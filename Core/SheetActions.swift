import Foundation

public struct FolderDeletion {
    public let deletedSheetIDs: Set<UUID>
    public let failures: [any Error]
    public var isFolderDeleted: Bool { failures.isEmpty }
}

public struct SheetActions {
    private let store: SheetStore
    public init(store: SheetStore) {
        self.store = store
    }

    public func rename(_ id: UUID, title: String, sheets: [StoredSheet]) throws -> [StoredSheet] {
        try store.rename(id, title: title)
        let renamed = try store.list().sheets.first { $0.id == id }
        guard let renamed, let index = sheets.firstIndex(where: { $0.id == id }) else { return sheets }
        var result = sheets
        let current = result.remove(at: index)
        result.insert(renamed.changing(text: current.text), at: 0)
        return result
    }

    public func duplicate(_ id: UUID, sheets: [StoredSheet], selectedID _: UUID?) throws -> (sheets: [StoredSheet], copy: StoredSheet) {
        guard let source = sheets.first(where: { $0.id == id }) else { throw SheetActionError.missingSheet }
        let copy = try store.duplicate(id: id, text: source.text)
        return ([copy] + sheets, copy)
    }

    public func move(_ id: UUID, to folderID: UUID?, sheets: [StoredSheet]) throws -> [StoredSheet] {
        try store.move(id, to: folderID)
        return sheets.map { $0.id == id ? $0.moving(to: folderID) : $0 }
    }

    /// Deletes a folder by moving its sheets to Recently Deleted. Once every sheet moves, the
    /// folder record is hidden while a deleted sheet has its folder ID, and removed otherwise. A failure
    /// to move the record after the sheets move is returned while the moved sheets stay deleted.
    public func deleteFolder(_ id: UUID, in folders: FolderStore, deletedAt: Date = Date()) -> FolderDeletion {
        let folderSheets: [StoredSheet]
        do {
            folderSheets = try store.list().sheets.filter { $0.folderID == id }
        } catch {
            return FolderDeletion(deletedSheetIDs: [], failures: [error])
        }

        var deletedSheetIDs: Set<UUID> = []
        var failures: [any Error] = []
        for sheet in folderSheets {
            do {
                try store.moveToRecentlyDeleted(sheet.id, deletedAt: deletedAt)
                deletedSheetIDs.insert(sheet.id)
            } catch {
                failures.append(error)
            }
        }

        guard failures.isEmpty else {
            return FolderDeletion(deletedSheetIDs: deletedSheetIDs, failures: failures)
        }

        do {
            if try store.listRecentlyDeleted().sheets.contains(where: { $0.folderID == id }) {
                try folders.hide(id)
            } else {
                try folders.delete(id)
            }
        } catch {
            failures.append(error)
        }
        return FolderDeletion(deletedSheetIDs: deletedSheetIDs, failures: failures)
    }

    /// The folder that holds the sheet. A folder ID with no matching folder counts as no folder.
    public static func folderID(of sheet: StoredSheet, in folders: [StoredFolder]) -> UUID? {
        folders.contains { $0.id == sheet.folderID } ? sheet.folderID : nil
    }

    /// The sheets of one folder, or of no folder, in the order they have in `sheets`.
    public static func sheets(_ sheets: [StoredSheet], in folderID: UUID?, of folders: [StoredFolder]) -> [StoredSheet] {
        sheets.filter { Self.folderID(of: $0, in: folders) == folderID }
    }

    /// The sheet to open after the open sheet `id` is deleted: the one that takes its place in its folder,
    /// or the most recently edited one when the folder has no other sheet.
    public static func sheetToOpen(afterDeleting id: UUID, from sheets: [StoredSheet], of folders: [StoredFolder]) -> UUID? {
        guard let deleted = sheets.first(where: { $0.id == id }) else { return nil }
        let siblings = Self.sheets(sheets, in: folderID(of: deleted, in: folders), of: folders)
        let index = siblings.firstIndex { $0.id == id } ?? 0
        let remaining = siblings.filter { $0.id != id }
        guard remaining.isEmpty else { return remaining[min(index, remaining.count - 1)].id }
        return sheets.filter { $0.id != id }.max { $0.updated < $1.updated }?.id
    }

    private enum SheetActionError: Error { case missingSheet }
}
