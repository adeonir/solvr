import Foundation
import Observation

protocol TelemetryTransport: Sendable {
    func send(_ report: TelemetryActionReport) async throws
}

struct TelemetryActionReport: Equatable, Sendable {
    let sessionToken: String
    let action: TelemetryAction
    let ordinal: Int
}

enum TelemetryAction: String, Equatable, Sendable {
    case launch
    case openSheet
    case openWindowFromHotkey
    case openWindowFromMenu
    case changePreference
    case checkForUpdates
}

/// The value of a preference that a field edits, as it was last recorded. A field stores each keystroke, so
/// the change counts once, when the edit ends.
struct PreferenceBaseline<Value: Equatable> {
    private var value: Value?

    mutating func start(at value: Value) {
        self.value = value
    }

    mutating func commit(_ value: Value) -> Bool {
        guard let previous = self.value, previous != value else { return false }
        self.value = value
        return true
    }
}

@MainActor
@Observable
final class TelemetryRecorder {
    static let preferenceKey = "telemetryEnabled"

    private let defaults: UserDefaults
    private let transport: (any TelemetryTransport)?
    private let sessionToken = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
    private var nextOrdinal = 1
    private var deliveries: [UUID: Task<Void, Never>] = [:]

    private(set) var isEnabled: Bool

    init(defaults: UserDefaults, transport: (any TelemetryTransport)?) {
        self.defaults = defaults
        self.transport = transport
        isEnabled = defaults.object(forKey: Self.preferenceKey) as? Bool ?? true
    }

    func setEnabled(_ isOn: Bool) {
        defaults.set(isOn, forKey: Self.preferenceKey)
        isEnabled = isOn
        guard !isOn else { return }
        for delivery in deliveries.values {
            delivery.cancel()
        }
        deliveries.removeAll()
    }

    func record(_ action: TelemetryAction) {
        guard isEnabled, let transport else { return }
        let report = TelemetryActionReport(sessionToken: sessionToken, action: action, ordinal: nextOrdinal)
        nextOrdinal += 1
        let id = UUID()
        deliveries[id] = Task { [weak self] in
            guard !Task.isCancelled else { return }
            try? await transport.send(report)
            self?.deliveries[id] = nil
        }
    }
}
