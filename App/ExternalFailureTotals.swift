import Core
import Foundation

/// The number of failures of one source for one reason during one UTC hour.
struct TelemetryExternalFailureReport: Codable, Equatable, Sendable {
    /// A retry keeps the identifier, so Sentry does not count a total that arrives twice as two.
    var id = UUID()
    let failure: ExternalServiceFailure
    /// The start of the hour.
    let hour: Date
    var count = 1
}

/// Counts the failures of external services on disk until their UTC hour ends, then hands each total over once.
@MainActor
final class ExternalFailureTotals {
    private static let hourLength: TimeInterval = 60 * 60

    private let openStore: PendingTelemetryStore
    private let pendingStore: PendingTelemetryStore
    private let clock: any TelemetryClock
    private let onClose: @MainActor (PendingTelemetryReport) -> Void
    private var open: [TelemetryExternalFailureReport]
    private var closing: Task<Void, Never>?

    /// `onClose` receives a total that is already saved as a pending report in `folder`.
    init(folder: URL, clock: any TelemetryClock, onClose: @escaping @MainActor (PendingTelemetryReport) -> Void) {
        openStore = PendingTelemetryStore(folder: folder, fileExtension: "open")
        pendingStore = PendingTelemetryStore(folder: folder)
        self.clock = clock
        self.onClose = onClose
        open = openStore.load().compactMap {
            guard case let .externalFailure(total) = $0.report else { return nil }
            return total
        }
    }

    deinit {
        closing?.cancel()
    }

    func start() {
        closeEndedHours()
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
        _ = openStore.save(entry(for: open[index ?? open.endIndex - 1]))
        scheduleClosing()
    }

    private var currentHour: Date {
        let hours = (clock.now.timeIntervalSince1970 / Self.hourLength).rounded(.down)
        return Date(timeIntervalSince1970: hours * Self.hourLength)
    }

    private func entry(for total: TelemetryExternalFailureReport) -> PendingTelemetryReport {
        PendingTelemetryReport(id: total.id, report: .externalFailure(total))
    }

    private func closeEndedHours() {
        let hour = currentHour
        let ended = open.filter { $0.hour < hour }
        open.removeAll { $0.hour < hour }
        for total in ended {
            // A total that could not be saved, as on a full disk, is still sent from memory.
            if !openStore.move(total.id, to: pendingStore) {
                openStore.delete(total.id)
            }
            onClose(entry(for: total))
        }
        scheduleClosing()
    }

    private func scheduleClosing() {
        closing?.cancel()
        closing = nil
        guard let hour = open.map(\.hour).min() else { return }
        let clock = clock
        closing = Task { [weak self] in
            try? await clock.sleep(until: hour.addingTimeInterval(Self.hourLength))
            guard !Task.isCancelled else { return }
            self?.closeEndedHours()
        }
    }
}
