import Core
import Foundation
import Observation
import OSLog

/// The folders that every main window shows.
@MainActor
@Observable
final class FolderList {
    static let shared = FolderList(
        store: FolderStore(folder: LaunchData.current.folder.appending(path: "Folders", directoryHint: .isDirectory))
    )

    private(set) var folders: [StoredFolder] = []
    private let store: FolderStore
    private let logger = Logger(subsystem: "Solvr", category: "FolderStore")

    private init(store: FolderStore) {
        self.store = store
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

    func create(name: String) {
        do {
            let folder = try store.create(name: name)
            folders = FolderStore.alphabetical(folders + [folder])
        } catch {
            logger.error("Could not create folder: \(error.localizedDescription)")
        }
    }
}
