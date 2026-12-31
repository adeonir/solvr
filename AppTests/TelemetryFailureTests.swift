import Core
import Foundation
@testable import Solvr
import Testing

@MainActor
@Suite(.serialized)
struct TelemetryFailureTests {
    private func makeRecorder(sendingTo receiver: LocalSentryReceiver, data: TestData) async throws -> TelemetryRecorder {
        let port = try await receiver.start()
        let transport = try #require(SentryTelemetryTransport(dsn: "http://publickey@127.0.0.1:\(port)/42"))
        return TelemetryRecorder(
            defaults: data.defaults,
            transport: transport,
            pendingReports: data.root.appending(path: "Telemetry", directoryHint: .isDirectory)
        )
    }

    private func lines(of request: ReceivedHTTPRequest) throws -> [[String: Any]] {
        try request.body.split(separator: 0x0A).map {
            try #require(try JSONSerialization.jsonObject(with: $0) as? [String: Any])
        }
    }

    private func message(of request: ReceivedHTTPRequest) throws -> String? {
        try lines(of: request).last?["message"] as? String
    }

    /// Usage logs share the receiver and can arrive before the failure report.
    private func nextFailureReport(on receiver: LocalSentryReceiver) async throws -> ReceivedHTTPRequest {
        while true {
            let request = try await receiver.nextRequest()
            if try lines(of: request).dropFirst().first?["type"] as? String == "event" {
                return request
            }
        }
    }

    private func expectNoRequest(on receiver: LocalSentryReceiver) async throws {
        try await Task.sleep(for: .milliseconds(300))
        #expect(receiver.pendingRequestCount == 0)
    }

    private func removeFiles(in folder: URL) throws {
        for file in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) {
            try FileManager.default.removeItem(at: file)
        }
    }

    @Test func aFailedSheetSaveReportsOnlyItsOperationAndFailureCategory() async throws {
        let data = try TestData()
        defer { data.remove() }
        let receiver = try LocalSentryReceiver()
        defer { receiver.stop() }
        let budgets = try data.folders.create(name: "Private budgets")
        try data.sheet("Salary of Ana", in: budgets)
        let recorder = try await makeRecorder(sendingTo: receiver, data: data)
        let (window, _) = data.launch(telemetry: recorder)
        try removeFiles(in: data.sheets.folder)

        window.edit("salary = 5000")
        window.saveText()
        let lines = try await lines(of: nextFailureReport(on: receiver))

        try #require(lines.count == 3)
        let eventID = try #require(lines[0]["event_id"] as? String)
        #expect(eventID.wholeMatch(of: /[0-9a-f]{32}/) != nil)
        #expect(lines[0].count == 1)
        #expect(lines[1] as NSDictionary == ["type": "event"])
        #expect(lines[2] as NSDictionary == [
            "event_id": eventID,
            "platform": "other",
            "level": "error",
            "message": "saveSheet: missingFile",
            "tags": ["operation": "saveSheet", "category": "missingFile"],
            "fingerprint": ["saveSheet", "missingFile"],
            "sdk": ["name": "solvr", "version": "1", "settings": ["infer_ip": "never"]]
        ])
    }

    @Test func aFailedFolderRenameReportsItsOperation() async throws {
        let data = try TestData()
        defer { data.remove() }
        let receiver = try LocalSentryReceiver()
        defer { receiver.stop() }
        let budgets = try data.folders.create(name: "Budgets")
        let recorder = try await makeRecorder(sendingTo: receiver, data: data)
        let (_, folderList) = data.launch(telemetry: recorder)
        try removeFiles(in: data.folders.folder)

        folderList.rename(budgets.id, to: "Home")

        #expect(try await message(of: receiver.nextRequest()) == "renameFolder: missingFile")
    }

    @Test func aFailedLaunchAtLoginRegistrationReportsItsOperation() async throws {
        let data = try TestData()
        defer { data.remove() }
        let receiver = try LocalSentryReceiver()
        defer { receiver.stop() }
        let loginItem = TestLoginItem()
        loginItem.registrationOutcome = .failure(TestLoginItemError())
        let access = try await AccessCoordinator(
            presentation: TestMainWindowPresentation(),
            hotkeys: TestHotkeyRegistration(),
            loginItem: loginItem,
            menuBarIcon: TestMenuBarIcon(),
            defaults: data.defaults,
            telemetry: makeRecorder(sendingTo: receiver, data: data)
        )

        access.setLaunchAtLogin(true)

        #expect(try await message(of: receiver.nextRequest()) == "setLaunchAtLogin: systemRefused")
    }

    @Test func aRefusedBlankNameReportsNothing() async throws {
        let data = try TestData()
        defer { data.remove() }
        let receiver = try LocalSentryReceiver()
        defer { receiver.stop() }
        let budgets = try data.folders.create(name: "Budgets")
        try data.sheet("Rent")
        let recorder = try await makeRecorder(sendingTo: receiver, data: data)
        let (window, folderList) = data.launch(telemetry: recorder)

        folderList.rename(budgets.id, to: "   ")
        folderList.create(name: " ")
        window.typedTitle = " "
        window.renameOpenSheet()

        try await expectNoRequest(on: receiver)
    }

    @Test(arguments: ["1 / 0", "2 +", "(3", "total = missing * 2"])
    func anInvalidOrIncompleteExpressionReportsNothing(expression: String) async throws {
        let data = try TestData()
        defer { data.remove() }
        let receiver = try LocalSentryReceiver()
        defer { receiver.stop() }
        try data.sheet("Rent")
        let recorder = try await makeRecorder(sendingTo: receiver, data: data)
        let (window, _) = data.launch(telemetry: recorder)
        let coordinator = SheetRefreshCoordinator(applicationEvents: TestApplicationEventSource())
        coordinator.openSheet(
            "",
            in: EvaluationContext(localeIdentifier: "en_US", timeZone: .current, now: Date(), displayPrecision: 2)
        )

        window.edit(expression)
        coordinator.sheetTextEdited(expression)
        window.saveText()

        let result = try #require(coordinator.results.first)
        #expect(result.display == nil)

        // The edit itself is usage, so its log is the only request.
        let usage = try await lines(of: receiver.nextRequest())
        #expect(usage.dropFirst().first?["type"] as? String == "log")
        try await expectNoRequest(on: receiver)
    }

    @Test func aFailureWhileDisabledReportsNothing() async throws {
        let data = try TestData()
        defer { data.remove() }
        let receiver = try LocalSentryReceiver()
        defer { receiver.stop() }
        try data.sheet("Rent")
        let recorder = try await makeRecorder(sendingTo: receiver, data: data)
        let (window, _) = data.launch(telemetry: recorder)
        recorder.setEnabled(false)
        try removeFiles(in: data.sheets.folder)

        window.edit("2 + 3")
        window.saveText()

        try await expectNoRequest(on: receiver)
    }
}
