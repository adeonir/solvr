import AppKit
import SwiftUI

enum SidebarHandle {
    static let width: CGFloat = 8
    static var pageOverlap: CGFloat { width / 2 }
}

enum SidebarWidth {
    static let key = "sidebarWidth"
    static let initial: Double = 256
    private static let minimum: CGFloat = 200
    private static let maximum: CGFloat = 400
    private static let pageMinimum: CGFloat = 300

    static func shown(_ chosen: CGFloat, inWindowOfWidth windowWidth: CGFloat) -> CGFloat {
        max(min(chosen, maximum, windowWidth - pageMinimum), minimum).rounded()
    }
}

struct SidebarSplitView<Sidebar: View, Page: View>: View {
    let sidebar: Sidebar
    let page: Page
    @AppStorage private var chosenWidth: Double
    @State private var widthAtDragStart: CGFloat?

    init(sidebar: Sidebar, defaults: UserDefaults = LaunchData.current.defaults, @ViewBuilder page: () -> Page) {
        self.sidebar = sidebar
        self.page = page()
        _chosenWidth = AppStorage(wrappedValue: SidebarWidth.initial, SidebarWidth.key, store: defaults)
    }

    var body: some View {
        GeometryReader { window in
            let width = SidebarWidth.shown(chosenWidth, inWindowOfWidth: window.size.width)
            HStack(spacing: 0) {
                sidebar
                    .frame(width: width)
                    .accessibilityElement(children: .contain)
                    .accessibilityIdentifier(AccessibilityIdentifiers.sidebar)
                page
            }
            .overlay(alignment: .leading) {
                handle(sidebarWidth: width, windowWidth: window.size.width)
                    .offset(x: width - SidebarHandle.pageOverlap)
            }
        }
    }

    private func handle(sidebarWidth: CGFloat, windowWidth: CGFloat) -> some View {
        SidebarHandleArea(
            dragStarted: { widthAtDragStart = sidebarWidth },
            dragged: { distance in
                guard let widthAtDragStart else { return }
                chosenWidth = SidebarWidth.shown(widthAtDragStart + distance, inWindowOfWidth: windowWidth)
            }
        )
        .frame(width: SidebarHandle.width)
        .pointerStyle(.columnResize)
        .accessibilityElement()
        .accessibilityIdentifier(AccessibilityIdentifiers.sidebarResizeHandle)
    }
}

private struct SidebarHandleArea: NSViewRepresentable {
    let dragStarted: () -> Void
    let dragged: (CGFloat) -> Void

    func makeNSView(context _: Context) -> SidebarHandleView {
        SidebarHandleView()
    }

    func updateNSView(_ view: SidebarHandleView, context _: Context) {
        view.dragStarted = dragStarted
        view.dragged = dragged
    }
}

/// macOS moves the window on a drag in the title bar, whatever view is there, so the window
/// cannot move while the pointer is over the handle.
private final class SidebarHandleView: NSView {
    var dragStarted: () -> Void = {}
    var dragged: (CGFloat) -> Void = { _ in }
    private var startX: CGFloat = 0

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        trackingAreas.forEach(removeTrackingArea)
        let options: NSTrackingArea.Options = [.mouseEnteredAndExited, .mouseMoved, .cursorUpdate, .activeAlways]
        addTrackingArea(NSTrackingArea(rect: bounds, options: options, owner: self))
    }

    override func viewWillMove(toWindow newWindow: NSWindow?) {
        super.viewWillMove(toWindow: newWindow)
        window?.isMovable = true
    }

    override func mouseEntered(with _: NSEvent) {
        window?.isMovable = false
    }

    override func mouseExited(with _: NSEvent) {
        window?.isMovable = true
    }

    override func mouseMoved(with _: NSEvent) {
        NSCursor.columnResize.set()
    }

    override func cursorUpdate(with _: NSEvent) {
        NSCursor.columnResize.set()
    }

    override func mouseDown(with event: NSEvent) {
        startX = event.locationInWindow.x
        dragStarted()
    }

    override func mouseDragged(with event: NSEvent) {
        dragged(event.locationInWindow.x - startX)
    }

    override func mouseUp(with event: NSEvent) {
        window?.isMovable = !bounds.contains(convert(event.locationInWindow, from: nil))
    }
}
