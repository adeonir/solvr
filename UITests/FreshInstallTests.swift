import XCTest

@MainActor
final class FreshInstallTests: SolvrUITestCase {
    func testFreshInstallShowsOneMainWindowAndNoMenuBarIcon() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        isolated.launch()

        XCTAssertTrue(isolated.app.windows[AccessibilityIdentifiers.mainWindow].waitForExistence(timeout: 10))
        XCTAssertEqual(isolated.app.windows.matching(identifier: AccessibilityIdentifiers.mainWindow).count, 1)
        XCTAssertEqual(isolated.app.statusItems.count, 0)
    }

    func testFreshInstallShowsTheAccessOptionsOff() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        isolated.launch()
        openSettings(of: isolated.app)

        let showInMenuBar = isolated.app.descendants(matching: .any)[AccessibilityIdentifiers.showInMenuBarToggle]
        XCTAssertTrue(showInMenuBar.waitForExistence(timeout: 10))
        XCTAssertFalse(isOn(showInMenuBar))

        let globalHotkeyField = isolated.app.descendants(matching: .any)[AccessibilityIdentifiers.globalHotkeyField]
        XCTAssertTrue(globalHotkeyField.waitForExistence(timeout: 10))
        XCTAssertEqual(globalHotkeyField.value as? String, "Record Shortcut")

        let launchAtLogin = isolated.app.descendants(matching: .any)[AccessibilityIdentifiers.launchAtLoginToggle]
        XCTAssertTrue(launchAtLogin.waitForExistence(timeout: 10))
        XCTAssertFalse(isOn(launchAtLogin))
    }

    func testDockShowsTheSolvrIcon() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        isolated.launch()

        let dock = XCUIApplication(bundleIdentifier: "com.apple.dock")
        XCTAssertTrue(dock.dockItems["Solvr"].waitForExistence(timeout: 10))
    }
}
