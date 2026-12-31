import AppKit
import Core
import Foundation
@testable import Solvr
import Testing

@MainActor
final class TestSaveTimer: SheetSaveTimer {
    private(set) var delay: Int?
    private var action: (@MainActor () -> Void)?

    func schedule(afterMilliseconds delay: Int, _ action: @escaping @MainActor () -> Void) {
        self.delay = delay
        self.action = action
    }

    func cancel() {
        delay = nil
        action = nil
    }

    func fire() throws {
        let scheduled = try #require(action)
        cancel()
        scheduled()
    }
}

/// A data folder and a defaults suite of its own, which every launch of the test reads again.
@MainActor
final class TestData {
    let sheets: SheetStore
    let folders: FolderStore
    let defaults: UserDefaults
    let root = FileManager.default.temporaryDirectory.appending(path: "SolvrAppTests-\(UUID().uuidString)")

    init() throws {
        sheets = SheetStore(folder: root.appending(path: "Sheets"))
        folders = FolderStore(folder: root.appending(path: "Folders"))
        defaults = try #require(UserDefaults(suiteName: root.lastPathComponent))
    }

    func remove() {
        try? FileManager.default.removeItem(at: root)
        defaults.removePersistentDomain(forName: root.lastPathComponent)
    }

    func launch(
        notifications: NotificationCenter = NotificationCenter(),
        telemetry: TelemetryRecorder? = nil,
        expiryTimer: TestSaveTimer = TestSaveTimer(),
        now: @escaping () -> Date = { Date(timeIntervalSince1970: 1_700_100_000) }
    ) -> (window: MainWindowSheets, folderList: Solvr.FolderList) {
        let folderList = Solvr.FolderList(store: folders, defaults: defaults, telemetry: telemetry)
        let window = MainWindowSheets(
            store: sheets,
            folderList: folderList,
            defaults: defaults,
            saveTimer: TestSaveTimer(),
            expiryTimer: expiryTimer,
            notifications: notifications,
            telemetry: telemetry,
            now: now
        )
        window.load()
        _ = window.showSelectedSheet()
        return (window, folderList)
    }

    @discardableResult
    func sheet(_ title: String, in folder: StoredFolder? = nil, day: Double = 1) throws -> StoredSheet {
        try sheets.create(title: title, folderID: folder?.id, now: Date(timeIntervalSince1970: day * 86400))
    }

    /// Creates an active sheet with text and moves it to Recently Deleted at the supplied time.
    @discardableResult
    func deletedSheet(
        _ title: String,
        text: String = "",
        in folder: StoredFolder? = nil,
        deletedAt: Date
    ) throws -> StoredSheet {
        let sheet = try sheet(title, in: folder)
        if !text.isEmpty {
            try sheets.write(sheet.id, text: text)
        }
        try sheets.moveToRecentlyDeleted(sheet.id, deletedAt: deletedAt)
        return sheet
    }

    /// A file in place of the sheet folder makes every later write fail.
    func blockSheetFolder() throws {
        let folder = root.appending(path: "Sheets")
        try FileManager.default.removeItem(at: folder)
        try Data().write(to: folder)
    }

    /// A directory at the sheet's deleted-file path makes its move to Recently Deleted fail.
    func blockMoveToRecentlyDeleted(for id: UUID) throws {
        let destination = sheets.deletedFolder.appending(path: "\(id.uuidString).md")
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
    }

    /// Removes a deleted sheet's file so recovery cannot read it.
    func removeDeletedFile(_ id: UUID) throws {
        try FileManager.default.removeItem(
            at: sheets.deletedFolder.appending(path: "\(id.uuidString).md")
        )
    }

    /// Writes a file with valid UUID name but invalid frontmatter into Recently Deleted.
    func writeUnreadableDeletedFile() throws {
        let folder = sheets.deletedFolder
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let file = folder.appending(path: "\(UUID().uuidString).md")
        try Data("not frontmatter".utf8).write(to: file)
    }

    func saved(_ id: UUID) throws -> StoredSheet {
        try #require(sheets.list().sheets.first { $0.id == id })
    }
}

@MainActor
struct MainWindowSheetsTests {
    private func select(_ sheet: StoredSheet, in window: MainWindowSheets) {
        window.open(sheet.id)
        _ = window.showSelectedSheet()
    }

    private func openTitle(of window: MainWindowSheets) -> String? {
        window.sheets.first { $0.id == window.selectedID }?.title
    }

    private func total(of sheet: StoredSheet) -> String? {
        let coordinator = SheetRefreshCoordinator(applicationEvents: TestApplicationEventSource())
        coordinator.openSheet(
            sheet.text,
            in: EvaluationContext(localeIdentifier: "en_US", timeZone: .current, now: Date(), displayPrecision: 2)
        )
        return coordinator.total
    }

    @Test func aNewSheetGoesToTheFolderOfTheOpenSheetAndOpensThatFolder() throws {
        let data = try TestData()
        defer { data.remove() }
        let budgets = try data.folders.create(name: "Budgets")
        try data.sheet("Rent", in: budgets)
        let (window, folderList) = data.launch()
        folderList.toggle(budgets.id)

        window.createSheetBesideOpenSheet()

        #expect(openTitle(of: window) == "Untitled")
        #expect(try data.saved(#require(window.selectedID)).folderID == budgets.id)
        #expect(folderList.closedIDs.isEmpty)
    }

    @Test func aNewSheetBesideASheetInNoFolderBelongsToNoFolder() throws {
        let data = try TestData()
        defer { data.remove() }
        let budgets = try data.folders.create(name: "Budgets")
        try data.sheet("Rent", in: budgets, day: 1)
        try data.sheet("Notes", day: 2)
        let (window, _) = data.launch()
        #expect(openTitle(of: window) == "Notes")

        window.createSheetBesideOpenSheet()

        #expect(openTitle(of: window) == "Untitled")
        #expect(try data.saved(#require(window.selectedID)).folderID == nil)
    }

