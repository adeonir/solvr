import AppKit
import Core
import Foundation
@testable import Solvr
import Testing

/// A window whose usage reaches a local receiver through the production transport.
@MainActor
private final class UsageProbe {
    let data: TestData
    let receiver: LocalSentryReceiver
    let recorder: TelemetryRecorder
    private(set) var bodies = ""

    init() async throws {
        data = try TestData()
        receiver = try LocalSentryReceiver()
        let port = try await receiver.start()
        let transport = try #require(SentryTelemetryTransport(dsn: "http://publickey@127.0.0.1:\(port)/42"))
        recorder = TelemetryRecorder(
            defaults: data.defaults,
            transport: transport,
            pendingReports: data.root.appending(path: "Telemetry", directoryHint: .isDirectory)
        )
    }

    func remove() {
        receiver.stop()
        data.remove()
    }

    func launch() -> (window: MainWindowSheets, folderList: Solvr.FolderList) {
        data.launch(telemetry: recorder)
    }

    private func isFailureReport(_ request: ReceivedHTTPRequest) throws -> Bool {
        let header = try #require(request.body.split(separator: 0x0A).dropFirst().first)
        let item = try #require(try JSONSerialization.jsonObject(with: header) as? [String: Any])
        return item["type"] as? String == "event"
    }

    /// The actions recorded so far, in session order. A last action of its own shows that no other one precedes it.
    func actions(_ count: Int) async throws -> [String] {
        recorder.record(.launch)
        var logs: [(ordinal: Int, body: String)] = []
        while logs.count <= count {
            let request = try await receiver.nextRequest()
            bodies += String(decoding: request.body, as: UTF8.self)
            // Failure reports share the receiver and are not usage.
            if try isFailureReport(request) { continue }
            let line = try #require(request.body.split(separator: 0x0A).last)
            let payload = try #require(try JSONSerialization.jsonObject(with: line) as? [String: Any])
            let log = try #require((payload["items"] as? [[String: Any]])?.first)
            let attributes = try #require(log["attributes"] as? [String: [String: Any]])
            try logs.append((#require(attributes["ordinal"]?["value"] as? Int), #require(log["body"] as? String)))
        }
        logs.sort { $0.ordinal < $1.ordinal }
        #expect(logs.map(\.ordinal) == Array(1 ... count + 1))
        #expect(logs.last?.body == "launch")
        return logs.dropLast().map(\.body)
    }
}

@MainActor
@Suite(.serialized)
struct UsageTelemetryTests {
    private func select(_ id: UUID, in window: MainWindowSheets) {
        window.open(id)
        _ = window.showSelectedSheet()
    }

    @Test func eachSheetActionIsRecordedOnceInOrder() async throws {
        let probe = try await UsageProbe()
        defer { probe.remove() }
        let budgets = try probe.data.folders.create(name: "Budgets")
        let rent = try probe.data.sheet("Rent", day: 1)
        let notes = try probe.data.sheet("Notes", day: 2)
        let (window, _) = probe.launch()

        select(rent.id, in: window)
        window.createSheetBesideOpenSheet()
        _ = window.showSelectedSheet()
        window.typedTitle = "June"
        window.renameOpenSheet()
        let june = try #require(window.sheets.first { $0.title == "June" })
        window.duplicate(june)
        _ = window.showSelectedSheet()
        window.move(june.id, to: budgets.id)
        window.requestDeletion(june)
        window.delete(june)
        _ = window.showSelectedSheet()
        select(rent.id, in: window)
        window.typedTitle = "July"
        select(notes.id, in: window)

        let actions = try await probe.actions(9)
        #expect(actions == [
            "openSheet", "createSheet", "renameSheet", "duplicateSheet", "moveSheet", "deleteSheet",
            "openSheet", "renameSheet", "openSheet"
        ])
        for name in ["Budgets", "Rent", "Notes", "June", "July"] {
            #expect(!probe.bodies.contains(name))
        }
    }

    @Test func droppingASheetOnAFolderRecordsOneMove() async throws {
        let probe = try await UsageProbe()
        defer { probe.remove() }
        let budgets = try probe.data.folders.create(name: "Budgets")
        let rent = try probe.data.sheet("Rent")
        let (window, _) = probe.launch()

        window.drop([.sheet(rent.id)], into: budgets.id)
        window.drop([.sheet(rent.id)], into: budgets.id)

        #expect(try await probe.actions(1) == ["moveSheet"])
    }

    @Test func deletingTheOnlySheetRecordsNothingForItsReplacement() async throws {
        let probe = try await UsageProbe()
        defer { probe.remove() }
        let rent = try probe.data.sheet("Rent")
        let (window, _) = probe.launch()

        window.delete(rent)

        #expect(try await probe.actions(1) == ["deleteSheet"])
    }

    @Test func creatingAndDeletingAFolderAreRecordedOnceEachWithoutItsSheets() async throws {
        let probe = try await UsageProbe()
        defer { probe.remove() }
        let budgets = try probe.data.folders.create(name: "Budgets")
        try probe.data.sheet("Rent", in: budgets, day: 1)
        try probe.data.sheet("Food", in: budgets, day: 2)
        let (window, folderList) = probe.launch()

        folderList.create(name: "Trips")
        window.delete(budgets)

        #expect(try await probe.actions(2) == ["createFolder", "deleteFolder"])
    }

