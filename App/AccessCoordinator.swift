import AppKit
import Core
import Observation

@MainActor
protocol AppWindow: AnyObject {
    func makeKeyAndOrderFront(_ sender: Any?)
}

@MainActor
protocol MainWindow: AppWindow {
    var isMiniaturized: Bool { get }
    func deminiaturize(_ sender: Any?)
}

extension NSWindow: MainWindow {}

@MainActor
protocol MainWindowPresentation: AnyObject {
    func createMainWindow()
    func activateApp()
}

@MainActor
protocol HotkeyRegistration: AnyObject {
    func replaceRegistration(_ shortcut: Shortcut, opening coordinator: AccessCoordinator) throws
    func unregister()
}

enum HotkeyRejection: Equatable {
    case missingModifier
    case registrationFailed(Shortcut)

    var message: String {
        switch self {
        case .missingModifier: Shortcut.modifierRuleMessage
        case let .registrationFailed(shortcut): "macOS could not register \(shortcut.displayText)."
        }
    }
}

enum LaunchAtLoginFailure: Equatable {
    case registrationFailed
    case removalFailed(LoginItemStatus)

    var message: String {
        switch self {
        case .registrationFailed:
            "macOS could not register Solvr to open at login."
        case let .removalFailed(status):
            "macOS could not remove the login item, and reports it as \(status.displayText)."
        }
    }
}

@MainActor
@Observable
final class AccessCoordinator {
    private(set) var isRecordingHotkey = false
    private(set) var isHotkeyInactive = false
    private(set) var hotkeyRejection: HotkeyRejection?
    private(set) var launchAtLoginStatus: LoginItemStatus
    private(set) var launchAtLoginFailure: LaunchAtLoginFailure?
    private(set) var isShowInMenuBarOn: Bool
    var selectedSettingsTab: SettingsTab = .general

    var isLaunchAtLoginAvailable: Bool {
        loginItem.isInApprovedLocation
    }

    var launchAtLoginExplanation: String? {
        isLaunchAtLoginAvailable ? nil : "Solvr must run from /Applications to open at login."
    }

    var isLaunchAtLoginOn: Bool {
        launchAtLoginStatus.isOn
    }

    var needsLaunchAtLoginApproval: Bool {
        launchAtLoginStatus == .requiresApproval
    }

    @ObservationIgnored private let presentation: MainWindowPresentation
    @ObservationIgnored private let hotkeys: HotkeyRegistration
    @ObservationIgnored private let loginItem: LoginItem
    @ObservationIgnored private let menuBarIcon: MenuBarIcon
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let telemetry: TelemetryRecorder?
    @ObservationIgnored private var mainWindow: (any MainWindow)?
    @ObservationIgnored var openSettings: (@MainActor () -> Void)?
    @ObservationIgnored private var createSheet: (@MainActor () -> Void)?
    @ObservationIgnored private var isNewSheetPending = false

    init(
        presentation: MainWindowPresentation,
        hotkeys: HotkeyRegistration,
        loginItem: LoginItem,
        menuBarIcon: MenuBarIcon,
        defaults: UserDefaults,
        telemetry: TelemetryRecorder? = nil
    ) {
        self.presentation = presentation
        self.hotkeys = hotkeys
        self.loginItem = loginItem
        self.menuBarIcon = menuBarIcon
        self.defaults = defaults
        self.telemetry = telemetry
        hotkey = defaults.string(forKey: PrecisionSettingsView.globalHotkeyKey).flatMap(Shortcut.init(rawValue:))
        launchAtLoginStatus = loginItem.status
        isShowInMenuBarOn = defaults.bool(forKey: PrecisionSettingsView.showInMenuBarKey)
        menuBarIcon.onRemovalByUser = { [weak self] in self?.menuBarIconWasRemoved() }
    }

    func readLaunchAtLoginStatus() {
        launchAtLoginStatus = loginItem.status
        if launchAtLoginStatus.isOn {
            launchAtLoginFailure = nil
        }
    }

    func setLaunchAtLogin(_ isOn: Bool) {
        let wasOn = isLaunchAtLoginOn
        launchAtLoginFailure = nil
        do {
            if isOn {
                try loginItem.register()
            } else {
                try loginItem.unregister()
            }
        } catch {
            telemetry?.recordFailure(of: .setLaunchAtLogin, category: .systemRefused)
            let status = loginItem.status
            launchAtLoginStatus = status
            launchAtLoginFailure = isOn ? .registrationFailed : .removalFailed(status)
            return
        }
        launchAtLoginStatus = loginItem.status
        if isOn, launchAtLoginStatus == .notFound {
            telemetry?.recordFailure(of: .setLaunchAtLogin, category: .systemRefused)
            launchAtLoginFailure = .registrationFailed
        }
        if isLaunchAtLoginOn != wasOn {
            telemetry?.record(.changePreference)
        }
    }

