import AppKit
import Core
import Foundation
@testable import Solvr
import Testing

/// A window whose usage is recorded in memory.
@MainActor
private final class UsageProbe {
    let data: TestData
    let recorder: TelemetryRecorder
    private let service = RecordedTelemetry()

    init() throws {
        data = try TestData()
        recorder = TelemetryRecorder(
            defaults: data.defaults,
            service: service,
            externalFailures: data.root.appending(path: "Telemetry", directoryHint: .isDirectory)
        )
    }

    func remove() {
        data.remove()
    }

    func launch() -> (window: MainWindowSheets, folderList: Solvr.FolderList) {
        data.launch(telemetry: recorder)
    }

    var actions: [TelemetryAction] {
        #expect(service.actionReports.map(\.ordinal) == Array(1 ..< service.actionReports.count + 1))
        return service.actions
    }
}

@MainActor
struct UsageTelemetryTests {
    private func select(_ id: UUID, in window: MainWindowSheets) {
        window.open(id)
        _ = window.showSelectedSheet()
    }

    @Test func eachSheetActionIsRecordedOnceInOrder() throws {
        let probe = try UsageProbe()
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

        #expect(probe.actions == [
            .openSheet, .createSheet, .renameSheet, .duplicateSheet, .moveSheet, .deleteSheet,
            .openSheet, .renameSheet, .openSheet
        ])
    }

    @Test func droppingASheetOnAFolderRecordsOneMove() throws {
        let probe = try UsageProbe()
        defer { probe.remove() }
        let budgets = try probe.data.folders.create(name: "Budgets")
        let rent = try probe.data.sheet("Rent")
        let (window, _) = probe.launch()

        window.drop([.sheet(rent.id)], into: budgets.id)
        window.drop([.sheet(rent.id)], into: budgets.id)

        #expect(probe.actions == [.moveSheet])
    }

    @Test func deletingTheOnlySheetRecordsNothingForItsReplacement() throws {
        let probe = try UsageProbe()
        defer { probe.remove() }
        let rent = try probe.data.sheet("Rent")
        let (window, _) = probe.launch()

        window.delete(rent)

        #expect(probe.actions == [.deleteSheet])
    }

    @Test func creatingAndDeletingAFolderAreRecordedOnceEachWithoutItsSheets() throws {
        let probe = try UsageProbe()
        defer { probe.remove() }
        let budgets = try probe.data.folders.create(name: "Budgets")
        try probe.data.sheet("Rent", in: budgets, day: 1)
        try probe.data.sheet("Food", in: budgets, day: 2)
        let (window, folderList) = probe.launch()

        folderList.create(name: "Trips")
        window.delete(budgets)

        #expect(probe.actions == [.createFolder, .deleteFolder])
    }

    @Test func eachChangeOfSortOrderIsRecordedOnce() throws {
        let probe = try UsageProbe()
        defer { probe.remove() }
        let (window, folderList) = probe.launch()

        folderList.choose(.alphabetical, sheets: window.sheets)
        folderList.choose(.lastEdited, sheets: window.sheets)
        folderList.choose(.lastEdited, sheets: window.sheets)
        folderList.choose(.alphabetical, sheets: window.sheets)

        #expect(probe.actions == [.changeSortOrder, .changeSortOrder])
    }

    @Test func continuousEditingCountsOnce() throws {
        let probe = try UsageProbe()
        defer { probe.remove() }
        try probe.data.sheet("Rent")
        let (window, _) = probe.launch()

        window.edit("1")
        window.edit("12")
        window.saveText()
        window.edit("123")
        window.saveOpenSheet()
        window.edit("1234")

        #expect(probe.actions == [.editSheet])
    }

    @Test func editingCountsAgainAfterTheEditorLosesFocusOrTheSelectedSheetChanges() throws {
        let probe = try UsageProbe()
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

        #expect(probe.actions == [.editSheet, .editSheet, .openSheet, .openSheet, .editSheet])
    }

    @Test func anEditThatChangesNoTextCountsNothing() throws {
        let probe = try UsageProbe()
        defer { probe.remove() }
        try probe.data.sheet("Rent")
        let (window, _) = probe.launch()

        window.edit("")

        #expect(probe.actions == [])
    }

    @Test func automaticSelectionCancelledActionsAndRecalculationRecordNothing() throws {
        let probe = try UsageProbe()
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

        #expect(probe.actions == [])
    }

    @Test func failedSheetActionsRecordNothing() throws {
        let probe = try UsageProbe()
        defer { probe.remove() }
        let rent = try probe.data.sheet("Rent")
        let (window, _) = probe.launch()

        window.typedTitle = "  "
        window.renameOpenSheet()
        try FileManager.default.removeItem(at: probe.data.sheets.folder.appending(path: "\(rent.id.uuidString).md"))
        window.typedTitle = "June"
        window.renameOpenSheet()
        window.duplicate(rent)
        window.move(rent.id, to: UUID())
        window.delete(rent)

        #expect(probe.actions == [])
    }

    @Test func failedCreationsAndFolderDeletionRecordNothing() throws {
        let probe = try UsageProbe()
        defer { probe.remove() }
        try probe.data.sheet("Rent")
        let budgets = try probe.data.folders.create(name: "Budgets")
        let (window, folderList) = probe.launch()
        try probe.data.folders.delete(budgets.id)

        folderList.create(name: " ")
        window.delete(budgets)
        try probe.data.blockSheetFolder()
        window.createSheet(in: nil)

        #expect(probe.actions == [])
    }

    @Test func actionsWhileDisabledNeverAppearAfterReactivation() throws {
        let probe = try UsageProbe()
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

        #expect(probe.actions == [.createFolder])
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

    @Test func recoveringADeletedSheetRecordsOneRecoverSheetAction() throws {
        let probe = try UsageProbe()
        defer { probe.remove() }
        let deleted = try probe.data.deletedSheet(
            "Draft",
            text: "1 + 1",
            deletedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
        let (window, _) = probe.launch()
        window.openDeleted(deleted.id)

        try window.recover(#require(window.deletedSheets.first { $0.id == deleted.id }))

        #expect(probe.actions == [.recoverSheet])
    }

    @Test func aPermanentDeletionRecordsOneActionAndACancelledOneRecordsNone() throws {
        let probe = try UsageProbe()
        defer { probe.remove() }
        let deleted = try probe.data.deletedSheet("Draft", deletedAt: Date(timeIntervalSince1970: 1_700_000_000))
        let (window, _) = probe.launch()
        let sheet = try #require(window.deletedSheets.first { $0.id == deleted.id })

        window.requestPermanentDeletion(sheet)
        window.sheetToDeletePermanently = nil
        #expect(probe.actions == [])

        window.requestPermanentDeletion(sheet)
        window.deletePermanently(sheet)

        #expect(probe.actions == [.deleteSheetPermanently])
    }

    @Test func aFailedPermanentDeletionRecordsNoAction() throws {
        let probe = try UsageProbe()
        defer { probe.remove() }
        let deleted = try probe.data.deletedSheet("Draft", deletedAt: Date(timeIntervalSince1970: 1_700_000_000))
        let (window, _) = probe.launch()
        try probe.data.removeDeletedFile(deleted.id)

        try window.deletePermanently(#require(window.deletedSheets.first { $0.id == deleted.id }))

        #expect(probe.actions == [])
    }

    @Test func aFailedRecoveryRecordsNoAction() throws {
        let probe = try UsageProbe()
        defer { probe.remove() }
        let deleted = try probe.data.deletedSheet(
            "Draft",
            deletedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
        let (window, _) = probe.launch()
        try probe.data.removeDeletedFile(deleted.id)
        window.openDeleted(deleted.id)

        try window.recover(#require(window.deletedSheets.first { $0.id == deleted.id }))

        #expect(probe.actions == [])
    }

    @Test func automaticExpiryRecordsNoUsageAndLeavesTheFirstDeletionUnconfirmed() throws {
        let probe = try UsageProbe()
        defer { probe.remove() }
        var now = Date(timeIntervalSince1970: 1_700_000_000)
        try probe.data.deletedSheet("Due at launch", deletedAt: now.addingTimeInterval(-720 * 3600))
        try probe.data.deletedSheet("Due later", deletedAt: now)
        let timer = TestSaveTimer()
        let (window, _) = probe.data.launch(telemetry: probe.recorder, expiryTimer: timer, now: { now })
        #expect(window.deletedSheets.count == 1)

        now.addTimeInterval(720 * 3600)
        try timer.fire()

        #expect(window.deletedSheets.isEmpty)
        #expect(probe.actions.isEmpty)
        let active = try #require(window.sheets.first)
        window.requestDeletion(active)
        #expect(window.sheetToDelete == active)
    }
}
