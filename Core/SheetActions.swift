import Foundation

public struct FolderDeletion {
    public let deletedSheetIDs: Set<UUID>
    public let failures: [any Error]
    public let isFolderDeleted: Bool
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

    /// The sheets come from disk, so a change made in another window counts.
    /// The folder stays while one of its sheets stays.
    public func deleteFolder(_ id: UUID, in folders: FolderStore) -> FolderDeletion {
        var deletedSheetIDs: Set<UUID> = []
        var failures: [any Error] = []
        do {
            for sheet in try store.list().sheets where sheet.folderID == id {
                do {
                    try store.delete(sheet.id)
                    deletedSheetIDs.insert(sheet.id)
                } catch {
                    failures.append(error)
                }
            }
            if failures.isEmpty {
                try folders.delete(id)
            }
        } catch {
            failures.append(error)
        }
        return FolderDeletion(deletedSheetIDs: deletedSheetIDs, failures: failures, isFolderDeleted: failures.isEmpty)
    }

    /// The folder that holds the sheet. A folder ID with no matching folder counts as no folder.
    public static func folderID(of sheet: StoredSheet, in folders: [StoredFolder]) -> UUID? {
        folders.contains { $0.id == sheet.folderID } ? sheet.folderID : nil
    }

    /// The sheets of one folder, or of no folder, in the order they have in `sheets`.
    public static func sheets(_ sheets: [StoredSheet], in folderID: UUID?, of folders: [StoredFolder]) -> [StoredSheet] {
        sheets.filter { Self.folderID(of: $0, in: folders) == folderID }
    }

    private enum SheetActionError: Error { case missingSheet }
}
