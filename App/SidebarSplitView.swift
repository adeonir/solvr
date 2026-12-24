import SwiftUI

/// The drag handle centred on the edge between the sidebar and the page.
enum SidebarHandle {
    static let width: CGFloat = 8
    /// How far the handle reaches over the page.
    static var pageOverlap: CGFloat { width / 2 }
    /// A drag in the title bar strip moves the window, so the handle starts below it.
    static let titleBarHeight: CGFloat = 52
}

/// The width of the sidebar, chosen by dragging its edge.
private enum SidebarWidth {
    static let key = "sidebarWidth"
    static let initial: Double = 256
    private static let minimum: CGFloat = 200
    private static let maximum: CGFloat = 400
    private static let pageMinimum: CGFloat = 300

    static func shown(_ chosen: CGFloat, inWindowOfWidth windowWidth: CGFloat) -> CGFloat {
        max(min(chosen, maximum, windowWidth - pageMinimum), minimum).rounded()
    }
}

/// The sidebar and the page side by side, with an invisible drag handle over the edge between them.
struct SidebarSplitView<Sidebar: View, Page: View>: View {
    let sidebar: Sidebar
    @ViewBuilder let page: Page
    @AppStorage(SidebarWidth.key, store: LaunchData.current.defaults) private var chosenWidth = SidebarWidth.initial
    @State private var widthAtDragStart: CGFloat?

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
        Color.clear
            .frame(width: SidebarHandle.width)
            .contentShape(Rectangle())
            .pointerStyle(.columnResize)
            .gesture(
                // The handle moves with the edge, so the drag is measured outside of it.
                DragGesture(minimumDistance: 1, coordinateSpace: .global)
                    .onChanged { drag in
                        let start = widthAtDragStart ?? sidebarWidth
                        widthAtDragStart = start
                        chosenWidth = SidebarWidth.shown(start + drag.translation.width, inWindowOfWidth: windowWidth)
                    }
                    .onEnded { _ in widthAtDragStart = nil }
            )
            .accessibilityElement()
            .accessibilityIdentifier(AccessibilityIdentifiers.sidebarResizeHandle)
            .padding(.top, SidebarHandle.titleBarHeight)
    }
}
