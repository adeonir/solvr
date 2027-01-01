import Foundation
@testable import Solvr
import Testing

@MainActor
struct MainWindowSheetSearchTests {
    @Test func anotherWindowAndTheNextLaunchStartWithAnEmptyQuery() throws {
        let data = try TestData()
        defer { data.remove() }
        let first = data.launch().window
        first.searchQuery = "rent"

        let second = data.launch().window
        #expect(first.searchQuery == "rent")
        #expect(second.searchQuery.isEmpty)
        #expect(second.searchResults == nil)

        first.saveOpenSheet()
        first.load()
        #expect(first.searchQuery.isEmpty)
        #expect(first.searchResults == nil)
    }

    @Test func changingTheQueryUpdatesResultsWithoutOpeningAnotherSheet() throws {
        let data = try TestData()
        defer { data.remove() }
        let rent = try data.sheet("Rent")
        let travel = try data.sheet("Travel")
        let current = try data.sheet("Current Calculation", day: 2)
        let window = data.launch().window
        #expect(window.selectedID == current.id)
        #expect(window.searchResults == nil)

        window.searchQuery = " Rent "
        #expect(window.searchResults?.map(\.id) == [rent.id])
        #expect(window.selectedID == current.id)

        window.searchQuery = "Travel"
        #expect(window.searchResults?.map(\.id) == [travel.id])
        #expect(window.selectedID == current.id)

        window.searchQuery = "unknown"
        #expect(window.searchResults?.isEmpty == true)
        #expect(window.selectedID == current.id)

        window.searchQuery = " \t\n "
        #expect(window.searchResults == nil)
        window.searchQuery = ""
        #expect(window.searchResults == nil)
    }

    @Test func searchKeepsReadableMatchesWhenAnActiveSheetCannotBeRead() throws {
        let data = try TestData()
        defer { data.remove() }
        let rent = try data.sheet("Rent")
        let unreadable = data.sheets.folder.appending(path: "\(UUID().uuidString).md")
        try Data("not frontmatter".utf8).write(to: unreadable)
        let window = data.launch().window

        window.searchQuery = "Rent"

        #expect(window.searchResults?.map(\.id) == [rent.id])
    }

    @Test func matchesEachActiveSheetThroughItsTitleOrWrittenText() throws {
        let data = try TestData()
        defer { data.remove() }
        let folder = try data.folders.create(name: "Payments")
        let filed = try data.sheet("Rent Estimate", in: folder)
        try data.sheets.write(filed.id, text: "Rent = 900")
        let unfiled = try data.sheet("Monthly Costs")
        try data.sheets.write(unfiled.id, text: "Rent = 1200")
        let titleOnly = try data.sheet("Rent History")
        let calculation = try data.sheet("Calculation", in: folder)
        try data.sheets.write(calculation.id, text: "1200 + 300")
        let deleted = try data.deletedSheet("Rent 1500", deletedAt: Date(timeIntervalSince1970: 1_700_100_000))
        let (window, folders) = data.launch()
        folders.toggle(folder.id)
        #expect(folders.closedIDs.contains(folder.id))
        #expect(window.deletedSheets.map(\.id) == [deleted.id])

        window.searchQuery = "Rent"
        let ids = try #require(window.searchResults?.map(\.id))
        #expect(Set(ids) == [filed.id, unfiled.id, titleOnly.id])
        #expect(ids.count == 3)

        window.searchQuery = "1500"
        #expect(window.searchResults?.isEmpty == true)

        window.searchQuery = "Payments"
        #expect(window.searchResults?.isEmpty == true)
    }
}
