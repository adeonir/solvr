import XCTest

@MainActor
final class MainWindowTests: SolvrUITestCase {
    override func prepareInitialState() throws {
        try writeSheet("Notes", in: isolated)
    }

    func testCommandNOpensANewSheet() {
        app.typeKey("n", modifierFlags: .command)

        assertOneMainWindowShowsANewSheet()
    }

    func testCommandNWithTheMainWindowClosedOpensItOnANewSheet() {
        closeFrontWindow(of: app)
        waitForDisappearance(of: mainWindows(of: app).firstMatch)

        app.typeKey("n", modifierFlags: .command)

        XCTAssertTrue(mainWindows(of: app).firstMatch.waitForExistence(timeout: 10))
        assertOneMainWindowShowsANewSheet()
    }

    func testCommandNWithSettingsInFrontOpensANewSheetInTheMainWindow() {
        openSettings(of: app)

        app.typeKey("n", modifierFlags: .command)

        assertOneMainWindowShowsANewSheet()
    }

    func testCommandNWithTheNewFolderDialogOpenCreatesNoSheet() {
        let dialog = openNewFolderDialog(in: app)

        app.typeKey("n", modifierFlags: .command)
        app.typeKey(.escape, modifierFlags: [])

        waitForDisappearance(of: dialog)
        XCTAssertEqual(app.textFields["Title"].value as? String, "Notes")
        XCTAssertEqual(sheetRows.count, 1)
    }

    func testTheNewSheetButtonOpensANewSheet() {
        app.buttons["New Sheet"].click()

        assertOneMainWindowShowsANewSheet()
    }

    func testTheFileMenuHoldsOnlyNewSheetAndClose() {
        let file = app.menuBars.menuBarItems["File"]
        XCTAssertTrue(file.waitForExistence(timeout: 10))
        file.click()

        let items = file.menus.firstMatch.menuItems.allElementsBoundByIndex.map(\.title).filter { !$0.isEmpty }
        XCTAssertEqual(items, ["New Sheet", "Close"])
        app.typeKey(.escape, modifierFlags: [])
    }

    private var sheetRows: XCUIElementQuery {
        app.buttons.matching(identifier: AccessibilityIdentifiers.sheetRow)
    }

    private func assertOneMainWindowShowsANewSheet(line: UInt = #line) {
        waitForValue(of: app.textFields["Title"], toBe: "Untitled", line: line)
        XCTAssertEqual(mainWindows(of: app).count, 1, line: line)
        XCTAssertEqual(sheetRows.count, 2, line: line)
    }
}
