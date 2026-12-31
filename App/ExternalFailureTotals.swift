import Core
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

/// The number of failures of one source for one reason during one UTC hour.
struct TelemetryExternalFailureReport: Codable, Equatable, Sendable {
    /// Saved with the total, so Sentry does not count a total that is handed over twice as two.
    var id = UUID()
    let failure: ExternalServiceFailure
    /// The start of the hour.
    let hour: Date
    var count = 1
}

/// Counts the failures of external services on disk until their UTC hour ends, then hands each total over.
@MainActor
final class ExternalFailureTotals {
    private static let hourLength: TimeInterval = 60 * 60

    private let store: ExternalFailureStore
    private let clock: any TelemetryClock
    private let onClose: @MainActor (TelemetryExternalFailureReport) -> Void
    private var open: [TelemetryExternalFailureReport]
    private var isRunning = false
    private var closing: Task<Void, Never>?

    init(
        folder: URL,
        clock: any TelemetryClock,
        onClose: @escaping @MainActor (TelemetryExternalFailureReport) -> Void
    ) {
        store = ExternalFailureStore(folder: folder)
        self.clock = clock
        self.onClose = onClose
        open = store.load()
    }

    deinit {
        closing?.cancel()
    }

    func start() {
        isRunning = true
        closeEndedHours()
    }

    /// The totals stay on disk until the next start.
    func stop() {
        isRunning = false
        closing?.cancel()
        closing = nil
    }

    func add(_ failure: ExternalServiceFailure) {
        closeEndedHours()
        let hour = currentHour
        let index = open.firstIndex { $0.failure == failure && $0.hour == hour }
        if let index {
            open[index].count += 1
        } else {
            open.append(TelemetryExternalFailureReport(failure: failure, hour: hour))
        }
        store.save(open[index ?? open.endIndex - 1])
        scheduleClosing()
    }

    private var currentHour: Date {
        let hours = (clock.now.timeIntervalSince1970 / Self.hourLength).rounded(.down)
        return Date(timeIntervalSince1970: hours * Self.hourLength)
    }

    private func closeEndedHours() {
        guard isRunning else { return }
        let hour = currentHour
        let ended = open.filter { $0.hour < hour }
        open.removeAll { $0.hour < hour }
        for total in ended {
            onClose(total)
            store.delete(total.id)
        }
        scheduleClosing()
    }

    private func scheduleClosing() {
        closing?.cancel()
        closing = nil
        guard isRunning, let hour = open.map(\.hour).min() else { return }
        let clock = clock
        closing = Task { [weak self] in
            try? await clock.sleep(until: hour.addingTimeInterval(Self.hourLength))
            guard !Task.isCancelled else { return }
            self?.closeEndedHours()
        }
    }
}

/// Failures to read or write are dropped: a failure of telemetry is never reported.
private struct ExternalFailureStore {
    let folder: URL

    /// A file that cannot be decoded can never be sent, so it is deleted.
    func load() -> [TelemetryExternalFailureReport] {
        let files = (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
        return files.filter { $0.pathExtension == "json" }.compactMap { file in
            guard let data = try? Data(contentsOf: file) else { return nil }
            guard let total = try? JSONDecoder().decode(TelemetryExternalFailureReport.self, from: data) else {
                try? FileManager.default.removeItem(at: file)
                return nil
            }
            return total
        }
    }

    func save(_ total: TelemetryExternalFailureReport) {
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try? JSONEncoder().encode(total).write(to: file(for: total.id), options: .atomic)
    }

    func delete(_ id: UUID) {
        try? FileManager.default.removeItem(at: file(for: id))
    }

    private func file(for id: UUID) -> URL {
        folder.appending(path: "\(id.uuidString).json")
    }
}
