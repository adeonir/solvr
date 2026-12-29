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
    }

    let installedVersion: String
    private(set) var state: State = .idle
    private(set) var isAutomaticUpdatesOn: Bool
    private(set) var isEnabled: Bool
    private(set) var isChecking = false

    @ObservationIgnored private let updater: Updater
    @ObservationIgnored private let logger = Logger(subsystem: "Solvr", category: "Updates")
    @ObservationIgnored private var pendingCheck = false

    init(updater: Updater) {
        self.updater = updater
        installedVersion = updater.installedVersion
        isAutomaticUpdatesOn = updater.isAutomaticUpdatesOn
        isEnabled = updater.isAvailable
        guard updater.isAvailable else { return }
        updater.delegate = self
        do {
            try updater.start()
        } catch {
            logger.error("Could not start the updater: \(error.localizedDescription, privacy: .public)")
            isEnabled = false
        }
    }

    var canCheckForUpdates: Bool {
        isEnabled && !isChecking
    }

    var canSetAutomaticUpdates: Bool {
        isEnabled
    }

    private var isReady: Bool {
        if case .ready = state {
            return true
        }
        return false
    }

    func checkForUpdates() {
        guard canCheckForUpdates, !isReady else { return }
        isChecking = true
        state = .checking
        if updater.canCheck {
            updater.check()
        } else {
            pendingCheck = true
        }
    }

    func setAutomaticUpdates(_ isOn: Bool) {
        guard canSetAutomaticUpdates else { return }
        updater.setAutomaticUpdates(isOn)
        isAutomaticUpdatesOn = updater.isAutomaticUpdatesOn
    }

    func updaterDidStartCheck() {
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
        guard !isReady else { return }
        state = .failed(message: message)
    }

    func updaterIsReadyToInstall(version: String) {
        state = .ready(version: version)
    }

    func updaterDidShowUpdateWindow() {
        pendingCheck = false
        guard !isReady else { return }
        state = .idle
    }

    func updaterDidChangeAutomaticUpdates(isOn: Bool) {
        isAutomaticUpdatesOn = isOn
    }

    func updaterDidFinishCheck() {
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
