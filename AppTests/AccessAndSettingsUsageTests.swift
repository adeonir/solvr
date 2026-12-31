import AppKit
import Carbon.HIToolbox
import Core
import Foundation
@testable import Solvr
import SwiftUI
import Testing

@MainActor
@Suite(.serialized)
final class AccessAndSettingsUsageTests {
    /// The hotkey handler holds the coordinator without retaining it, and stays installed after the test.
    private static var hotkeyCoordinators: [AccessCoordinator] = []
    private static let shortcut = Shortcut(keyCode: 105, modifiers: [.control, .option, .shift, .command])
    private static let otherShortcut = Shortcut(keyCode: 107, modifiers: [.control, .option, .shift, .command])
    private let suiteName = "dev.adeonir.labs.AppTests.AccessAndSettingsUsage.\(UUID().uuidString)"
    private let defaults: UserDefaults
    private let service = RecordedTelemetry()
    private let folder = FileManager.default.temporaryDirectory
        .appending(path: UUID().uuidString, directoryHint: .isDirectory)
    private let loginItem = TestLoginItem()
    private let menuBarIcon = TestMenuBarIcon()
    private let hotkeys = TestHotkeyRegistration()
    private let presentation = TestMainWindowPresentation()

    init() throws {
        defaults = try #require(UserDefaults(suiteName: suiteName))
    }

    deinit {
        try? FileManager.default.removeItem(at: folder)
        UserDefaults.standard.removePersistentDomain(forName: suiteName)
    }

    private func makeRecorder() -> TelemetryRecorder {
        TelemetryRecorder(defaults: defaults, service: service, externalFailures: folder)
    }

    private func makeCoordinator(_ telemetry: TelemetryRecorder, hotkeys: HotkeyRegistration? = nil) -> AccessCoordinator {
        AccessCoordinator(
            presentation: presentation,
            hotkeys: hotkeys ?? self.hotkeys,
            loginItem: loginItem,
            menuBarIcon: menuBarIcon,
            defaults: defaults,
            telemetry: telemetry
        )
    }

    private func settle() {
        RunLoop.main.run(until: Date().addingTimeInterval(0.1))
    }

    private func views<View: NSView>(_: View.Type, in view: NSView) -> [View] {
        (view as? View).map { [$0] } ?? view.subviews.flatMap { views(View.self, in: $0) }
    }

    private func type(_ text: String, into field: NSTextField, of view: HostedView) throws {
        #expect(view.window.makeFirstResponder(field))
        settle()
        let editor = try #require(field.currentEditor() as? NSTextView)
        editor.selectAll(nil)
        for character in text {
            editor.insertText(String(character), replacementRange: editor.selectedRange())
            settle()
        }
    }

    private func endEditing(_ view: HostedView) {
        view.window.makeFirstResponder(nil)
        settle()
    }

    private func textFields(of view: HostedView) throws -> [NSTextField] {
        settle()
        let content = try #require(view.window.contentView)
        return views(NSTextField.self, in: content).filter(\.isEditable)
    }

    @Test func aPressOfTheGlobalHotkeyRecordsOneHotkeyAction() async throws {
        let registration = CarbonHotkeyRegistration()
        defer { registration.unregister() }
        let coordinator = makeCoordinator(makeRecorder(), hotkeys: registration)
        Self.hotkeyCoordinators.append(coordinator)
        try registration.replaceRegistration(Self.shortcut, opening: coordinator)

        var event: EventRef?
        CreateEvent(nil, OSType(kEventClassKeyboard), UInt32(kEventHotKeyPressed), 0, 0, &event)
        let pressed = try #require(event)
        defer { ReleaseEvent(pressed) }
        #expect(SendEventToEventTarget(pressed, GetApplicationEventTarget()) == noErr)
        for _ in 0 ..< 250 where service.actions.isEmpty {
            try await Task.sleep(for: .milliseconds(20))
        }

        #expect(service.actions == [.openWindowFromHotkey])
        #expect(presentation.frontToBack.count == 1)
    }

