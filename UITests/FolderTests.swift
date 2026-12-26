import XCTest

@MainActor
final class FolderTests: SolvrUITestCase {
    func testTheCreateButtonCreatesAFolderWithTheTypedName() {
        let dialog = openNewFolderDialog(in: app)
        app.typeText("Budgets")
        dialog.buttons["Create"].click()

        waitForDisappearance(of: dialog)
        XCTAssertTrue(folderRow("Budgets", in: app).waitForExistence(timeout: 10))
    }

    func testReturnCreatesOneFolder() {
        createFolder("Budgets", in: app)

        XCTAssertTrue(folderRow("Budgets", in: app).waitForExistence(timeout: 10))
        XCTAssertEqual(folderRows.count, 1)
    }

    func testCancelAndEscCreateNoFolder() {
        var dialog = openNewFolderDialog(in: app)
        dialog.buttons["Cancel"].click()
        waitForDisappearance(of: dialog)

        dialog = openNewFolderDialog(in: app)
        app.typeKey(.escape, modifierFlags: [])
        waitForDisappearance(of: dialog)

        XCTAssertEqual(folderRows.count, 0)
    }

    func testReturnWithABlankNameKeepsTheDialogOpen() {
        let dialog = openNewFolderDialog(in: app)
        app.typeText("   ")
        app.typeKey(.return, modifierFlags: [])

        XCTAssertTrue(dialog.exists)
        XCTAssertFalse(dialog.buttons["Create"].isEnabled)
        XCTAssertEqual(folderRows.count, 0)
    }

    func testMoveToIsDisabledWithNoFolders() {
        sheetRow("Untitled", in: app).rightClick()

        let moveTo = app.menuItems["Move to"]
        XCTAssertTrue(moveTo.waitForExistence(timeout: 10))
        XCTAssertFalse(moveTo.isEnabled)
    }

    private var folderRows: XCUIElementQuery {
        app.descendants(matching: .any).matching(identifier: AccessibilityIdentifiers.folderRow)
    }
}
