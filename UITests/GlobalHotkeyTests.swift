import XCTest

@MainActor
final class GlobalHotkeyTests: SolvrUITestCase {
    override func prepareInitialState() throws {
        isolated.setPreference("globalHotkey", to: controlOptionSPreference)
    }

    override func prepareInterface() {
        openSettings(of: app)
    }

    func testRecordingAnotherShortcutReplacesTheOneThatOpensSolvr() {
        recordGlobalHotkey(XCUIKeyboardKey("d"), controlOption, showing: "⌃⌥D", in: app)
        closeFrontWindow(of: app)

        assertTheGlobalShortcutBringsSolvrForward(XCUIKeyboardKey("d"), controlOption, app: app)

        pressGlobalShortcut(XCUIKeyboardKey("s"), controlOption)
        assertSolvrStaysInTheBackground()
    }

    func testDeleteInTheFieldClearsTheShortcutThatOpensSolvr() {
        let field = globalHotkeyField(in: app)
        field.click()
        waitForValue(of: field, toBe: "Type Shortcut")
        app.typeKey(.delete, modifierFlags: [])
        waitForValue(of: field, toBe: "Record Shortcut")
        closeFrontWindow(of: app)

        pressGlobalShortcut(XCUIKeyboardKey("s"), controlOption)
        assertSolvrStaysInTheBackground()
    }
}
