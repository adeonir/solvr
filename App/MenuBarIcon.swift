import AppKit
import SwiftUI

@MainActor
protocol MenuBarIcon: AnyObject {
    func insert()
    func remove()
    var onRemovalByUser: (@MainActor () -> Void)? { get set }
}

/// A status item owned by the app. macOS reports a Command-drag removal by setting
/// the item's visible flag to false, which the coordinator observes through KVO.
@MainActor
final class SystemMenuBarIcon: NSObject, MenuBarIcon {
    var onRemovalByUser: (@MainActor () -> Void)?
    weak var coordinator: AccessCoordinator?
    private var item: NSStatusItem?
    private var visibility: NSKeyValueObservation?

    func insert() {
        guard item == nil else { return }
        let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
        item.behavior = .removalAllowed
        item.button?.image = NSImage(named: "MenuBarIcon")
        item.button?.setAccessibilityLabel("Solvr")
        if let coordinator {
            item.menu = NSHostingMenu(rootView: AccessMenu(coordinator: coordinator))
        }
        visibility = item.observe(\.isVisible, options: [.new]) { [weak self] _, change in
            guard change.newValue == false else { return }
            Task { @MainActor in self?.onRemovalByUser?() }
        }
        item.isVisible = true
        self.item = item
    }

    func remove() {
        visibility = nil
        guard let item else { return }
        NSStatusBar.system.removeStatusItem(item)
        self.item = nil
    }
}
