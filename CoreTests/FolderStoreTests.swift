@testable import Core
import Foundation
import Testing

private func temporaryDataFolder() -> URL {
    FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
}

@Test func createsEmptyFoldersThatANewStoreLists() throws {
    let folder = temporaryDataFolder()
    let created = try FolderStore(folder: folder).create(name: "Budgets", now: Date(timeIntervalSince1970: 1.23456))
    let listed = try FolderStore(folder: folder).list()
    #expect(listed.folders == [created])
    #expect(listed.skipped.isEmpty)
    #expect(try FileManager.default.contentsOfDirectory(atPath: folder.path) == ["\(created.id.uuidString).json"])
}

@Test func keepsTwoFoldersWithTheSameName() throws {
    let store = FolderStore(folder: temporaryDataFolder())
    let first = try store.create(name: "Budgets", now: Date(timeIntervalSince1970: 1))
    let second = try store.create(name: "Budgets", now: Date(timeIntervalSince1970: 2))
    #expect(try store.list().folders.map(\.name) == ["Budgets", "Budgets"])
    #expect(first.id != second.id)
}

@Test(arguments: ["", "   ", "\n\t"])
func rejectsBlankFolderNames(name: String) throws {
    let store = FolderStore(folder: temporaryDataFolder())
    #expect(throws: (any Error).self) { try store.create(name: name) }
    #expect(try store.list().folders.isEmpty)
}

@Test func skipsUnreadableFolderFileWithoutChangingIt() throws {
    let folder = temporaryDataFolder()
    let store = FolderStore(folder: folder)
    let budgets = try store.create(name: "Budgets")
    let file = folder.appending(path: "\(UUID().uuidString).json")
    try "not a folder".write(to: file, atomically: true, encoding: .utf8)
    let listed = try store.list()
    #expect(listed.folders == [budgets])
    #expect(listed.skipped.map(\.url.lastPathComponent) == [file.lastPathComponent])
    #expect(try String(contentsOf: file, encoding: .utf8) == "not a folder")
}

@Test func ordersFoldersAlphabeticallyAsFinderDoes() throws {
    let store = FolderStore(folder: temporaryDataFolder())
    for (time, name) in ["Folder 10", "folder 2", "Budget", "Água"].enumerated() {
        _ = try store.create(name: name, now: Date(timeIntervalSince1970: Double(time)))
    }
    #expect(try store.list().folders.map(\.name) == ["Água", "Budget", "folder 2", "Folder 10"])
}

@Test func ordersFoldersWithTheSameNameFromOldestToNewest() throws {
    let store = FolderStore(folder: temporaryDataFolder())
    var created: [UUID] = []
    for time in [3, 1, 2] {
        try created.append(store.create(name: "Budgets", now: Date(timeIntervalSince1970: Double(time))).id)
    }
    #expect(try store.list().folders.map(\.id) == [created[1], created[2], created[0]])
}

@Test func creatingFoldersLeavesSavedSheetsUnchanged() throws {
    let data = temporaryDataFolder()
    let sheets = SheetStore(folder: data.appending(path: "Sheets"))
    let sheet = try sheets.create(title: "Rent", now: Date(timeIntervalSince1970: 1))
    try sheets.write(sheet.id, text: "rent = 500", now: Date(timeIntervalSince1970: 2))
    let before = try sheets.list().sheets
    _ = try FolderStore(folder: data.appending(path: "Folders")).create(name: "Budgets")
    #expect(try sheets.list().sheets == before)
}

@Test func renamesAFolderKeepingItsIdentityAndCreationTime() throws {
    let folder = temporaryDataFolder()
    let store = FolderStore(folder: folder)
    let budgets = try store.create(name: "Budgets", now: Date(timeIntervalSince1970: 1.23456))
    let renamed = try store.rename(budgets.id, name: "Home")
    #expect(renamed == StoredFolder(id: budgets.id, name: "Home", created: budgets.created))
    #expect(try FolderStore(folder: folder).list().folders == [renamed])
}

@Test(arguments: ["", "   ", "\n\t"])
func keepsTheFolderFileWhenRenamedToABlankName(name: String) throws {
    let folder = temporaryDataFolder()
    let store = FolderStore(folder: folder)
    let budgets = try store.create(name: "Budgets")
    let file = folder.appending(path: "\(budgets.id.uuidString).json")
    let before = try Data(contentsOf: file)
    #expect(throws: (any Error).self) { try store.rename(budgets.id, name: name) }
    #expect(try Data(contentsOf: file) == before)
}
