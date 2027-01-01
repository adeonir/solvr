import Foundation
@testable import Solvr
import Testing

@MainActor
struct MainWindowSheetSearchTests {
    @Test func searchPreviewShowsTheFolderOnlyForFiledSheets() throws {
        let data = try TestData()
        defer { data.remove() }
        let folder = try data.folders.create(name: "Finances")
        let filed = try data.sheet("Salary", in: folder)
        try data.sheets.write(filed.id, text: "salary = R$ 8.000")
        let unfiled = try data.sheet("Salary Estimate")
        try data.sheets.write(unfiled.id, text: "salary = R$ 9.000")
        let (window, folders) = data.launch()
        window.searchQuery = "salary"

        let results = try #require(window.searchResults)
        let subtitles = Dictionary(uniqueKeysWithValues: results.map { result in
            let folderName = folders.folders.first { $0.id == result.sheet.folderID }?.name
            let row = SheetSearchRow(result: result, folderName: folderName)
            return (result.id, String(row.subtitle.characters))
        })
        #expect(subtitles[filed.id] == "Finances · salary = R$ 8.000")
        #expect(subtitles[unfiled.id] == "salary = R$ 9.000")
    }

    @Test func searchPreviewShowsThePassageAroundTheEarliestTextMatch() throws {
        let data = try TestData()
        defer { data.remove() }
        let sheet = try data.sheet("Budget")
        try data.sheets.write(sheet.id, text: """
        Notes from the previous month
        A long description that would push the actual result out of view before Café = 10
        rent = 1200
        """)
        let window = data.launch().window
        window.searchQuery = "rent cafe"

        let result = try #require(window.searchResults?.first)
        let subtitle = String(SheetSearchRow(result: result, folderName: nil).subtitle.characters)
        #expect(subtitle.hasPrefix("…"))
        #expect(subtitle.hasSuffix("before Café = 10"))
        #expect(!subtitle.contains("rent"))
    }

    @Test func titleOnlySearchKeepsTheUsualSheetPreview() throws {
        let data = try TestData()
        defer { data.remove() }
        let sheet = try data.sheet("Café")
        try data.sheets.write(sheet.id, text: "\n  \n  Usual preview\nLater line")
        let window = data.launch().window
        window.searchQuery = "cafe"

        let result = try #require(window.searchResults?.first)
        let subtitle = SheetSearchRow(result: result, folderName: nil).subtitle
        #expect(String(subtitle.characters) == "  Usual preview")
    }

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
        let current = try data.sheet("Open Calculation", day: 2)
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

    @Test func resultsFollowTheTypedTitleAndKeepTheSheetOpenWhenItStopsMatching() throws {
        let data = try TestData()
        defer { data.remove() }
        let sheet = try data.sheet("Rent")
        let window = data.launch().window
        window.searchQuery = "July"

        window.typedTitle = "July Rent"

        #expect(window.searchResults?.map(\.sheet.title) == ["July Rent"])
        #expect(try data.saved(sheet.id).title == "Rent")
        window.renameOpenSheet()
        #expect(window.searchResults?.map(\.sheet.title) == ["July Rent"])

        window.typedTitle = "August Rent"

        #expect(window.searchResults?.isEmpty == true)
        #expect(window.selectedID == sheet.id)
    }

    @Test func aFailedRenameRestoresThePreviousSearchMatch() throws {
        let data = try TestData()
        defer { data.remove() }
        let sheet = try data.sheet("Rent")
        let window = data.launch().window
        window.searchQuery = "rent"
        try data.blockSheetFolder()

        window.typedTitle = "Expenses"
        #expect(window.searchResults?.isEmpty == true)

        window.renameOpenSheet()

        #expect(window.typedTitle == "Rent")
        #expect(window.searchResults?.map(\.id) == [sheet.id])
        #expect(window.selectedID == sheet.id)
    }

