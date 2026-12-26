import AppKit
import SwiftUI

/// A view in a window that never comes to the screen.
@MainActor
final class HostedView {
    let window: NSWindow

    init(_ view: some View, width: CGFloat = 500, height: CGFloat = 400) {
        window = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: width, height: height),
            styleMask: [.titled],
            backing: .buffered,
            defer: true
        )
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: view)
        window.contentView?.layoutSubtreeIfNeeded()
    }

    func first<View: NSView>(_: View.Type) -> View? {
        func search(_ view: NSView) -> View? {
            view as? View ?? view.subviews.lazy.compactMap(search).first
        }
        return window.contentView.flatMap(search)
    }

    /// The texts that VoiceOver finds in the view. SwiftUI builds its accessibility elements only while an
    /// assistive app is in use, and they answer to the accessibility properties without adopting the protocol.
    var texts: [String] {
        let setAttribute = Selector(("accessibilitySetValue:forAttribute:"))
        NSApp.perform(setAttribute, with: true as NSNumber, with: "AXEnhancedUserInterface")
        defer { NSApp.perform(setAttribute, with: false as NSNumber, with: "AXEnhancedUserInterface") }
        window.contentView?.layoutSubtreeIfNeeded()
        func collect(_ element: NSObject) -> [String] {
            let own = ["accessibilityValue", "accessibilityLabel"].compactMap { element.value(forKey: $0) as? String }
            let children = element.value(forKey: "accessibilityChildren") as? [NSObject] ?? []
            return own + children.flatMap(collect)
        }
        return window.contentView.map(collect) ?? []
    }
}
