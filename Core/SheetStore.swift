import Foundation

public struct StoredSheet: Sendable, Identifiable, Equatable {
    public private(set) var id: UUID
    public private(set) var title: String
    public private(set) var created: Date
    public private(set) var updated: Date
    public private(set) var text: String
    public private(set) var folderID: UUID?
    public private(set) var deletedAt: Date?
    public init(
        id: UUID,
        title: String,
        created: Date,
        updated: Date,
        text: String,
        folderID: UUID? = nil,
        deletedAt: Date? = nil
    ) {
        self.id = id
        self.title = title
        self.created = created
        self.updated = updated
        self.text = text
        self.folderID = folderID
        self.deletedAt = deletedAt
    }

    /// A nil folder ID takes the sheet out of its folder.
    public func moving(to folderID: UUID?) -> StoredSheet {
        var sheet = self
        sheet.folderID = folderID
        return sheet
    }

    /// The copy stored in Recently Deleted, carrying the supplied deletion time.
    public func recordingDeletion(at deletedAt: Date) -> StoredSheet {
        var sheet = self
        sheet.deletedAt = deletedAt
        return sheet
    }

    /// The active-sheet copy after recovery removes the deletion time.
    public func clearingDeletionTime() -> StoredSheet {
        var sheet = self
        sheet.deletedAt = nil
        return sheet
    }

    /// The order of the active sheets: the most recently edited one first.
    public static func isEditedLater(_ first: StoredSheet, _ second: StoredSheet) -> Bool {
        first.updated == second.updated ? first.id.uuidString < second.id.uuidString : first.updated > second.updated
    }

    /// The order of Recently Deleted: the most recently deleted sheet first.
    public static func isDeletedLater(_ first: StoredSheet, _ second: StoredSheet) -> Bool {
        let firstTime = first.deletedAt ?? .distantPast
        let secondTime = second.deletedAt ?? .distantPast
        return firstTime == secondTime ? first.id.uuidString < second.id.uuidString : firstTime > secondTime
    }

    public func isExpired(now: Date) -> Bool {
        guard let deletedAt else { return false }
        return RecentlyDeletedRetention.isExpired(deletedAt: deletedAt, now: now)
    }

    public func changing(
        id: UUID? = nil,
        title: String? = nil,
        created: Date? = nil,
        updated: Date? = nil,
        text: String? = nil
    ) -> StoredSheet {
        var sheet = self
        sheet.id = id ?? sheet.id
        sheet.title = title ?? sheet.title
        sheet.created = created ?? sheet.created
        sheet.updated = updated ?? sheet.updated
        sheet.text = text ?? sheet.text
        return sheet
    }
}

public struct SkippedSheet: Sendable {
    public let url: URL
    public let reason: String
}

public struct SheetList: Sendable {
    public let sheets: [StoredSheet]
    public let skipped: [SkippedSheet]
}

public struct SheetStore: Sendable {
    public let folder: URL
    public init(folder: URL) {
        self.folder = folder
    }

    /// The Recently Deleted folder next to the active `Sheets` folder.
    public var deletedFolder: URL {
        StoreLayout.sibling(StoreLayout.recentlyDeleted, of: folder)
    }

    /// The live `Folders` folder that shares the data root with `Sheets`.
    private var foldersFolder: URL {
        StoreLayout.sibling(StoreLayout.folders, of: folder)
    }

    /// The hidden `Deleted Folders` folder that shares the data root with `Sheets`.
    private var hiddenFoldersFolder: URL {
        StoreLayout.sibling(StoreLayout.deletedFolders, of: folder)
    }

    /// Moves a sheet from `Sheets` to `Recently Deleted`, recording the supplied deletion time.
    /// The destination is written before the source is removed, and a failed move leaves no copy
    /// in the destination and the source file unchanged.
    public func moveToRecentlyDeleted(_ id: UUID, deletedAt: Date) throws {
        let source = file(for: id)
        let sheet = try read(source).recordingDeletion(at: deletedAt)
        try transfer(sheet, from: source, to: sheetFile(for: id, in: deletedFolder), in: deletedFolder)
    }

    /// Moves a deleted sheet back to `Sheets` and removes its deletion time. When its folder was
    /// deleted, the hidden folder record returns to `Folders` before the sheet moves and goes
    /// back to hidden storage if the sheet move fails.
    @discardableResult
    public func recover(_ id: UUID) throws -> StoredSheet {
        let source = sheetFile(for: id, in: deletedFolder)
        let sheet = try readDeleted(source)
        let restoredFolder = try restoreFolderRecordIfNeeded(for: sheet.folderID)
        let recovered = sheet.clearingDeletionTime()
        do {
            try transfer(recovered, from: source, to: file(for: id), in: folder)
        } catch {
            if restoredFolder, let folderID = sheet.folderID {
                try? FileManager.default.moveItem(
                    at: folderRecord(folderID, in: foldersFolder),
                    to: folderRecord(folderID, in: hiddenFoldersFolder)
                )
            }
            throw error
        }
        return recovered
    }

