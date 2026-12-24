import Foundation

public enum FolderSortOrder: String, CaseIterable, Sendable {
    case alphabetical, lastEdited, manual
}

public enum FolderSorting {
    public static func folders(
        _ folders: [StoredFolder],
        sheets: [StoredSheet],
        order: FolderSortOrder,
        positions: [UUID]?
    ) -> [StoredFolder] {
        switch order {
        case .alphabetical:
            return FolderStore.alphabetical(folders)
        case .lastEdited:
            let edits = Dictionary(
                sheets.compactMap { sheet in sheet.folderID.map { ($0, sheet.updated) } },
                uniquingKeysWith: max
            )
            return folders.sorted { first, second in
                let firstEdit = edits[first.id] ?? first.created
                let secondEdit = edits[second.id] ?? second.created
                return firstEdit == secondEdit ? isOlder(first, second) : firstEdit > secondEdit
            }
        case .manual:
            let ranks = Dictionary((positions ?? []).enumerated().map { ($1, $0) }, uniquingKeysWith: min)
            let unplaced = folders.filter { ranks[$0.id] == nil }.sorted { isOlder($1, $0) }
            let placed = folders.filter { ranks[$0.id] != nil }.sorted { ranks[$0.id, default: 0] < ranks[$1.id, default: 0] }
            return unplaced + placed
        }
    }

    /// The positions to use for the manual sort order when the user chooses it: the saved ones,
    /// or the order on the screen when none were ever saved.
    public static func manualPositions(
        leaving order: FolderSortOrder,
        _ folders: [StoredFolder],
        sheets: [StoredSheet],
        positions: [UUID]?
    ) -> [UUID] {
        positions ?? self.folders(folders, sheets: sheets, order: order, positions: nil).map(\.id)
    }

    /// The positions after a drag: the dragged folder takes the place of the folder it is
    /// dropped on, so it lands before a folder above it and after a folder below it.
    public static func positions(moving id: UUID, onto targetID: UUID, in positions: [UUID]) -> [UUID] {
        guard let source = positions.firstIndex(of: id), let target = positions.firstIndex(of: targetID) else { return positions }
        var moved = positions
        moved.insert(moved.remove(at: source), at: target)
        return moved
    }

    static func isOlder(_ first: StoredFolder, _ second: StoredFolder) -> Bool {
        if first.created != second.created {
            return first.created < second.created
        }
        return first.id.uuidString < second.id.uuidString
    }
}