    @Test func openSolvrInTheMenuRecordsOneMenuAction() throws {
        let coordinator = makeCoordinator(makeRecorder())
        let menu = NSHostingMenu(rootView: AccessMenu(coordinator: coordinator))
        menu.update()
        let item = menu.indexOfItem(withTitle: "Open Solvr")
        try #require(item >= 0)

        menu.performActionForItem(at: item)

        #expect(service.actions == [.openWindowFromMenu])
        #expect(presentation.frontToBack.count == 1)
    }

    @Test func openingTheWindowAnyOtherWayAddsNoEvent() {
        let coordinator = makeCoordinator(makeRecorder())

        coordinator.launch(isLoginLaunch: false)
        coordinator.openMainWindow()
        coordinator.openNewSheet()

        #expect(service.actions == [])
    }

    @Test func eachCommittedAccessPreferenceRecordsOneActionWithoutItsValue() {
        let coordinator = makeCoordinator(makeRecorder())

        coordinator.setShowInMenuBar(true)
        coordinator.setShowInMenuBar(true)
        menuBarIcon.onRemovalByUser?()
        coordinator.setLaunchAtLogin(true)
        loginItem.status = .enabled
        coordinator.readLaunchAtLoginStatus()
        coordinator.setLaunchAtLogin(false)
        coordinator.startRecordingHotkey()
        coordinator.handleHotkeyFieldKey(Self.shortcut)
        coordinator.startRecordingHotkey()
        coordinator.handleHotkeyFieldKey(Self.otherShortcut)
        coordinator.handleHotkeyFieldKey(Shortcut(keyCode: 51, modifiers: []))

        #expect(service.actions == Array(repeating: .changePreference, count: 7))
    }

    @Test func cancelledAndFailedAccessActionsAddNoEvent() {
        let coordinator = makeCoordinator(makeRecorder())
        hotkeys.failing = [Self.shortcut]
        loginItem.registrationOutcome = .failure(TestLoginItemError())

        coordinator.setLaunchAtLogin(true)
        coordinator.startRecordingHotkey()
        coordinator.cancelRecordingHotkey()
        coordinator.startRecordingHotkey()
        coordinator.handleHotkeyFieldKey(Shortcut(keyCode: 53, modifiers: []))
        coordinator.startRecordingHotkey()
        coordinator.handleHotkeyFieldKey(Shortcut(keyCode: 1, modifiers: []))
        coordinator.startRecordingHotkey()
        coordinator.handleHotkeyFieldKey(Self.shortcut)
        coordinator.handleHotkeyFieldKey(Shortcut(keyCode: 51, modifiers: []))

        #expect(service.actions == [])
    }

    @Test func eachManualCheckRecordsOneActionAndABackgroundCheckNone() {
        let updater = TestUpdater()
        updater.isAvailable = true
        let model = UpdateModel(updater: updater, telemetry: makeRecorder())

        updater.check()
        updater.finishCheck()
        model.checkForUpdates()
        model.checkForUpdates()
        updater.finishCheck()
        updater.canCheck = false
        model.checkForUpdates()
        updater.canCheck = true
        updater.finishCheck()
        updater.fail(message: "offline")
        updater.finishCheck()

        #expect(service.actions == [.checkForUpdates, .checkForUpdates])
    }

    @Test func eachChangeOfAutomaticUpdatesRecordsOneAction() {
        let updater = TestUpdater()
        updater.isAvailable = true
        let model = UpdateModel(updater: updater, telemetry: makeRecorder())

        model.setAutomaticUpdates(false)
        updater.changeAutomaticUpdatesInSparkleWindow(isOn: false)
        updater.changeAutomaticUpdatesInSparkleWindow(isOn: true)

        #expect(service.actions == [.changePreference, .changePreference])
    }

