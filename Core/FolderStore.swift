import Foundation

public struct StoredFolder: Sendable, Identifiable, Equatable {
    public let id: UUID
    public let name: String
    public let created: Date
    public init(id: UUID, name: String, created: Date) {
        self.id = id
        self.name = name
        self.created = created
    }
}

public struct SkippedFolder: Sendable {
    public let url: URL
    public let reason: String
}

public struct FolderList: Sendable {
    public let folders: [StoredFolder]
    public let skipped: [SkippedFolder]
}

public struct FolderStore: Sendable {
    public let folder: URL
    public init(folder: URL) {
        self.folder = folder
    }

    /// The hidden `Deleted Folders` folder next to the live `Folders` folder. `list()` never reads it.
    public var deletedFolder: URL {
        StoreLayout.sibling(StoreLayout.deletedFolders, of: folder)
    }

    public static func isValid(name: String) -> Bool {
        !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public func create(name: String, now: Date = Date()) throws -> StoredFolder {
        guard Self.isValid(name: name) else { throw StoreError.invalidName }
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let id = UUID()
        let file = file(for: id)
        let record = Record(name: name, created: ISO8601DateFormatter.withFractionalSeconds.string(from: now))
        try JSONEncoder().encode(record).write(to: file, options: .atomic)
        return try read(file)
    }

    public func rename(_ id: UUID, name: String) throws -> StoredFolder {
        guard Self.isValid(name: name) else { throw StoreError.invalidName }
        let file = file(for: id)
        let old = try JSONDecoder().decode(Record.self, from: Data(contentsOf: file))
        try JSONEncoder().encode(Record(name: name, created: old.created)).write(to: file, options: .atomic)
        return try read(file)
    }

    public func delete(_ id: UUID) throws {
        try FileManager.default.removeItem(at: file(for: id))
    }

    /// Moves a deleted folder's record from `Folders` to the hidden `Deleted Folders` folder.
    public func hide(_ id: UUID) throws {
        try FileManager.default.createDirectory(at: deletedFolder, withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: file(for: id), to: deletedFile(for: id))
    }

    /// The folders come in alphabetical order.
    public func list() throws -> FolderList {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        var folders: [StoredFolder] = []
        var skipped: [SkippedFolder] = []
        for file in files where file.pathExtension == "json" {
            do { try folders.append(read(file)) }
            catch { skipped.append(SkippedFolder(url: file, reason: String(describing: error))) }
        }
        return FolderList(folders: Self.alphabetical(folders), skipped: skipped)
    }

    public static func alphabetical(_ folders: [StoredFolder]) -> [StoredFolder] {
        folders.sorted { first, second in
            let names = first.name.localizedStandardCompare(second.name)
            if names != .orderedSame {
                return names == .orderedAscending
            }
            return FolderSortOrder.isOlder(first, second)
        }
    }

    private func file(for id: UUID) -> URL {
        folder.appending(path: "\(id.uuidString).json")
    }

    private func deletedFile(for id: UUID) -> URL {
        deletedFolder.appending(path: "\(id.uuidString).json")
    }

    private func read(_ file: URL) throws -> StoredFolder {
        guard let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent) else { throw StoreError.invalidFilename }
        let record = try JSONDecoder().decode(Record.self, from: Data(contentsOf: file))
        guard let created = ISO8601DateFormatter.withFractionalSeconds.date(from: record.created) else { throw StoreError.invalidCreationTime }
        return StoredFolder(id: id, name: record.name, created: created)
    }

    private struct Record: Codable {
        let name: String
        let created: String
    }

    private enum StoreError: Error { case invalidFilename, invalidCreationTime, invalidName }
}
