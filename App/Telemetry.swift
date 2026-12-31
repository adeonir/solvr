import Foundation
import Observation

protocol TelemetryTransport: Sendable {
    func send(_ report: TelemetryActionReport) async throws
    func send(_ report: TelemetryCrashReport) async throws
}

struct TelemetryActionReport: Codable, Equatable, Sendable {
    let sessionToken: String
    let action: TelemetryAction
    let ordinal: Int
}

enum TelemetryAction: String, Codable, Equatable, Sendable {
    case launch
    case openSheet
}

@MainActor
@Observable
final class TelemetryRecorder {
    static let preferenceKey = "telemetryEnabled"

    private let defaults: UserDefaults
    private let delivery: TelemetryDelivery
    private let crashes: CrashDiagnostics?
    private let sessionToken = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
    private var nextOrdinal = 1

    private(set) var isEnabled: Bool

    init(
        defaults: UserDefaults,
        transport: (any TelemetryTransport)?,
        pendingReports folder: URL,
        crashes: CrashDiagnostics? = nil,
        clock: any TelemetryClock = SystemTelemetryClock()
    ) {
        self.defaults = defaults
        self.crashes = crashes
        let isEnabled = defaults.object(forKey: Self.preferenceKey) as? Bool ?? true
        self.isEnabled = isEnabled
        delivery = TelemetryDelivery(
            transport: transport,
            store: PendingTelemetryStore(folder: folder),
            clock: clock,
            isSending: isEnabled
        )
    }

    /// Recovers the reports that earlier runs could not deliver. Expired ones are deleted even while telemetry is off.
    func start() {
        delivery.start()
    }

    func setEnabled(_ isOn: Bool) {
        guard isOn != isEnabled else { return }
        defaults.set(isOn, forKey: Self.preferenceKey)
        isEnabled = isOn
        if isOn {
            delivery.resume()
            startCrashReporting()
        } else {
            crashes?.stopCapture()
            delivery.suspend()
        }
    }

    func record(_ action: TelemetryAction) {
        guard isEnabled else { return }
        delivery.deliver(.action(TelemetryActionReport(sessionToken: sessionToken, action: action, ordinal: nextOrdinal)))
        nextOrdinal += 1
    }

    /// Captures a crash of this run and reports the crashes of previous runs.
    func startCrashReporting() {
        guard isEnabled, delivery.hasDestination, let crashes else { return }
        crashes.startCapture()
        for record in crashes.records() {
            // Turning telemetry off cancels the send, and the record waits for telemetry to be on again.
            delivery.deliver(.crash(record.report)) { crashes.delete(record) }
        }
    }
}
