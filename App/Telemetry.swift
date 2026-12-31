import Foundation
import Observation

protocol TelemetryTransport: Sendable {
    func send(_ report: TelemetryActionReport) async throws
    func send(_ report: TelemetryFailureReport) async throws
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

/// A failed app operation. The predefined values are everything a report says about it.
struct TelemetryFailureReport: Equatable, Sendable {
    let operation: TelemetryOperation
    let category: TelemetryFailureCategory
}

enum TelemetryOperation: String, Equatable, Sendable {
    case listSheets, readSheet, createSheet, saveSheet, renameSheet, duplicateSheet, moveSheet, deleteSheet
    case listFolders, readFolder, createFolder, renameFolder, deleteFolder
    case setLaunchAtLogin, registerHotkey, startUpdater
}

enum TelemetryFailureCategory: String, Equatable, Sendable {
    case missingFile, accessDenied, diskFull, invalidData, unreadableFile, systemRefused, unknown

    init(_ error: any Error) {
        if error is DecodingError {
            self = .invalidData
            return
        }
        switch (error as? CocoaError)?.code {
        case .fileNoSuchFile, .fileReadNoSuchFile: self = .missingFile
        case .fileReadNoPermission, .fileWriteNoPermission, .fileWriteVolumeReadOnly: self = .accessDenied
        case .fileWriteOutOfSpace: self = .diskFull
        case .fileReadCorruptFile, .fileReadInapplicableStringEncoding: self = .invalidData
        default: self = .unknown
        }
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
        deliver { try await transport.send(report) }
    }

    func recordFailure(of operation: TelemetryOperation, category: TelemetryFailureCategory) {
        guard isEnabled, let transport else { return }
        let report = TelemetryFailureReport(operation: operation, category: category)
        deliver { try await transport.send(report) }
    }

    func recordFailure(of operation: TelemetryOperation, error: any Error) {
        recordFailure(of: operation, category: TelemetryFailureCategory(error))
    }

    private func deliver(_ send: @escaping @Sendable () async throws -> Void) {
        let id = UUID()
        deliveries[id] = Task { [weak self] in
            guard !Task.isCancelled else { return }
            try? await send()
            self?.deliveries[id] = nil
        }
    }
}
