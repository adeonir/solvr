@testable import Core
import Foundation
import Testing

struct RecentlyDeletedFolderTests {
    private let root = FileManager.default.temporaryDirectory
        .appending(path: "RecentlyDeletedFolderTests-\(UUID().uuidString)")
    private var store: SheetStore { SheetStore(folder: root.appending(path: "Sheets")) }
    private var folders: FolderStore { FolderStore(folder: root.appending(path: "Folders")) }
    private let deletionTime = Date(timeIntervalSince1970: 1_700_000_000)

    private func hiddenRecord(_ id: UUID) -> URL {
        folders.deletedFolder.appending(path: "\(id.uuidString).json")
    }

    private func liveRecord(_ id: UUID) -> URL {
        folders.folder.appending(path: "\(id.uuidString).json")
    }

    private func deleteSheetAndHideFolder(_ folder: StoredFolder, _ sheet: StoredSheet, at time: Date) throws {
        try store.moveToRecentlyDeleted(sheet.id, deletedAt: time)
        try folders.hide(folder.id)
    }

    @Test func theFolderListReadsOnlyLiveFoldersAndNotHiddenOnes() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let live = try folders.create(name: "Live")
        let hidden = try folders.create(name: "Hidden")
        try folders.hide(hidden.id)

        let result = try folders.list()