    @Test func aNewSheetInAClosedFolderOpensTheFolderAndTheSheet() throws {
        let data = try TestData()
        defer { data.remove() }
        let budgets = try data.folders.create(name: "Budgets")
        let trips = try data.folders.create(name: "Trips")
        try data.sheet("Rent", in: budgets)
        let (window, folderList) = data.launch()
        folderList.toggle(trips.id)

        window.createSheet(in: trips.id)

        #expect(openTitle(of: window) == "Untitled")
        #expect(try data.saved(#require(window.selectedID)).folderID == trips.id)
        #expect(folderList.closedIDs.isEmpty)
    }

    @Test func openingOrCreatingAnotherSheetKeepsTheTypedTitle() throws {
        let data = try TestData()
        defer { data.remove() }
        let notes = try data.sheet("Notes", day: 1)
        let rent = try data.sheet("Rent", day: 2)
        let (window, _) = data.launch()

        window.typedTitle = "June"
        select(notes, in: window)
        #expect(try data.saved(rent.id).title == "June")

        window.typedTitle = "July"
        window.createSheetBesideOpenSheet()
        #expect(try data.saved(notes.id).title == "July")
    }

    @Test func aBlankTitleKeepsThePreviousTitle() throws {
        let data = try TestData()
        defer { data.remove() }
        let notes = try data.sheet("Notes", day: 1)
        let rent = try data.sheet("Rent", day: 2)
        let (window, _) = data.launch()

        window.typedTitle = "   "
        select(notes, in: window)

        #expect(try data.saved(rent.id).title == "Rent")
        #expect(window.sheets.first { $0.id == rent.id }?.title == "Rent")
    }

    @Test func savingTheOpenSheetKeepsItsTypedTitleAndTextAfterTheNextLaunch() throws {
        let data = try TestData()
        defer { data.remove() }
        try data.sheet("Rent")
        let (window, _) = data.launch()
        window.typedTitle = "June"
        window.edit("2 + 3")

        window.saveOpenSheet()

        let (nextLaunch, _) = data.launch()
        #expect(nextLaunch.typedTitle == "June")
        #expect(nextLaunch.sheets.map(\.text) == ["2 + 3"])
    }

    @Test(arguments: [NSWindow.willCloseNotification, NSApplication.willTerminateNotification])
    func closingTheWindowOrQuittingSavesTheTypedTitleAndText(notification: Notification.Name) throws {
        let data = try TestData()
        defer { data.remove() }
        let rent = try data.sheet("Rent")
        let notifications = NotificationCenter()
        let (window, _) = data.launch(notifications: notifications)
        window.typedTitle = "June"
        window.edit("2 + 3")

        notifications.post(name: notification, object: nil)

        #expect(try data.saved(rent.id).title == "June")
        #expect(try data.saved(rent.id).text == "2 + 3")
    }

    @Test func theLastOpenedSheetOpensAgainAfterTheNextLaunchAlsoInsideAClosedFolder() throws {
        let data = try TestData()
        defer { data.remove() }
        let trips = try data.folders.create(name: "Trips")
        let lisbon = try data.sheet("Lisbon", in: trips, day: 1)
        try data.sheet("Rent", day: 2)
        let (window, folderList) = data.launch()
        select(lisbon, in: window)
        folderList.toggle(trips.id)

        let nextLaunch = data.launch()

        #expect(openTitle(of: nextLaunch.window) == "Lisbon")
        #expect(nextLaunch.folderList.closedIDs == [trips.id])
    }

    @Test func loadingAgainShowsASheetFileChangedInTheMeantime() throws {
        let data = try TestData()
        defer { data.remove() }
        let rent = try data.sheet("Rent")
        let (window, _) = data.launch()
        window.edit("2 + 3")
        window.saveOpenSheet()
        #expect(try total(of: #require(window.showSelectedSheet())) == "5")
        try data.sheets.write(rent.id, text: "4 + 5")
        try data.sheets.rename(rent.id, title: "Home")

        window.load()

        let reloaded = try #require(window.showSelectedSheet())
        #expect(reloaded.text == "4 + 5")
        #expect(total(of: reloaded) == "9")
        #expect(window.typedTitle == "Home")
    }

    @Test func movingTheOpenSheetKeepsItOpenWithTheTextJustTyped() throws {
        let data = try TestData()
        defer { data.remove() }
        let budgets = try data.folders.create(name: "Budgets")
        let rent = try data.sheet("Rent")
        let (window, _) = data.launch()
        window.edit("rent = 500")

        window.move(rent.id, to: budgets.id)

        #expect(window.selectedID == rent.id)
        #expect(window.sheets.map(\.text) == ["rent = 500"])
        #expect(try data.saved(rent.id).folderID == budgets.id)
        #expect(try data.saved(rent.id).text == "rent = 500")
    }

    @Test func aDroppedSheetGoesToTheFolderAndOutOfItKeepingItsDateAndTheFolderClosed() throws {
        let data = try TestData()
        defer { data.remove() }
        let budgets = try data.folders.create(name: "Budgets")
        let rent = try data.sheet("Rent")
        let (window, folderList) = data.launch()
        folderList.toggle(budgets.id)

        window.drop([.sheet(rent.id)], into: budgets.id)

        #expect(try data.saved(rent.id) == rent.moving(to: budgets.id))
        #expect(window.sheets == [rent.moving(to: budgets.id)])
        #expect(folderList.closedIDs == [budgets.id])

        window.drop([.sheet(rent.id)], into: nil)

        #expect(try data.saved(rent.id) == rent)
    }

    @Test func theFirstFolderDeletionAsksAlsoForAnEmptyFolderAndAgainAfterCancel() throws {
        let data = try TestData()
        defer { data.remove() }
        let budgets = try data.folders.create(name: "Budgets")
        let trips = try data.folders.create(name: "Trips")
        try data.sheet("Rent", in: budgets)
        let (window, folderList) = data.launch()

        for folder in [budgets, budgets, trips] {
            window.requestDeletion(folder)
            #expect(window.folderToDelete == folder)
            window.folderToDelete = nil
        }

        #expect(folderList.folders == [budgets, trips])
        #expect(window.sheets.map(\.title) == ["Rent"])
    }

