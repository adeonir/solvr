import XCTest

@MainActor
final class MenuBarIconMenuTests: SolvrUITestCase {
    override func prepareInitialState() throws {
        isolated.setPreference("showInMenuBar", to: "YES")
        isolated.setPreference("globalHotkey", to: controlOptionSPreference)
    }

    func testTheMenuBarIconMenuHoldsExactlyOpenSolvrSettingsAndQuitSolvr() {
        let icon = app.statusItems.firstMatch
        XCTAssertTrue(icon.waitForExistence(timeout: 10))
        icon.click()

        let items = icon.menuItems
        XCTAssertTrue(items["Open Solvr"].waitForExistence(timeout: 10))
        XCTAssertEqual(
            (0 ..< items.count).map { items.element(boundBy: $0).title },
            ["Open Solvr", "Settings…", "Quit Solvr"]
        )
    }

    func testQuitSolvrEndsTheAppAndRemovesTheMenuBarIcon() {
        chooseFromMenuBarIconMenu("Quit Solvr", of: app)

        XCTAssertTrue(app.wait(for: .notRunning, timeout: 15))
        XCTAssertFalse(app.statusItems.firstMatch.exists)
    }

    func testOpenSolvrWithNoMainWindowOpensOne() {
        closeMainWindow(of: app)
        XCTAssertNotEqual(app.state, .notRunning)

        chooseFromMenuBarIconMenu("Open Solvr", of: app)

        XCTAssertTrue(mainWindows(of: app).firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(mainWindows(of: app).count, 1)
    }

    func testOpenSolvrBringsTheMainWindowBehindFinderToTheFront() {
        bringFinderToTheFront(of: app)

        chooseFromMenuBarIconMenu("Open Solvr", of: app)

        assertTheMainWindowIsInFront()
    }

    func testOpenSolvrRestoresTheMinimizedMainWindow() {
        let window = mainWindows(of: app).firstMatch
        window.click()
        app.typeKey("m", modifierFlags: .command)
        waitForHittability(of: window, false)
        bringFinderToTheFront(of: app)

        chooseFromMenuBarIconMenu("Open Solvr", of: app)

        assertTheMainWindowIsInFront()
    }

    func testSettingsFromTheMenuActivatesSolvrAndShowsTheSettingsWindowInFront() {
        bringFinderToTheFront(of: app)

        chooseFromMenuBarIconMenu("Settings…", of: app)

        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        let settings = settingsWindow(of: app)
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        waitForHittability(of: settings, true)
    }

    func testTheGlobalHotkeyBringsTheMainWindowForward() {
        assertTheGlobalShortcutBringsSolvrForward(XCUIKeyboardKey("s"), controlOption, app: app)
    }

    func testRemovingTheMenuBarIconTurnsShowInMenuBarOff() {
        let icon = app.statusItems.firstMatch
        XCTAssertTrue(icon.waitForExistence(timeout: 10))

        let dragStart = icon.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let dragEnd = dragStart.withOffset(CGVector(dx: 0, dy: 300))
        XCUIElement.perform(withKeyModifiers: .command) {
            dragStart.click(forDuration: 1, thenDragTo: dragEnd)
        }

        XCTAssertTrue(icon.waitForNonExistence(timeout: 10))
        openSettings(of: app)
        XCTAssertFalse(isOn(showInMenuBarToggle(of: app)))
    }

    private func assertTheMainWindowIsInFront(line: UInt = #line) {
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10), line: line)
        XCTAssertEqual(mainWindows(of: app).count, 1, line: line)
        waitForHittability(of: mainWindows(of: app).firstMatch, true, line: line)
    }
}
