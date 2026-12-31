import AppKit
import SwiftUI

/// Reports that the window that holds the view is about to close.
struct WindowCloseObserver: NSViewRepresentable {
    let onClose: () -> Void

    func makeNSView(context _: Context) -> WindowCloseObservingView {
        WindowCloseObservingView()
    }

    func updateNSView(_ view: WindowCloseObservingView, context _: Context) {
        view.onClose = onClose
    }
}

final class WindowCloseObservingView: NSView {
    var onClose: () -> Void = {}

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        let center = NotificationCenter.default
        center.removeObserver(self, name: NSWindow.willCloseNotification, object: nil)
        guard let window else { return }
        center.addObserver(self, selector: #selector(windowWillClose), name: NSWindow.willCloseNotification, object: window)
    }

    @objc private func windowWillClose() {
        onClose()
    }
}
