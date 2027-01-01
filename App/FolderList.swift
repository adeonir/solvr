import Core
import Foundation
import Observation
import OSLog

@MainActor
@Observable
final class FolderList {
    static let shared = FolderList(
        store: FolderStore(folder: LaunchData.current.folder.appending(path: "Folders", directoryHint: .isDirectory)),
        defaults: LaunchData.current.defaults,
        telemetry: SolvrApplicationDelegate.telemetry
    )

    private(set) var folders: [StoredFolder] = []
    private(set) var closedIDs: Set<UUID>
    private(set) var sortOrder: FolderSortOrder
    private var manualPositions: [UUID]?
    private static let closedKey = "closedFolderIDs"
    private static let sortOrderKey = "folderSortOrder"
    private static let manualPositionsKey = "manualFolderPositions"
    private let store: FolderStore
    private let defaults: UserDefaults
    private let telemetry: TelemetryRecorder?
    private let logger = Logger(subsystem: "Solvr", category: "FolderStore")

    init(store: FolderStore, defaults: UserDefaults, telemetry: TelemetryRecorder? = nil) {
        self.store = store
        self.defaults = defaults
        self.telemetry = telemetry
        closedIDs = Set((defaults.stringArray(forKey: Self.closedKey) ?? []).compactMap(UUID.init(uuidString:)))
        sortOrder = defaults.string(forKey: Self.sortOrderKey).flatMap(FolderSortOrder.init(rawValue:)) ?? .alphabetical
        manualPositions = defaults.stringArray(forKey: Self.manualPositionsKey)?.compactMap(UUID.init(uuidString:))
        reload()
    }

    /// Re-reads the live folder records after an operation outside this list restores one.
    func reload() {
        do {
            let result = try store.list()
            folders = result.folders
            for skipped in result.skipped {
                logger.error("Skipped \(skipped.url.path): \(skipped.reason)")
                telemetry?.recordFailure(of: .readFolder, category: .unreadableFile)
            }
        } catch {
            logger.error("Could not list folders: \(error.localizedDescription)")
            telemetry?.recordFailure(of: .listFolders, error: error)
        }
    }

    func ordered(with sheets: [StoredSheet]) -> [StoredFolder] {
        FolderSortOrder.folders(folders, sheets: sheets, order: sortOrder, positions: manualPositions)
    }

    func choose(_ order: FolderSortOrder, sheets: [StoredSheet]) {
        if order == .manual {
            storeManualPositions(FolderSortOrder.manualPositions(leaving: sortOrder, folders, sheets: sheets, positions: manualPositions))
        }
        guard order != sortOrder else { return }
        sortOrder = order
        defaults.set(order.rawValue, forKey: Self.sortOrderKey)
        telemetry?.record(.changeSortOrder)
    }

    func move(_ id: UUID, onto targetID: UUID, sheets: [StoredSheet]) {
        guard sortOrder == .manual else { return }
        storeManualPositions(FolderSortOrder.positions(moving: id, onto: targetID, in: ordered(with: sheets).map(\.id)))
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

    func restoreClosed(_ ids: Set<UUID>) {
        closedIDs = ids
        storeClosedIDs()
    }

    private func storeClosedIDs() {
        defaults.set(closedIDs.map(\.uuidString), forKey: Self.closedKey)
    }

    func create(name: String) {
        do {
            try folders.append(store.create(name: name))
            telemetry?.record(.createFolder)
        } catch {
            logger.error("Could not create folder: \(error.localizedDescription)")
            if FolderStore.isValid(name: name) {
                telemetry?.recordFailure(of: .createFolder, error: error)
            }
        }
    }

    func delete(_ id: UUID, with actions: SheetActions, deletedAt: Date) -> FolderDeletion {
        let deletion = actions.deleteFolder(id, in: store, deletedAt: deletedAt)
        for failure in deletion.failures {
            logger.error("Could not delete folder: \(failure.localizedDescription)")
        }
        if let failure = deletion.failures.first {
            telemetry?.recordFailure(of: .deleteFolder, error: failure)
        }
        if deletion.isFolderDeleted {
            folders.removeAll { $0.id == id }
            closedIDs.remove(id)
            storeClosedIDs()
            telemetry?.record(.deleteFolder)
        }
        return deletion
    }

    func rename(_ id: UUID, to name: String) {
        do {
            let renamed = try store.rename(id, name: name)
            folders = folders.map { $0.id == id ? renamed : $0 }
        } catch {
            logger.error("Could not rename folder: \(error.localizedDescription)")
            if FolderStore.isValid(name: name) {
                telemetry?.recordFailure(of: .renameFolder, error: error)
            }
        }
    }
}
