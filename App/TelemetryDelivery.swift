import Foundation

protocol TelemetryClock: Sendable {
    var now: Date { get }
    func sleep(until date: Date) async throws
}

struct SystemTelemetryClock: TelemetryClock {
    var now: Date { Date() }

    func sleep(until date: Date) async throws {
        try await Task.sleep(for: .seconds(max(0, date.timeIntervalSince(now))))
    }
}

enum TelemetryReport: Codable, Equatable, Sendable {
    case action(TelemetryActionReport)
    case crash(TelemetryCrashReport)
    case externalFailure(TelemetryExternalFailureReport)
    case failure(TelemetryFailureReport)
}

struct PendingTelemetryReport: Codable, Equatable, Sendable {
    let id: UUID
    let report: TelemetryReport
    /// Missing until a send of the report fails.
    var deadline: Date?
}

/// Failures to read or write are dropped: a failure of telemetry is never reported.
struct PendingTelemetryStore {
    let folder: URL
    var fileExtension = "json"

    /// A file that cannot be decoded can never be sent, so it is deleted.
    func load() -> [PendingTelemetryReport] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == fileExtension }.compactMap { file in
            guard let data = try? Data(contentsOf: file) else { return nil }
            guard let entry = try? JSONDecoder().decode(PendingTelemetryReport.self, from: data) else {
                try? FileManager.default.removeItem(at: file)
                return nil
            }
            return entry
        }
    }

    /// Returns whether the report is on disk.
    func save(_ entry: PendingTelemetryReport) -> Bool {
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try JSONEncoder().encode(entry).write(to: file(for: entry.id), options: .atomic)
            return true
        } catch {
            return false
        }
    }

    func delete(_ id: UUID) {
        try? FileManager.default.removeItem(at: file(for: id))
    }

    /// Moves a report in one step, so that it is never in both stores. Returns whether it moved.
    func move(_ id: UUID, to other: PendingTelemetryStore) -> Bool {
        (try? FileManager.default.moveItem(at: file(for: id), to: other.file(for: id))) != nil
    }

    private func file(for id: UUID) -> URL {
        folder.appending(path: "\(id.uuidString).\(fileExtension)")
    }
}

/// Sends reports and keeps each one that fails until it is acknowledged or 24 hours pass from its first failure.
@MainActor
final class TelemetryDelivery {
    private static let lifetime: TimeInterval = 24 * 60 * 60
    private static let firstRetryDelay: TimeInterval = 60
    private static let longestRetryDelay: TimeInterval = 60 * 60

    private let transport: (any TelemetryTransport)?
    private let store: PendingTelemetryStore
    private let clock: any TelemetryClock
    private var isSending: Bool
    private var pending: [UUID: PendingTelemetryReport]
    private var sends: [UUID: Task<Void, Never>] = [:]
    private var retries: Task<Void, Never>?
    private var expiry: Task<Void, Never>?

    init(
        transport: (any TelemetryTransport)?,
        store: PendingTelemetryStore,
        clock: any TelemetryClock,
        isSending: Bool
    ) {
        self.transport = transport
        self.store = store
        self.clock = clock
        self.isSending = isSending
        pending = Dictionary(store.load().map { ($0.id, $0) }) { first, _ in first }
    }

    var hasDestination: Bool {
        transport != nil
    }

    deinit {
        retries?.cancel()
        expiry?.cancel()
    }

    func start() {
        deleteExpired()
        scheduleExpiry()
        scheduleRetries(after: 0)
    }

    func resume() {
        isSending = true
        scheduleRetries(after: 0)
    }

    /// Expiry stays scheduled, because expired reports are deleted while telemetry is off too.
    func suspend() {
        isSending = false
        retries?.cancel()
        retries = nil
        for send in sends.values {
            send.cancel()
        }
        sends.removeAll()
    }

