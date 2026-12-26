import XCTest

final class SidebarWidthTests: SolvrUITestCase {
    func testDraggingTheEdgeSetsTheSidebarWidthAndTheNextLaunchKeepsIt() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        let app = isolated.app
        isolated.launch()
        resizeMainWindow(of: app, toAbout: 1000)
        assertSidebarWidth(256, of: app)

        dragSidebarEdge(of: app, by: 60)

        assertSidebarWidth(316, of: app)

        quit(app)
        isolated.launch()
        resizeMainWindow(of: app, toAbout: 1000)
        assertSidebarWidth(316, of: app)
    }

    func testAtTheTopOfTheWindowTheEdgeSetsTheSidebarWidthAndBothSidesOfItMoveTheWindow() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        let app = isolated.app
        isolated.launch()
        resizeMainWindow(of: app, toAbout: 1000)
        let window = app.windows[AccessibilityIdentifiers.mainWindow]
        let top = window.coordinate(withNormalizedOffset: .zero)
        let start = window.frame

        drag(top.withOffset(CGVector(dx: 256, dy: 26)), by: CGVector(dx: 60, dy: 0))
        assertSidebarWidth(316, of: app)
        XCTAssertEqual(window.frame, start)

        for side: CGFloat in [-100, 40] {
            let before = window.frame
            drag(top.withOffset(CGVector(dx: 316 + side, dy: 26)), by: CGVector(dx: 0, dy: 40))
            XCTAssertEqual(window.frame.minY, before.minY + 40, accuracy: 5)
            assertSidebarWidth(316, of: app)
        }
    }

    func testSidebarStaysWithinItsLimitsAndLeavesRoomForThePage() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        let app = isolated.app
        isolated.launch()
        resizeMainWindow(of: app, toAbout: 1000)

        dragSidebarEdge(of: app, by: -500)
        assertSidebarWidth(200, of: app)

        dragSidebarEdge(of: app, by: 600)
        assertSidebarWidth(400, of: app)

        let narrowed = resizeMainWindow(of: app, toAbout: 600)
        assertSidebarWidth(narrowed - 300, of: app)

        resizeMainWindow(of: app, toAbout: 1000)
        assertSidebarWidth(400, of: app)

        dragMainWindowCorner(of: app, by: CGVector(dx: -900, dy: -900))
        let window = app.windows[AccessibilityIdentifiers.mainWindow]
        XCTAssertEqual(window.frame.width, 500)
        // A content height of 300 below the 32 points of the title bar area.
        XCTAssertEqual(window.frame.height, 332)
        assertSidebarWidth(200, of: app)
    }

    private func assertSidebarWidth(
        _ width: CGFloat,
        of app: XCUIApplication,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let window = app.windows[AccessibilityIdentifiers.mainWindow]
        let sidebar = app.descendants(matching: .any)[AccessibilityIdentifiers.sidebar]
        XCTAssertTrue(sidebar.waitForExistence(timeout: 10), file: file, line: line)
        XCTAssertEqual(sidebar.frame.width, width, accuracy: 1, file: file, line: line)
        let page = window.textViews.firstMatch.frame
        XCTAssertEqual(page.minX - window.frame.minX, width, accuracy: 1, file: file, line: line)
        XCTAssertEqual(page.maxX, window.frame.maxX, accuracy: 1, file: file, line: line)
    }

    private func dragSidebarEdge(of app: XCUIApplication, by distance: CGFloat) {
        let handle = app.descendants(matching: .any)[AccessibilityIdentifiers.sidebarResizeHandle]
        XCTAssertTrue(handle.waitForExistence(timeout: 10))
        drag(handle.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)), by: CGVector(dx: distance, dy: 0))
    }

    /// A window resize by drag lands short of or past its target, so a width that
    /// decides the sidebar is read back from the window.
    @discardableResult
    private func resizeMainWindow(of app: XCUIApplication, toAbout width: CGFloat) -> CGFloat {
        let window = app.windows[AccessibilityIdentifiers.mainWindow]
        XCTAssertTrue(window.waitForExistence(timeout: 10))
        dragMainWindowCorner(of: app, by: CGVector(dx: width - window.frame.width, dy: 0))
        XCTAssertEqual(window.frame.width, width, accuracy: 50)
        return window.frame.width
    }

    private func dragMainWindowCorner(of app: XCUIApplication, by offset: CGVector) {
        let window = app.windows[AccessibilityIdentifiers.mainWindow]
        let corner = window.coordinate(withNormalizedOffset: CGVector(dx: 1, dy: 1))
            .withOffset(CGVector(dx: -1, dy: -1))
        drag(corner, by: offset)
    }

    private func drag(_ start: XCUICoordinate, by offset: CGVector) {
        start.click(forDuration: 0.2, thenDragTo: start.withOffset(offset), withVelocity: .default, thenHoldForDuration: 0.2)
    }
}
