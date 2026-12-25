@testable import Core
import Foundation
import Testing

private func date(_ time: Double) -> Date {
    Date(timeIntervalSince1970: time)
}

private func folder(_ name: String, created: Double) -> StoredFolder {
    StoredFolder(id: UUID(), name: name, created: date(created))
}

private func sheet(in folder: StoredFolder, updated: Double) -> StoredSheet {
    StoredSheet(id: UUID(), title: "Rent", created: date(0), updated: date(updated), text: "", folderID: folder.id)
}

private func names(
    _ folders: [StoredFolder],
    sheets: [StoredSheet] = [],
    order: FolderSortOrder,
    positions: [UUID]? = nil
) -> [String] {
    FolderSortOrder.folders(folders, sheets: sheets, order: order, positions: positions).map(\.name)
}

@Test func alphabeticalSortOrderComparesNamesAsFinderDoes() {
    let folders = ["Folder 10", "folder 2", "Budget", "Água"].map { folder($0, created: 1) }
    #expect(names(folders, order: .alphabetical) == ["Água", "Budget", "folder 2", "Folder 10"])
}

@Test func lastEditedSortOrderPutsTheFolderWithTheNewestSheetFirst() {
    let budgets = folder("Budgets", created: 1)
    let trips = folder("Trips", created: 2)
    let sheets = [sheet(in: budgets, updated: 30), sheet(in: budgets, updated: 10), sheet(in: trips, updated: 20)]
    #expect(names([trips, budgets], sheets: sheets, order: .lastEdited) == ["Budgets", "Trips"])
    let edited = sheets + [sheet(in: trips, updated: 40)]
    #expect(names([budgets, trips], sheets: edited, order: .lastEdited) == ["Trips", "Budgets"])
}

@Test func lastEditedSortOrderUsesTheCreationTimeOfAnEmptyFolder() {
    let budgets = folder("Budgets", created: 1)
    let trips = folder("Trips", created: 100_000)
    let sheets = [sheet(in: budgets, updated: 13600)]
    #expect(names([budgets, trips], sheets: sheets, order: .lastEdited) == ["Trips", "Budgets"])
}

@Test func manualSortOrderPutsFoldersWithNoPositionFirstFromTheNewest() {
    let budgets = folder("Budgets", created: 1)
    let trips = folder("Trips", created: 2)
    let older = folder("Older", created: 3)
    let newer = folder("Newer", created: 4)
    let all = [budgets, older, trips, newer]
    #expect(names(all, order: .manual, positions: [trips.id, budgets.id]) == ["Newer", "Older", "Trips", "Budgets"])
}

@Test func choosingManualForTheFirstTimeKeepsTheOrderOnTheScreen() {
    let budgets = folder("Budgets", created: 1)
    let trips = folder("Trips", created: 2)
    let sheets = [sheet(in: trips, updated: 50)]
    let positions = FolderSortOrder.manualPositions(leaving: .lastEdited, [budgets, trips], sheets: sheets, positions: nil)
    #expect(positions == [trips.id, budgets.id])
}

@Test func choosingManualAgainBringsBackTheSavedPositions() {
    let budgets = folder("Budgets", created: 1)
    let trips = folder("Trips", created: 2)
    let home = folder("Home", created: 3)
    let saved = [trips.id, budgets.id]
    let positions = FolderSortOrder.manualPositions(leaving: .alphabetical, [budgets, home, trips], sheets: [], positions: saved)
    #expect(positions == saved)
    #expect(names([budgets, home, trips], order: .manual, positions: positions) == ["Home", "Trips", "Budgets"])
}

@Test func draggedFolderTakesThePlaceOfTheFolderItIsDroppedOn() {
    let ids = (0 ..< 4).map { _ in UUID() }
    let (first, second, third, fourth) = (ids[0], ids[1], ids[2], ids[3])
    #expect(FolderSortOrder.positions(moving: third, onto: first, in: ids) == [third, first, second, fourth])
    #expect(FolderSortOrder.positions(moving: first, onto: third, in: ids) == [second, third, first, fourth])
    #expect(FolderSortOrder.positions(moving: first, onto: fourth, in: ids) == [second, third, fourth, first])
}

@Test func droppingAFolderOnItselfOrAnUnknownOneKeepsThePositions() {
    let ids = [UUID(), UUID()]
    #expect(FolderSortOrder.positions(moving: ids[0], onto: ids[0], in: ids) == ids)
    #expect(FolderSortOrder.positions(moving: UUID(), onto: ids[0], in: ids) == ids)
    #expect(FolderSortOrder.positions(moving: ids[0], onto: UUID(), in: ids) == ids)
}
