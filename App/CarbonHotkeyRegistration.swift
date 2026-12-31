import Carbon.HIToolbox
import Core

@MainActor
final class CarbonHotkeyRegistration: HotkeyRegistration {
    struct Failure: Error {
        let status: OSStatus
    }

    private static let id = EventHotKeyID(signature: 0x536C_7672, id: 1)

    private var handler: EventHandlerRef?
    private var hotkey: EventHotKeyRef?

    func replaceRegistration(_ shortcut: Shortcut, opening coordinator: AccessCoordinator) throws {
        unregister()
        try installHandler(opening: coordinator)
        let status = RegisterEventHotKey(
            UInt32(shortcut.keyCode),
            Self.carbonModifiers(of: shortcut.modifiers),
            Self.id,
            GetApplicationEventTarget(),
            OptionBits(kEventHotKeyNoOptions),
            &hotkey
        )
        guard status == noErr else { throw Failure(status: status) }
    }

    func unregister() {
        guard let hotkey else { return }
        UnregisterEventHotKey(hotkey)
        self.hotkey = nil
    }

    private func installHandler(opening coordinator: AccessCoordinator) throws {
        guard handler == nil else { return }
        var pressed = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let status = InstallEventHandler(
            GetApplicationEventTarget(),
            openMainWindowOnHotkeyPress,
            1,
            &pressed,
            Unmanaged.passUnretained(coordinator).toOpaque(),
            &handler
        )
        guard status == noErr else { throw Failure(status: status) }
    }

    private static func carbonModifiers(of modifiers: Shortcut.Modifiers) -> UInt32 {
        let flags: [(Shortcut.Modifiers, Int)] = [
            (.control, controlKey), (.option, optionKey), (.shift, shiftKey), (.command, cmdKey)
        ]
        return flags.filter { modifiers.contains($0.0) }.reduce(0) { $0 | UInt32($1.1) }
    }
}

private func openMainWindowOnHotkeyPress(
    _: EventHandlerCallRef?,
    _: EventRef?,
    _ userData: UnsafeMutableRawPointer?
) -> OSStatus {
    guard let userData else { return OSStatus(eventNotHandledErr) }
    let coordinator = Unmanaged<AccessCoordinator>.fromOpaque(userData).takeUnretainedValue()
    Task { @MainActor in coordinator.openMainWindowFromHotkey() }
    return noErr
}
