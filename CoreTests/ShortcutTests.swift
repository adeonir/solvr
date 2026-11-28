@testable import Core
import Testing

struct ShortcutTests {
    private static let s: UInt16 = 1

    @Test(arguments: [
        Shortcut.Modifiers.command,
        .option,
        .control,
        [.control, .option],
        [.shift, .command]
    ])
    func aCombinationWithCommandOptionOrControlIsAccepted(modifiers: Shortcut.Modifiers) {
        #expect(Shortcut(keyCode: Self.s, modifiers: modifiers).meetsModifierRule)
    }

    @Test(arguments: [Shortcut.Modifiers(), .shift])
    func aCombinationWithoutCommandOptionOrControlIsRejected(modifiers: Shortcut.Modifiers) {
        #expect(!Shortcut(keyCode: Self.s, modifiers: modifiers).meetsModifierRule)
    }

    @Test func theRejectionMessageNamesTheRequiredKeys() {
        #expect(Shortcut.modifierRuleMessage == "A shortcut needs Command, Option or Control.")
    }

    @Test(arguments: [
        (Shortcut(keyCode: 1, modifiers: [.control, .option]), "⌃⌥S"),
        (Shortcut(keyCode: 40, modifiers: [.command, .shift, .option, .control]), "⌃⌥⇧⌘K"),
        (Shortcut(keyCode: 18, modifiers: .command), "⌘1"),
        (Shortcut(keyCode: 49, modifiers: .option), "⌥Space"),
        (Shortcut(keyCode: 122, modifiers: .control), "⌃F1"),
        (Shortcut(keyCode: 126, modifiers: .command), "⌘↑"),
        (Shortcut(keyCode: 200, modifiers: .command), "⌘Key 200"),
    ])
    func theDisplayTextListsTheModifiersInTheSystemOrderBeforeTheKey(shortcut: Shortcut, text: String) {
        #expect(shortcut.displayText == text)
    }

    @Test func aStoredShortcutReadsBackAsTheRecordedOne() {
        let recorded = Shortcut(keyCode: 1, modifiers: [.control, .option])

        #expect(Shortcut(rawValue: recorded.rawValue) == recorded)
    }

    @Test(arguments: ["", "1", "a:b", "3:", ":1", "3:1:2", "3:70000"])
    func aStoredTextThatNamesNoShortcutReadsAsNone(text: String) {
        #expect(Shortcut(rawValue: text) == nil)
    }
}
