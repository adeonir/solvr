@testable import Core
import Foundation
import Testing

private func edited(_ sheet: StoredSheet, text: String) -> StoredSheet {
    sheet.changing(text: text)
}

@Test func renamingPreservesPendingText() throws {
    let store = SheetStore(folder: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))
    let original = try store.create(title: "Budget")
    let sheets = try SheetActions(store: store).rename(original.id, title: "Budget 2027", sheets: [edited(original, text: "salary = 8000")])
    #expect(sheets.first?.id == original.id)
    #expect(sheets.first?.title == "Budget 2027")
    #expect(sheets.first?.text == "salary = 8000")
}

@Test func duplicatingPreservesPendingTextInOriginal() throws {
    let store = SheetStore(folder: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))
    let original = try store.create(title: "Budget")
    let result = try SheetActions(store: store).duplicate(original.id, sheets: [edited(original, text: "salary = 8000")], selectedID: original.id)
    #expect(result.copy.text == "salary = 8000")
    #expect(result.sheets.first { $0.id == original.id }?.text == "salary = 8000")
}

@Test func duplicatingUnselectedSheetUsesPendingText() throws {
    let store = SheetStore(folder: FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))
    let original = try store.create(title: "Budget")
    let other = try store.create(title: "Other")
    let result = try SheetActions(store: store).duplicate(original.id, sheets: [edited(original, text: "salary = 9000"), other], selectedID: other.id)
    #expect(result.copy.text == "salary = 9000")
    #expect(result.sheets.first { $0.id == original.id }?.text == "salary = 9000")
}

private func sheet(_ title: String, in folder: StoredFolder? = nil, updated: Double) -> StoredSheet {
    StoredSheet(id: UUID(), title: title, created: .distantPast, updated: Date(timeIntervalSince1970: updated), text: "", folderID: folder?.id)
}

@Test func deletingTheOpenSheetOpensTheNextSheetOfItsFolder() {
    let budgets = StoredFolder(id: UUID(), name: "Budgets", created: .distantPast)
    let rent = sheet("Rent", in: budgets, updated: 40)
    let notes = sheet("Notes", updated: 30)
    let food = sheet("Food", in: budgets, updated: 20)
    let sheets = [rent, notes, food]
    #expect(SheetActions.sheetToOpen(afterDeleting: rent.id, from: sheets, of: [budgets]) == food.id)
    #expect(SheetActions.sheetToOpen(afterDeleting: food.id, from: sheets, of: [budgets]) == rent.id)
}

@Test func deletingTheOnlySheetOfAFolderOpensTheMostRecentlyEditedSheet() {
    let budgets = StoredFolder(id: UUID(), name: "Budgets", created: .distantPast)
    let older = sheet("Older", updated: 10)
    let rent = sheet("Rent", in: budgets, updated: 20)
    let newer = sheet("Newer", updated: 30)
    #expect(SheetActions.sheetToOpen(afterDeleting: rent.id, from: [older, rent, newer], of: [budgets]) == newer.id)
    #expect(SheetActions.sheetToOpen(afterDeleting: rent.id, from: [rent], of: [budgets]) == nil)
}
