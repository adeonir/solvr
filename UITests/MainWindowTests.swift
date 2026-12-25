import XCTest

@MainActor
final class MainWindowTests: SolvrUITestCase {
    private let budgets = UUID()

    func testCommandNCreatesASheetInTheFolderOfTheOpenSheet() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        try writeBudgetsFolder(in: isolated)
        try writeSheet("Rent", folder: budgets, in: isolated)
        isolated.launch()
        let app = isolated.app
        waitForValue(of: app.textFields["Title"], toBe: "Rent")

        app.typeKey("n", modifierFlags: .command)

        waitForValue(of: app.textFields["Title"], toBe: "Untitled")
        XCTAssertEqual(mainWindows(of: app).count, 1)
        let added = try contentOfTheAddedSheet(in: isolated)
        XCTAssertTrue(added.contains("folder: \(budgets.uuidString)"))
    }

    func testCommandNWithASheetInNoFolderCreatesASheetInNoFolder() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        try writeBudgetsFolder(in: isolated)
        try writeSheet("Notes", in: isolated)
        isolated.launch()
        let app = isolated.app
        waitForValue(of: app.textFields["Title"], toBe: "Notes")

        app.typeKey("n", modifierFlags: .command)

        waitForValue(of: app.textFields["Title"], toBe: "Untitled")
        XCTAssertEqual(mainWindows(of: app).count, 1)
        XCTAssertFalse(try contentOfTheAddedSheet(in: isolated).contains("folder:"))
    }

    func testTheFileMenuHoldsOnlyNewSheetAndClose() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        isolated.launch()
        let app = isolated.app
        XCTAssertTrue(mainWindows(of: app).firstMatch.waitForExistence(timeout: 10))

        let file = app.menuBars.menuBarItems["File"]
        XCTAssertTrue(file.waitForExistence(timeout: 10))
        file.click()

        let items = file.menus.firstMatch.menuItems.allElementsBoundByIndex.map(\.title).filter { !$0.isEmpty }
        XCTAssertEqual(items, ["New Sheet", "Close"])
        app.typeKey(.escape, modifierFlags: [])
    }

    func testCommandWClosesTheMainWindowAndOpeningSolvrAgainShowsTheLastOpenedSheet() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        isolated.launch()
        let app = isolated.app
        XCTAssertTrue(mainWindows(of: app).firstMatch.waitForExistence(timeout: 10))
        createSheet(in: app)
        typeInSheet("2 + 3", of: app)
        XCTAssertTrue(app.staticTexts["Total 5"].waitForExistence(timeout: 10))

        for _ in 0 ..< 2 {
            closeFrontWindow(of: app)
            waitForDisappearance(of: mainWindows(of: app).firstMatch)
            XCTAssertNotEqual(app.state, .notRunning)

            openSolvrAgain()

            XCTAssertTrue(mainWindows(of: app).firstMatch.waitForExistence(timeout: 10))
            XCTAssertEqual(mainWindows(of: app).count, 1)
            XCTAssertEqual(sheetText(of: app), "2 + 3")
            XCTAssertTrue(app.staticTexts["Total 5"].waitForExistence(timeout: 10))
        }
    }

    private func contentOfTheAddedSheet(in isolated: IsolatedApp) throws -> String {
        let sheets = isolated.folder.appending(path: "Sheets", directoryHint: .isDirectory)
        let contents = try FileManager.default.contentsOfDirectory(at: sheets, includingPropertiesForKeys: nil)
            .map { try String(contentsOf: $0, encoding: .utf8) }
        XCTAssertEqual(contents.count, 2)
        return try XCTUnwrap(contents.first { $0.contains("title: \"Untitled\"") })
    }

    private func writeBudgetsFolder(in isolated: IsolatedApp) throws {
        let folders = isolated.folder.appending(path: "Folders", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folders, withIntermediateDirectories: true)
        let record = ["name": "Budgets", "created": "2026-01-01T00:00:00.000Z"]
        try JSONEncoder().encode(record).write(to: folders.appending(path: "\(budgets.uuidString).json"))
    }

    private func writeSheet(_ title: String, folder: UUID? = nil, in isolated: IsolatedApp) throws {
        let sheets = isolated.folder.appending(path: "Sheets", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: sheets, withIntermediateDirectories: true)
        let folderLine = folder.map { "\nfolder: \($0.uuidString)" } ?? ""
        let content = """
        ---
        title: "\(title)"
        created: 2026-01-01T00:00:00.000Z
        updated: 2026-01-01T00:00:00.000Z\(folderLine)
        ---

        """
        try content.write(to: sheets.appending(path: "\(UUID().uuidString).md"), atomically: true, encoding: .utf8)
    }
}
