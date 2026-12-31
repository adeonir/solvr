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
    private let receiver: LocalSentryReceiver
    private let pendingReports = FileManager.default.temporaryDirectory
        .appending(path: UUID().uuidString, directoryHint: .isDirectory)
    private let loginItem = TestLoginItem()
    private let menuBarIcon = TestMenuBarIcon()
    private let hotkeys = TestHotkeyRegistration()
    private let presentation = TestMainWindowPresentation()

    init() throws {
        defaults = try #require(UserDefaults(suiteName: suiteName))
        receiver = try LocalSentryReceiver()
    }

    deinit {
        receiver.stop()
        try? FileManager.default.removeItem(at: pendingReports)
        UserDefaults.standard.removePersistentDomain(forName: suiteName)
    }

    private func makeRecorder() async throws -> TelemetryRecorder {
        let port = try await receiver.start()
        let transport = try #require(SentryTelemetryTransport(dsn: "http://publickey@127.0.0.1:\(port)/42"))
        return TelemetryRecorder(defaults: defaults, transport: transport, pendingReports: pendingReports)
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

    private func isFailureReport(_ request: ReceivedHTTPRequest) throws -> Bool {
        let header = try #require(request.body.split(separator: 0x0A).dropFirst().first)
        let item = try #require(try JSONSerialization.jsonObject(with: header) as? [String: Any])
        return item["type"] as? String == "event"
    }

    /// The actions that reached the receiver, in session order. Fails when more or fewer than `count` arrive.
    private func actions(_ count: Int) async throws -> [String] {
        var logs: [(ordinal: Int, action: String)] = []
        while logs.count < count {
            let request = try await receiver.nextRequest()
            // Failure reports share the receiver and are not usage.
            if try isFailureReport(request) { continue }
            let line = try #require(request.body.split(separator: 0x0A).last)
            let payload = try #require(try JSONSerialization.jsonObject(with: line) as? [String: Any])
            let log = try #require((payload["items"] as? [[String: Any]])?.first)
            #expect(Set(log.keys) == ["attributes", "body", "level", "timestamp", "trace_id"])
            let attributes = try #require(log["attributes"] as? [String: [String: Any]])
            #expect(Array(attributes.keys) == ["ordinal"])
            try logs.append((#require(attributes["ordinal"]?["value"] as? Int), #require(log["body"] as? String)))
        }
        try await Task.sleep(for: .milliseconds(300))
        while receiver.pendingRequestCount > 0 {
            let request = try await receiver.nextRequest()
            #expect(try isFailureReport(request))
        }
        return logs.sorted { $0.ordinal < $1.ordinal }.map(\.action)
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
        let coordinator = try await makeCoordinator(makeRecorder(), hotkeys: registration)
        Self.hotkeyCoordinators.append(coordinator)
        try registration.replaceRegistration(Self.shortcut, opening: coordinator)

        var event: EventRef?
        CreateEvent(nil, OSType(kEventClassKeyboard), UInt32(kEventHotKeyPressed), 0, 0, &event)
        let pressed = try #require(event)
        defer { ReleaseEvent(pressed) }
        #expect(SendEventToEventTarget(pressed, GetApplicationEventTarget()) == noErr)

        #expect(try await actions(1) == ["openWindowFromHotkey"])
        #expect(presentation.frontToBack.count == 1)
    }

    @Test func openSolvrInTheMenuRecordsOneMenuAction() async throws {
        let coordinator = try await makeCoordinator(makeRecorder())
        let menu = NSHostingMenu(rootView: AccessMenu(coordinator: coordinator))
        menu.update()
        let item = menu.indexOfItem(withTitle: "Open Solvr")
        try #require(item >= 0)

        menu.performActionForItem(at: item)

        #expect(try await actions(1) == ["openWindowFromMenu"])
        #expect(presentation.frontToBack.count == 1)
    }

    @Test func openingTheWindowAnyOtherWayAddsNoEvent() async throws {
        let coordinator = try await makeCoordinator(makeRecorder())

        coordinator.launch(isLoginLaunch: false)
        coordinator.openMainWindow()
        coordinator.openNewSheet()

        #expect(try await actions(0) == [])
    }

    @Test func eachCommittedAccessPreferenceRecordsOneActionWithoutItsValue() async throws {
        let coordinator = try await makeCoordinator(makeRecorder())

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

        #expect(try await actions(7) == Array(repeating: "changePreference", count: 7))
    }

    @Test func cancelledAndFailedAccessActionsAddNoEvent() async throws {
        let coordinator = try await makeCoordinator(makeRecorder())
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

        #expect(try await actions(0) == [])
    }

    @Test func eachManualCheckRecordsOneActionAndABackgroundCheckNone() async throws {
        let updater = TestUpdater()
        updater.isAvailable = true
        let model = try await UpdateModel(updater: updater, telemetry: makeRecorder())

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

        #expect(try await actions(2) == ["checkForUpdates", "checkForUpdates"])
    }

    @Test func eachChangeOfAutomaticUpdatesRecordsOneAction() async throws {
        let updater = TestUpdater()
        updater.isAvailable = true
        let model = try await UpdateModel(updater: updater, telemetry: makeRecorder())

        model.setAutomaticUpdates(false)
        updater.changeAutomaticUpdatesInSparkleWindow(isOn: false)
        updater.changeAutomaticUpdatesInSparkleWindow(isOn: true)

        #expect(try await actions(2) == ["changePreference", "changePreference"])
    }

    @Test func aTypedPrecisionRecordsOneActionWhenTheEditEnds() async throws {
        let telemetry = try await makeRecorder()
        let view = HostedView(PrecisionSettingsView(
            access: makeCoordinator(telemetry),
            telemetry: telemetry,
            defaults: defaults
        ))
        let fields = try textFields(of: view)
        try #require(fields.count == 2)

        try type("12", into: fields[0], of: view)
        #expect(receiver.pendingRequestCount == 0)
        endEditing(view)
        try type("12", into: fields[0], of: view)
        endEditing(view)
        try type("7", into: fields[1], of: view)
        NotificationCenter.default.post(name: NSWindow.willCloseNotification, object: view.window)
        settle()
        endEditing(view)

        #expect(try await actions(2) == ["changePreference", "changePreference"])
    }

    @Test func aPreferenceTypedWhileTelemetryIsOffIsNeverReported() async throws {
        let telemetry = try await makeRecorder()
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
        #expect(try await actions(0) == [])

        try type("5", into: fields[0], of: view)
        endEditing(view)
        #expect(try await actions(1) == ["changePreference"])
    }

    @Test func eachAppearanceChoiceAndTypedValueRecordsOneAction() async throws {
        let view = try await HostedView(AppearanceSettingsView(telemetry: makeRecorder(), defaults: defaults), height: 600)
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

        #expect(try await actions(3) == Array(repeating: "changePreference", count: 3))
    }

    @Test func changingTelemetryAddsNoEventAndDisabledActionsAreNeverReported() async throws {
        let telemetry = try await makeRecorder()
        let coordinator = makeCoordinator(telemetry)

        coordinator.openMainWindowFromMenu()
        telemetry.setEnabled(true)
        coordinator.openMainWindowFromHotkey()
        #expect(try await actions(2) == ["openWindowFromMenu", "openWindowFromHotkey"])

        telemetry.setEnabled(false)
        coordinator.openMainWindowFromMenu()
        coordinator.setShowInMenuBar(true)
        telemetry.setEnabled(true)
        #expect(try await actions(0) == [])

        coordinator.openMainWindowFromMenu()
        coordinator.openMainWindowFromMenu()
        #expect(try await actions(2) == ["openWindowFromMenu", "openWindowFromMenu"])
    }
}
