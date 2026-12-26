import Core
import Foundation
@testable import Solvr
import Testing

@MainActor
struct FolderListTests {
    private func names(_ folderList: Solvr.FolderList, _ sheets: [StoredSheet] = []) -> [String] {
        folderList.ordered(with: sheets).map(\.name)
    }

    @Test func closedFoldersStayClosedAfterTheNextLaunch() throws {
        let data = try TestData()
        defer { data.remove() }
        let budgets = try data.folders.create(name: "Budgets")
        let trips = try data.folders.create(name: "Trips")
        let (_, folderList) = data.launch()
        folderList.toggle(budgets.id)
        folderList.toggle(trips.id)
        folderList.toggle(budgets.id)

        #expect(data.launch().folderList.closedIDs == [trips.id])
    }

    @Test func aRenamedFolderKeepsItsNameAndABlankNameChangesNothing() throws {
        let data = try TestData()
        defer { data.remove() }
        let budgets = try data.folders.create(name: "Budgets")
        let (_, folderList) = data.launch()

        folderList.rename(budgets.id, to: "Home")
        folderList.rename(budgets.id, to: "   ")

        #expect(names(folderList) == ["Home"])
        #expect(names(data.launch().folderList) == ["Home"])
    }

    @Test func aRenamedFolderKeepsItsSheets() throws {
        let data = try TestData()
        defer { data.remove() }
        let budgets = try data.folders.create(name: "Budgets")
        let rent = try data.sheet("Rent", in: budgets)
        let (window, folderList) = data.launch()

        folderList.rename(budgets.id, to: "Home")

        for (window, folderList) in [(window, folderList), data.launch()] {
            let home = try #require(folderList.folders.first { $0.name == "Home" })
            #expect(SheetActions.sheets(window.sheets, in: home.id, of: folderList.folders) == [rent])
        }
    }

    @Test func createdFoldersAreThereAfterTheNextLaunch() throws {
        let data = try TestData()
        defer { data.remove() }
        let (_, folderList) = data.launch()

        folderList.create(name: "Budgets")
        folderList.create(name: "Budgets")
        folderList.create(name: "   ")

        #expect(names(folderList) == ["Budgets", "Budgets"])
        #expect(folderList.closedIDs.isEmpty)
        #expect(names(data.launch().folderList) == ["Budgets", "Budgets"])
    }

    @Test func theSortOrderIsAlphabeticalUntilTheUserChoosesAnotherOne() throws {
        let data = try TestData()
        defer { data.remove() }
        let budgets = try data.folders.create(name: "Budgets", now: Date(timeIntervalSince1970: 1))
        let trips = try data.folders.create(name: "Trips", now: Date(timeIntervalSince1970: 2))
        let rent = try data.sheet("Rent", in: budgets, day: 3)
        try data.sheet("Lisbon", in: trips, day: 4)
        let (window, folderList) = data.launch()
        #expect(folderList.sortOrder == .alphabetical)
        #expect(names(folderList, window.sheets) == ["Budgets", "Trips"])

        folderList.choose(.lastEdited, sheets: window.sheets)
        #expect(names(folderList, window.sheets) == ["Trips", "Budgets"])

        window.open(rent.id)
        window.edit("rent = 500")
        #expect(names(folderList, window.sheets) == ["Budgets", "Trips"])
        #expect(data.launch().folderList.sortOrder == .lastEdited)
    }

    @Test func manualPositionsOutliveOtherSortOrdersAndTheApp() throws {
        let data = try TestData()
        defer { data.remove() }
        let budgets = try data.folders.create(name: "Budgets")
        _ = try data.folders.create(name: "Home")
        let trips = try data.folders.create(name: "Trips")
        let lisbon = try data.sheet("Lisbon", in: trips)
        let (window, folderList) = data.launch()
        folderList.choose(.manual, sheets: window.sheets)

        folderList.move(trips.id, onto: budgets.id, sheets: window.sheets)

        #expect(names(folderList) == ["Trips", "Budgets", "Home"])
        let manualLaunch = data.launch().folderList
        #expect(manualLaunch.sortOrder == .manual)
        #expect(names(manualLaunch) == ["Trips", "Budgets", "Home"])
        #expect(try data.sheets.list().sheets == [lisbon])
        folderList.choose(.alphabetical, sheets: window.sheets)
        #expect(names(folderList) == ["Budgets", "Home", "Trips"])
        let nextLaunch = data.launch().folderList
        #expect(names(nextLaunch) == ["Budgets", "Home", "Trips"])
        nextLaunch.choose(.manual, sheets: window.sheets)
        #expect(names(nextLaunch) == ["Trips", "Budgets", "Home"])
        nextLaunch.create(name: "New")
        #expect(names(nextLaunch) == ["New", "Trips", "Budgets", "Home"])
    }

    @Test(arguments: [FolderSortOrder.alphabetical, .lastEdited])
    func movingAFolderChangesNothingOutsideManual(order: FolderSortOrder) throws {
        let data = try TestData()
        defer { data.remove() }
        let budgets = try data.folders.create(name: "Budgets")
        let trips = try data.folders.create(name: "Trips")
        let (_, folderList) = data.launch()
        folderList.choose(.manual, sheets: [])
        let manual = names(folderList)
        folderList.choose(order, sheets: [])
        let shown = names(folderList)

        folderList.move(trips.id, onto: budgets.id, sheets: [])

        #expect(names(folderList) == shown)
        folderList.choose(.manual, sheets: [])
        #expect(names(folderList) == manual)
    }
}
