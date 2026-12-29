import Foundation
import Sparkle

@MainActor
final class SparkleUpdater: NSObject, Updater {
    weak var delegate: (any UpdaterDelegate)?

    private let userDriver: SparkleUserDriver
    private let updaterDelegate: SparkleUpdaterDelegateProxy
    private let updater: SPUUpdater
    private var automaticDownloadsObservation: NSKeyValueObservation?

    var installedVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
    }

    var isAvailable: Bool {
        true
    }

    var canCheck: Bool {
        updater.canCheckForUpdates
    }

    var isAutomaticUpdatesOn: Bool {
        updater.automaticallyChecksForUpdates && updater.automaticallyDownloadsUpdates
    }

    override init() {
        let standardDriver = SPUStandardUserDriver(hostBundle: .main, delegate: nil)
        let driver = SparkleUserDriver(standard: standardDriver)
        let proxy = SparkleUpdaterDelegateProxy()
        userDriver = driver
        updaterDelegate = proxy
        updater = SPUUpdater(hostBundle: .main, applicationBundle: .main, userDriver: driver, delegate: proxy)
        super.init()
        driver.owner = self
        proxy.owner = self
        automaticDownloadsObservation = updater.observe(\.automaticallyDownloadsUpdates, options: [.new]) { [weak self] updater, _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if !updater.automaticallyDownloadsUpdates, updater.automaticallyChecksForUpdates {
                    updater.automaticallyChecksForUpdates = false
                }
                let isOn = updater.automaticallyChecksForUpdates && updater.automaticallyDownloadsUpdates
                delegate?.updaterDidChangeAutomaticUpdates(isOn: isOn)
            }
        }
    }

    func start() throws {
        try updater.start()
    }

    func check() {
        userDriver.checkStarted()
        updater.checkForUpdates()
    }

    func restartToUpdate() {
        userDriver.checkStarted()
        updater.checkForUpdates()
    }

    func setAutomaticUpdates(_ isOn: Bool) {
        // Sparkle ignores changes to automatic downloads while automatic checks are off.
        if isOn {
            updater.automaticallyChecksForUpdates = true
            updater.automaticallyDownloadsUpdates = true
        } else {
            updater.automaticallyDownloadsUpdates = false
            updater.automaticallyChecksForUpdates = false
        }
    }

    fileprivate func updateCycleFinished() {
        userDriver.checkFinished()
        delegate?.updaterDidFinishCheck()
    }

    fileprivate func willInstallUpdateOnQuit(item: SUAppcastItem) -> Bool {
        delegate?.updaterIsReadyToInstall(version: item.displayVersionString)
        return false
    }
}

@MainActor
private final class SparkleUpdaterDelegateProxy: NSObject, SPUUpdaterDelegate {
    weak var owner: SparkleUpdater?

    func updater(
        _: SPUUpdater,
        didFinishUpdateCycleFor _: SPUUpdateCheck,
        error _: (any Error)?
    ) {
        owner?.updateCycleFinished()
    }

    func updater(
        _: SPUUpdater,
        willInstallUpdateOnQuit item: SUAppcastItem,
        immediateInstallationBlock _: @escaping () -> Void
    ) -> Bool {
        owner?.willInstallUpdateOnQuit(item: item) ?? false
    }
}

@MainActor
private final class SparkleUserDriver: NSObject, SPUUserDriver {
    weak var owner: SparkleUpdater?

    private let standard: SPUStandardUserDriver
    private var hasShownUpdateWindow = false

    init(standard: SPUStandardUserDriver) {
        self.standard = standard
        super.init()
    }

    func checkStarted() {
        hasShownUpdateWindow = false
    }

    func checkFinished() {
        hasShownUpdateWindow = false
    }

    func show(_ request: SPUUpdatePermissionRequest) async -> SUUpdatePermissionResponse {
        await standard.show(request)
    }

