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
    private static let closedKey = "closedFolderIDs"
    private let store: FolderStore
    private let defaults: UserDefaults
    private let logger = Logger(subsystem: "Solvr", category: "FolderStore")

    private init(store: FolderStore, defaults: UserDefaults) {
        self.store = store
        self.defaults = defaults
        closedIDs = Set((defaults.stringArray(forKey: Self.closedKey) ?? []).compactMap(UUID.init(uuidString:)))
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
            let folder = try store.create(name: name)
            folders = FolderStore.alphabetical(folders + [folder])
        } catch {
            logger.error("Could not create folder: \(error.localizedDescription)")
        }
    }

    func rename(_ id: UUID, to name: String) {
        do {
            let renamed = try store.rename(id, name: name)
            folders = FolderStore.alphabetical(folders.map { $0.id == id ? renamed : $0 })
        } catch {
            logger.error("Could not rename folder: \(error.localizedDescription)")
        }
    }
}