    @Test func aTypedPrecisionRecordsOneActionWhenTheEditEnds() throws {
        let telemetry = makeRecorder()
        let view = HostedView(PrecisionSettingsView(
            access: makeCoordinator(telemetry),
            telemetry: telemetry,
            defaults: defaults
        ))
        let fields = try textFields(of: view)
        try #require(fields.count == 2)

        try type("12", into: fields[0], of: view)
        #expect(service.actions.isEmpty)
        endEditing(view)
        try type("12", into: fields[0], of: view)
        endEditing(view)
        try type("7", into: fields[1], of: view)
        NotificationCenter.default.post(name: NSWindow.willCloseNotification, object: view.window)
        settle()
        endEditing(view)

        #expect(service.actions == [.changePreference, .changePreference])
    }

    @Test func closingAnotherWindowDoesNotEndAnEdit() throws {
        let telemetry = makeRecorder()
        let precision = HostedView(PrecisionSettingsView(
            access: makeCoordinator(telemetry),
            telemetry: telemetry,
            defaults: defaults
        ))
        let appearance = HostedView(AppearanceSettingsView(telemetry: telemetry, defaults: defaults), height: 600)

        for (view, texts) in [(precision, ["7", "12"]), (appearance, ["18", "20"])] {
            let field = try #require(textFields(of: view).first)
            try type(texts[0], into: field, of: view)
            NotificationCenter.default.post(name: NSWindow.willCloseNotification, object: NSWindow())
            settle()
            try type(texts[1], into: field, of: view)
            endEditing(view)
        }

        #expect(service.actions == [.changePreference, .changePreference])
    }

    @Test func aPreferenceTypedWhileTelemetryIsOffIsNeverReported() throws {
        let telemetry = makeRecorder()
        let view = HostedView(PrecisionSettingsView(
            access: makeCoordinator(telemetry),
            telemetry: telemetry,
            defaults: defaults
        ))
        let fields = try textFields(of: view)
        try #require(fields.count == 2)

        telemetry.setEnabled(false)
        settle()
        try type("12", into: fields[0], of: view)
        telemetry.setEnabled(true)
        settle()
        endEditing(view)
        #expect(service.actions == [])

        try type("5", into: fields[0], of: view)
        endEditing(view)
        #expect(service.actions == [.changePreference])
    }

    @Test func eachAppearanceChoiceAndTypedValueRecordsOneAction() throws {
        let view = HostedView(AppearanceSettingsView(telemetry: makeRecorder(), defaults: defaults), height: 600)
        let fields = try textFields(of: view)
        try #require(fields.count == 2)
        let content = try #require(view.window.contentView)
        let mode = try #require(views(NSSegmentedControl.self, in: content).first)

        mode.selectedSegment = mode.selectedSegment == 0 ? 1 : 0
        mode.sendAction(mode.action, to: mode.target)
        settle()
        try type("18", into: fields[0], of: view)
        endEditing(view)
        try type("2.5", into: fields[1], of: view)
        endEditing(view)

        #expect(service.actions == Array(repeating: .changePreference, count: 3))
    }

    @Test func changingTelemetryAddsNoEventAndDisabledActionsAreNeverReported() {
        let telemetry = makeRecorder()
        let coordinator = makeCoordinator(telemetry)

        coordinator.openMainWindowFromMenu()
        telemetry.setEnabled(true)
        coordinator.openMainWindowFromHotkey()
        #expect(service.actions == [.openWindowFromMenu, .openWindowFromHotkey])

        telemetry.setEnabled(false)
        coordinator.openMainWindowFromMenu()
        coordinator.setShowInMenuBar(true)
        telemetry.setEnabled(true)
        #expect(service.actions == [.openWindowFromMenu, .openWindowFromHotkey])

        coordinator.openMainWindowFromMenu()
        coordinator.openMainWindowFromMenu()
        #expect(service.actions == [.openWindowFromMenu, .openWindowFromHotkey, .openWindowFromMenu, .openWindowFromMenu])
    }
}
