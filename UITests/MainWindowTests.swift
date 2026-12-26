import XCTest

@MainActor
final class MainWindowTests: SolvrUITestCase {
    override func prepareInitialState() throws {
        try writeSheet("Notes", in: isolated)
    }

    func testCommandNOpensANewSheet() {
        app.typeKey("n", modifierFlags: .command)

        assertANewSheetIsOpen(besides: 1)
    }

    func testTheNewSheetButtonOpensANewSheet() {
        app.buttons["New Sheet"].click()

        assertANewSheetIsOpen(besides: 1)
    }

    func testTheFileMenuHoldsOnlyNewSheetAndClose() {
        let file = app.menuBars.menuBarItems["File"]
        XCTAssertTrue(file.waitForExistence(timeout: 10))
        file.click()

        let items = file.menus.firstMatch.menuItems.allElementsBoundByIndex.map(\.title).filter { !$0.isEmpty }
        XCTAssertEqual(items, ["New Sheet", "Close"])
        app.typeKey(.escape, modifierFlags: [])
    }

    func testMoveToIsDisabledWithNoFolders() {
        sheetRow("Notes", in: app).rightClick()

        let moveTo = app.menuItems["Move to"]
        XCTAssertTrue(moveTo.waitForExistence(timeout: 10))
        XCTAssertFalse(moveTo.isEnabled)
    }
}
