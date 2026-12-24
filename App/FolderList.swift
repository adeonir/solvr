import Core
import Foundation
import Observation
import OSLog

/// The folders that every main window shows.
@MainActor
@Observable
final class FolderList {
    static let shared = FolderList(
        store: FolderStore(folder: LaunchData.current.folder.appending(path: "Folders", directoryHint: .isDirectory)),
        defaults: LaunchData.current.defaults
    )

    private(set) var folders: [StoredFolder] = []
    /// Closed folders are stored, so a new folder starts open.
    private(set) var closedIDs: Set<UUID>
    private(set) var sortOrder: FolderSortOrder
    /// The manual order of the folders, or nil before the first choice of Manual.
    private var manualPositions: [UUID]?
    private static let closedKey = "closedFolderIDs"
    private static let sortOrderKey = "folderSortOrder"
    private static let manualPositionsKey = "manualFolderPositions"
    private let store: FolderStore
    private let defaults: UserDefaults
    private let logger = Logger(subsystem: "Solvr", category: "FolderStore")

    private init(store: FolderStore, defaults: UserDefaults) {
        self.store = store
        self.defaults = defaults
        closedIDs = Set((defaults.stringArray(forKey: Self.closedKey) ?? []).compactMap(UUID.init(uuidString:)))
        sortOrder = defaults.string(forKey: Self.sortOrderKey).flatMap(FolderSortOrder.init(rawValue:)) ?? .alphabetical
        manualPositions = defaults.stringArray(forKey: Self.manualPositionsKey)?.compactMap(UUID.init(uuidString:))
        do {
            let result = try store.list()
            folders = result.folders
            for skipped in result.skipped {
                logger.error("Skipped \(skipped.url.path): \(skipped.reason)")
            }
        } catch {
            logger.error("Could not list folders: \(error.localizedDescription)")
        }
    }

    func ordered(with sheets: [StoredSheet]) -> [StoredFolder] {
        FolderSorting.folders(folders, sheets: sheets, order: sortOrder, positions: manualPositions)
    }

    func choose(_ order: FolderSortOrder, sheets: [StoredSheet]) {
        if order == .manual {
            storeManualPositions(FolderSorting.manualPositions(leaving: sortOrder, folders, sheets: sheets, positions: manualPositions))
        }
        sortOrder = order
        defaults.set(order.rawValue, forKey: Self.sortOrderKey)
    }

    /// A drag reorders the folders only in the manual sort order.
    func move(_ id: UUID, onto targetID: UUID, sheets: [StoredSheet]) {
        guard sortOrder == .manual else { return }
        // The order on the screen also holds the folders that have no saved position yet.
        storeManualPositions(FolderSorting.positions(moving: id, onto: targetID, in: ordered(with: sheets).map(\.id)))
    }

    private func storeManualPositions(_ positions: [UUID]) {
        manualPositions = positions
        defaults.set(positions.map(\.uuidString), forKey: Self.manualPositionsKey)
    }

    func toggle(_ id: UUID) {
        closedIDs.formSymmetricDifference([id])
        storeClosedIDs()
    }

    func open(_ id: UUID) {
        closedIDs.remove(id)
        storeClosedIDs()
    }

    private func storeClosedIDs() {
        defaults.set(closedIDs.map(\.uuidString), forKey: Self.closedKey)
    }

    func create(name: String) {
        do {
            try folders.append(store.create(name: name))
        } catch {
            logger.error("Could not create folder: \(error.localizedDescription)")
        }
    }

    /// The folder leaves the list only when the deletion took its file.
    func delete(_ id: UUID, with actions: SheetActions) -> FolderDeletion {
        let deletion = actions.deleteFolder(id, in: store)
        for failure in deletion.failures {
            logger.error("Could not delete folder: \(failure.localizedDescription)")
        }
        if deletion.isFolderDeleted {
            folders.removeAll { $0.id == id }
            closedIDs.remove(id)
            storeClosedIDs()
        }
        return deletion
    }

    func rename(_ id: UUID, to name: String) {
        do {
            let renamed = try store.rename(id, name: name)
            folders = folders.map { $0.id == id ? renamed : $0 }
        } catch {
            logger.error("Could not rename folder: \(error.localizedDescription)")
        }
    }
}
