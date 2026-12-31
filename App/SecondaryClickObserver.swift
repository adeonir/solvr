import AppKit
import SwiftUI

/// Reports a right-click or a Control-click inside the view before its context menu opens. AppKit leaves
/// the keyboard focus where it is on such a click.
struct SecondaryClickObserver: NSViewRepresentable {
    let onClick: () -> Void

    func makeNSView(context _: Context) -> SecondaryClickObservingView {
        SecondaryClickObservingView()
    }

    func updateNSView(_ view: SecondaryClickObservingView, context _: Context) {
        view.onClick = onClick
    }
}

final class SecondaryClickObservingView: NSView {
    var onClick: () -> Void = {}
    private var monitor: Any?

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        if let monitor {
            NSEvent.removeMonitor(monitor)
        }
        monitor = nil
        guard window != nil else { return }
        monitor = NSEvent.addLocalMonitorForEvents(matching: [.rightMouseDown, .leftMouseDown]) { [weak self] event in
            self?.report(event)
            return event
        }
    }

    private func report(_ event: NSEvent) {
        guard event.window === window,
              event.type == .rightMouseDown || event.modifierFlags.contains(.control),
              bounds.contains(convert(event.locationInWindow, from: nil))
        else { return }
        onClick()
    }
}
