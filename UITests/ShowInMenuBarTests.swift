import XCTest

@MainActor
final class ShowInMenuBarTests: SolvrUITestCase {
    func testTogglingShowInMenuBarShowsAndRemovesTheIconAndKeepsTheWindowTheDockIconAndTheAppMenu() {
        openSettings(of: app)
        let toggle = showInMenuBarToggle(of: app)
        let icon = app.statusItems.firstMatch
        let dock = XCUIApplication(bundleIdentifier: "com.apple.dock")

        toggle.click()
        XCTAssertTrue(icon.waitForExistence(timeout: 10))
        assertTheRestOfTheAppStays(dock)

        toggle.click()
        XCTAssertTrue(icon.waitForNonExistence(timeout: 10))
        assertTheRestOfTheAppStays(dock)
    }

    private func assertTheRestOfTheAppStays(_ dock: XCUIApplication, line: UInt = #line) {
        XCTAssertTrue(mainWindows(of: app).firstMatch.exists, line: line)
        XCTAssertTrue(dock.dockItems["Solvr"].waitForExistence(timeout: 10), line: line)
        XCTAssertTrue(app.menuBars.menuBarItems["Solvr"].waitForExistence(timeout: 10), line: line)
    }
}
