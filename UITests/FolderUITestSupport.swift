import XCTest

@MainActor
extension SolvrUITestCase {
    func folderRow(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(identifier: AccessibilityIdentifiers.folderRow)
            .matching(NSPredicate(format: "label == %@", name))
            .firstMatch
    }

    func sheetRow(_ title: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons
            .matching(identifier: AccessibilityIdentifiers.sheetRow)
            .matching(NSPredicate(format: "label BEGINSWITH %@", title))
            .firstMatch
    }

    func openFolderMenu(_ name: String, in app: XCUIApplication) {
        let folder = folderRow(name, in: app)
        XCTAssertTrue(folder.waitForExistence(timeout: 10))
        waitForHittability(of: folder, true)
        folder.rightClick()
    }

    func writeFolder(_ name: String, _ id: UUID, day: Int = 1, in isolated: IsolatedApp) throws {
        let folders = isolated.folder.appending(path: "Folders", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folders, withIntermediateDirectories: true)
        let record = ["name": name, "created": "2026-01-0\(day)T00:00:00.000Z"]
        try JSONEncoder().encode(record).write(to: folders.appending(path: "\(id.uuidString).json"))
    }

    @discardableResult
    func writeSheet(_ title: String, folder: UUID? = nil, day: Int = 1, in isolated: IsolatedApp) throws -> URL {
        let sheets = isolated.folder.appending(path: "Sheets", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: sheets, withIntermediateDirectories: true)
        let file = sheets.appending(path: "\(UUID().uuidString).md")
        let folderLine = folder.map { "\nfolder: \($0.uuidString)" } ?? ""
        let content = """
        ---
        title: "\(title)"
        created: 2026-01-0\(day)T00:00:00.000Z
        updated: 2026-01-0\(day)T00:00:00.000Z\(folderLine)
        ---

        """
        try content.write(to: file, atomically: true, encoding: .utf8)
        return file
    }
}
