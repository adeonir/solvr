import Core
import Foundation
@testable import Solvr
import Testing

@MainActor
final class TestHotkeyRegistration: HotkeyRegistration {
    struct Failure: Error {}

    private(set) var registered: Shortcut?
    var failing: [Shortcut] = []

    func replaceRegistration(_ shortcut: Shortcut, opening _: AccessCoordinator) throws {
        guard !failing.contains(shortcut) else { throw Failure() }
        registered = shortcut
    }

    func unregister() {
        registered = nil
    }
}

@MainActor
@Suite(.serialized)
struct HotkeyTests {
    private static let suiteName = "dev.adeonir.labs.AppTests.Hotkey"
    private static let controlOptionS = Shortcut(keyCode: 1, modifiers: [.control, .option])
    private static let commandOptionK = Shortcut(keyCode: 40, modifiers: [.command, .option])
    private static let escape = Shortcut(keyCode: 53, modifiers: [])
    private let hotkeys = TestHotkeyRegistration()
    private let defaults: UserDefaults

    init() throws {
        defaults = try #require(UserDefaults(suiteName: Self.suiteName))
        defaults.removePersistentDomain(forName: Self.suiteName)
    }

    private func makeCoordinator() -> AccessCoordinator {
        AccessCoordinator(
            presentation: TestSheetWindowPresentation(),
            hotkeys: hotkeys,
            loginItem: TestLoginItem(),
            menuBarIcon: TestMenuBarIcon(),
            defaults: defaults
        )
    }

    private func store(_ shortcut: Shortcut) {
        defaults.set(shortcut.rawValue, forKey: PrecisionSettingsView.globalHotkeyKey)
    }

    private var storedShortcut: Shortcut? {
        defaults.string(forKey: PrecisionSettingsView.globalHotkeyKey).flatMap(Shortcut.init(rawValue:))
    }

    @Test func recordingSuspendsTheRegistrationAndRestoresItWhenItEndsWithoutAShortcut() {
        store(Self.controlOptionS)
        defer { defaults.removePersistentDomain(forName: Self.suiteName) }
        let coordinator = makeCoordinator()
        coordinator.registerStoredHotkey()

        coordinator.startRecordingHotkey()
        #expect(hotkeys.registered == nil)
        coordinator.cancelRecordingHotkey()

        #expect(hotkeys.registered == Self.controlOptionS)
    }

    @Test func escapeDuringRecordingKeepsThePreviousShortcutAndRestoresItsRegistration() {
        store(Self.controlOptionS)
        defer { defaults.removePersistentDomain(forName: Self.suiteName) }
        let coordinator = makeCoordinator()
        coordinator.registerStoredHotkey()
        coordinator.startRecordingHotkey()

        coordinator.handleHotkeyFieldKey(Self.escape)

        #expect(!coordinator.isRecordingHotkey)
        #expect(storedShortcut == Self.controlOptionS)
        #expect(hotkeys.registered == Self.controlOptionS)
    }

    @Test func aRecordedShortcutReplacesTheOldOneAndIsRegisteredAgainAfterARelaunch() {
        store(Self.controlOptionS)
        defer { defaults.removePersistentDomain(forName: Self.suiteName) }
        let coordinator = makeCoordinator()
        coordinator.registerStoredHotkey()
        coordinator.startRecordingHotkey()

        coordinator.handleHotkeyFieldKey(Self.commandOptionK)

        #expect(!coordinator.isRecordingHotkey)
        #expect(hotkeys.registered == Self.commandOptionK)
        hotkeys.unregister()
        makeCoordinator().registerStoredHotkey()
        #expect(hotkeys.registered == Self.commandOptionK)
    }

    @Test func aFailedRegistrationWhileRecordingShowsAMessageAndKeepsThePreviousShortcutWorking() {
        store(Self.controlOptionS)
        defer { defaults.removePersistentDomain(forName: Self.suiteName) }
        let coordinator = makeCoordinator()
        coordinator.registerStoredHotkey()
        hotkeys.failing = [Self.commandOptionK]
        coordinator.startRecordingHotkey()

        coordinator.handleHotkeyFieldKey(Self.commandOptionK)

        #expect(!coordinator.isRecordingHotkey)
        #expect(coordinator.hotkeyRejection == .registrationFailed(Self.commandOptionK))
        #expect(coordinator.hotkeyRejection?.message == "macOS could not register ⌥⌘K.")
        #expect(storedShortcut == Self.controlOptionS)
        #expect(hotkeys.registered == Self.controlOptionS)
    }

