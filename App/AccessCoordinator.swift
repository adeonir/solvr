import AppKit
import Core
import Observation

@MainActor
protocol AppWindow: AnyObject {
    func makeKeyAndOrderFront(_ sender: Any?)
    func orderFrontRegardless()
}

@MainActor
protocol SheetWindow: AppWindow {
    var isMiniaturized: Bool { get }
    func deminiaturize(_ sender: Any?)
}

extension NSWindow: SheetWindow {}

@MainActor
protocol SheetWindowPresentation: AnyObject {
    var frontWindow: (any AppWindow)? { get }
    func createSheetWindow()
    func activateApp()
}

@MainActor
protocol AppPresence: AnyObject {
    func showInDock()
    func showInMenuBar()
}

@MainActor
protocol HotkeyRegistration: AnyObject {
    /// Replaces any earlier registration. A press opens the sheet window of the coordinator.
    func register(_ shortcut: Shortcut, opening coordinator: AccessCoordinator) throws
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

    var isLaunchAtLoginAvailable: Bool {
        loginItem.isAvailable
    }

    var isLaunchAtLoginOn: Bool {
        launchAtLoginStatus.isOn
    }

    var needsLaunchAtLoginApproval: Bool {
        launchAtLoginStatus == .requiresApproval
    }

    @ObservationIgnored private let presentation: SheetWindowPresentation
    @ObservationIgnored private let presence: AppPresence
    @ObservationIgnored private let hotkeys: HotkeyRegistration
    @ObservationIgnored private let loginItem: LoginItem
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var sheetWindows: [any SheetWindow] = []
    @ObservationIgnored private var ordersNextSheetWindowForward = false

    init(
        presentation: SheetWindowPresentation,
        presence: AppPresence,
        hotkeys: HotkeyRegistration,
        loginItem: LoginItem,
        defaults: UserDefaults
    ) {
        self.presentation = presentation
        self.presence = presence
        self.hotkeys = hotkeys
        self.loginItem = loginItem
        self.defaults = defaults
        launchAtLoginStatus = loginItem.status
    }

    func readLaunchAtLoginStatus() {
        launchAtLoginStatus = loginItem.status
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

    private var showsInMenuBar: Bool {
        defaults.bool(forKey: PrecisionSettingsView.showInMenuBarKey)
    }

    private var storedHotkey: Shortcut? {
        defaults.string(forKey: PrecisionSettingsView.globalHotkeyKey).flatMap(Shortcut.init(rawValue:))
    }

    func applyStoredPresence() {
        if showsInMenuBar {
            presence.showInMenuBar()
        } else {
            presence.showInDock()
        }
    }

    func showInMenuBarChanged() {
        let frontWindow = presentation.frontWindow
        applyStoredPresence()
        guard let frontWindow else { return }
        // macOS can send the app behind other apps after the activation policy change returns.
        DispatchQueue.main.async { [presentation] in
            presentation.activateApp()
            frontWindow.makeKeyAndOrderFront(nil)
            frontWindow.orderFrontRegardless()
        }
    }

    func sheetWindowOpened(_ window: any SheetWindow) {
        sheetWindows.append(window)
        guard ordersNextSheetWindowForward else { return }
        ordersNextSheetWindowForward = false
        // A new window reports itself while SwiftUI still attaches its content, so ordering waits a turn.
        DispatchQueue.main.async {
            window.orderFrontRegardless()
        }
    }

    func sheetWindowActivated(_ window: any SheetWindow) {
        remove(window)
        sheetWindows.insert(window, at: 0)
    }

    func sheetWindowClosed(_ window: any SheetWindow) {
        remove(window)
    }

    func openSheetWindowOnLaunchOrReopen() {
        guard showsInMenuBar else {
            openSheetWindow()
            return
        }
        presence.showInMenuBar()
        let existingWindow = sheetWindows.first
        ordersNextSheetWindowForward = existingWindow == nil
        openSheetWindow()
        existingWindow?.orderFrontRegardless()
    }

    func openSettingsWindow(_ open: () -> Void) {
        presentation.activateApp()
        open()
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

    func registerStoredHotkey() {
        guard let storedHotkey else { return }
        do {
            try hotkeys.register(storedHotkey, opening: self)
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
            try hotkeys.register(shortcut, opening: self)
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
        defaults.removeObject(forKey: PrecisionSettingsView.globalHotkeyKey)
    }

    private func remove(_ window: any SheetWindow) {
        sheetWindows.removeAll { $0 === window }
    }
}
