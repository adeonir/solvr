import Foundation

struct UpdaterSelection {
    let isDebugBuild: Bool
    let environment: [String: String]

    var usesSparkle: Bool {
        !isDebugBuild && environment[LaunchData.folderVariable] == nil
    }
}

@MainActor
protocol Updater: AnyObject {
    var installedVersion: String { get }
    var isAvailable: Bool { get }
    var canCheck: Bool { get }
    var isAutomaticUpdatesOn: Bool { get }
    var delegate: (any UpdaterDelegate)? { get set }
    func start() throws
    func check()
    func restartToUpdate()
    func setAutomaticUpdates(_ isOn: Bool)
}

@MainActor
protocol UpdaterDelegate: AnyObject {
    func updaterDidStartCheck()
    func updaterDidFindNoNewerVersion()
    func updaterNeedsNewerMacOS(version: String)
    func updaterDidFail(message: String)
    func updaterIsReadyToInstall(version: String)
    func updaterDidShowUpdateWindow()
    func updaterDidFinishCheck()
    func updaterDidChangeAutomaticUpdates(isOn: Bool)
}

/// An updater that never checks, downloads, or installs a version.
@MainActor
final class UnavailableUpdater: Updater {
    weak var delegate: (any UpdaterDelegate)?

    var installedVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    var isAvailable: Bool {
        false
    }

    var canCheck: Bool {
        false
    }

    var isAutomaticUpdatesOn: Bool {
        true
    }

    func start() throws {}

    func check() {}

    func restartToUpdate() {}

    func setAutomaticUpdates(_: Bool) {}
}