    func openLoginItemsSettings() {
        loginItem.openLoginItemsSettings()
    }

    private(set) var hotkey: Shortcut?

    var hotkeyDisplayText: String {
        isRecordingHotkey ? "Type Shortcut" : hotkey?.displayText ?? "Record Shortcut"
    }

    func mainWindowOpened(_ window: any MainWindow) {
        mainWindow = window
    }

    func mainWindowClosed(_ window: any MainWindow) {
        if mainWindow === window {
            mainWindow = nil
        }
    }

    func openSettingsWindow() {
        presentation.activateApp()
        openSettings?()
    }

    func openSettingsWindow(on tab: SettingsTab) {
        selectedSettingsTab = tab
        openSettingsWindow()
    }

    func setShowInMenuBar(_ isOn: Bool) {
        guard isOn != isShowInMenuBarOn else { return }
        isShowInMenuBarOn = isOn
        defaults.set(isOn, forKey: PrecisionSettingsView.showInMenuBarKey)
        if isOn {
            menuBarIcon.insert()
        } else {
            menuBarIcon.remove()
        }
        telemetry?.record(.changePreference)
    }

    func openMainWindowFromHotkey() {
        openMainWindow()
        telemetry?.record(.openWindowFromHotkey)
    }

    func openMainWindowFromMenu() {
        openMainWindow()
        telemetry?.record(.openWindowFromMenu)
    }

    func openMainWindow() {
        if let window = mainWindow {
            if window.isMiniaturized {
                window.deminiaturize(nil)
            }
            window.makeKeyAndOrderFront(nil)
        } else {
            presentation.createMainWindow()
        }
        presentation.activateApp()
    }

    func openNewSheet() {
        openMainWindow()
        if let createSheet {
            createSheet()
        } else {
            isNewSheetPending = true
        }
    }

    func mainWindowContentAppeared(createSheet: @escaping @MainActor () -> Void) {
        self.createSheet = createSheet
        if isNewSheetPending {
            isNewSheetPending = false
            createSheet()
        }
    }

    func mainWindowContentDisappeared() {
        createSheet = nil
    }

    func launch(isLoginLaunch: Bool) {
        if isShowInMenuBarOn {
            menuBarIcon.insert()
        }
        registerStoredHotkey()
        guard !isLoginLaunch else { return }
        openMainWindow()
    }

    func registerStoredHotkey() {
        guard let hotkey else { return }
        do {
            try hotkeys.replaceRegistration(hotkey, opening: self)
            isHotkeyInactive = false
        } catch {
            telemetry?.recordFailure(of: .registerHotkey, category: .systemRefused)
            isHotkeyInactive = true
        }
    }

    func startRecordingHotkey() {
        isRecordingHotkey = true
        hotkeyRejection = nil
        hotkeys.unregister()
    }

    func cancelRecordingHotkey() {
        guard isRecordingHotkey else { return }
        isRecordingHotkey = false
        registerStoredHotkey()
    }

    @discardableResult
    func handleHotkeyFieldKey(_ shortcut: Shortcut) -> Bool {
        if shortcut.isPlainDelete {
            clearHotkey()
            return true
        }
        guard isRecordingHotkey else { return false }
        if shortcut.isPlainEscape {
            cancelRecordingHotkey()
        } else if !shortcut.meetsModifierRule {
            hotkeyRejection = .missingModifier
            cancelRecordingHotkey()
        } else {
            record(shortcut)
        }
        return true
    }

    private func record(_ shortcut: Shortcut) {
        isRecordingHotkey = false
        do {
            try hotkeys.replaceRegistration(shortcut, opening: self)
            let isChange = shortcut != hotkey
            hotkey = shortcut
            defaults.set(shortcut.rawValue, forKey: PrecisionSettingsView.globalHotkeyKey)
            isHotkeyInactive = false
            if isChange {
                telemetry?.record(.changePreference)
            }
        } catch {
            telemetry?.recordFailure(of: .registerHotkey, category: .systemRefused)
            hotkeyRejection = .registrationFailed(shortcut)
            registerStoredHotkey()
        }
    }

    private func clearHotkey() {
        isRecordingHotkey = false
        hotkeyRejection = nil
        isHotkeyInactive = false
        hotkeys.unregister()
        let isChange = hotkey != nil
        hotkey = nil
        defaults.removeObject(forKey: PrecisionSettingsView.globalHotkeyKey)
        if isChange {
            telemetry?.record(.changePreference)
        }
    }

    private func menuBarIconWasRemoved() {
        let isChange = isShowInMenuBarOn
        isShowInMenuBarOn = false
        defaults.set(false, forKey: PrecisionSettingsView.showInMenuBarKey)
        menuBarIcon.remove()
        if isChange {
            telemetry?.record(.changePreference)
        }
    }
}
