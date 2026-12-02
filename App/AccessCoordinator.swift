import AppKit
import Core
import Observation

@MainActor
protocol AppWindow: AnyObject {
    func makeKeyAndOrderFront(_ sender: Any?)
}

@MainActor
protocol SheetWindow: AppWindow {
    var isMiniaturized: Bool { get }
    func deminiaturize(_ sender: Any?)
}

extension NSWindow: SheetWindow {}

@MainActor
protocol SheetWindowPresentation: AnyObject {
    func createSheetWindow()
    func sheetWindowDidAttach()
    func activateApp()
}

extension SheetWindowPresentation {
    func sheetWindowDidAttach() {}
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

    var isLaunchAtLoginAvailable: Bool {
        loginItem.isInApprovedLocation
    }

    var isLaunchAtLoginOn: Bool {
        launchAtLoginStatus.isOn
    }

    var needsLaunchAtLoginApproval: Bool {
        launchAtLoginStatus == .requiresApproval
    }

    @ObservationIgnored private let presentation: SheetWindowPresentation
    @ObservationIgnored private let hotkeys: HotkeyRegistration
    @ObservationIgnored private let loginItem: LoginItem
    @ObservationIgnored private let menuBarIcon: MenuBarIcon
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var sheetWindows: [any SheetWindow] = []
    @ObservationIgnored var openSettings: (@MainActor () -> Void)?

    init(
        presentation: SheetWindowPresentation,
        hotkeys: HotkeyRegistration,
        loginItem: LoginItem,
        menuBarIcon: MenuBarIcon,
        defaults: UserDefaults
    ) {
        self.presentation = presentation
        self.hotkeys = hotkeys
        self.loginItem = loginItem
        self.menuBarIcon = menuBarIcon
        self.defaults = defaults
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
        launchAtLoginFailure = nil
        do {
            if isOn {
                try loginItem.register()
            } else {
                try loginItem.unregister()
            }
        } catch {
            let status = loginItem.status
            launchAtLoginStatus = status
            launchAtLoginFailure = isOn ? .registrationFailed : .removalFailed(status)
            return
        }
        launchAtLoginStatus = loginItem.status
        if isOn, launchAtLoginStatus == .notFound {
            launchAtLoginFailure = .registrationFailed
        }
    }

    func openLoginItemsSettings() {
        loginItem.openLoginItemsSettings()
    }

    private(set) var hotkey: Shortcut?

    var hotkeyDisplayText: String {
        isRecordingHotkey ? "Type Shortcut" : hotkey?.displayText ?? "Record Shortcut"
    }

    func sheetWindowOpened(_ window: any SheetWindow) {
        sheetWindows.append(window)
        presentation.sheetWindowDidAttach()
    }

    func sheetWindowActivated(_ window: any SheetWindow) {
        remove(window)
        sheetWindows.insert(window, at: 0)
    }

    func sheetWindowClosed(_ window: any SheetWindow) {
        remove(window)
    }

    func openSettingsWindow() {
        presentation.activateApp()
        openSettings?()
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
    }

    func openSheetWindow() {
        if let window = sheetWindows.first {
            if window.isMiniaturized {
                window.deminiaturize(nil)
            }
            window.makeKeyAndOrderFront(nil)
        } else {
            presentation.createSheetWindow()
        }
        presentation.activateApp()
    }

    func launch(isLoginLaunch: Bool) {
        if isShowInMenuBarOn {
            menuBarIcon.insert()
        }
        registerStoredHotkey()
        guard !isLoginLaunch else { return }
        openSheetWindow()
    }

    func registerStoredHotkey() {
        guard let hotkey else { return }
        do {
            try hotkeys.replaceRegistration(hotkey, opening: self)
            isHotkeyInactive = false
        } catch {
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
            hotkey = shortcut
            defaults.set(shortcut.rawValue, forKey: PrecisionSettingsView.globalHotkeyKey)
            isHotkeyInactive = false
        } catch {
            hotkeyRejection = .registrationFailed(shortcut)
            registerStoredHotkey()
        }
    }

    private func clearHotkey() {
        isRecordingHotkey = false
        hotkeyRejection = nil
        isHotkeyInactive = false
        hotkeys.unregister()
        hotkey = nil
        defaults.removeObject(forKey: PrecisionSettingsView.globalHotkeyKey)
    }

    private func remove(_ window: any SheetWindow) {
        sheetWindows.removeAll { $0 === window }
    }

    private func menuBarIconWasRemoved() {
        isShowInMenuBarOn = false
        defaults.set(false, forKey: PrecisionSettingsView.showInMenuBarKey)
        menuBarIcon.remove()
    }
}
