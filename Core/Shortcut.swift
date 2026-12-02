/// A key and the modifiers held with it, as the global hotkey records them.
public struct Shortcut: Equatable, Sendable, RawRepresentable {
    public struct Modifiers: OptionSet, Sendable {
        public static let control = Modifiers(rawValue: 1 << 0)
        public static let option = Modifiers(rawValue: 1 << 1)
        public static let shift = Modifiers(rawValue: 1 << 2)
        public static let command = Modifiers(rawValue: 1 << 3)

        public let rawValue: Int

        public init(rawValue: Int) {
            self.rawValue = rawValue
        }
    }

    public static let modifierRuleMessage = "A shortcut needs Command, Option or Control."

    /// The virtual key code, which names a key position and not a character.
    public let keyCode: UInt16
    public let modifiers: Modifiers

    public init(keyCode: UInt16, modifiers: Modifiers) {
        self.keyCode = keyCode
        self.modifiers = modifiers
    }

    public var rawValue: String {
        "\(modifiers.rawValue):\(keyCode)"
    }

    public init?(rawValue: String) {
        let parts = rawValue.split(separator: ":", omittingEmptySubsequences: false)
        guard parts.count == 2, let modifiers = Int(parts[0]), let keyCode = UInt16(parts[1]) else { return nil }
        self.init(keyCode: keyCode, modifiers: Modifiers(rawValue: modifiers))
    }

    public var meetsModifierRule: Bool {
        !modifiers.isDisjoint(with: [.command, .option, .control])
    }

    public var isPlainEscape: Bool {
        keyCode == 53 && !meetsModifierRule
    }

    public var isPlainDelete: Bool {
        (keyCode == 51 || keyCode == 117) && !meetsModifierRule
    }

    public var displayText: String {
        let symbols: [(Modifiers, String)] = [(.control, "⌃"), (.option, "⌥"), (.shift, "⇧"), (.command, "⌘")]
        let held = symbols.filter { modifiers.contains($0.0) }.map(\.1).joined()
        return held + (Self.usANSIKeyNames[keyCode] ?? "Key \(keyCode)")
    }

    private static let usANSIKeyNames: [UInt16: String] = [
        0: "A", 1: "S", 2: "D", 3: "F", 4: "H", 5: "G", 6: "Z", 7: "X", 8: "C", 9: "V", 10: "§",
        11: "B", 12: "Q", 13: "W", 14: "E", 15: "R", 16: "Y", 17: "T", 18: "1", 19: "2", 20: "3",
        21: "4", 22: "6", 23: "5", 24: "=", 25: "9", 26: "7", 27: "-", 28: "8", 29: "0", 30: "]",
        31: "O", 32: "U", 33: "[", 34: "I", 35: "P", 36: "↩", 37: "L", 38: "J", 39: "'", 40: "K",
        41: ";", 42: "\\", 43: ",", 44: "/", 45: "N", 46: "M", 47: ".", 48: "⇥", 49: "Space",
        50: "`", 51: "⌫", 53: "⎋", 64: "F17", 65: "Keypad .", 67: "Keypad *", 69: "Keypad +",
        71: "⌧", 75: "Keypad /", 76: "⌅", 78: "Keypad -", 79: "F18", 80: "F19", 81: "Keypad =",
        82: "Keypad 0", 83: "Keypad 1", 84: "Keypad 2", 85: "Keypad 3", 86: "Keypad 4",
        87: "Keypad 5", 88: "Keypad 6", 89: "Keypad 7", 90: "F20", 91: "Keypad 8", 92: "Keypad 9",
        96: "F5", 97: "F6", 98: "F7", 99: "F3", 100: "F8", 101: "F9", 103: "F11", 105: "F13",
        106: "F16", 107: "F14", 109: "F10", 111: "F12", 113: "F15", 115: "↖", 116: "⇞", 117: "⌦",
        118: "F4", 119: "↘", 120: "F2", 121: "⇟", 122: "F1", 123: "←", 124: "→", 125: "↓", 126: "↑"
    ]
}
