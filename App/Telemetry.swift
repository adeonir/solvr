import Core
import Foundation
import Observation

protocol TelemetryTransport: Sendable {
    func send(_ report: TelemetryActionReport) async throws
    func send(_ report: TelemetryFailureReport) async throws
    func send(_ report: TelemetryCrashReport) async throws
    func send(_ report: TelemetryExternalFailureReport) async throws
}

struct TelemetryActionReport: Codable, Equatable, Sendable {
    let sessionToken: String
    let action: TelemetryAction
    let ordinal: Int
    let time: Date
}

enum TelemetryAction: String, Codable, Equatable, Sendable {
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

/// A failed app operation. The predefined values and a random identifier are everything a report says about it.
struct TelemetryFailureReport: Codable, Equatable, Sendable {
    /// A retry keeps the identifier, so Sentry does not count a report that arrives twice as two failures.
    var id = UUID()
    let operation: TelemetryOperation
    let category: TelemetryFailureCategory
}

enum TelemetryOperation: String, Codable, Equatable, Sendable {
    case listSheets, readSheet, createSheet, saveSheet, renameSheet, duplicateSheet, moveSheet, deleteSheet
    case listFolders, readFolder, createFolder, renameFolder, deleteFolder
    case setLaunchAtLogin, registerHotkey, startUpdater
}

enum TelemetryFailureCategory: String, Codable, Equatable, Sendable {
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
    private let delivery: TelemetryDelivery
    private let externalFailures: ExternalFailureTotals
    private let crashes: CrashDiagnostics?
    private let clock: any TelemetryClock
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
        self.clock = clock
        let isEnabled = defaults.object(forKey: Self.preferenceKey) as? Bool ?? true
        self.isEnabled = isEnabled
        let delivery = TelemetryDelivery(
            transport: transport,
            store: PendingTelemetryStore(folder: folder),
            clock: clock,
            isSending: isEnabled
        )
        self.delivery = delivery
        externalFailures = ExternalFailureTotals(folder: folder, clock: clock, onClose: delivery.deliver(saved:))
    }

    /// Recovers the reports that earlier runs could not deliver. Expired ones are deleted even while telemetry is off.
    func start() {
        delivery.start()
        externalFailures.start()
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
        delivery.deliver(.action(TelemetryActionReport(
            sessionToken: sessionToken,
            action: action,
            ordinal: nextOrdinal,
            time: clock.now
        )))
        nextOrdinal += 1
    }

    func recordFailure(of operation: TelemetryOperation, category: TelemetryFailureCategory) {
        guard isEnabled else { return }
        delivery.deliver(.failure(TelemetryFailureReport(operation: operation, category: category)))
    }

    func recordFailure(of operation: TelemetryOperation, error: any Error) {
        recordFailure(of: operation, category: TelemetryFailureCategory(error))
    }

    /// Without a destination no total would ever leave the disk, so nothing is counted.
    func recordExternalFailure(_ failure: ExternalServiceFailure) {
        guard isEnabled, delivery.hasDestination else { return }
        externalFailures.add(failure)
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
