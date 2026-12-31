import Foundation
import Observation

protocol TelemetryTransport: Sendable {
    func send(_ report: TelemetryActionReport) async throws
    func send(_ report: TelemetryCrashReport) async throws
}

struct TelemetryActionReport: Equatable, Sendable {
    let sessionToken: String
    let action: TelemetryAction
    let ordinal: Int
}

enum TelemetryAction: String, Equatable, Sendable {
    case launch
    case openSheet
}

@MainActor
@Observable
final class TelemetryRecorder {
    static let preferenceKey = "telemetryEnabled"

    private let defaults: UserDefaults
    private let transport: (any TelemetryTransport)?
    private let crashes: CrashDiagnostics?
    private let sessionToken = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
    private var nextOrdinal = 1
    private var deliveries: [UUID: Task<Void, Never>] = [:]

    private(set) var isEnabled: Bool

    init(defaults: UserDefaults, transport: (any TelemetryTransport)?, crashes: CrashDiagnostics? = nil) {
        self.defaults = defaults
        self.transport = transport
        self.crashes = crashes
        isEnabled = defaults.object(forKey: Self.preferenceKey) as? Bool ?? true
    }

    func setEnabled(_ isOn: Bool) {
        guard isOn != isEnabled else { return }
        defaults.set(isOn, forKey: Self.preferenceKey)
        isEnabled = isOn
        guard !isOn else {
            startCrashReporting()
            return
        }
        crashes?.stopCapture()
        for delivery in deliveries.values {
            delivery.cancel()
        }
        deliveries.removeAll()
    }

    func record(_ action: TelemetryAction) {
        guard isEnabled, let transport else { return }
        let report = TelemetryActionReport(sessionToken: sessionToken, action: action, ordinal: nextOrdinal)
        nextOrdinal += 1
        deliver { try? await transport.send(report) }
    }

    /// Captures a crash of this run and reports the crashes of previous runs.
    func startCrashReporting() {
        guard isEnabled, let transport, let crashes else { return }
        crashes.startCapture()
        for record in crashes.records() {
            deliver {
                try? await transport.send(record.report)
                // Turning telemetry off cancels the send, and the record waits for telemetry to be on again.
                guard !Task.isCancelled else { return }
                crashes.delete(record)
            }
        }
    }

    private func deliver(_ send: @escaping @MainActor () async -> Void) {
        let id = UUID()
        deliveries[id] = Task { [weak self] in
            guard !Task.isCancelled else { return }
            await send()
            self?.deliveries[id] = nil
        }
    }
}
