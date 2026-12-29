import Foundation
import Observation
import OSLog

@MainActor
@Observable
final class UpdateModel {
    enum State: Equatable {
        case idle
    }

    let installedVersion: String
    private(set) var state: State = .idle
    private(set) var isAutomaticUpdatesOn: Bool
    private(set) var isEnabled: Bool

    @ObservationIgnored private let updater: Updater
    @ObservationIgnored private let logger = Logger(subsystem: "Solvr", category: "Updates")

    init(updater: Updater) {
        self.updater = updater
        installedVersion = updater.installedVersion
        isAutomaticUpdatesOn = updater.isAutomaticUpdatesOn
        isEnabled = updater.isAvailable
        guard updater.isAvailable else { return }
        do {
            try updater.start()
        } catch {
            logger.error("Could not start the updater: \(error.localizedDescription, privacy: .public)")
            isEnabled = false
        }
    }

    var canCheckForUpdates: Bool {
        isEnabled && updater.canCheck
    }

    var canSetAutomaticUpdates: Bool {
        isEnabled
    }

    func checkForUpdates() {
        guard canCheckForUpdates else { return }
        updater.check()
    }

    func setAutomaticUpdates(_ isOn: Bool) {
        guard canSetAutomaticUpdates else { return }
        updater.setAutomaticUpdates(isOn)
        isAutomaticUpdatesOn = updater.isAutomaticUpdatesOn
    }
}
