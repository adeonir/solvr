import XCTest

@MainActor
final class FreshInstallTests: SolvrUITestCase {
    func testFreshInstallShowsOneMainWindowAndNoMenuBarIcon() {
        XCTAssertEqual(mainWindows(of: app).count, 1)
        XCTAssertEqual(app.statusItems.count, 0)
    }

    func testDockShowsTheSolvrIcon() {
        let dock = XCUIApplication(bundleIdentifier: "com.apple.dock")
        XCTAssertTrue(dock.dockItems["Solvr"].waitForExistence(timeout: 10))
    }
}
