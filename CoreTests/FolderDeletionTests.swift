import Core
import Foundation
import Testing

struct FolderDeletionTests {
    private let root = FileManager.default.temporaryDirectory.appending(path: "FolderDeletionTests-\(UUID().uuidString)")
    private var store: SheetStore {
        SheetStore(folder: root.appending(path: "Sheets"))
    }

    private var folders: FolderStore {
        FolderStore(folder: root.appending(path: "Folders"))
    }

    @Test func deletingAFolderDeletesItsSheetsAndNoOthers() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let budgets = try folders.create(name: "Budgets")
        let trips = try folders.create(name: "Trips")
        let rent = try store.create(title: "Rent", folderID: budgets.id)
        let lisbon = try store.create(title: "Lisbon", folderID: trips.id)
        let notes = try store.create(title: "Notes")

        let deletion = SheetActions(store: store).deleteFolder(budgets.id, in: folders)

        #expect(deletion.isFolderDeleted)
        #expect(deletion.deletedSheetIDs == [rent.id])
        #expect(try Set(store.list().sheets.map(\.id)) == [lisbon.id, notes.id])
        #expect(try folders.list().folders.map(\.id) == [trips.id])
    }

    @Test func aFolderStaysWithTheSheetsThatCannotBeDeleted() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let budgets = try folders.create(name: "Budgets")
        let locked = try store.create(title: "Locked", folderID: budgets.id)
        let rent = try store.create(title: "Rent", folderID: budgets.id)
        let file = store.folder.appending(path: "\(locked.id.uuidString).md").path
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: file)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: file) }

        let deletion = SheetActions(store: store).deleteFolder(budgets.id, in: folders)

        #expect(!deletion.isFolderDeleted)
        #expect(deletion.deletedSheetIDs == [rent.id])
        #expect(deletion.failures.count == 1)
        #expect(try store.list().sheets.map(\.folderID) == [budgets.id])
        #expect(try folders.list().folders.map(\.id) == [budgets.id])
    }
}