    /// Calls `onSecured` once the report is acknowledged or saved for a retry. A cancelled send never calls it.
    func deliver(_ report: TelemetryReport, onSecured: @escaping @MainActor () -> Void = {}) {
        let id = UUID()
        send(report, id: id, onSuccess: onSecured) { [weak self] in
            if self?.keep(report, id: id) == true {
                onSecured()
            }
        }
    }

    /// Takes a report that is already on disk and whose first send is still to come.
    func deliver(saved entry: PendingTelemetryReport) {
        pending[entry.id] = entry
        guard isSending else { return }
        sendPending(entry)
    }

    @discardableResult
    private func sendPending(_ entry: PendingTelemetryReport) -> Task<Void, Never>? {
        send(entry.report, id: entry.id, onFailure: { [weak self] in
            guard entry.deadline == nil else { return }
            self?.keep(entry.report, id: entry.id)
        })
    }

    private func send(
        _ report: TelemetryReport,
        id: UUID,
        onSuccess: @escaping @MainActor () -> Void = {},
        onFailure: @escaping @MainActor () -> Void = {}
    ) -> Task<Void, Never>? {
        guard let transport else { return nil }
        let task = Task { [weak self] in
            guard !Task.isCancelled else { return }
            do {
                switch report {
                case let .action(action): try await transport.send(action)
                case let .crash(crash): try await transport.send(crash)
                case let .externalFailure(total): try await transport.send(total)
                case let .failure(failure): try await transport.send(failure)
                }
                self?.delete(id)
                onSuccess()
            } catch is CancellationError {
            } catch let error as URLError where error.code == .cancelled {
            } catch {
                onFailure()
            }
            // Whoever cancels a send removes it, and a new send of the same report can already be in its place.
            if !Task.isCancelled {
                self?.sends[id] = nil
            }
        }
        sends[id] = task
        return task
    }

    /// Returns whether the report is on disk.
    @discardableResult
    private func keep(_ report: TelemetryReport, id: UUID) -> Bool {
        let entry = PendingTelemetryReport(id: id, report: report, deadline: clock.now.addingTimeInterval(Self.lifetime))
        pending[id] = entry
        let isSaved = store.save(entry)
        scheduleExpiry()
        scheduleRetries(after: Self.firstRetryDelay)
        return isSaved
    }

    private func delete(_ id: UUID) {
        guard pending.removeValue(forKey: id) != nil else { return }
        store.delete(id)
    }

    private func scheduleRetries(after firstDelay: TimeInterval) {
        guard isSending, transport != nil, retries == nil, !pending.isEmpty else { return }
        let clock = clock
        let firstRetry = clock.now.addingTimeInterval(firstDelay)
        retries = Task { [weak self] in
            var delay = firstDelay
            var next = firstRetry
            while true {
                try? await clock.sleep(until: next)
                guard !Task.isCancelled, await self?.retryPending() == true else { return }
                delay = min(max(delay * 2, Self.firstRetryDelay), Self.longestRetryDelay)
                next = clock.now.addingTimeInterval(delay)
            }
        }
    }

    /// Returns whether another round is needed.
    private func retryPending() async -> Bool {
        for entry in pending.values.sorted(by: { ($0.deadline ?? .distantFuture) < ($1.deadline ?? .distantFuture) }) {
            deleteExpired()
            guard let entry = pending[entry.id], sends[entry.id] == nil else { continue }
            await sendPending(entry)?.value
            guard !Task.isCancelled else { return false }
        }
        guard pending.isEmpty else { return true }
        retries = nil
        return false
    }

    private func scheduleExpiry() {
        expiry?.cancel()
        expiry = nil
        guard let next = pending.values.compactMap(\.deadline).min() else { return }
        let clock = clock
        expiry = Task { [weak self] in
            try? await clock.sleep(until: next)
            guard !Task.isCancelled else { return }
            self?.deleteExpired()
            self?.scheduleExpiry()
        }
    }

    private func deleteExpired() {
        let now = clock.now
        for entry in pending.values where entry.deadline.map({ $0 <= now }) == true {
            sends.removeValue(forKey: entry.id)?.cancel()
            delete(entry.id)
        }
    }
}
