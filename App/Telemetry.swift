import Core
import Foundation
import Observation

/// Reports sent between `start` and `stop` are delivered in the background.
@MainActor
protocol TelemetryService {
    func start()
    func stop()
    func send(_ report: TelemetryActionReport)
    func send(_ report: TelemetryFailureReport)
    func send(_ report: TelemetryExternalFailureReport)
}

struct TelemetryActionReport: Equatable {
    let action: TelemetryAction
    let ordinal: Int
}

enum TelemetryAction: String {
    case launch
    case openSheet
    case openWindowFromHotkey
    case openWindowFromMenu
    case changePreference
    case checkForUpdates
    case createSheet
    case editSheet
    case renameSheet
    case duplicateSheet
    case moveSheet
    case deleteSheet
    case recoverSheet
    case deleteSheetPermanently
    case createFolder
    case deleteFolder
    case changeSortOrder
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

/// A failed app operation. The predefined values are everything a report says about it.
struct TelemetryFailureReport: Equatable {
    let operation: TelemetryOperation
    let category: TelemetryFailureCategory
}

enum TelemetryOperation: String {
    case listSheets, readSheet, createSheet, saveSheet, renameSheet, duplicateSheet, moveSheet, deleteSheet, recoverSheet, deleteSheetPermanently
    case listFolders, readFolder, createFolder, renameFolder, deleteFolder
    case setLaunchAtLogin, registerHotkey, startUpdater
}

enum TelemetryFailureCategory: String {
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
    private let service: (any TelemetryService)?
    private let externalFailures: ExternalFailureTotals
    private var nextOrdinal = 1

    private(set) var isEnabled: Bool

    /// Without a service nothing is recorded.
    init(
        defaults: UserDefaults,
        service: (any TelemetryService)?,
        externalFailures folder: URL,
        clock: any TelemetryClock = SystemTelemetryClock()
    ) {
        self.defaults = defaults
        self.service = service
        isEnabled = defaults.object(forKey: Self.preferenceKey) as? Bool ?? true
        externalFailures = ExternalFailureTotals(folder: folder, clock: clock) { service?.send($0) }
        if isEnabled {
            start()
        }
    }

    func setEnabled(_ isOn: Bool) {
        guard isOn != isEnabled else { return }
        defaults.set(isOn, forKey: Self.preferenceKey)
        isEnabled = isOn
        if isOn {
            start()
        } else {
            externalFailures.stop()
            service?.stop()
        }
    }

    private func start() {
        guard let service else { return }
        service.start()
        externalFailures.start()
    }

    func record(_ action: TelemetryAction) {
        guard isEnabled else { return }
        service?.send(TelemetryActionReport(action: action, ordinal: nextOrdinal))
        nextOrdinal += 1
    }

    func recordFailure(of operation: TelemetryOperation, category: TelemetryFailureCategory) {
        guard isEnabled else { return }
        service?.send(TelemetryFailureReport(operation: operation, category: category))
    }

    func recordFailure(of operation: TelemetryOperation, error: any Error) {
        recordFailure(of: operation, category: TelemetryFailureCategory(error))
    }

    func recordExternalFailure(_ failure: ExternalServiceFailure) {
        guard isEnabled, service != nil else { return }
        externalFailures.add(failure)
    }
}
