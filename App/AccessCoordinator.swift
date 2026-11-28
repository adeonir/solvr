import AppKit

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
final class AccessCoordinator {
    private let presentation: SheetWindowPresentation
    private let presence: AppPresence
    private let defaults: UserDefaults
    private var sheetWindows: [any SheetWindow] = []
    private var ordersNextSheetWindowForward = false

    init(presentation: SheetWindowPresentation, presence: AppPresence, defaults: UserDefaults) {
        self.presentation = presentation
        self.presence = presence
        self.defaults = defaults
    }

    private var showsInMenuBar: Bool {
        defaults.bool(forKey: PrecisionSettingsView.showInMenuBarKey)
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

    private func remove(_ window: any SheetWindow) {
        sheetWindows.removeAll { $0 === window }
    }
}