    @Test func eachChangeOfSortOrderIsRecordedOnce() async throws {
        let probe = try await UsageProbe()
        defer { probe.remove() }
        let (window, folderList) = probe.launch()

        folderList.choose(.alphabetical, sheets: window.sheets)
        folderList.choose(.lastEdited, sheets: window.sheets)
        folderList.choose(.lastEdited, sheets: window.sheets)
        folderList.choose(.alphabetical, sheets: window.sheets)

        #expect(try await probe.actions(2) == ["changeSortOrder", "changeSortOrder"])
    }

    @Test func continuousEditingCountsOnce() async throws {
        let probe = try await UsageProbe()
        defer { probe.remove() }
        try probe.data.sheet("Rent")
        let (window, _) = probe.launch()

        window.edit("1")
        window.edit("12")
        window.saveText()
        window.edit("123")
        window.saveOpenSheet()
        window.edit("1234")

        #expect(try await probe.actions(1) == ["editSheet"])
        #expect(!probe.bodies.contains("1234"))
    }

    @Test func editingCountsAgainAfterTheEditorLosesFocusOrTheSelectedSheetChanges() async throws {
        let probe = try await UsageProbe()
        defer { probe.remove() }
        let rent = try probe.data.sheet("Rent", day: 1)
        let notes = try probe.data.sheet("Notes", day: 2)
        let (window, _) = probe.launch()

        window.edit("1")
        window.endEditing()
        window.edit("2")
        select(rent.id, in: window)
        select(notes.id, in: window)
        window.edit("3")

        #expect(try await probe.actions(5) == ["editSheet", "editSheet", "openSheet", "openSheet", "editSheet"])
    }

    @Test func anEditThatChangesNoTextCountsNothing() async throws {
        let probe = try await UsageProbe()
        defer { probe.remove() }
        try probe.data.sheet("Rent")
        let (window, _) = probe.launch()

        window.edit("")

        #expect(try await probe.actions(0) == [])
    }

    @Test func automaticSelectionCancelledActionsAndRecalculationRecordNothing() async throws {
        let probe = try await UsageProbe()
        defer { probe.remove() }
        let budgets = try probe.data.folders.create(name: "Budgets")
        let rent = try probe.data.sheet("Rent", in: budgets)
        let (window, folderList) = probe.launch()

        window.load()
        _ = window.showSelectedSheet()
        window.open(rent.id)
        window.renameOpenSheet()
        window.requestDeletion(rent)
        window.sheetToDelete = nil
        window.requestDeletion(budgets)
        window.folderToDelete = nil
        window.drop([.sheet(rent.id)], into: budgets.id)
        folderList.toggle(budgets.id)

        #expect(try await probe.actions(0) == [])
    }

    @Test func failedSheetActionsRecordNothing() async throws {
        let probe = try await UsageProbe()
        defer { probe.remove() }
        let rent = try probe.data.sheet("Rent")
        let (window, _) = probe.launch()

        window.typedTitle = "  "
        window.renameOpenSheet()
        try probe.data.sheets.delete(rent.id)
        window.typedTitle = "June"
        window.renameOpenSheet()
        window.duplicate(rent)
        window.move(rent.id, to: UUID())
        window.delete(rent)

        #expect(try await probe.actions(0) == [])
    }

    @Test func failedCreationsAndFolderDeletionRecordNothing() async throws {
        let probe = try await UsageProbe()
        defer { probe.remove() }
        try probe.data.sheet("Rent")
        let budgets = try probe.data.folders.create(name: "Budgets")
        let (window, folderList) = probe.launch()
        try probe.data.folders.delete(budgets.id)

        folderList.create(name: " ")
        window.delete(budgets)
        try probe.data.blockSheetFolder()
        window.createSheet(in: nil)

        #expect(try await probe.actions(0) == [])
    }

    @Test func actionsWhileDisabledNeverAppearAfterReactivation() async throws {
        let probe = try await UsageProbe()
        defer { probe.remove() }
        try probe.data.sheet("Rent")
        let (window, folderList) = probe.launch()

        probe.recorder.setEnabled(false)
        window.edit("1")
        folderList.create(name: "Budgets")
        window.createSheetBesideOpenSheet()
        _ = window.showSelectedSheet()
        window.edit("2")
        probe.recorder.setEnabled(true)
        window.edit("23")
        folderList.create(name: "Trips")

        #expect(try await probe.actions(1) == ["createFolder"])
    }

    @Test func theEditorReportsThatItLostFocus() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 100, height: 100), styleMask: .titled, backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        let editor = FocusReportingTextView()
        var losses = 0
        editor.onFocusLost = { losses += 1 }
        window.contentView?.addSubview(editor)

        window.makeFirstResponder(editor)
        #expect(losses == 0)
        window.makeFirstResponder(nil)

        #expect(losses == 1)
    }
}