    /// Deletes a sheet from `Recently Deleted` and removes its hidden folder record once no
    /// remaining deleted sheet and no live folder use that folder ID.
    public func removePermanently(_ id: UUID) throws {
        let source = sheetFile(for: id, in: deletedFolder)
        let sheet = try readDeleted(source)
        // The record goes first and comes back if the sheet stays, so a failure changes nothing.
        let record = try unreferencedHiddenRecord(leftBy: sheet)
        let contents = try record.map { try Data(contentsOf: $0) }
        if let record {
            try FileManager.default.removeItem(at: record)
        }
        do {
            try FileManager.default.removeItem(at: source)
        } catch {
            if let record, let contents {
                try? contents.write(to: record, options: .atomic)
            }
            throw error
        }
    }

    public func listRecentlyDeleted() throws -> SheetList {
        try FileManager.default.createDirectory(at: deletedFolder, withIntermediateDirectories: true)
        let files = try FileManager.default.contentsOfDirectory(at: deletedFolder, includingPropertiesForKeys: nil)
        var sheets: [StoredSheet] = []
        var skipped: [SkippedSheet] = []
        for file in files where file.pathExtension == "md" {
            do {
                let sheet = try read(file)
                guard sheet.deletedAt != nil else { throw StoreError.missingDeletionTime }
                sheets.append(sheet)
            } catch {
                skipped.append(SkippedSheet(url: file, reason: String(describing: error)))
            }
        }
        sheets.sort(by: StoredSheet.isDeletedLater)
        return SheetList(sheets: sheets, skipped: skipped)
    }

    public func create(title: String, folderID: UUID? = nil, now: Date = Date()) throws -> StoredSheet {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let sheet = StoredSheet(id: UUID(), title: title, created: now, updated: now, text: "", folderID: folderID)
        try save(sheet)
        return sheet
    }

    public func write(_ id: UUID, text: String, now: Date = Date()) throws {
        let sheet = try read(file(for: id))
        try save(sheet.changing(updated: now, text: text))
    }

    public func rename(_ id: UUID, title: String, now: Date = Date()) throws {
        guard !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { throw StoreError.invalidTitle }
        let sheet = try read(file(for: id))
        try save(sheet.changing(title: title, updated: now))
    }

    public func move(_ id: UUID, to folderID: UUID?) throws {
        let sheet = try read(file(for: id))
        try save(sheet.moving(to: folderID))
    }

    public func duplicate(id: UUID, text: String? = nil, now: Date = Date()) throws -> StoredSheet {
        let source = try read(file(for: id))
        let copy = source.changing(id: UUID(), created: now, updated: now, text: text)
        try save(copy)
        return copy
    }

    public func list() throws -> SheetList {
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        var sheets: [StoredSheet] = []
        var skipped: [SkippedSheet] = []
        for file in files where file.pathExtension == "md" {
            do { try sheets.append(read(file)) }
            catch { skipped.append(SkippedSheet(url: file, reason: String(describing: error))) }
        }
        sheets.sort(by: StoredSheet.isEditedLater)
        return SheetList(sheets: sheets, skipped: skipped)
    }

    private func file(for id: UUID) -> URL {
        sheetFile(for: id, in: folder)
    }

    private func sheetFile(for id: UUID, in directory: URL) -> URL {
        directory.appending(path: "\(id.uuidString).md")
    }

    private func folderRecord(_ id: UUID, in directory: URL) -> URL {
        directory.appending(path: "\(id.uuidString).json")
    }

    private func save(_ sheet: StoredSheet) throws {
        try persist(sheet, in: folder)
    }

    private func persist(_ sheet: StoredSheet, in directory: URL) throws {
        let title = try String(decoding: JSONEncoder().encode(sheet.title), as: UTF8.self)
        let formatter = ISO8601DateFormatter.withFractionalSeconds
        var lines = [
            "title: \(title)",
            "created: \(formatter.string(from: sheet.created))",
            "updated: \(formatter.string(from: sheet.updated))"
        ]
        if let deletedAt = sheet.deletedAt {
            lines.append("deleted: \(formatter.string(from: deletedAt))")
        }
        if let folderID = sheet.folderID {
            lines.append("folder: \(folderID.uuidString)")
        }
        let content = "---\n" + lines.joined(separator: "\n") + "\n---\n" + sheet.text
        try content.write(to: sheetFile(for: sheet.id, in: directory), atomically: true, encoding: .utf8)
    }