    @Test func onlyTheFirstFolderDeletionAsksAlsoAfterTheNextLaunch() throws {
        let data = try TestData()
        defer { data.remove() }
        let budgets = try data.folders.create(name: "Budgets")
        let taxes = try data.folders.create(name: "Taxes")
        let trips = try data.folders.create(name: "Trips")
        try data.sheet("Rent", in: budgets)
        try data.sheet("Lisbon", in: trips)
        let (window, folderList) = data.launch()
        window.requestDeletion(budgets)
        window.delete(budgets)

        window.requestDeletion(taxes)

        #expect(window.folderToDelete == nil)
        #expect(folderList.folders == [trips])

        let nextLaunch = data.launch()
        #expect(nextLaunch.folderList.folders == [trips])
        #expect(nextLaunch.window.sheets.map(\.title) == ["Lisbon"])
        nextLaunch.window.requestDeletion(trips)
        #expect(nextLaunch.window.folderToDelete == nil)
        #expect(nextLaunch.folderList.folders.isEmpty)
    }

    @Test func aConfirmedSheetDeletionDoesNotConfirmFolderDeletion() throws {
        let data = try TestData()
        defer { data.remove() }
        let budgets = try data.folders.create(name: "Budgets")
        let notes = try data.sheet("Notes")
        try data.sheet("Other")
        let (window, folderList) = data.launch()
        window.requestDeletion(notes)
        #expect(window.sheetToDelete == notes)
        window.delete(notes)

        window.requestDeletion(budgets)

        #expect(window.folderToDelete == budgets)
        #expect(folderList.folders == [budgets])
    }

