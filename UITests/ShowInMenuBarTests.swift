import XCTest

@MainActor
final class ShowInMenuBarTests: SolvrUITestCase {
    func testTurningShowInMenuBarOnShowsTheMenuBarIconAndKeepsTheWindowOpen() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        isolated.launch()
        let window = isolated.app.windows[AccessibilityIdentifiers.mainWindow]
        XCTAssertTrue(window.waitForExistence(timeout: 10))
        openSettings(of: isolated.app)

        let toggle = showInMenuBarToggle(of: isolated.app)
        toggle.click()

        XCTAssertTrue(isOn(toggle))
        XCTAssertTrue(isolated.app.statusItems.firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(window.exists)
    }

    func testTurningShowInMenuBarOffRemovesTheMenuBarIconAndKeepsTheWindowOpen() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        isolated.launch()
        let window = isolated.app.windows[AccessibilityIdentifiers.mainWindow]
        XCTAssertTrue(window.waitForExistence(timeout: 10))
        openSettings(of: isolated.app)

        let toggle = showInMenuBarToggle(of: isolated.app)
        toggle.click()
        let icon = isolated.app.statusItems.firstMatch
        XCTAssertTrue(icon.waitForExistence(timeout: 10))

        toggle.click()

        XCTAssertFalse(isOn(toggle))
        XCTAssertTrue(icon.waitForNonExistence(timeout: 10))
        XCTAssertTrue(window.exists)
    }

    func testWithShowInMenuBarOnRelaunchingShowsTheIconAndTheToggleOn() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        isolated.launch()
        XCTAssertTrue(isolated.app.windows[AccessibilityIdentifiers.mainWindow].waitForExistence(timeout: 10))
        openSettings(of: isolated.app)

        let toggle = showInMenuBarToggle(of: isolated.app)
        toggle.click()
        XCTAssertTrue(isolated.app.statusItems.firstMatch.waitForExistence(timeout: 10))
        isolated.app.terminate()

        isolated.launch()

        XCTAssertTrue(isolated.app.windows[AccessibilityIdentifiers.mainWindow].waitForExistence(timeout: 10))
        XCTAssertTrue(isolated.app.statusItems.firstMatch.waitForExistence(timeout: 10))
        openSettings(of: isolated.app)
        XCTAssertTrue(isOn(showInMenuBarToggle(of: isolated.app)))
    }

    func testTogglingShowInMenuBarKeepsTheDockIconAndTheAppMenu() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        isolated.launch()
        XCTAssertTrue(isolated.app.windows[AccessibilityIdentifiers.mainWindow].waitForExistence(timeout: 10))
        openSettings(of: isolated.app)

        let toggle = showInMenuBarToggle(of: isolated.app)
        let dock = XCUIApplication(bundleIdentifier: "com.apple.dock")
        let appMenu = isolated.app.menuBars.menuBarItems["Solvr"]
        for expectedIsOn in [true, false] {
            if isOn(toggle) != expectedIsOn {
                toggle.click()
            }
            XCTAssertEqual(isOn(toggle), expectedIsOn)
            XCTAssertTrue(dock.dockItems["Solvr"].waitForExistence(timeout: 10))
            XCTAssertTrue(appMenu.waitForExistence(timeout: 10))
        }
    }

    func testRemovingTheMenuBarIconTurnsShowInMenuBarOff() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        isolated.launch()
        XCTAssertTrue(isolated.app.windows[AccessibilityIdentifiers.mainWindow].waitForExistence(timeout: 10))
        openSettings(of: isolated.app)

        let toggle = showInMenuBarToggle(of: isolated.app)
        toggle.click()
        let icon = isolated.app.statusItems.firstMatch
        XCTAssertTrue(icon.waitForExistence(timeout: 10))

        let dragStart = icon.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let dragEnd = dragStart.withOffset(CGVector(dx: 0, dy: 300))
        XCUIElement.perform(withKeyModifiers: .command) {
            dragStart.click(forDuration: 1, thenDragTo: dragEnd)
        }

        XCTAssertTrue(icon.waitForNonExistence(timeout: 10))
        XCTAssertFalse(isOn(toggle))
        isolated.app.terminate()

        isolated.launch()

        XCTAssertTrue(isolated.app.windows[AccessibilityIdentifiers.mainWindow].waitForExistence(timeout: 10))
        XCTAssertEqual(isolated.app.statusItems.count, 0)
        openSettings(of: isolated.app)
        XCTAssertFalse(isOn(showInMenuBarToggle(of: isolated.app)))
    }

    private func showInMenuBarToggle(of app: XCUIApplication) -> XCUIElement {
        let toggle = app.descendants(matching: .any)[AccessibilityIdentifiers.showInMenuBarToggle]
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        return toggle
    }
}
