import XCTest

@MainActor
final class ShortcutRecorderTests: SolvrUITestCase {
    private let controlOption: XCUIElement.KeyModifierFlags = [.control, .option]
    private let sKey = XCUIKeyboardKey("s")
    private let controlOptionS = "⌃⌥S"

    func testEscapeDuringRecordingKeepsThePreviousShortcutWorking() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        isolated.launch()
        openSettings(of: isolated.app)
        recordGlobalHotkey(sKey, controlOption, showing: controlOptionS, in: isolated.app)

        let field = globalHotkeyField(in: isolated.app)
        field.click()
        waitForValue(of: field, toBe: "Type Shortcut")
        isolated.app.typeKey(XCUIKeyboardKey.escape, modifierFlags: [])
        waitForValue(of: field, toBe: controlOptionS)
        closeFrontWindow(of: isolated.app)

        assertTheGlobalShortcutBringsSolvrForward(sKey, controlOption, app: isolated.app)
    }

    func testAShortcutWithoutCommandOptionOrControlShowsTheRuleAndKeepsThePreviousShortcut() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        isolated.launch()
        openSettings(of: isolated.app)
        recordGlobalHotkey(sKey, controlOption, showing: controlOptionS, in: isolated.app)

        let field = globalHotkeyField(in: isolated.app)
        field.click()
        waitForValue(of: field, toBe: "Type Shortcut")
        isolated.app.typeKey(sKey, modifierFlags: .shift)
        waitForValue(of: field, toBe: controlOptionS)

        let message = isolated.app.staticTexts[AccessibilityIdentifiers.globalHotkeyMessage]
        XCTAssertTrue(message.waitForExistence(timeout: 10))
        XCTAssertEqual(message.value as? String, "A shortcut needs Command, Option or Control.")
        closeFrontWindow(of: isolated.app)

        assertTheGlobalShortcutBringsSolvrForward(sKey, controlOption, app: isolated.app)
    }

    func testTheOtherAppNoteShowsInTheIdleFieldAndWhileRecording() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        isolated.launch()
        openSettings(of: isolated.app)

        let note = isolated.app.staticTexts[AccessibilityIdentifiers.globalHotkeyNote]
        XCTAssertTrue(note.waitForExistence(timeout: 10))
        XCTAssertEqual(note.value as? String, "Another app or macOS may already hold the combination. Solvr does not check.")

        let field = globalHotkeyField(in: isolated.app)
        field.click()
        waitForValue(of: field, toBe: "Type Shortcut")

        XCTAssertTrue(note.exists)
        XCTAssertEqual(note.value as? String, "Another app or macOS may already hold the combination. Solvr does not check.")
    }
}
