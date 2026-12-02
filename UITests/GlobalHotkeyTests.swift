import XCTest

@MainActor
final class GlobalHotkeyTests: SolvrUITestCase {
    private let controlOption: XCUIElement.KeyModifierFlags = [.control, .option]
    private let sKey = XCUIKeyboardKey("s")
    private let dKey = XCUIKeyboardKey("d")
    private let controlOptionS = "⌃⌥S"

    func testPressingControlOptionSBeforeAnyShortcutIsRecordedLeavesSolvrInTheBackground() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        isolated.launch()
        XCTAssertTrue(isolated.app.windows[AccessibilityIdentifiers.mainWindow].waitForExistence(timeout: 10))

        pressGlobalShortcut(sKey, controlOption)

        assertSolvrStaysInTheBackground()
    }

    func testTheRecordedShortcutBringsTheMainWindowForwardWithShowInMenuBarOnAndOff() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        isolated.launch()
        XCTAssertTrue(isolated.app.windows[AccessibilityIdentifiers.mainWindow].waitForExistence(timeout: 10))
        openSettings(of: isolated.app)
        recordGlobalHotkey(sKey, controlOption, showing: controlOptionS, in: isolated.app)
        closeFrontWindow(of: isolated.app)

        assertTheGlobalShortcutBringsSolvrForward(sKey, controlOption, app: isolated.app)

        openSettings(of: isolated.app)
        let showInMenuBar = isolated.app.descendants(matching: .any)[AccessibilityIdentifiers.showInMenuBarToggle]
        XCTAssertTrue(showInMenuBar.waitForExistence(timeout: 10))
        let wasOn = isOn(showInMenuBar)
        showInMenuBar.click()
        XCTAssertEqual(isOn(showInMenuBar), !wasOn)
        closeFrontWindow(of: isolated.app)

        assertTheGlobalShortcutBringsSolvrForward(sKey, controlOption, app: isolated.app)
    }

    func testTheShortcutCreatesAWindowOnTheLastOpenedSheetWhenNoneIsOpen() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        isolated.launch()
        XCTAssertTrue(isolated.app.windows[AccessibilityIdentifiers.mainWindow].waitForExistence(timeout: 10))
        openSettings(of: isolated.app)
        recordGlobalHotkey(sKey, controlOption, showing: controlOptionS, in: isolated.app)
        closeFrontWindow(of: isolated.app)

        let sheet = isolated.app.textViews.firstMatch
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        sheet.click()
        isolated.app.typeText("2 + 3")
        closeFrontWindow(of: isolated.app)
        waitForDisappearance(of: isolated.app.windows[AccessibilityIdentifiers.mainWindow])

        assertTheGlobalShortcutBringsSolvrForward(sKey, controlOption, app: isolated.app)
        XCTAssertEqual(isolated.app.textViews.firstMatch.value as? String, "2 + 3")
        XCTAssertEqual(isolated.app.windows.matching(identifier: AccessibilityIdentifiers.mainWindow).count, 1)
    }

    func testTheShortcutRestoresAMinimizedWindowWithoutOpeningASecond() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        isolated.launch()
        XCTAssertTrue(isolated.app.windows[AccessibilityIdentifiers.mainWindow].waitForExistence(timeout: 10))
        openSettings(of: isolated.app)
        recordGlobalHotkey(sKey, controlOption, showing: controlOptionS, in: isolated.app)
        closeFrontWindow(of: isolated.app)

        let window = isolated.app.windows[AccessibilityIdentifiers.mainWindow]
        XCTAssertTrue(window.waitForExistence(timeout: 10))
        isolated.app.typeKey("m", modifierFlags: .command)
        waitForHittability(of: window, false)

        assertTheGlobalShortcutBringsSolvrForward(sKey, controlOption, app: isolated.app)
        waitForHittability(of: isolated.app.windows[AccessibilityIdentifiers.mainWindow], true)
        XCTAssertEqual(isolated.app.windows.matching(identifier: AccessibilityIdentifiers.mainWindow).count, 1)
    }

    func testRecordingAnotherShortcutReplacesTheOneThatOpensSolvr() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        isolated.launch()
        XCTAssertTrue(isolated.app.windows[AccessibilityIdentifiers.mainWindow].waitForExistence(timeout: 10))
        openSettings(of: isolated.app)
        recordGlobalHotkey(sKey, controlOption, showing: controlOptionS, in: isolated.app)
        recordGlobalHotkey(dKey, controlOption, showing: "⌃⌥D", in: isolated.app)
        closeFrontWindow(of: isolated.app)

        assertTheGlobalShortcutBringsSolvrForward(dKey, controlOption, app: isolated.app)

        pressGlobalShortcut(sKey, controlOption)
        assertSolvrStaysInTheBackground()
    }

    func testTheRecordedShortcutStillOpensSolvrAfterARelaunch() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        isolated.launch()
        XCTAssertTrue(isolated.app.windows[AccessibilityIdentifiers.mainWindow].waitForExistence(timeout: 10))
        openSettings(of: isolated.app)
        recordGlobalHotkey(sKey, controlOption, showing: controlOptionS, in: isolated.app)
        closeFrontWindow(of: isolated.app)
        quit(isolated.app)

        isolated.launch()
        XCTAssertTrue(isolated.app.windows[AccessibilityIdentifiers.mainWindow].waitForExistence(timeout: 10))

        assertTheGlobalShortcutBringsSolvrForward(sKey, controlOption, app: isolated.app)
    }

    func testClearingTheShortcutWithDeleteLeavesItUnsetAlsoAfterARelaunch() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        isolated.launch()
        XCTAssertTrue(isolated.app.windows[AccessibilityIdentifiers.mainWindow].waitForExistence(timeout: 10))
        openSettings(of: isolated.app)
        recordGlobalHotkey(sKey, controlOption, showing: controlOptionS, in: isolated.app)

        let field = globalHotkeyField(in: isolated.app)
        field.click()
        waitForValue(of: field, toBe: "Type Shortcut")
        isolated.app.typeKey(XCUIKeyboardKey.delete, modifierFlags: [])
        waitForValue(of: field, toBe: "Record Shortcut")
        closeFrontWindow(of: isolated.app)

        pressGlobalShortcut(sKey, controlOption)
        assertSolvrStaysInTheBackground()
        quit(isolated.app)

        isolated.launch()
        openSettings(of: isolated.app)
        XCTAssertEqual(globalHotkeyField(in: isolated.app).value as? String, "Record Shortcut")
        closeFrontWindow(of: isolated.app)

        pressGlobalShortcut(sKey, controlOption)
        assertSolvrStaysInTheBackground()
    }
}
