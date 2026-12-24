@testable import Core
import Foundation
import Testing

private func temporaryFolder() -> URL {
    FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
}

private func contents(of sheet: StoredSheet, in folder: URL) throws -> String {
    try String(contentsOf: folder.appending(path: "\(sheet.id.uuidString).md"), encoding: .utf8)
}

@Test func movingASheetKeepsItsLastEditTime() throws {
    let folder = temporaryFolder()
    let store = SheetStore(folder: folder)
    let sheet = try store.create(title: "Budget", now: Date(timeIntervalSince1970: 1))
    let budgets = UUID()

    try store.move(sheet.id, to: budgets)

    let listed = try #require(try SheetStore(folder: folder).list().sheets.first)
    #expect(listed.folderID == budgets)
    #expect(listed.updated == Date(timeIntervalSince1970: 1))
    #expect(try contents(of: sheet, in: folder).contains("\nfolder: \(budgets.uuidString)\n---\n"))
}

@Test func aSheetWithNoFolderHasNoFolderField() throws {
    let folder = temporaryFolder()
    let store = SheetStore(folder: folder)
    let sheet = try store.create(title: "Budget", now: Date(timeIntervalSince1970: 1))
    let original = try contents(of: sheet, in: folder)

    try store.move(sheet.id, to: UUID())
    try store.move(sheet.id, to: nil)

    #expect(try contents(of: sheet, in: folder) == original)
    #expect(try store.list().sheets.first?.folderID == nil)
}

@Test func aSheetKeepsItsFolderThroughEditRenameAndDuplicate() throws {
    let store = SheetStore(folder: temporaryFolder())
    let sheet = try store.create(title: "Budget")
    let budgets = UUID()
    try store.move(sheet.id, to: budgets)

    try store.write(sheet.id, text: "rent = 500")
    try store.rename(sheet.id, title: "Home")
    let copy = try store.duplicate(id: sheet.id)

    let listed = try store.list().sheets
    #expect(listed.map(\.folderID) == [budgets, budgets])
    #expect(copy.folderID == budgets)
}

@Test func movingASheetPreservesItsPendingTextAndPosition() throws {
    let store = SheetStore(folder: temporaryFolder())
    let first = try store.create(title: "Budget", now: Date(timeIntervalSince1970: 1))
    let second = try store.create(title: "Other", now: Date(timeIntervalSince1970: 2))
    let budgets = UUID()

    let sheets = try SheetActions(store: store).move(
        first.id, to: budgets, sheets: [second, first.changing(text: "salary = 8000")]
    )

    #expect(sheets.map(\.id) == [second.id, first.id])
    #expect(sheets[1].folderID == budgets)
    #expect(sheets[1].text == "salary = 8000")
    #expect(sheets[1].updated == Date(timeIntervalSince1970: 1))
}

@Test func sheetsAreGroupedByFolderWithTheMostRecentEditFirst() throws {
    let folderStore = FolderStore(folder: temporaryFolder())
    let budgets = try folderStore.create(name: "Budgets")
    let store = SheetStore(folder: temporaryFolder())
    for (title, hour) in [("nine", 9), ("eleven", 11), ("ten", 10)] {
        let sheet = try store.create(title: title, now: Date(timeIntervalSince1970: Double(hour) * 3600))
        try store.move(sheet.id, to: budgets.id)
        _ = try store.create(title: "loose \(title)", now: Date(timeIntervalSince1970: Double(hour) * 3600))
    }
    let sheets = try store.list().sheets
    let folders = try folderStore.list().folders

    #expect(SheetActions.sheets(sheets, in: budgets.id, of: folders).map(\.title) == ["eleven", "ten", "nine"])
    #expect(SheetActions.sheets(sheets, in: nil, of: folders).map(\.title) == ["loose eleven", "loose ten", "loose nine"])
}

@Test func aSheetWhoseFolderDoesNotExistBelongsToNoFolder() throws {
    let folder = temporaryFolder()
    let store = SheetStore(folder: folder)
    let sheet = try store.create(title: "Budget")
    let missing = UUID()
    try store.move(sheet.id, to: missing)
    let sheets = try store.list().sheets

    #expect(SheetActions.sheets(sheets, in: nil, of: []).map(\.id) == [sheet.id])
    #expect(SheetActions.folderID(of: sheets[0], in: []) == nil)
    #expect(try contents(of: sheet, in: folder).contains("folder: \(missing.uuidString)"))
}

@Test func aSheetIsCreatedInTheGivenFolder() throws {
    let folder = temporaryFolder()
    let store = SheetStore(folder: folder)
    let budgets = UUID()

    let sheet = try store.create(title: "Untitled", folderID: budgets)

    #expect(sheet.folderID == budgets)
    #expect(try store.list().sheets.first?.folderID == budgets)
    #expect(try contents(of: sheet, in: folder).contains("\nfolder: \(budgets.uuidString)\n---\n"))
}

@Test func aDuplicateStaysInTheFolderOfTheOriginalWhileAnotherSheetIsOpen() throws {
    let store = SheetStore(folder: temporaryFolder())
    let budgets = UUID()
    let filed = try store.create(title: "Budget", folderID: budgets)
    let loose = try store.create(title: "Other")
    let actions = SheetActions(store: store)

    let filedCopy = try actions.duplicate(filed.id, sheets: [loose, filed], selectedID: loose.id).copy
    let looseCopy = try actions.duplicate(loose.id, sheets: [loose, filed], selectedID: filed.id).copy

    #expect(filedCopy.folderID == budgets)
    #expect(looseCopy.folderID == nil)
}
