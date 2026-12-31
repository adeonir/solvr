import XCTest

@MainActor
final class SettingsWindowTests: SolvrUITestCase {
    override func prepareInitialState() throws {
        try writeSheet("Notes", in: isolated)
    }

    override func prepareInterface() {
        openSettings(of: app)
    }

    func testCommandNOpensANewSheetInTheMainWindow() {
        app.typeKey("n", modifierFlags: .command)

        assertANewSheetIsOpen(besides: 1)
        XCTAssertEqual(mainWindows(of: app).count, 1)
    }

    func testCheckForUpdatesInTheSolvrMenuShowsTheUpdatesTab() {
        let settings = settingsWindow(of: app)
        let general = settings.buttons["General"]
        let appearance = settings.buttons["Appearance"]
        let updates = settings.buttons["Updates"]
        let version = settings.staticTexts[AccessibilityIdentifiers.updatesInstalledVersion]
        XCTAssertTrue(general.exists)
        XCTAssertTrue(appearance.exists)
        XCTAssertTrue(updates.exists)
        XCTAssertLessThan(general.frame.minX, appearance.frame.minX)
        XCTAssertLessThan(appearance.frame.minX, updates.frame.minX)
        XCTAssertFalse(version.exists)
        app.activate()
        XCTAssertTrue(waitForFrontmost(Self.solvrBundleIdentifier))
        let appMenu = app.menuBars.menuBarItems["Solvr"]
        XCTAssertTrue(appMenu.waitForExistence(timeout: 10))
        appMenu.click()
        let about = appMenu.menuItems["About Solvr"]
        let item = appMenu.menuItems["Check for Updates…"]
        XCTAssertTrue(about.waitForExistence(timeout: 10))
        XCTAssertTrue(item.waitForExistence(timeout: 10))
        XCTAssertLessThan(about.frame.minY, item.frame.minY)

        item.click()

        XCTAssertTrue(version.waitForExistence(timeout: 10))
    }

    func testTelemetryDefaultsOnAndTheSelectionSurvivesRelaunch() {
        let toggle = telemetryToggle(of: app)
        XCTAssertTrue(isOn(toggle))

        toggle.click()
        XCTAssertFalse(isOn(toggle))
        isolated.relaunch()
        XCTAssertTrue(mainWindows(of: app).firstMatch.waitForExistence(timeout: 10))
        openSettings(of: app)

        XCTAssertFalse(isOn(telemetryToggle(of: app)))
    }

    func testTogglingShowInMenuBarShowsAndRemovesTheIconAndKeepsTheWindowTheDockIconAndTheAppMenu() {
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