    @Test func aStoredShortcutThatFailsAtLaunchShowsAsNotActive() {
        store(Self.controlOptionS)
        defer { defaults.removePersistentDomain(forName: Self.suiteName) }
        hotkeys.failing = [Self.controlOptionS]
        let coordinator = makeCoordinator()

        coordinator.registerStoredHotkey()

        #expect(coordinator.isHotkeyInactive)
        #expect(storedShortcut == Self.controlOptionS)
    }

    @Test func recordingAShortcutThatRegistersEndsTheNotActiveState() {
        store(Self.controlOptionS)
        defer { defaults.removePersistentDomain(forName: Self.suiteName) }
        hotkeys.failing = [Self.controlOptionS]
        let coordinator = makeCoordinator()
        coordinator.registerStoredHotkey()
        coordinator.startRecordingHotkey()

        coordinator.handleHotkeyFieldKey(Self.commandOptionK)

        #expect(!coordinator.isHotkeyInactive)
    }

    @Test func beforeAnyShortcutIsRecordedNothingIsRegistered() {
        let coordinator = makeCoordinator()

        coordinator.registerStoredHotkey()
        coordinator.startRecordingHotkey()
        coordinator.cancelRecordingHotkey()

        #expect(hotkeys.registered == nil)
        #expect(!coordinator.isHotkeyInactive)
    }

    @Test(arguments: [(UInt16(51), false), (UInt16(117), false), (UInt16(51), true)])
    func deleteInTheFieldClearsTheShortcutAndLeavesNothingRegisteredAfterARelaunch(keyCode: UInt16, whileRecording: Bool) {
        store(Self.controlOptionS)
        defer { defaults.removePersistentDomain(forName: Self.suiteName) }
        let coordinator = makeCoordinator()
        coordinator.registerStoredHotkey()
        if whileRecording {
            coordinator.startRecordingHotkey()
        }

        coordinator.handleHotkeyFieldKey(Shortcut(keyCode: keyCode, modifiers: []))

        #expect(!coordinator.isRecordingHotkey)
        #expect(storedShortcut == nil)
        #expect(hotkeys.registered == nil)
        makeCoordinator().registerStoredHotkey()
        #expect(hotkeys.registered == nil)
    }

    @Test func clearingAShortcutThatIsNotActiveEndsThatState() {
        store(Self.controlOptionS)
        defer { defaults.removePersistentDomain(forName: Self.suiteName) }
        hotkeys.failing = [Self.controlOptionS]
        let coordinator = makeCoordinator()
        coordinator.registerStoredHotkey()

        coordinator.handleHotkeyFieldKey(Shortcut(keyCode: 51, modifiers: []))

        #expect(!coordinator.isHotkeyInactive)
    }

    @Test func aKeyReceivedWhileTheFieldIsNotRecordingChangesNothing() {
        store(Self.controlOptionS)
        defer { defaults.removePersistentDomain(forName: Self.suiteName) }
        let coordinator = makeCoordinator()
        coordinator.registerStoredHotkey()

        let handled = coordinator.handleHotkeyFieldKey(Self.commandOptionK)

        #expect(!handled)
        #expect(storedShortcut == Self.controlOptionS)
        #expect(hotkeys.registered == Self.controlOptionS)
    }

    @Test func aCombinationWithoutCommandOptionOrControlIsRejectedAndThePreviousShortcutStillWorks() {
        store(Self.controlOptionS)
        defer { defaults.removePersistentDomain(forName: Self.suiteName) }
        let coordinator = makeCoordinator()
        coordinator.registerStoredHotkey()
        coordinator.startRecordingHotkey()

        coordinator.handleHotkeyFieldKey(Shortcut(keyCode: 1, modifiers: .shift))

        #expect(!coordinator.isRecordingHotkey)
        #expect(coordinator.hotkeyRejection == .missingModifier)
        #expect(storedShortcut == Self.controlOptionS)
        #expect(hotkeys.registered == Self.controlOptionS)
    }
}
