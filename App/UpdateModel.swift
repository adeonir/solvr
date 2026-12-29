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
    }

    let installedVersion: String
    private(set) var state: State = .idle
    private(set) var isAutomaticUpdatesOn: Bool
    private(set) var isEnabled: Bool
    private(set) var isChecking = false

    @ObservationIgnored private let updater: Updater
    @ObservationIgnored private let logger = Logger(subsystem: "Solvr", category: "Updates")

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
        isEnabled && updater.canCheck && !isChecking
    }

    var canSetAutomaticUpdates: Bool {
        isEnabled
    }

    func checkForUpdates() {
        guard canCheckForUpdates else { return }
        isChecking = true
        state = .checking
        updater.check()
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
        state = .upToDate
    }

    func updaterNeedsNewerMacOS(version: String) {
        state = .needsNewerMacOS(version: version)
    }

    func updaterDidFail(message: String) {
        state = .failed(message: message)
    }

    func updaterIsReadyToInstall(version _: String) {}

    func updaterDidShowUpdateWindow() {
        state = .idle
    }

    func updaterDidFinishCheck() {
        isChecking = false
        if state == .checking {
            state = .idle
        }
    }
}