    /// Writes the sheet at the destination and removes the source. When the source removal fails,
    /// the destination copy is removed so the sheet never exists in both lists.
    private func transfer(_ sheet: StoredSheet, from source: URL, to destination: URL, in directory: URL) throws {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let destinationExisted = FileManager.default.fileExists(atPath: destination.path)
        do {
            try persist(sheet, in: directory)
            try FileManager.default.removeItem(at: source)
        } catch {
            if !destinationExisted {
                try? FileManager.default.removeItem(at: destination)
            }
            throw error
        }
    }

    /// Moves a matching hidden folder record back to `Folders` before the sheet moves. A live
    /// folder or no record in either place leaves nothing to restore. The result is true only when
    /// this call moved a hidden record, so a failed sheet move can return it to hidden storage.
    private func restoreFolderRecordIfNeeded(for folderID: UUID?) throws -> Bool {
        guard let folderID else { return false }
        let live = folderRecord(folderID, in: foldersFolder)
        let hidden = folderRecord(folderID, in: hiddenFoldersFolder)
        if FileManager.default.fileExists(atPath: live.path) { return false }
        guard FileManager.default.fileExists(atPath: hidden.path) else { return false }
        try FileManager.default.createDirectory(at: foldersFolder, withIntermediateDirectories: true)
        try FileManager.default.moveItem(at: hidden, to: live)
        return true
    }

    /// The hidden folder record that no live folder and no other deleted sheet uses once this
    /// sheet is gone.
    private func unreferencedHiddenRecord(leftBy sheet: StoredSheet) throws -> URL? {
        guard let folderID = sheet.folderID else { return nil }
        let live = folderRecord(folderID, in: foldersFolder)
        if FileManager.default.fileExists(atPath: live.path) { return nil }
        let others = try listRecentlyDeleted().sheets
        if others.contains(where: { $0.id != sheet.id && $0.folderID == folderID }) { return nil }
        let hidden = folderRecord(folderID, in: hiddenFoldersFolder)
        return FileManager.default.fileExists(atPath: hidden.path) ? hidden : nil
    }

    private func readDeleted(_ file: URL) throws -> StoredSheet {
        let sheet = try read(file)
        guard sheet.deletedAt != nil else { throw StoreError.missingDeletionTime }
        return sheet
    }

    private func read(_ file: URL) throws -> StoredSheet {
        guard let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent) else { throw StoreError.invalidFilename }
        let content = try String(contentsOf: file, encoding: .utf8)
        let parts = content.components(separatedBy: "\n---\n")
        guard parts.count >= 2, parts[0].hasPrefix("---\n") else { throw StoreError.invalidFrontmatter }
        let lines = String(parts[0].dropFirst(4)).components(separatedBy: "\n")
        var title: String?
        var created: Date?
        var updated: Date?
        var deletedAt: Date?
        var folderID: UUID?
        for line in lines {
            if line.hasPrefix("title: ") {
                let value = String(line.dropFirst("title: ".count))
                guard let decoded = try? JSONDecoder().decode(String.self, from: Data(value.utf8)) else {
                    throw StoreError.invalidFrontmatter
                }
                title = decoded
            } else if line.hasPrefix("created: ") {
                guard let value = parseDate(String(line.dropFirst("created: ".count))) else { throw StoreError.invalidFrontmatter }
                created = value
            } else if line.hasPrefix("updated: ") {
                guard let value = parseDate(String(line.dropFirst("updated: ".count))) else { throw StoreError.invalidFrontmatter }
                updated = value
            } else if line.hasPrefix("deleted: ") {
                guard let value = parseDate(String(line.dropFirst("deleted: ".count))) else { throw StoreError.invalidFrontmatter }
                deletedAt = value
            } else if line.hasPrefix("folder: ") {
                guard let value = UUID(uuidString: String(line.dropFirst("folder: ".count))) else { throw StoreError.invalidFrontmatter }
                folderID = value
            } else {
                throw StoreError.invalidFrontmatter
            }
        }
        guard let title, let created, let updated else { throw StoreError.invalidFrontmatter }
        let text = parts.dropFirst().joined(separator: "\n---\n")
        return StoredSheet(
            id: id,
            title: title,
            created: created,
            updated: updated,
            text: text,
            folderID: folderID,
            deletedAt: deletedAt
        )
    }

    private func parseDate(_ value: String) -> Date? {
        ISO8601DateFormatter.withFractionalSeconds.date(from: value) ?? ISO8601DateFormatter().date(from: value)
    }

    private enum StoreError: Error {
        case invalidFilename
        case invalidFrontmatter
        case invalidTitle
        case missingDeletionTime
    }
}
