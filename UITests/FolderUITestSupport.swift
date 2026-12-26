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

    func chooseFromOpenMenu(_ command: String) {
        let item = app.windows.menuItems[command].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10))
        item.click()
    }

    func answerDeletion(of name: String, with button: String) {
        let alert = app.sheets.firstMatch
        XCTAssertTrue(alert.staticTexts["Delete \"\(name)\"?"].waitForExistence(timeout: 10))
        alert.buttons[button].click()
        waitForDisappearance(of: alert)
    }

    func isSheet(_ title: String, between upper: XCUIElement, and lower: XCUIElement) -> Bool {
        let row = sheetRow(title, in: app)
        guard row.exists, upper.exists, lower.exists else { return false }
        return row.frame.minY >= upper.frame.maxY && row.frame.maxY <= lower.frame.minY
    }

    func sheetRows(in app: XCUIApplication) -> XCUIElementQuery {
        app.buttons.matching(identifier: AccessibilityIdentifiers.sheetRow)
    }

    func assertANewSheetIsOpen(besides others: Int, line: UInt = #line) {
        waitForValue(of: app.textFields["Title"], toBe: "Untitled", line: line)
        XCTAssertEqual(sheetRows(in: app).count, others + 1, line: line)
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
