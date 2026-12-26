import XCTest

@MainActor
final class MainWindowTests: SolvrUITestCase {
    private let budgets = UUID()

    func testCommandNCreatesASheetInTheFolderOfTheOpenSheet() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        try writeFolder("Budgets", budgets, in: isolated)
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
        try writeFolder("Budgets", budgets, in: isolated)
        try writeSheet("Notes", in: isolated)
        isolated.launch()
        let app = isolated.app
        waitForValue(of: app.textFields["Title"], toBe: "Notes")

        app.typeKey("n", modifierFlags: .command)

        waitForValue(of: app.textFields["Title"], toBe: "Untitled")
        XCTAssertEqual(mainWindows(of: app).count, 1)
        XCTAssertFalse(try contentOfTheAddedSheet(in: isolated).contains("folder:"))
    }

    func testCommandNWithTheMainWindowClosedOpensItOnANewSheet() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        try writeFolder("Budgets", budgets, in: isolated)
        try writeSheet("Rent", folder: budgets, in: isolated)
        isolated.launch()
        let app = isolated.app
        waitForValue(of: app.textFields["Title"], toBe: "Rent")
        closeFrontWindow(of: app)
        waitForDisappearance(of: mainWindows(of: app).firstMatch)

        app.typeKey("n", modifierFlags: .command)

        XCTAssertTrue(mainWindows(of: app).firstMatch.waitForExistence(timeout: 10))
        waitForValue(of: app.textFields["Title"], toBe: "Untitled")
        XCTAssertEqual(mainWindows(of: app).count, 1)
        XCTAssertTrue(try contentOfTheAddedSheet(in: isolated).contains("folder: \(budgets.uuidString)"))
    }

    func testCommandNWithSettingsInFrontCreatesASheetInTheMainWindow() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        try writeSheet("Notes", in: isolated)
        isolated.launch()
        let app = isolated.app
        waitForValue(of: app.textFields["Title"], toBe: "Notes")
        openSettings(of: app)

        app.typeKey("n", modifierFlags: .command)

        waitForValue(of: app.textFields["Title"], toBe: "Untitled")
        XCTAssertEqual(mainWindows(of: app).count, 1)
        _ = try contentOfTheAddedSheet(in: isolated)
    }

    func testCommandNWithTheNewFolderDialogOpenCreatesNoSheet() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        try writeSheet("Notes", in: isolated)
        isolated.launch()
        let app = isolated.app
        waitForValue(of: app.textFields["Title"], toBe: "Notes")
        let dialog = openNewFolderDialog(in: app)

        app.typeKey("n", modifierFlags: .command)
        app.typeKey(.escape, modifierFlags: [])

        waitForDisappearance(of: dialog)
        XCTAssertEqual(app.textFields["Title"].value as? String, "Notes")
        XCTAssertEqual(app.buttons.matching(identifier: AccessibilityIdentifiers.sheetRow).count, 1)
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

    func testOpeningSolvrAgainShowsASheetFileChangedWhileTheWindowWasClosed() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        let file = try writeSheet("Rent", in: isolated)
        isolated.launch()
        let app = isolated.app
        waitForValue(of: app.textFields["Title"], toBe: "Rent")
        typeInSheet("2 + 3", of: app)

        closeFrontWindow(of: app)
        waitForDisappearance(of: mainWindows(of: app).firstMatch)
        let saved = try String(contentsOf: file, encoding: .utf8)
        XCTAssertTrue(saved.contains("2 + 3"))
        try saved
            .replacingOccurrences(of: "2 + 3", with: "4 + 5")
            .replacingOccurrences(of: "\"Rent\"", with: "\"Home\"")
            .write(to: file, atomically: true, encoding: .utf8)
        openSolvrAgain()

        XCTAssertTrue(mainWindows(of: app).firstMatch.waitForExistence(timeout: 10))
        waitForValue(of: app.textFields["Title"], toBe: "Home")
        XCTAssertEqual(sheetText(of: app), "4 + 5")
        XCTAssertTrue(app.staticTexts["Total 9"].waitForExistence(timeout: 10))
    }

    private func contentOfTheAddedSheet(in isolated: IsolatedApp) throws -> String {
        let sheets = isolated.folder.appending(path: "Sheets", directoryHint: .isDirectory)
        let contents = try FileManager.default.contentsOfDirectory(at: sheets, includingPropertiesForKeys: nil)
            .map { try String(contentsOf: $0, encoding: .utf8) }
        XCTAssertEqual(contents.count, 2)
        return try XCTUnwrap(contents.first { $0.contains("title: \"Untitled\"") })
    }
}