    @Test func theDeletionMessagesExplainTheMoveToRecentlyDeleted() {
        #expect(MainWindowSheets.sheetDeletionMessage
            == "This sheet moves to Recently Deleted and can be recovered for 30 days.")
        #expect(MainWindowSheets.folderDeletionMessage
            == "This folder is removed. Its sheets move to Recently Deleted and can be recovered for 30 days.")
    }

    @Test func deletingTheFolderOfTheOpenSheetOpensTheMostRecentlyEditedSheet() throws {
        let data = try TestData()
        defer { data.remove() }
        let budgets = try data.folders.create(name: "Budgets")
        let rent = try data.sheet("Rent", in: budgets, day: 2)
        try data.sheet("Newest", day: 3)
        try data.sheet("Oldest", day: 1)
        let (window, _) = data.launch()
        select(rent, in: window)

        window.delete(budgets)

        #expect(openTitle(of: window) == "Newest")
    }

    @Test func deletingTheOpenSheetOpensAnotherSheetOfItsFolder() throws {
        let data = try TestData()
        defer { data.remove() }
        let budgets = try data.folders.create(name: "Budgets")
        let rent = try data.sheet("Rent", in: budgets, day: 3)
        try data.sheet("Notes", day: 2)
        try data.sheet("Food", in: budgets, day: 1)
        let (window, _) = data.launch()
        #expect(window.selectedID == rent.id)

        window.delete(rent)

        #expect(openTitle(of: window) == "Food")
    }

    @Test func deletingTheLastSheetsOpensANewSheetInNoFolder() throws {
        let data = try TestData()
        defer { data.remove() }
        let budgets = try data.folders.create(name: "Budgets")
        let rent = try data.sheet("Rent", in: budgets)
        let (window, _) = data.launch()

        window.delete(budgets)

        #expect(openTitle(of: window) == "Untitled")
        #expect(try data.sheets.list().sheets.map(\.folderID) == [nil])
        #expect(window.deletedSheets.map(\.id) == [rent.id])
    }

    @Test func deletingASheetMovesItToRecentlyDeletedAtTheClockTime() throws {
        let data = try TestData()
        defer { data.remove() }
        let budgets = try data.folders.create(name: "Budgets")
        let rent = try data.sheet("Rent", in: budgets, day: 2)
        let other = try data.sheet("Other", day: 3)
        let deletionTime = Date(timeIntervalSince1970: 1_700_000_000)
        let (window, _) = data.launch(now: { deletionTime })

        window.delete(rent)

        #expect(window.sheets.map(\.id) == [other.id])
        let deleted = try #require(window.deletedSheets.first { $0.id == rent.id })
        #expect(deleted.deletedAt == deletionTime)
        #expect(deleted.folderID == budgets.id)
        #expect(deleted.title == "Rent")
        let stored = try #require(data.sheets.listRecentlyDeleted().sheets.first { $0.id == rent.id })
        #expect(stored.deletedAt == deletionTime)
        #expect(stored.folderID == budgets.id)
        #expect(try data.sheets.list().sheets.map(\.id) == [other.id])
    }

    @Test func theDeletionTimeIsReadWhenTheDeletionRunsNotWhenAsked() throws {
        let data = try TestData()
        defer { data.remove() }
        let rent = try data.sheet("Rent")
        var clock = Date(timeIntervalSince1970: 1_700_000_000)
        let (window, _) = data.launch(now: { clock })

        window.requestDeletion(rent)
        clock = Date(timeIntervalSince1970: 1_700_000_100)
        window.delete(rent)

        #expect(window.deletedSheets.first?.deletedAt == clock)
    }

    @Test func deletingTheOnlySheetOpensANewUntitledSheetInNoFolderAndKeepsTheDeletedOne() throws {
        let data = try TestData()
        defer { data.remove() }
        let rent = try data.sheet("Rent")
        let (window, _) = data.launch()

        window.delete(rent)

        #expect(window.sheets.map(\.title) == ["Untitled"])
        #expect(window.sheets.first?.folderID == nil)
        #expect(window.selectedID == window.sheets.first?.id)
        #expect(try data.sheets.list().sheets.map(\.folderID) == [nil])
        #expect(window.deletedSheets.map(\.id) == [rent.id])
    }

    @Test func aSheetThatCannotMoveStaysActiveAndTheFirstDeletionStillAsks() throws {
        let data = try TestData()
        defer { data.remove() }
        let budgets = try data.folders.create(name: "Budgets")
        let rent = try data.sheet("Rent", in: budgets)
        let (window, _) = data.launch()
        try data.blockMoveToRecentlyDeleted(for: rent.id)

        window.requestDeletion(rent)
        #expect(window.sheetToDelete?.id == rent.id)
        window.delete(rent)

        #expect(window.sheets.contains { $0.id == rent.id })
        #expect(window.sheets.first { $0.id == rent.id }?.folderID == budgets.id)
        #expect(try data.saved(rent.id).folderID == budgets.id)
        #expect(window.deletedSheets.isEmpty)
        #expect(window.sheetToDelete == nil)
        window.requestDeletion(rent)
        #expect(window.sheetToDelete?.id == rent.id)
    }

    @Test func deletingAFolderMovesItsSheetsToRecentlyDeletedAndLeavesOtherFoldersUntouched() throws {
        let data = try TestData()
        defer { data.remove() }
        let budgets = try data.folders.create(name: "Budgets")
        let trips = try data.folders.create(name: "Trips")
        let rent = try data.sheet("Rent", in: budgets, day: 2)
        let food = try data.sheet("Food", in: budgets, day: 1)
        let lisbon = try data.sheet("Lisbon", in: trips, day: 3)
        let (window, folderList) = data.launch()

        window.delete(budgets)

        #expect(folderList.folders.map(\.id) == [trips.id])
        #expect(try data.folders.list().folders.map(\.id) == [trips.id])
        #expect(window.sheets.map(\.id) == [lisbon.id])
        #expect(window.sheets.first?.folderID == trips.id)
        let deletedIDs = Set(window.deletedSheets.map(\.id))
        #expect(deletedIDs == [rent.id, food.id])
        #expect(window.deletedSheets.allSatisfy { $0.folderID == budgets.id })
        #expect(try data.sheets.list().sheets.map(\.id) == [lisbon.id])
        #expect(try data.sheets.listRecentlyDeleted().sheets.map(\.id).sorted() == [rent.id, food.id].sorted())
    }

    @Test func aFolderWithASheetThatCannotMoveStaysWithThatSheetWhileMovedSheetsStayDeleted() throws {
        let data = try TestData()
        defer { data.remove() }
        let budgets = try data.folders.create(name: "Budgets")
        let locked = try data.sheet("Locked", in: budgets)
        let rent = try data.sheet("Rent", in: budgets)
        let (window, folderList) = data.launch()
        try data.blockMoveToRecentlyDeleted(for: locked.id)

        window.delete(budgets)

        #expect(folderList.folders.contains { $0.id == budgets.id })
        #expect(window.sheets.contains { $0.id == locked.id })
        #expect(window.sheets.first { $0.id == locked.id }?.folderID == budgets.id)
        #expect(window.deletedSheets.map(\.id) == [rent.id])
        #expect(window.deletedSheets.first?.folderID == budgets.id)
        window.requestDeletion(budgets)
        #expect(window.folderToDelete?.id == budgets.id)
    }

    @Test func cancellingTheFirstSheetDeletionKeepsTheSheetAndAsksAgain() throws {
        let data = try TestData()
        defer { data.remove() }
        let notes = try data.sheet("Notes")
        let (window, _) = data.launch()

        window.requestDeletion(notes)
        #expect(window.sheetToDelete == notes)
        window.sheetToDelete = nil

        #expect(window.sheets.contains { $0.id == notes.id })
        window.requestDeletion(notes)
        #expect(window.sheetToDelete == notes)
    }

    @Test func afterTheFirstConfirmedSheetDeletionLaterDeletionsDoNotAskAlsoAfterRelaunch() throws {
        let data = try TestData()
        defer { data.remove() }
        let notes = try data.sheet("Notes", day: 1)
        let next = try data.sheet("Next", day: 2)
        let (window, _) = data.launch()
        window.requestDeletion(notes)
        window.delete(notes)

        let relaunch = data.launch()
        relaunch.window.requestDeletion(next)

        #expect(relaunch.window.sheetToDelete == nil)
        #expect(!relaunch.window.sheets.contains { $0.id == next.id })
        #expect(relaunch.window.deletedSheets.contains { $0.id == next.id })
    }

    @Test func aConfirmedFolderDeletionDoesNotConfirmSheetDeletion() throws {
        let data = try TestData()
        defer { data.remove() }
        let budgets = try data.folders.create(name: "Budgets")
        let notes = try data.sheet("Notes")
        let (window, _) = data.launch()

        window.requestDeletion(budgets)
        window.delete(budgets)
        window.requestDeletion(notes)

        #expect(window.sheetToDelete == notes)
    }

    @Test func aSheetDroppedOnRecentlyDeletedIsDeletedAsFromItsMenu() throws {
        let data = try TestData()
        defer { data.remove() }
        let trips = try data.folders.create(name: "Trips")
        let lisbon = try data.sheet("Lisbon", in: trips)
        let porto = try data.sheet("Porto", in: trips)
        try data.sheet("Notes")
        let (window, folderList) = data.launch()

        window.dropOnRecentlyDeleted([.folder(trips.id)])
        #expect(window.sheetToDelete == nil)
        #expect(window.folderToDelete == nil)

        window.dropOnRecentlyDeleted([.sheet(lisbon.id)])
        #expect(window.sheetToDelete?.id == lisbon.id)
        window.sheetToDelete = nil
        #expect(try data.saved(lisbon.id) == lisbon)

        window.dropOnRecentlyDeleted([.sheet(lisbon.id)])
        try window.delete(#require(window.sheetToDelete))
        window.dropOnRecentlyDeleted([.sheet(porto.id)])

        #expect(window.sheetToDelete == nil)
        #expect(Set(window.deletedSheets.map(\.id)) == [lisbon.id, porto.id])
        #expect(window.deletedSheets.allSatisfy { $0.folderID == trips.id })
        #expect(folderList.folders.map(\.id) == [trips.id])
    }

    @Test func recentlyDeletedIsEmptyAndCollapsedOnLaunch() throws {
        let data = try TestData()
        defer { data.remove() }
        try data.sheet("Notes")
        let (window, _) = data.launch()

        #expect(window.deletedSheets.isEmpty)
        #expect(window.isRecentlyDeletedExpanded == false)
    }

    @Test func expandingAndCollapsingRecentlyDeletedChangesOnlyInMemoryExpansion() throws {
        let data = try TestData()
        defer { data.remove() }
        try data.deletedSheet("Rent", deletedAt: Date(timeIntervalSince1970: 1_700_000_000))
        let (window, _) = data.launch()

        #expect(window.isRecentlyDeletedExpanded == false)
        window.toggleRecentlyDeleted()
        #expect(window.isRecentlyDeletedExpanded == true)
        window.toggleRecentlyDeleted()
        #expect(window.isRecentlyDeletedExpanded == false)
    }

    @Test func recentlyDeletedStartsCollapsedAtEveryLaunchEvenAfterExpanding() throws {
        let data = try TestData()
        defer { data.remove() }
        try data.deletedSheet("Rent", deletedAt: Date(timeIntervalSince1970: 1_700_000_000))
        let (window, _) = data.launch()
        window.toggleRecentlyDeleted()
        #expect(window.isRecentlyDeletedExpanded == true)

        let relaunch = data.launch()

        #expect(relaunch.window.isRecentlyDeletedExpanded == false)
    }

    @Test func reopeningTheWindowShowsTheLastActiveSheetAndCollapsesRecentlyDeleted() throws {
        let data = try TestData()
        defer { data.remove() }
        let trip = try data.deletedSheet("Trip", deletedAt: Date(timeIntervalSince1970: 1_700_050_000))
        let budget = try data.sheet("Budget")
        let (window, _) = data.launch()
        window.toggleRecentlyDeleted()
        window.openDeleted(trip.id)

        window.load()

        #expect(window.selectedDeletedID == nil)
        #expect(window.selectedID == budget.id)
        #expect(!window.isRecentlyDeletedExpanded)
        #expect(window.deletedSheets.map(\.id) == [trip.id])
    }

    @Test func launchListsDeletedSheetsNewestFirstWithTheirTextAndDeletionDate() throws {
        let data = try TestData()
        defer { data.remove() }
        let olderTime = Date(timeIntervalSince1970: 1_700_000_000)
        let newerTime = Date(timeIntervalSince1970: 1_700_100_000)
        let older = try data.deletedSheet("Older", text: "old first line", deletedAt: olderTime)
        let newer = try data.deletedSheet("Newer", text: "new first line", deletedAt: newerTime)

        let (window, _) = data.launch()

        #expect(window.deletedSheets.map(\.id) == [newer.id, older.id])
        #expect(window.deletedSheets.first?.title == "Newer")
        #expect(window.deletedSheets.first?.deletedAt == newerTime)
        #expect(window.deletedSheets.first?.text == "new first line")
        #expect(window.deletedSheets.last?.deletedAt == olderTime)
    }

    @Test func anUnreadableDeletedFileIsSkippedWhileValidDeletedSheetsStillAppear() throws {
        let data = try TestData()
        defer { data.remove() }
        let valid = try data.deletedSheet("Valid", deletedAt: Date(timeIntervalSince1970: 1_700_000_000))
        try data.writeUnreadableDeletedFile()
        let badFile = try #require(FileManager.default.contentsOfDirectory(
            at: data.sheets.deletedFolder,
            includingPropertiesForKeys: nil
        ).first { $0.pathExtension == "md" && $0.lastPathComponent != "\(valid.id.uuidString).md" })

        let (window, _) = data.launch()

        #expect(window.deletedSheets.map(\.id) == [valid.id])
        #expect(try String(contentsOf: badFile) == "not frontmatter")
    }

    @Test func selectingADeletedSheetSavesTheOpenSheetAndKeepsTheLastOpenedActiveSheet() throws {
        let data = try TestData()
        defer { data.remove() }
        let active = try data.sheet("Active", day: 2)
        let deleted = try data.deletedSheet(
            "Deleted",
            text: "1 + 1",
            deletedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
        let (window, _) = data.launch()
        window.typedTitle = "Active renamed"
        window.edit("2 + 2")

        window.openDeleted(deleted.id)

        #expect(window.selectedDeletedID == deleted.id)
        #expect(window.selectedID == active.id)
        #expect(try data.saved(active.id).title == "Active renamed")
        #expect(try data.saved(active.id).text == "2 + 2")
        #expect(data.defaults.string(forKey: "lastOpenedSheetID") == active.id.uuidString)

        let relaunch = data.launch()
        #expect(relaunch.window.selectedID == active.id)
        #expect(relaunch.window.selectedDeletedID == nil)
    }

    @Test func editingOrRenamingWhileADeletedSheetIsOpenChangesNoSheet() throws {
        let data = try TestData()
        defer { data.remove() }
        let active = try data.sheet("Active")
        let deleted = try data.deletedSheet(
            "Deleted",
            text: "original text",
            deletedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
        let (window, _) = data.launch()
        window.openDeleted(deleted.id)

        window.edit("hacked text")
        window.typedTitle = "Hacked title"
        window.renameOpenSheet()
        window.saveOpenSheet()

        let storedDeleted = try #require(data.sheets.listRecentlyDeleted().sheets.first { $0.id == deleted.id })
        #expect(storedDeleted.text == "original text")
        #expect(storedDeleted.title == "Deleted")
        #expect(try data.saved(active.id).title == "Active")
        #expect(try data.saved(active.id).text == "")
    }

    @Test(arguments: LeavingADeletedSheet.allCases)
    private func leavingADeletedSheetAfterDeletingTheOpenSheetRenamesNoSheet(_ leaving: LeavingADeletedSheet) throws {
        let data = try TestData()
        defer { data.remove() }
        let trip = try data.deletedSheet("Trip", deletedAt: Date(timeIntervalSince1970: 1_700_050_000))
        let taxes = try data.sheet("Taxes", day: 1)
        let notes = try data.sheet("Notes", day: 2)
        let budget = try data.sheet("Budget", day: 3)
        let (window, _) = data.launch()
        select(budget, in: window)
        window.openDeleted(trip.id)
        window.delete(budget)

        switch leaving {
        case .open: window.open(taxes.id)
        case .create: window.createSheet(in: nil)
        case .duplicate: window.duplicate(taxes)
        }

        #expect(window.selectedDeletedID == nil)
        #expect(try data.saved(taxes.id) == taxes)
        #expect(try data.saved(notes.id) == notes)
    }

    private enum LeavingADeletedSheet: CaseIterable {
        case open, create, duplicate
    }

    @Test func recoveringADeletedSheetReturnsItToTheActiveListAndOpensIt() throws {
        let data = try TestData()
        defer { data.remove() }
        let deleted = try data.deletedSheet(
            "Draft",
            text: "120 + 80",
            deletedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
        let (window, _) = data.launch()
        let loaded = try #require(window.deletedSheets.first { $0.id == deleted.id })
        window.openDeleted(deleted.id)

        window.recover(loaded)

        #expect(window.deletedSheets.isEmpty)
        #expect(window.selectedDeletedID == nil)
        #expect(window.selectedID == deleted.id)
        let recovered = try #require(window.sheets.first { $0.id == deleted.id })
        #expect(recovered == loaded.clearingDeletionTime())
        #expect(try data.sheets.listRecentlyDeleted().sheets.isEmpty)
        let stored = try data.saved(deleted.id)
        #expect(stored.deletedAt == nil)
        #expect(stored.text == "120 + 80")

        _ = window.showSelectedSheet()
        #expect(window.typedTitle == "Draft")
        #expect(data.defaults.string(forKey: "lastOpenedSheetID") == deleted.id.uuidString)
    }

    @Test func recoveringASheetInALiveFolderExpandsTheFolderAndShowsTheSheetInside() throws {
        let data = try TestData()
        defer { data.remove() }
        let folder = try data.folders.create(name: "Budgets")
        let deleted = try data.deletedSheet(
            "Rent",
            text: "1",
            in: folder,
            deletedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
        let (window, folderList) = data.launch()
        folderList.toggle(folder.id)
        #expect(folderList.closedIDs == [folder.id])
        window.openDeleted(deleted.id)

        try window.recover(#require(window.deletedSheets.first { $0.id == deleted.id }))

        #expect(folderList.folders.map(\.id) == [folder.id])
        #expect(folderList.closedIDs.isEmpty)
        let inside = SheetActions.sheets(window.sheets, in: folder.id, of: folderList.folders)
        #expect(inside.map(\.id) == [deleted.id])
    }

    @Test func recoveringASheetFromADeletedFolderRestoresExpandsAndContainsTheSheet() throws {
        let data = try TestData()
        defer { data.remove() }
        let folder = try data.folders.create(name: "Budgets")
        let deleted = try data.deletedSheet(
            "Rent",
            text: "1",
            in: folder,
            deletedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
        try data.folders.hide(folder.id)
        let (window, folderList) = data.launch()
        #expect(folderList.folders.isEmpty)
        window.openDeleted(deleted.id)

        try window.recover(#require(window.deletedSheets.first { $0.id == deleted.id }))

        #expect(folderList.folders.map(\.id) == [folder.id])
        #expect(folderList.closedIDs.isEmpty)
        #expect(try data.folders.list().folders.map(\.id) == [folder.id])
        let hiddenRecord = data.folders.deletedFolder.appending(path: "\(folder.id.uuidString).json")
        #expect(!FileManager.default.fileExists(atPath: hiddenRecord.path))
        let inside = SheetActions.sheets(window.sheets, in: folder.id, of: folderList.folders)
        #expect(inside.map(\.id) == [deleted.id])
    }

    @Test func aFailedRecoveryKeepsTheSheetDeletedAndTheFolderHidden() throws {
        let data = try TestData()
        defer { data.remove() }
        let folder = try data.folders.create(name: "Budgets")
        let deleted = try data.deletedSheet(
            "Rent",
            in: folder,
            deletedAt: Date(timeIntervalSince1970: 1_700_000_000)
        )
        try data.folders.hide(folder.id)
        let (window, folderList) = data.launch()
        let activeID = try #require(window.selectedID)
        try data.removeDeletedFile(deleted.id)
        window.openDeleted(deleted.id)

        try window.recover(#require(window.deletedSheets.first { $0.id == deleted.id }))

        #expect(window.deletedSheets.map(\.id) == [deleted.id])
        #expect(window.selectedDeletedID == deleted.id)
        #expect(window.selectedID == activeID)
        #expect(folderList.folders.isEmpty)
        #expect(try data.folders.list().folders.isEmpty)
        let hiddenRecord = data.folders.deletedFolder.appending(path: "\(folder.id.uuidString).json")
        #expect(FileManager.default.fileExists(atPath: hiddenRecord.path))
        #expect(try data.sheets.list().sheets.map(\.id) == [activeID])
        #expect(window.sheetToDelete == nil)
        #expect(window.folderToDelete == nil)
    }

    @Test func thePermanentDeletionMessageSaysTheSheetCannotBeRecovered() {
        #expect(MainWindowSheets.permanentDeletionMessage
            == "This sheet will be removed permanently and cannot be recovered.")
    }

    /// Three deleted sheets, listed newest first as Newest, Middle, Oldest.
    private func threeDeletedSheets(in data: TestData) throws -> (newest: UUID, middle: UUID, oldest: UUID) {
        let oldest = try data.deletedSheet("Oldest", deletedAt: Date(timeIntervalSince1970: 1_700_000_000))
        let middle = try data.deletedSheet("Middle", deletedAt: Date(timeIntervalSince1970: 1_700_000_100))
        let newest = try data.deletedSheet("Newest", deletedAt: Date(timeIntervalSince1970: 1_700_000_200))
        return (newest.id, middle.id, oldest.id)
    }

    private func deletedSheet(_ id: UUID, in window: MainWindowSheets) throws -> StoredSheet {
        try #require(window.deletedSheets.first { $0.id == id })
    }

    @Test func theFirstPermanentDeletionAsksAndCancellingKeepsTheSheetAndAsksAgain() throws {
        let data = try TestData()
        defer { data.remove() }
        let ids = try threeDeletedSheets(in: data)
        let (window, _) = data.launch()
        let middle = try deletedSheet(ids.middle, in: window)

        window.requestPermanentDeletion(middle)
        #expect(window.sheetToDeletePermanently == middle)
        window.sheetToDeletePermanently = nil

        #expect(window.deletedSheets.map(\.id) == [ids.newest, ids.middle, ids.oldest])
        #expect(try data.sheets.listRecentlyDeleted().sheets.count == 3)
        window.requestPermanentDeletion(middle)
        #expect(window.sheetToDeletePermanently == middle)
    }

    @Test func confirmingAPermanentDeletionRemovesTheSheetAndStopsLaterQuestionsAlsoAfterRelaunch() throws {
        let data = try TestData()
        defer { data.remove() }
        let ids = try threeDeletedSheets(in: data)
        let active = try data.sheet("Active")
        let (window, _) = data.launch()

        try window.requestPermanentDeletion(deletedSheet(ids.middle, in: window))
        try window.deletePermanently(#require(window.sheetToDeletePermanently))

        #expect(window.sheetToDeletePermanently == nil)
        #expect(window.deletedSheets.map(\.id) == [ids.newest, ids.oldest])
        #expect(try data.sheets.listRecentlyDeleted().sheets.map(\.id) == [ids.newest, ids.oldest])
        #expect(try data.sheets.list().sheets.map(\.id) == [active.id])

        let relaunch = data.launch()
        try relaunch.window.requestPermanentDeletion(deletedSheet(ids.oldest, in: relaunch.window))
        #expect(relaunch.window.sheetToDeletePermanently == nil)
        #expect(relaunch.window.deletedSheets.map(\.id) == [ids.newest])
        relaunch.window.requestDeletion(active)
        #expect(relaunch.window.sheetToDelete == nil)
        #expect(relaunch.window.deletedSheets.contains { $0.id == active.id })
    }

    @Test func aConfirmedSheetDeletionMakesPermanentDeletionSkipTheQuestion() throws {
        let data = try TestData()
        defer { data.remove() }
        let notes = try data.sheet("Notes")
        let (window, _) = data.launch()
        window.requestDeletion(notes)
        window.delete(notes)

        try window.requestPermanentDeletion(deletedSheet(notes.id, in: window))

        #expect(window.sheetToDeletePermanently == nil)
        #expect(window.deletedSheets.isEmpty)
        #expect(try data.sheets.listRecentlyDeleted().sheets.isEmpty)
    }

    @Test func deletingTheOpenDeletedSheetSelectsTheNextRowOrThePreviousWhenItWasLast() throws {
        let data = try TestData()
        defer { data.remove() }
        let ids = try threeDeletedSheets(in: data)
        let (window, _) = data.launch()
        window.openDeleted(ids.middle)

        try window.deletePermanently(deletedSheet(ids.middle, in: window))
        #expect(window.selectedDeletedID == ids.oldest)

        try window.deletePermanently(deletedSheet(ids.oldest, in: window))
        #expect(window.selectedDeletedID == ids.newest)
    }

    @Test func deletingAnotherDeletedSheetKeepsThePageThatIsOpen() throws {
        let data = try TestData()
        defer { data.remove() }
        let ids = try threeDeletedSheets(in: data)
        let (window, _) = data.launch()
        let activeID = window.selectedID

        try window.deletePermanently(deletedSheet(ids.newest, in: window))
        #expect(window.selectedDeletedID == nil)
        #expect(window.selectedID == activeID)

        window.openDeleted(ids.oldest)
        try window.deletePermanently(deletedSheet(ids.middle, in: window))
        #expect(window.selectedDeletedID == ids.oldest)
    }

    @Test func deletingTheLastDeletedSheetOpensTheLastOpenedActiveSheet() throws {
        let data = try TestData()
        defer { data.remove() }
        let lastOpened = try data.sheet("Last opened", day: 1)
        try data.sheet("Newer", day: 2)
        let deleted = try data.deletedSheet("Gone", deletedAt: Date(timeIntervalSince1970: 1_700_000_000))
        let (window, _) = data.launch()
        select(lastOpened, in: window)
        window.openDeleted(deleted.id)

        try window.deletePermanently(deletedSheet(deleted.id, in: window))

        #expect(window.deletedSheets.isEmpty)
        #expect(window.selectedDeletedID == nil)
        #expect(window.selectedID == lastOpened.id)
        #expect(window.showSelectedSheet()?.id == lastOpened.id)
        #expect(window.typedTitle == "Last opened")
    }

    @Test func aFailedPermanentDeletionKeepsTheSheetAndItsSelectionAndStillAsks() throws {
        let data = try TestData()
        defer { data.remove() }
        let ids = try threeDeletedSheets(in: data)
        let (window, _) = data.launch()
        window.openDeleted(ids.middle)
        let file = data.sheets.deletedFolder.appending(path: "\(ids.middle.uuidString).md")
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: file.path)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: file.path) }
        let middle = try deletedSheet(ids.middle, in: window)

        window.requestPermanentDeletion(middle)
        window.deletePermanently(middle)

        #expect(window.deletedSheets.map(\.id) == [ids.newest, ids.middle, ids.oldest])
        #expect(window.selectedDeletedID == ids.middle)
        #expect(window.sheetToDeletePermanently == nil)
        #expect(FileManager.default.fileExists(atPath: file.path))
        window.requestPermanentDeletion(middle)
        #expect(window.sheetToDeletePermanently == middle)
    }

    @Test func recoveringWithoutOpeningTheDeletedSheetSavesTheTitleTypedInTheOpenSheet() throws {
        let data = try TestData()
        defer { data.remove() }
        let active = try data.sheet("Active", day: 2)
        let deleted = try data.deletedSheet("Deleted", deletedAt: Date(timeIntervalSince1970: 1_700_000_000))
        let (window, _) = data.launch()
        window.typedTitle = "Active renamed"

        try window.recover(deletedSheet(deleted.id, in: window))

        #expect(try data.saved(active.id).title == "Active renamed")
        #expect(window.selectedID == deleted.id)
        #expect(window.typedTitle == "Deleted")
    }

    @Test func launchRemovesOverdueSheetsAndKeepsThoseShortOf720Hours() throws {
        let data = try TestData()
        defer { data.remove() }
        let now = Date(timeIntervalSince1970: 1_700_100_000)
        let cutoff = now.addingTimeInterval(-720 * 3600)
        try data.deletedSheet("Overdue", deletedAt: cutoff.addingTimeInterval(-1))
        try data.deletedSheet("Due", deletedAt: cutoff)
        let kept = try data.deletedSheet("Still recoverable", deletedAt: cutoff.addingTimeInterval(1))

        let (window, _) = data.launch(now: { now })

        #expect(window.deletedSheets.map(\.id) == [kept.id])
        #expect(try data.sheets.listRecentlyDeleted().sheets.map(\.id) == [kept.id])
        #expect(!window.isRecentlyDeletedExpanded)
    }

    @Test func openingRecentlyDeletedRemovesOverdueSheetsBeforeShowingTheList() throws {
        let data = try TestData()
        defer { data.remove() }
        var now = Date(timeIntervalSince1970: 1_700_000_000)
        try data.deletedSheet("Overdue", deletedAt: now.addingTimeInterval(-2))
        let kept = try data.deletedSheet("Newer", deletedAt: now)
        let (window, _) = data.launch(now: { now })
        #expect(window.deletedSheets.count == 2)

        now.addTimeInterval(720 * 3600 - 1)
        window.toggleRecentlyDeleted()

        #expect(window.isRecentlyDeletedExpanded)
        #expect(window.deletedSheets.map(\.id) == [kept.id])
        #expect(try data.sheets.listRecentlyDeleted().sheets.map(\.id) == [kept.id])
    }

    @Test func theExpiryTimerRemovesEveryDueSheetAndSchedulesTheNextDeadline() throws {
        let data = try TestData()
        defer { data.remove() }
        let ids = try threeDeletedSheets(in: data)
        let timer = TestSaveTimer()
        var now = Date(timeIntervalSince1970: 1_700_000_000 + 720 * 3600 - 1)
        let (window, _) = data.launch(expiryTimer: timer, now: { now })

        #expect(timer.delay == 1000)
        try timer.fire()
        #expect(window.deletedSheets.count == 3)
        #expect(timer.delay == 1000)

        now.addTimeInterval(101)
        try timer.fire()
        #expect(window.deletedSheets.map(\.id) == [ids.newest])
        #expect(try data.sheets.listRecentlyDeleted().sheets.map(\.id) == [ids.newest])
        #expect(timer.delay == 100_000)

        now.addTimeInterval(100)
        try timer.fire()
        #expect(window.deletedSheets.isEmpty)
        #expect(timer.delay == nil)
    }

    @Test func deletionsStartTheTimerAndRecoveryAndPermanentDeletionUpdateIt() throws {
        let data = try TestData()
        defer { data.remove() }
        let folder = try data.folders.create(name: "Budgets")
        let rent = try data.sheet("Rent", in: folder)
        let draft = try data.sheet("Draft")
        let timer = TestSaveTimer()
        var now = Date(timeIntervalSince1970: 1_700_000_000)
        let (window, _) = data.launch(expiryTimer: timer, now: { now })

        window.delete(draft)
        #expect(timer.delay == 720 * 3600 * 1000)
        now.addTimeInterval(60)
        window.delete(folder)
        now.addTimeInterval(1)
        try window.recover(deletedSheet(draft.id, in: window))
        #expect(timer.delay == (720 * 3600 - 1) * 1000)
        try window.deletePermanently(deletedSheet(rent.id, in: window))
        #expect(timer.delay == nil)

        window.delete(draft)
        now.addTimeInterval(720 * 3600)
        try timer.fire()
        #expect(window.deletedSheets.isEmpty)
        #expect(try data.sheets.listRecentlyDeleted().sheets.isEmpty)
    }

    @Test func expirySelectsThePreviousRowThenReturnsToTheLastOpenedActiveSheet() throws {
        let data = try TestData()
        defer { data.remove() }
        let lastOpened = try data.sheet("Last opened", day: 1)
        try data.sheet("Newer", day: 2)
        var now = Date(timeIntervalSince1970: 1_700_000_000)
        let oldest = try data.deletedSheet("Oldest", deletedAt: now.addingTimeInterval(-1))
        let newest = try data.deletedSheet("Newest", deletedAt: now)
        let timer = TestSaveTimer()
        let (window, _) = data.launch(expiryTimer: timer, now: { now })
        select(lastOpened, in: window)
        window.toggleRecentlyDeleted()
        window.openDeleted(oldest.id)

        now.addTimeInterval(720 * 3600 - 1)
        try timer.fire()
        #expect(window.selectedDeletedSheet?.id == newest.id)
        #expect(window.isRecentlyDeletedExpanded)

        now.addTimeInterval(1)
        try timer.fire()
        #expect(window.deletedSheets.isEmpty)
        #expect(window.selectedDeletedID == nil)
        #expect(window.selectedID == lastOpened.id)
        #expect(window.typedTitle == lastOpened.title)
    }
}
