import XCTest

@MainActor
final class BackgroundAppTests: SolvrUITestCase {
    override func prepareInitialState() throws {
        isolated.setPreference("showInMenuBar", to: "YES")
        isolated.setPreference("globalHotkey", to: controlOptionSPreference)
    }

    override func prepareInterface() {
        bringFinderToTheFront(of: app)
    }

    func testOpenSolvrInTheMenuBarIconMenuBringsTheMainWindowToTheFront() {
        chooseFromMenuBarIconMenu("Open Solvr", of: app)

        assertTheMainWindowIsInFront()
    }

    func testOpeningSolvrAgainBringsTheMainWindowToTheFront() {
        openSolvrAgain()

        assertTheMainWindowIsInFront()
    }

    func testTheGlobalHotkeyBringsTheMainWindowToTheFront() {
        assertTheGlobalShortcutBringsSolvrForward(XCUIKeyboardKey("s"), controlOption, app: app)
    }

    func testSettingsInTheMenuBarIconMenuShowsTheSettingsWindowInFront() {
        chooseFromMenuBarIconMenu("Settings…", of: app)

        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10))
        let settings = settingsWindow(of: app)
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        waitForHittability(of: settings, true)
    }
}
