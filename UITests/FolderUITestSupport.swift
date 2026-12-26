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

    func openNewFolderDialog(in app: XCUIApplication) -> XCUIElement {
        let button = app.buttons[AccessibilityIdentifiers.newFolderButton].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        button.click()
        let dialog = app.descendants(matching: .any)[AccessibilityIdentifiers.newFolderDialog].firstMatch
        XCTAssertTrue(dialog.waitForExistence(timeout: 10))
        return dialog
    }

    func isSheet(_ title: String, between upper: XCUIElement, and lower: XCUIElement) -> Bool {
        let row = sheetRow(title, in: app)
        guard row.exists, upper.exists, lower.exists else { return false }
        return row.frame.minY >= upper.frame.maxY && row.frame.maxY <= lower.frame.minY
    }

    func createFolder(_ name: String, in app: XCUIApplication) {
        let dialog = openNewFolderDialog(in: app)
        app.typeText(name)
        app.typeKey(.return, modifierFlags: [])
        waitForDisappearance(of: dialog)
    }

    func drag(_ source: XCUIElement, to target: XCUIElement) {
        XCTAssertTrue(source.waitForExistence(timeout: 10))
        XCTAssertTrue(target.waitForExistence(timeout: 10))
        // Released on arrival, the drop can reach the app seconds later.
        source.click(forDuration: 0.5, thenDragTo: target, withVelocity: .default, thenHoldForDuration: 0.5)
    }

    func writeFolder(_ name: String, _ id: UUID, day: Int = 1, in isolated: IsolatedApp) throws {
        let folders = isolated.folder.appending(path: "Folders", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folders, withIntermediateDirectories: true)
        let record = ["name": name, "created": "2026-01-0\(day)T00:00:00.000Z"]
        try JSONEncoder().encode(record).write(to: folders.appending(path: "\(id.uuidString).json"))
    }

    @discardableResult
    func writeSheet(_ title: String, text: String = "", folder: UUID? = nil, day: Int = 1, in isolated: IsolatedApp) throws -> URL {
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
        \(text)
        """
        try content.write(to: file, atomically: true, encoding: .utf8)
        return file
    }
}
