import Foundation

public struct StoredSheet: Sendable, Identifiable, Equatable {
    public private(set) var id: UUID
    public private(set) var title: String
    public private(set) var created: Date
    public private(set) var updated: Date
    public private(set) var text: String
    public private(set) var folderID: UUID?
    public init(id: UUID, title: String, created: Date, updated: Date, text: String, folderID: UUID? = nil) {
        self.id = id
        self.title = title
        self.created = created
        self.updated = updated
        self.text = text
        self.folderID = folderID
    }

    /// A nil folder ID takes the sheet out of its folder.
    public func moving(to folderID: UUID?) -> StoredSheet {
        var sheet = self
        sheet.folderID = folderID
        return sheet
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

    public func delete(_ id: UUID) throws {
        try FileManager.default.removeItem(at: file(for: id))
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
        sheets.sort { $0.updated == $1.updated ? $0.id.uuidString < $1.id.uuidString : $0.updated > $1.updated }
        return SheetList(sheets: sheets, skipped: skipped)
    }

    private func file(for id: UUID) -> URL {
        folder.appending(path: "\(id.uuidString).md")
    }

    private func save(_ sheet: StoredSheet) throws {
        let title = try String(decoding: JSONEncoder().encode(sheet.title), as: UTF8.self)
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let folderLine = sheet.folderID.map { "\nfolder: \($0.uuidString)" } ?? ""
        let content = """
        ---
        title: \(title)
        created: \(formatter.string(from: sheet.created))
        updated: \(formatter.string(from: sheet.updated))\(folderLine)
        ---
        \(sheet.text)
        """
        try content.write(to: file(for: sheet.id), atomically: true, encoding: .utf8)
    }

    private func read(_ file: URL) throws -> StoredSheet {
        guard let id = UUID(uuidString: file.deletingPathExtension().lastPathComponent) else { throw StoreError.invalidFilename }
        let content = try String(contentsOf: file, encoding: .utf8)
        let parts = content.components(separatedBy: "\n---\n")
        guard parts.count >= 2, parts[0].hasPrefix("---\n") else { throw StoreError.invalidFrontmatter }
        let lines = parts[0].dropFirst(4).components(separatedBy: "\n")
        guard lines.count == 3 || lines.count == 4, lines[0].hasPrefix("title: "), lines[1].hasPrefix("created: "), lines[2].hasPrefix("updated: "),
              let title = try? JSONDecoder().decode(String.self, from: Data(lines[0].dropFirst(7).utf8)),
              let created = parseDate(String(lines[1].dropFirst(9))),
              let updated = parseDate(String(lines[2].dropFirst(9))) else { throw StoreError.invalidFrontmatter }
        var folderID: UUID?
        if lines.count == 4 {
            guard lines[3].hasPrefix("folder: "), let value = UUID(uuidString: String(lines[3].dropFirst(8))) else {
                throw StoreError.invalidFrontmatter
            }
            folderID = value
        }
        let text = parts.dropFirst().joined(separator: "\n---\n")
        return StoredSheet(id: id, title: title, created: created, updated: updated, text: text, folderID: folderID)
    }

    private func parseDate(_ value: String) -> Date? {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter.date(from: value) ?? ISO8601DateFormatter().date(from: value)
    }

    private enum StoreError: Error { case invalidFilename, invalidFrontmatter, invalidTitle }
}
