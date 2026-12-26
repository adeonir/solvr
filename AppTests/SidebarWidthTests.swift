import AppKit
@testable import Solvr
import SwiftUI
import Testing

@MainActor
struct SidebarWidthTests {
    private final class Measured {
        var width: CGFloat = 0
    }

    private func launch(_ defaults: UserDefaults) -> (view: HostedView, measured: Measured) {
        let measured = Measured()
        let sidebar = Color.clear.onGeometryChange(for: CGFloat.self, of: \.size.width) { measured.width = $0 }
        let view = HostedView(SidebarSplitView(sidebar: sidebar, defaults: defaults) { Color.clear }, width: 800)
        return (view, measured)
    }

    private func drag(_ handle: SidebarHandleView, by distance: CGFloat) throws {
        func event(_ type: NSEvent.EventType, x: CGFloat) throws -> NSEvent {
            try #require(NSEvent.mouseEvent(
                with: type,
                location: NSPoint(x: x, y: 200),
                modifierFlags: [],
                timestamp: 0,
                windowNumber: 0,
                context: nil,
                eventNumber: 0,
                clickCount: 1,
                pressure: 1
            ))
        }
        try handle.mouseDown(with: event(.leftMouseDown, x: 256))
        try handle.mouseDragged(with: event(.leftMouseDragged, x: 256 + distance))
        try handle.mouseUp(with: event(.leftMouseUp, x: 256 + distance))
    }

    @Test func theNextLaunchShowsTheWidthTheUserDragged() throws {
        let suiteName = "SidebarWidthTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let (view, measured) = launch(defaults)
        #expect(measured.width == 256)

        try drag(#require(view.first(SidebarHandleView.self)), by: 60)

        #expect(launch(defaults).measured.width == 316)
    }
}
