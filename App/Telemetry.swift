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
    case createSheet
    case editSheet
    case renameSheet
    case duplicateSheet
    case moveSheet
    case deleteSheet
    case createFolder
    case deleteFolder
    case changeSortOrder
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
