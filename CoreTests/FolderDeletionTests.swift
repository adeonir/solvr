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

    private let deletionTime = Date(timeIntervalSince1970: 1_700_000_000)

    @Test func deletingAFolderMovesItsSheetsToRecentlyDeletedAndHidesItsRecord() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let budgets = try folders.create(name: "Budgets")
        let trips = try folders.create(name: "Trips")
        let rent = try store.create(title: "Rent", folderID: budgets.id)
        let lisbon = try store.create(title: "Lisbon", folderID: trips.id)
        let notes = try store.create(title: "Notes")

        let deletion = SheetActions(store: store).deleteFolder(budgets.id, in: folders, deletedAt: deletionTime)

        #expect(deletion.isFolderDeleted)
        #expect(deletion.deletedSheetIDs == [rent.id])
        #expect(try Set(store.list().sheets.map(\.id)) == [lisbon.id, notes.id])
        let deleted = try store.listRecentlyDeleted().sheets
        #expect(deleted.map(\.id) == [rent.id])
        #expect(deleted.first?.folderID == budgets.id)
        #expect(deleted.first?.deletedAt == deletionTime)
        #expect(try folders.list().folders.map(\.id) == [trips.id])
        #expect(FileManager.default.fileExists(
            atPath: folders.deletedFolder.appending(path: "\(budgets.id.uuidString).json").path
        ))
        #expect(!FileManager.default.fileExists(
            atPath: folders.folder.appending(path: "\(budgets.id.uuidString).json").path
        ))
        #expect(try store.list().sheets.first { $0.id == lisbon.id }?.folderID == trips.id)
    }

    @Test func deletingAnEmptyFolderRemovesItsRecordDirectlyWithoutHidingIt() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let empty = try folders.create(name: "Empty")
        let other = try folders.create(name: "Other")

        let deletion = SheetActions(store: store).deleteFolder(empty.id, in: folders, deletedAt: deletionTime)

        #expect(deletion.isFolderDeleted)
        #expect(deletion.deletedSheetIDs.isEmpty)
        #expect(deletion.failures.isEmpty)
        #expect(try folders.list().folders.map(\.id) == [other.id])
        #expect(!FileManager.default.fileExists(
            atPath: folders.folder.appending(path: "\(empty.id.uuidString).json").path
        ))
        #expect(!FileManager.default.fileExists(
            atPath: folders.deletedFolder.appending(path: "\(empty.id.uuidString).json").path
        ))
    }

    @Test func deletingAFolderWhoseSheetsWereDeletedBeforeKeepsItsRecordForRecovery() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let trips = try folders.create(name: "Trips")
        let lisbon = try store.create(title: "Lisbon", folderID: trips.id)
        try store.moveToRecentlyDeleted(lisbon.id, deletedAt: deletionTime)

        let deletion = SheetActions(store: store).deleteFolder(trips.id, in: folders, deletedAt: deletionTime)

        #expect(deletion.isFolderDeleted)
        #expect(try folders.list().folders.isEmpty)
        try store.recover(lisbon.id)
        #expect(try folders.list().folders == [trips])
        #expect(try store.list().sheets.first?.folderID == trips.id)
    }

    @Test func aFolderStaysWithTheSheetsThatFailToMoveWhileMovedSheetsStayDeleted() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let budgets = try folders.create(name: "Budgets")
        let trips = try folders.create(name: "Trips")
        let locked = try store.create(title: "Locked", folderID: budgets.id)
        let rent = try store.create(title: "Rent", folderID: budgets.id)
        let lisbon = try store.create(title: "Lisbon", folderID: trips.id)
        let notes = try store.create(title: "Notes")
        let file = store.folder.appending(path: "\(locked.id.uuidString).md").path
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: file)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: file) }

        let deletion = SheetActions(store: store).deleteFolder(budgets.id, in: folders, deletedAt: deletionTime)

        #expect(!deletion.isFolderDeleted)
        #expect(deletion.deletedSheetIDs == [rent.id])
        #expect(deletion.failures.count == 1)
        let active = try store.list().sheets
        #expect(Set(active.map(\.id)) == [locked.id, lisbon.id, notes.id])
        #expect(active.first { $0.id == locked.id }?.folderID == budgets.id)
        #expect(active.first { $0.id == lisbon.id }?.folderID == trips.id)
        #expect(active.first { $0.id == notes.id }?.folderID == nil)
        let deleted = try store.listRecentlyDeleted().sheets
        #expect(deleted.map(\.id) == [rent.id])
        #expect(deleted.first?.folderID == budgets.id)
        #expect(try folders.list().folders.map(\.id) == [budgets.id, trips.id])
        #expect(FileManager.default.fileExists(
            atPath: folders.folder.appending(path: "\(trips.id.uuidString).json").path
        ))
        #expect(!FileManager.default.fileExists(
            atPath: folders.deletedFolder.appending(path: "\(budgets.id.uuidString).json").path
        ))
    }

    @Test func aFolderWhoseRecordCannotHideStaysActiveAndReportsTheFailureAfterItsSheetsMove() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let budgets = try folders.create(name: "Budgets")
        let rent = try store.create(title: "Rent", folderID: budgets.id)
        // A file in place of the hidden folder directory makes the record move fail.
        try Data().write(to: folders.deletedFolder)

        let deletion = SheetActions(store: store).deleteFolder(budgets.id, in: folders, deletedAt: deletionTime)

        #expect(!deletion.isFolderDeleted)
        #expect(deletion.deletedSheetIDs == [rent.id])
        #expect(deletion.failures.count == 1)
        #expect(try folders.list().folders.map(\.id) == [budgets.id])
        #expect(FileManager.default.fileExists(
            atPath: folders.folder.appending(path: "\(budgets.id.uuidString).json").path
        ))
        #expect(try store.list().sheets.isEmpty)
        let deleted = try store.listRecentlyDeleted().sheets
        #expect(deleted.map(\.id) == [rent.id])
        #expect(deleted.first?.folderID == budgets.id)
    }
}