        #expect(result.folders.map(\.id) == [live.id])
        #expect(result.skipped.isEmpty)
        #expect(try FolderStore(folder: root.appending(path: "Folders")).list().folders.map(\.id) == [live.id])
    }

    @Test func recoveringASheetRestoresItsDeletedFolderBeforeReturningTheSheet() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = try folders.create(name: "Budgets")
        let sheet = try store.create(title: "Rent", folderID: folder.id)
        try deleteSheetAndHideFolder(folder, sheet, at: deletionTime)
        #expect(try folders.list().folders.isEmpty)

        let recovered = try store.recover(sheet.id)

        #expect(recovered.folderID == folder.id)
        #expect(recovered.deletedAt == nil)
        #expect(try store.list().sheets.map(\.id) == [sheet.id])
        #expect(try store.listRecentlyDeleted().sheets.isEmpty)
        let liveFolders = try folders.list().folders
        #expect(liveFolders.map(\.id) == [folder.id])
        #expect(FileManager.default.fileExists(atPath: liveRecord(folder.id).path))
        #expect(!FileManager.default.fileExists(atPath: hiddenRecord(folder.id).path))
        let activeSheets = try store.list().sheets
        #expect(SheetActions.sheets(activeSheets, in: folder.id, of: liveFolders).map(\.id) == [sheet.id])
    }

    @Test func aFailedSheetMoveDuringRecoveryReturnsTheFolderToHiddenStorage() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = try folders.create(name: "Budgets")
        let sheet = try store.create(title: "Rent", folderID: folder.id)
        try deleteSheetAndHideFolder(folder, sheet, at: deletionTime)
        let deletedFile = store.deletedFolder.appending(path: "\(sheet.id.uuidString).md")
        let before = try Data(contentsOf: deletedFile)
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: deletedFile.path)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: deletedFile.path) }

        #expect(throws: (any Error).self) { try store.recover(sheet.id) }

        #expect(try Data(contentsOf: deletedFile) == before)
        #expect(try store.listRecentlyDeleted().sheets.map(\.id) == [sheet.id])
        #expect(try store.list().sheets.isEmpty)
        #expect(!FileManager.default.fileExists(
            atPath: store.folder.appending(path: "\(sheet.id.uuidString).md").path
        ))
        #expect(try folders.list().folders.isEmpty)
        #expect(FileManager.default.fileExists(atPath: hiddenRecord(folder.id).path))
        #expect(!FileManager.default.fileExists(atPath: liveRecord(folder.id).path))
    }

    @Test func anUnmovableHiddenFolderRecordStopsRecoveryWithTheSheetStillDeleted() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = try folders.create(name: "Budgets")
        let sheet = try store.create(title: "Rent", folderID: folder.id)
        try deleteSheetAndHideFolder(folder, sheet, at: deletionTime)
        let record = hiddenRecord(folder.id)
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: record.path)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: record.path) }

        #expect(throws: (any Error).self) { try store.recover(sheet.id) }

        #expect(try store.listRecentlyDeleted().sheets.map(\.id) == [sheet.id])
        #expect(try store.list().sheets.isEmpty)
        #expect(try folders.list().folders.isEmpty)
        #expect(FileManager.default.fileExists(atPath: record.path))
        #expect(!FileManager.default.fileExists(atPath: liveRecord(folder.id).path))
    }

    @Test func aSheetWithNoFolderRecordReturnsWithItsFolderIDAndBelongsToNoFolder() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let missingFolderID = UUID()
        let sheet = try store.create(title: "Orphan", folderID: missingFolderID)
        try store.moveToRecentlyDeleted(sheet.id, deletedAt: deletionTime)

        let recovered = try store.recover(sheet.id)

        #expect(recovered.folderID == missingFolderID)
        #expect(try store.list().sheets.map(\.id) == [sheet.id])
        #expect(try folders.list().folders.isEmpty)
        #expect(SheetActions.folderID(of: recovered, in: []) == nil)
        #expect(SheetActions.sheets([recovered], in: nil, of: []).map(\.id) == [sheet.id])
    }

    @Test func permanentRemovalKeepsTheHiddenFolderWhileAnotherDeletedSheetReferencesIt() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = try folders.create(name: "Budgets")
        let first = try store.create(title: "Rent", folderID: folder.id)
        let second = try store.create(title: "Food", folderID: folder.id)
        try store.moveToRecentlyDeleted(first.id, deletedAt: Date(timeIntervalSince1970: 1000))
        try store.moveToRecentlyDeleted(second.id, deletedAt: Date(timeIntervalSince1970: 2000))
        try folders.hide(folder.id)

        try store.removePermanently(first.id)

        #expect(FileManager.default.fileExists(atPath: hiddenRecord(folder.id).path))
        #expect(try store.listRecentlyDeleted().sheets.map(\.id) == [second.id])
        #expect(try folders.list().folders.isEmpty)
    }

    @Test func permanentRemovalRemovesTheHiddenFolderAfterTheLastReferencingSheetExpires() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = try folders.create(name: "Budgets")
        let first = try store.create(title: "Rent", folderID: folder.id)
        let second = try store.create(title: "Food", folderID: folder.id)
        let firstTime = Date(timeIntervalSince1970: 1000)
        let secondTime = Date(timeIntervalSince1970: 2000)
        try store.moveToRecentlyDeleted(first.id, deletedAt: firstTime)
        try store.moveToRecentlyDeleted(second.id, deletedAt: secondTime)
        try folders.hide(folder.id)

        // The expiry sweep removes the first sheet once it reaches the deadline.
        let firstDeadline = firstTime.addingTimeInterval(RecentlyDeletedRetention.duration)
        #expect(RecentlyDeletedRetention.isExpired(deletedAt: firstTime, now: firstDeadline))
        try store.removePermanently(first.id)
        #expect(FileManager.default.fileExists(atPath: hiddenRecord(folder.id).path))

        // The last sheet expires at its own deadline; the sweep then removes it the same way.
        let secondDeadline = secondTime.addingTimeInterval(RecentlyDeletedRetention.duration)
        let remaining = try store.listRecentlyDeleted().sheets
        #expect(remaining.allSatisfy { $0.isExpired(now: secondDeadline) })
        try store.removePermanently(second.id)

        #expect(try store.listRecentlyDeleted().sheets.isEmpty)
        #expect(try folders.list().folders.isEmpty)
        #expect(!FileManager.default.fileExists(atPath: hiddenRecord(folder.id).path))
    }

    @Test func aHiddenFolderRecordThatCannotBeRemovedKeepsTheSheetDeleted() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = try folders.create(name: "Budgets")
        let sheet = try store.create(title: "Rent", folderID: folder.id)
        try deleteSheetAndHideFolder(folder, sheet, at: deletionTime)
        let record = hiddenRecord(folder.id)
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: record.path)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: record.path) }

        #expect(throws: (any Error).self) { try store.removePermanently(sheet.id) }

        #expect(try store.listRecentlyDeleted().sheets.map(\.id) == [sheet.id])
        #expect(FileManager.default.fileExists(atPath: record.path))
    }

    @Test func aSheetThatCannotBeRemovedKeepsItsHiddenFolderRecord() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let folder = try folders.create(name: "Budgets")
        let sheet = try store.create(title: "Rent", folderID: folder.id)
        try deleteSheetAndHideFolder(folder, sheet, at: deletionTime)
        let record = try Data(contentsOf: hiddenRecord(folder.id))
        let deletedFile = store.deletedFolder.appending(path: "\(sheet.id.uuidString).md")
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: deletedFile.path)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: deletedFile.path) }

        #expect(throws: (any Error).self) { try store.removePermanently(sheet.id) }

        #expect(try store.listRecentlyDeleted().sheets.map(\.id) == [sheet.id])
        #expect(try Data(contentsOf: hiddenRecord(folder.id)) == record)
    }

    @Test func permanentRemovalKeepsTheHiddenFolderWhenALiveFolderHasTheSameID() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let folderID = UUID()
        let record = """
        {"name":"Budgets","created":"2026-01-01T00:00:00.000Z"}
        """
        try FileManager.default.createDirectory(at: folders.deletedFolder, withIntermediateDirectories: true)
        try record.write(to: hiddenRecord(folderID), atomically: true, encoding: .utf8)
        try FileManager.default.createDirectory(at: folders.folder, withIntermediateDirectories: true)
        try record.write(to: liveRecord(folderID), atomically: true, encoding: .utf8)
        let sheet = try store.create(title: "Rent", folderID: folderID)
        try store.moveToRecentlyDeleted(sheet.id, deletedAt: deletionTime)

        try store.removePermanently(sheet.id)

        #expect(FileManager.default.fileExists(atPath: hiddenRecord(folderID).path))
        #expect(FileManager.default.fileExists(atPath: liveRecord(folderID).path))
        #expect(try store.listRecentlyDeleted().sheets.isEmpty)
    }
}
