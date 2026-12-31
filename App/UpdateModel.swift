import Foundation
import Observation
import OSLog

@MainActor
@Observable
final class UpdateModel: UpdaterDelegate {
    enum State: Equatable {
        case idle
        case checking
        case upToDate
        case needsNewerMacOS(version: String)
        case failed(message: String)
        case ready(version: String)
        case installFailed(version: String, message: String)
    }

    let installedVersion: String
    private(set) var state: State = .idle
    private(set) var isAutomaticUpdatesOn: Bool
    private(set) var isEnabled: Bool
    private(set) var isChecking = false

    @ObservationIgnored private let updater: Updater
    @ObservationIgnored private let telemetry: TelemetryRecorder?
    @ObservationIgnored private let logger = Logger(subsystem: "Solvr", category: "Updates")
    @ObservationIgnored private var pendingCheck = false
    @ObservationIgnored private var isRestarting = false

    init(updater: Updater, telemetry: TelemetryRecorder? = nil) {
        self.updater = updater
        self.telemetry = telemetry
        installedVersion = updater.installedVersion
        isAutomaticUpdatesOn = updater.isAutomaticUpdatesOn
        isEnabled = updater.isAvailable
        guard updater.isAvailable else { return }
        updater.delegate = self
        do {
            try updater.start()
        } catch {
            logger.error("Could not start the updater: \(error.localizedDescription, privacy: .public)")
            telemetry?.recordFailure(of: .startUpdater, category: .systemRefused)
            isEnabled = false
        }
    }

    var canCheckForUpdates: Bool {
        isEnabled && !isChecking
    }

    var canSetAutomaticUpdates: Bool {
        isEnabled
    }

    var isReadyToInstall: Bool {
        isReady
    }

    var canRestartToUpdate: Bool {
        isEnabled && isReady
    }

    private var isReady: Bool {
        switch state {
        case .ready, .installFailed:
            true
        default:
            false
        }
    }

    private var readyVersion: String? {
        switch state {
        case let .ready(version):
            version
        case let .installFailed(version, _):
            version
        default:
            nil
        }
    }

    func checkForUpdates() {
        guard canCheckForUpdates, !isReady else { return }
        isChecking = true
        state = .checking
        telemetry?.record(.checkForUpdates)
        if updater.canCheck {
            updater.check()
        } else {
            pendingCheck = true
        }
    }

    func restartToUpdate() {
        guard canRestartToUpdate else { return }
        isRestarting = true
        updater.restartToUpdate()
    }

    func setAutomaticUpdates(_ isOn: Bool) {
        guard canSetAutomaticUpdates else { return }
        updater.setAutomaticUpdates(isOn)
        showAutomaticUpdates(updater.isAutomaticUpdatesOn)
    }

    func updaterDidStartCheck() {
        guard !isReady else { return }
        state = .checking
    }

    func updaterDidFindNoNewerVersion() {
        guard !isReady else { return }
        state = .upToDate
    }

    func updaterNeedsNewerMacOS(version: String) {
        guard !isReady else { return }
        state = .needsNewerMacOS(version: version)
    }

    func updaterDidFail(message: String) {
        if isRestarting {
            isRestarting = false
            if let version = readyVersion {
                state = .installFailed(version: version, message: message)
                return
            }
        }
        guard !isReady else { return }
        state = .failed(message: message)
    }

    func updaterIsReadyToInstall(version: String) {
        isRestarting = false
        state = .ready(version: version)
    }

    func updaterDidShowUpdateWindow() {
        pendingCheck = false
        isRestarting = false
        if case let .installFailed(version, _) = state {
            state = .ready(version: version)
            return
        }
        guard !isReady else { return }
        state = .idle
    }

    func updaterDidChangeAutomaticUpdates(isOn: Bool) {
        showAutomaticUpdates(isOn)
    }

    private func showAutomaticUpdates(_ isOn: Bool) {
        guard isOn != isAutomaticUpdatesOn else { return }
        isAutomaticUpdatesOn = isOn
        telemetry?.record(.changePreference)
    }

    func updaterDidFinishCheck() {
        isRestarting = false
        if pendingCheck, !isReady {
            if updater.canCheck {
                pendingCheck = false
                updater.check()
                return
            }
            return
        }
        pendingCheck = false
        isChecking = false
        if state == .checking {
            state = .idle
        }
    }
}
