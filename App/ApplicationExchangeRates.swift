import AppKit
import Carbon
import Core

@MainActor
final class ApplicationExchangeRates: NSObject {
    static let shared = ApplicationExchangeRates()
    let service: ExchangeRateService
    private var timer: Timer?

    override private init() {
        service = ExchangeRateService(
            source: CoinbaseExchangeRateSource(),
            cache: FileExchangeRateCache(url: LaunchData.current.folder.appending(path: "exchange-rates.json")),
            onFailure: { SolvrApplicationDelegate.telemetry.recordExternalFailure($0) }
        )
        super.init()
    }

    func setForeground(_ foreground: Bool) {
        timer?.invalidate()
        timer = nil
        Task {
            await service.setForeground(foreground, now: Date())
            schedule()
        }
    }

    private func schedule() {
        timer?.invalidate()
        timer = nil
        guard service.isForeground, let next = service.nextRefreshDate else { return }
        let timer = Timer(fireAt: next, interval: 0, target: self, selector: #selector(refresh), userInfo: nil, repeats: false)
        self.timer = timer
        RunLoop.main.add(timer, forMode: .common)
    }

    @objc private func refresh() {
        guard NSApp.isActive else { setForeground(false); return }
        Task {
            await service.refreshIfDue(now: Date())
            schedule()
        }
    }
}

@MainActor
final class SolvrApplicationDelegate: NSObject, NSApplicationDelegate {
    let mainWindows = SceneMainWindowPresentation()
    private(set) lazy var updateModel = UpdateModel(updater: Self.makeUpdater(), telemetry: telemetry)
    /// Static because the folder list and the window read it without a reference to the delegate.
    static let telemetry = TelemetryRecorder(
        defaults: LaunchData.current.defaults,
        service: makeTelemetryService(),
        externalFailures: LaunchData.current.folder.appending(path: "Telemetry", directoryHint: .isDirectory)
    )
    let telemetry: TelemetryRecorder

    override convenience init() {
        self.init(telemetry: Self.telemetry)
    }

    init(telemetry: TelemetryRecorder) {
        self.telemetry = telemetry
        super.init()
    }

    private static var isDebugBuild: Bool {
        #if DEBUG
            true
        #else
            false
        #endif
    }

    private static func makeTelemetryService() -> (any TelemetryService)? {
        let selection = TelemetryDestination(
            isDebugBuild: isDebugBuild,
            environment: ProcessInfo.processInfo.environment
        )
        return selection.dsn.map {
            SentryTelemetry(
                dsn: $0,
                folder: LaunchData.current.folder.appending(path: "Sentry", directoryHint: .isDirectory),
                solvrVersion: Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
            )
        }
    }

    private static func makeUpdater() -> Updater {
        let selection = UpdaterSelection(
            isDebugBuild: isDebugBuild,
            environment: ProcessInfo.processInfo.environment
        )
        return selection.usesSparkle ? SparkleUpdater() : UnavailableUpdater()
    }

    private(set) lazy var access: AccessCoordinator = {
        let menuBarIcon = SystemMenuBarIcon()
        let coordinator = AccessCoordinator(
            presentation: mainWindows,
            hotkeys: CarbonHotkeyRegistration(),
            loginItem: SystemLoginItem(),
            menuBarIcon: menuBarIcon,
            defaults: LaunchData.current.defaults,
            telemetry: telemetry
        )
        menuBarIcon.coordinator = coordinator
        return coordinator
    }()

    func applicationWillFinishLaunching(_: Notification) {
        telemetry.record(.launch)
    }

    func applicationDidFinishLaunching(_: Notification) {
        ApplicationExchangeRates.shared.setForeground(NSApp.isActive)
        _ = updateModel
        let isLoginLaunch = Self.isLoginLaunch()
        // SwiftUI attaches the content of a new launch window only after this method returns.
        DispatchQueue.main.async {
            guard !NSApp.isHidden else { return }
            self.access.launch(isLoginLaunch: isLoginLaunch)
        }
    }

    private static func isLoginLaunch() -> Bool {
        guard let event = NSAppleEventManager.shared().currentAppleEvent,
              event.eventClass == AEEventClass(kCoreEventClass),
              event.eventID == AEEventID(kAEOpenApplication)
        else { return false }
        return event.paramDescriptor(forKeyword: keyAEPropData)?.enumCodeValue == OSType(keyAELaunchedAsLogInItem)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_: NSApplication) -> Bool {
        false
    }

    func applicationShouldHandleReopen(_: NSApplication, hasVisibleWindows _: Bool) -> Bool {
        DispatchQueue.main.async {
            self.access.openMainWindow()
        }
        return false
    }

    func applicationDidBecomeActive(_: Notification) {
        ApplicationExchangeRates.shared.setForeground(true)
        access.readLaunchAtLoginStatus()
    }

    func applicationDidResignActive(_: Notification) {
        ApplicationExchangeRates.shared.setForeground(false)
    }
}
