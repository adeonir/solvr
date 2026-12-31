import Foundation

/// The folder names the stores share inside one data folder. Each store is initialized with its
/// own primary folder, and the sibling locations derive from the same data-folder root.
enum StoreLayout {
    static let sheets = "Sheets"
    static let recentlyDeleted = "Recently Deleted"
    static let folders = "Folders"
    static let deletedFolders = "Deleted Folders"

    static func sibling(_ name: String, of folder: URL) -> URL {
        folder.deletingLastPathComponent().appending(path: name, directoryHint: .isDirectory)
    }
}