    @Test func openingAMatchKeepsSearchActiveAndResultsFollowUnsavedTextEdits() throws {
        let data = try TestData()
        defer { data.remove() }
        let budget = try data.sheet("Budget")
        try data.sheets.write(budget.id, text: "rent = 1200", now: budget.updated)
        let current = try data.sheet("Open Calculation", day: 2)
        let window = data.launch().window
        #expect(window.selectedID == current.id)
        window.searchQuery = "rent"
        let match = try #require(window.searchResults?.first)

        window.open(match.id)

        #expect(window.showSelectedSheet()?.id == budget.id)
        #expect(window.searchQuery == "rent")
        #expect(window.searchResults?.map(\.id) == [budget.id])

        window.edit("insurance = 400")

        #expect(window.searchResults?.isEmpty == true)
        #expect(window.selectedID == budget.id)
        #expect(try data.saved(budget.id).text == "rent = 1200")

        window.edit("new rent = 1300")

        #expect(window.searchResults?.first?.sheet.text == "new rent = 1300")
        #expect(try data.saved(budget.id).text == "rent = 1200")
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

    @Test func matchesRegardlessOfCaseAndAccents() throws {
        let data = try TestData()
        defer { data.remove() }
        let sheet = try data.sheet("Café")
        let window = data.launch().window

        window.searchQuery = "cafe"
        #expect(window.searchResults?.map(\.id) == [sheet.id])
    }

    @Test func matchesEveryFragmentAcrossTitleAndTextInAnyOrder() throws {
        let data = try TestData()
        defer { data.remove() }
        let split = try data.sheet("Rent")
        try data.sheets.write(split.id, text: "March 1250")
        let reversed = try data.sheet("Budget")
        try data.sheets.write(reversed.id, text: "rent in March 1250")
        _ = try data.sheet("Rent only")
        let window = data.launch().window

        window.searchQuery = " march\t rent\n25 "
        #expect(Set(window.searchResults?.map(\.id) ?? []) == [split.id, reversed.id])
    }

    @Test func ranksCompleteTitleMatchesFirstAndEachGroupByLastEdit() throws {
        let data = try TestData()
        defer { data.remove() }
        let olderTitle = try data.sheet("March Rent", day: 1)
        let newerTitle = try data.sheet("Rent for March", day: 2)
        let split = try data.sheet("Rent")
        try data.sheets.write(split.id, text: "March", now: Date(timeIntervalSince1970: 300_000))
        let textOnly = try data.sheet("Budget")
        try data.sheets.write(textOnly.id, text: "March rent", now: Date(timeIntervalSince1970: 400_000))
        let window = data.launch().window

        window.searchQuery = "march rent"
        #expect(window.searchResults?.map(\.id) == [newerTitle.id, olderTitle.id, textOnly.id, split.id])
    }

    @Test func keepsLiteralMatchesInOriginalTitleAndTextOrder() throws {
        let data = try TestData()
        defer { data.remove() }
        let sheet = try data.sheet("Café 10%")
        try data.sheets.write(sheet.id, text: "𝄞 10% Cafe\u{301} CAFÉ")
        _ = try data.sheet("Cafe 10 and 10 %")
        let window = data.launch().window

        window.searchQuery = "cafe 10%"
        let results = try #require(window.searchResults)
        #expect(results.map(\.id) == [sheet.id])
        let match = try #require(results.first)
        #expect(match.titleRanges.map { String(match.sheet.title[$0]) } == ["Café", "10%"])
        #expect(match.textRanges.map { String(match.sheet.text[$0]) } == ["10%", "Cafe\u{301}", "CAFÉ"])
        #expect(match.textRanges.map { NSRange($0, in: match.sheet.text).length } == [3, 5, 4])
    }

    @Test func firstArrowPressInEitherDirectionSelectsTheFirstResultWithoutOpeningIt() throws {
        let data = try TestData()
        defer { data.remove() }
        let first = try data.sheet("Rent First")
        try data.sheets.write(first.id, text: "rent = 10", now: Date(timeIntervalSince1970: 2000))
        let second = try data.sheet("Rent Second")
        try data.sheets.write(second.id, text: "rent = 20", now: Date(timeIntervalSince1970: 1000))
        let open = try data.sheet("Open Calculation", day: 5)
        let window = data.launch().window
        #expect(window.selectedID == open.id)
        window.searchQuery = "rent"

        window.moveSearchSelectionDown()
        #expect(window.searchSelectionID == first.id)
        #expect(window.selectedID == open.id)

        window.searchQuery = "rent "
        #expect(window.searchSelectionID == nil)
        window.moveSearchSelectionUp()
        #expect(window.searchSelectionID == first.id)
        #expect(window.selectedID == open.id)
    }

    @Test func laterArrowPressesMoveOneRowAndStopAtTheEndsWithoutChangingTheEditor() throws {
        let data = try TestData()
        defer { data.remove() }
        let newest = try data.sheet("Rent Newest")
        try data.sheets.write(newest.id, text: "rent", now: Date(timeIntervalSince1970: 3000))
        let middle = try data.sheet("Rent Middle")
        try data.sheets.write(middle.id, text: "rent", now: Date(timeIntervalSince1970: 2000))
        let oldest = try data.sheet("Rent Oldest")
        try data.sheets.write(oldest.id, text: "rent", now: Date(timeIntervalSince1970: 1000))
        let open = try data.sheet("Open Calculation", day: 5)
        let window = data.launch().window
        window.searchQuery = "rent"

        window.moveSearchSelectionUp()
        #expect(window.searchSelectionID == newest.id)
        window.moveSearchSelectionUp()
        #expect(window.searchSelectionID == newest.id)

        window.moveSearchSelectionDown()
        #expect(window.searchSelectionID == middle.id)
        window.moveSearchSelectionDown()
        #expect(window.searchSelectionID == oldest.id)
        window.moveSearchSelectionDown()
        #expect(window.searchSelectionID == oldest.id)
        #expect(window.selectedID == open.id)
    }

    @Test func openingAResultMovesAnExistingKeyboardSelectionToIt() throws {
        let data = try TestData()
        defer { data.remove() }
        let third = try data.sheet("Rent Third", day: 1)
        let second = try data.sheet("Rent Second", day: 2)
        let first = try data.sheet("Rent First", day: 3)
        let (window, _) = data.launch()
        window.searchQuery = "rent"

        window.open(second.id)
        #expect(window.searchSelectionID == nil)

        window.moveSearchSelectionDown()
        #expect(window.searchSelectionID == first.id)
        window.open(third.id)
        #expect(window.searchSelectionID == third.id)
        #expect(window.openSearchSelection()?.id == third.id)
        #expect(window.selectedID == third.id)
    }

    @Test func changingTheQueryResetsKeyboardNavigation() throws {
        let data = try TestData()
        defer { data.remove() }
        let first = try data.sheet("Rent First")
        try data.sheets.write(first.id, text: "rent", now: Date(timeIntervalSince1970: 2000))
        let second = try data.sheet("Rent Second")
        try data.sheets.write(second.id, text: "rent", now: Date(timeIntervalSince1970: 1000))
        let window = data.launch().window
        window.searchQuery = "rent"
        window.moveSearchSelectionDown()
        window.moveSearchSelectionDown()
        #expect(window.searchSelectionID == second.id)

        window.searchQuery = "ren"
        #expect(window.searchSelectionID == nil)
        window.moveSearchSelectionDown()
        #expect(window.searchSelectionID == first.id)

        window.moveSearchSelectionDown()
        #expect(window.searchSelectionID == second.id)
        window.searchQuery = "   "
        #expect(window.searchSelectionID == nil)
        #expect(window.searchResults == nil)
    }

    @Test func arrowsAndReturnDoNothingWhenThereAreNoResults() throws {
        let data = try TestData()
        defer { data.remove() }
        _ = try data.sheet("Rent Estimate")
        let open = try data.sheet("Open Calculation", day: 5)
        let window = data.launch().window
        window.searchQuery = "unmatched"

        window.moveSearchSelectionDown()
        window.moveSearchSelectionUp()
        let opened = window.openSearchSelection()

        #expect(opened == nil)
        #expect(window.searchSelectionID == nil)
        #expect(window.selectedID == open.id)
        #expect(window.searchQuery == "unmatched")
    }

    @Test func returnOpensTheSelectedResultOrTheFirstWithoutLeavingSearch() throws {
        let data = try TestData()
        defer { data.remove() }
        let first = try data.sheet("Rent First")
        try data.sheets.write(first.id, text: "rent = 10", now: Date(timeIntervalSince1970: 2000))
        let second = try data.sheet("Rent Second")
        try data.sheets.write(second.id, text: "rent = 20", now: Date(timeIntervalSince1970: 1000))
        let open = try data.sheet("Open Calculation", day: 5)
        let window = data.launch().window
        window.searchQuery = "rent"

        let openedFirst = try #require(window.openSearchSelection())
        _ = window.showSelectedSheet()
        #expect(openedFirst.id == first.id)
        #expect(window.selectedID == first.id)
        #expect(window.searchQuery == "rent")
        #expect(window.searchResults?.count == 2)

        window.open(open.id)
        _ = window.showSelectedSheet()
        window.moveSearchSelectionUp()
        window.moveSearchSelectionDown()
        #expect(window.searchSelectionID == second.id)
        let openedSecond = try #require(window.openSearchSelection())
        _ = window.showSelectedSheet()
        #expect(openedSecond.id == second.id)
        #expect(openedSecond.textRanges.first != nil)
        #expect(window.selectedID == second.id)
        #expect(window.searchQuery == "rent")
        #expect(window.searchResults?.map(\.id) == [first.id, second.id])
    }
}
