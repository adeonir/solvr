import AppKit
@testable import Solvr
import SwiftUI
import Testing

@MainActor
struct SidebarWidthTests {
    private final class Measured {
        var width: CGFloat = 0
    }

    private func sidebarWidth(chosen: Double?, inWindowOfWidth windowWidth: CGFloat) throws -> CGFloat {
        let suiteName = "SidebarWidthTests-\(UUID().uuidString)"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defer { defaults.removePersistentDomain(forName: suiteName) }
        if let chosen {
            defaults.set(chosen, forKey: SidebarWidth.key)
        }
        let measured = Measured()
        let sidebar = Color.clear.onGeometryChange(for: CGFloat.self, of: \.size.width) { measured.width = $0 }
        let host = NSHostingView(rootView: SidebarSplitView(sidebar: sidebar, defaults: defaults) { Color.clear })
        host.frame = NSRect(x: 0, y: 0, width: windowWidth, height: 400)
        host.layoutSubtreeIfNeeded()
        return measured.width
    }

    @Test func aLaunchShowsTheWidthChosenBefore() throws {
        #expect(try sidebarWidth(chosen: nil, inWindowOfWidth: 800) == 256)
        #expect(try sidebarWidth(chosen: 316, inWindowOfWidth: 800) == 316)
    }
}
