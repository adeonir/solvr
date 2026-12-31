import Core
import Foundation
@testable import Solvr

/// Keeps the reports of a recorder in memory. Like the production service, it drops reports while it is stopped.
@MainActor
final class RecordedTelemetry: TelemetryService {
    private(set) var isStarted = false
    private(set) var actionReports: [TelemetryActionReport] = []
    private(set) var failures: [TelemetryFailureReport] = []
    private(set) var totals: [TelemetryExternalFailureReport] = []

    var actions: [TelemetryAction] {
        actionReports.map(\.action)
    }

    func start() {
        isStarted = true
    }

    func stop() {
        isStarted = false
    }

    func send(_ report: TelemetryActionReport) {
        guard isStarted else { return }
        actionReports.append(report)
    }

    func send(_ report: TelemetryFailureReport) {
        guard isStarted else { return }
        failures.append(report)
    }

    func send(_ report: TelemetryExternalFailureReport) {
        guard isStarted else { return }
        totals.append(report)
    }
}
