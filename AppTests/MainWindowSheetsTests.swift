import AppKit
import Core
import Foundation
@testable import Solvr
import Testing

@MainActor
final class TestSaveTimer: SheetSaveTimer {
    func schedule(afterMilliseconds _: Int, _: @escaping @MainActor () -> Void) {}
    func cancel() {}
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
        telemetry: TelemetryRecorder? = nil
    ) -> (window: MainWindowSheets, folderList: Solvr.FolderList) {
        let folderList = Solvr.FolderList(store: folders, defaults: defaults, telemetry: telemetry)
        let window = MainWindowSheets(
            store: sheets,
            folderList: folderList,
            defaults: defaults,
            saveTimer: TestSaveTimer(),
            notifications: notifications,
            telemetry: telemetry
        )
        window.load()
        _ = window.showSelectedSheet()
        return (window, folderList)
    }

    @discardableResult
    func sheet(_ title: String, in folder: StoredFolder? = nil, day: Double = 1) throws -> StoredSheet {
        try sheets.create(title: title, folderID: folder?.id, now: Date(timeIntervalSince1970: day * 86400))
    }

    /// A file in place of the sheet folder makes every later write fail.
    func blockSheetFolder() throws {
        let folder = root.appending(path: "Sheets")
        try FileManager.default.removeItem(at: folder)
        try Data().write(to: folder)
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

    @Test func theDeletionMessagesSayThatTheRemovalIsPermanent() {
        #expect(MainWindowSheets.folderDeletionMessage
            == "This folder and its sheets will be removed permanently and cannot be recovered.")
        #expect(MainWindowSheets.sheetDeletionMessage == "This sheet will be removed permanently and cannot be recovered.")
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
        try data.sheet("Rent", in: budgets)
        let (window, _) = data.launch()

        window.delete(budgets)

        #expect(openTitle(of: window) == "Untitled")
        #expect(try data.sheets.list().sheets.map(\.folderID) == [nil])
    }
}