    func showUserInitiatedUpdateCheck(cancellation _: @escaping () -> Void) {
        hasShownUpdateWindow = false
        owner?.delegate?.updaterDidStartCheck()
    }

    func showUpdateFound(with appcastItem: SUAppcastItem, state: SPUUserUpdateState) async -> SPUUserUpdateChoice {
        if state.userInitiated, state.stage == .installing {
            return .install
        }
        hasShownUpdateWindow = true
        owner?.delegate?.updaterDidShowUpdateWindow()
        return await standard.showUpdateFound(with: appcastItem, state: state)
    }

    func showUpdateReleaseNotes(with downloadData: SPUDownloadData) {
        guard hasShownUpdateWindow else { return }
        standard.showUpdateReleaseNotes(with: downloadData)
    }

    func showUpdateReleaseNotesFailedToDownloadWithError(_ error: any Error) {
        guard hasShownUpdateWindow else { return }
        standard.showUpdateReleaseNotesFailedToDownloadWithError(error)
    }

    func showUpdateNotFoundWithError(_ error: any Error) async {
        if hasShownUpdateWindow {
            await standard.showUpdateNotFoundWithError(error)
            return
        }
        let nsError = error as NSError
        let reason = (nsError.userInfo[SPUNoUpdateFoundReasonKey] as? NSNumber)
            .flatMap { SPUNoUpdateFoundReason(rawValue: $0.int32Value) }
        if reason == .systemIsTooOld {
            let item = nsError.userInfo[SPULatestAppcastItemFoundKey] as? SUAppcastItem
            owner?.delegate?.updaterNeedsNewerMacOS(version: item?.displayVersionString ?? item?.versionString ?? "")
        } else {
            owner?.delegate?.updaterDidFindNoNewerVersion()
        }
    }

    func showUpdaterError(_ error: any Error) async {
        if hasShownUpdateWindow {
            await standard.showUpdaterError(error)
        } else {
            owner?.delegate?.updaterDidFail(message: error.localizedDescription)
        }
    }

    func showDownloadInitiated(cancellation: @escaping () -> Void) {
        guard hasShownUpdateWindow else { return }
        standard.showDownloadInitiated(cancellation: cancellation)
    }

    func showDownloadDidReceiveExpectedContentLength(_ expectedContentLength: UInt64) {
        guard hasShownUpdateWindow else { return }
        standard.showDownloadDidReceiveExpectedContentLength(expectedContentLength)
    }

    func showDownloadDidReceiveData(ofLength length: UInt64) {
        guard hasShownUpdateWindow else { return }
        standard.showDownloadDidReceiveData(ofLength: length)
    }

    func showDownloadDidStartExtractingUpdate() {
        guard hasShownUpdateWindow else { return }
        standard.showDownloadDidStartExtractingUpdate()
    }

    func showExtractionReceivedProgress(_ progress: Double) {
        guard hasShownUpdateWindow else { return }
        standard.showExtractionReceivedProgress(progress)
    }

    func showReadyToInstallAndRelaunch() async -> SPUUserUpdateChoice {
        guard hasShownUpdateWindow else { return .dismiss }
        return await standard.showReadyToInstallAndRelaunch()
    }

    func showInstallingUpdate(withApplicationTerminated applicationTerminated: Bool, retryTerminatingApplication: @escaping () -> Void) {
        guard hasShownUpdateWindow else { return }
        standard.showInstallingUpdate(
            withApplicationTerminated: applicationTerminated,
            retryTerminatingApplication: retryTerminatingApplication
        )
    }

    func showUpdateInstalledAndRelaunched(_ relaunched: Bool) async {
        guard hasShownUpdateWindow else { return }
        await standard.showUpdateInstalledAndRelaunched(relaunched)
    }

    func dismissUpdateInstallation() {
        hasShownUpdateWindow = false
        standard.dismissUpdateInstallation()
    }

    func showUpdateInFocus() {
        standard.showUpdateInFocus()
    }
}
