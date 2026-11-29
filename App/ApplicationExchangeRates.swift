import AppKit
import Core

@MainActor
final class ApplicationExchangeRates: NSObject {
    static let shared = ApplicationExchangeRates()
    let service: ExchangeRateService
    private var timer: Timer?

    override private init() {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        service = ExchangeRateService(
            source: CoinbaseExchangeRateSource(),
            cache: FileExchangeRateCache(url: folder.appending(path: "Solvr/exchange-rates.json"))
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
    let sheetWindows = SceneSheetWindowPresentation()
    private(set) lazy var access = AccessCoordinator(
        presentation: sheetWindows,
        hotkeys: CarbonHotkeyRegistration(),
        loginItem: SystemLoginItem(),
        defaults: .standard
    )

    func applicationDidFinishLaunching(_ notification: Notification) {
        ApplicationExchangeRates.shared.setForeground(NSApp.isActive)
        access.registerStoredHotkey()
        guard !Self.isLoginLaunch(notification) else { return }
        // SwiftUI attaches the content of a new launch window only after this method returns.
        DispatchQueue.main.async {
            guard !NSApp.isHidden else { return }
            self.access.openSheetWindow()
        }
    }

    private static func isLoginLaunch(_ notification: Notification) -> Bool {
        !(notification.userInfo?[NSApplication.launchIsDefaultUserInfoKey] as? Bool ?? true)
    }

    func applicationShouldHandleReopen(_: NSApplication, hasVisibleWindows _: Bool) -> Bool {
        DispatchQueue.main.async {
            self.access.openSheetWindow()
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
