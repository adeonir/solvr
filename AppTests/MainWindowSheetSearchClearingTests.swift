import Foundation
@testable import Solvr
import Testing

@MainActor
struct MainWindowSheetSearchClearingTests {
    @Test func clearingSearchWithoutOpeningAnotherSheetRestoresFolderExpansion() throws {
        let data = try TestData()
        defer { data.remove() }
        let closedFolder = try data.folders.create(name: "Closed Folder")
        let openFolder = try data.folders.create(name: "Open Folder")
        let current = try data.sheet("Current Budget", day: 2)
        _ = try data.sheet("Other Budget", day: 1)
        let (window, folders) = data.launch()
        folders.toggle(closedFolder.id)
        let closedBefore = folders.closedIDs

        window.searchQuery = "budget"
        folders.toggle(closedFolder.id)
        folders.toggle(openFolder.id)
        #expect(folders.closedIDs != closedBefore)

        window.searchQuery = ""
        #expect(window.searchResults == nil)
        #expect(folders.closedIDs == closedBefore)
        #expect(window.selectedID == current.id)
        #expect(window.revealSelectionCount == 0)
        #expect(data.launch().folderList.closedIDs == closedBefore)
    }

    @Test func clearingSearchAfterOpeningAnotherSheetRevealsOnlyItsFolder() throws {
        let data = try TestData()
        defer { data.remove() }
        let targetFolder = try data.folders.create(name: "Target Folder")
        let otherClosedFolder = try data.folders.create(name: "Other Closed Folder")
        let otherOpenFolder = try data.folders.create(name: "Other Open Folder")
        let target = try data.sheet("Travel Budget", in: targetFolder)
        let current = try data.sheet("Current Budget", day: 2)
        let (window, folders) = data.launch()
        folders.toggle(targetFolder.id)
        folders.toggle(otherClosedFolder.id)
        #expect(!folders.closedIDs.contains(otherOpenFolder.id))

        window.searchQuery = "budget"
        window.open(current.id)
        window.searchQuery = ""
        #expect(folders.closedIDs == [targetFolder.id, otherClosedFolder.id])
        #expect(window.revealSelectionCount == 0)

        window.searchQuery = "budget"
        window.open(target.id)
        #expect(folders.closedIDs == [targetFolder.id, otherClosedFolder.id])

        window.searchQuery = "  "
        #expect(window.searchResults == nil)
        #expect(window.selectedID == target.id)
        #expect(folders.closedIDs == [otherClosedFolder.id])
        #expect(window.revealSelectionCount == 1)
        #expect(data.launch().folderList.closedIDs == [otherClosedFolder.id])
    }

    @Test func reopeningTheSelectedResultDoesNotTriggerRevealOnClear() throws {
        let data = try TestData()
        defer { data.remove() }
        let folder = try data.folders.create(name: "Target Folder")
        let otherFolder = try data.folders.create(name: "Other Folder")
        let target = try data.sheet("Travel Budget", in: folder)
        _ = try data.sheet("Other Budget", day: 2)
        let (window, folders) = data.launch()
        folders.toggle(folder.id)
        folders.toggle(otherFolder.id)

        window.searchQuery = "travel"
        window.open(target.id)
        window.searchQuery = ""
        #expect(window.revealSelectionCount == 1)
        #expect(folders.closedIDs == [otherFolder.id])

        let closedBeforeSecondSearch = folders.closedIDs
        window.searchQuery = "budget"
        window.open(target.id)
        window.searchQuery = ""
        #expect(window.revealSelectionCount == 1)
        #expect(folders.closedIDs == closedBeforeSecondSearch)
    }

    @Test func reloadingClearsSearchWithoutRestoringStaleExpansion() throws {
        let data = try TestData()
        defer { data.remove() }
        let folder = try data.folders.create(name: "Target Folder")
        _ = try data.sheet("Travel Budget", in: folder)
        let (window, folders) = data.launch()
        folders.toggle(folder.id)

        window.searchQuery = "travel"
        folders.toggle(folder.id)
        window.load()
        #expect(window.searchQuery.isEmpty)
        #expect(folders.closedIDs.isEmpty)
        #expect(window.revealSelectionCount == 0)
    }
}
