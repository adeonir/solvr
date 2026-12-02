import AppKit
import SwiftUI

@MainActor
final class SceneMainWindowPresentation: MainWindowPresentation {
    static let sceneID = "mainWindow"

    var openWindow: OpenWindowAction?
    private var isCreationPending = false

    func createMainWindow() {
        guard !isCreationPending, let openWindow else { return }
        isCreationPending = true
        openWindow(id: Self.sceneID)
    }

    func mainWindowDidAttach() {
        isCreationPending = false
    }

    func activateApp() {
        if NSApp.isHidden {
            NSApp.unhide(nil)
        }
        NSApp.activate()
    }
}

struct MainWindowTracker: NSViewRepresentable {
    let coordinator: AccessCoordinator

    func makeNSView(context _: Context) -> MainWindowTrackingView {
        MainWindowTrackingView(coordinator: coordinator)
    }

    func updateNSView(_: MainWindowTrackingView, context _: Context) {}
}

final class MainWindowTrackingView: NSView {
    private let coordinator: AccessCoordinator

    init(coordinator: AccessCoordinator) {
        self.coordinator = coordinator
        super.init(frame: .zero)
        let center = NotificationCenter.default
        center.addObserver(self, selector: #selector(windowDidBecomeMain(_:)), name: NSWindow.didBecomeMainNotification, object: nil)
        center.addObserver(self, selector: #selector(windowWillClose(_:)), name: NSWindow.willCloseNotification, object: nil)
    }

    @available(*, unavailable)
    required init?(coder _: NSCoder) {
        fatalError("init(coder:) is not supported")
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard let window else { return }
        window.setAccessibilityIdentifier(AccessibilityIdentifiers.mainWindow)
        coordinator.mainWindowOpened(window)
        if window.isMainWindow {
            coordinator.mainWindowActivated(window)
        }
    }

    @objc private func windowDidBecomeMain(_ notification: Notification) {
        guard let window, notification.object as? NSWindow === window else { return }
        coordinator.mainWindowActivated(window)
    }

    @objc private func windowWillClose(_ notification: Notification) {
        guard let window, notification.object as? NSWindow === window else { return }
        coordinator.mainWindowClosed(window)
    }
}
