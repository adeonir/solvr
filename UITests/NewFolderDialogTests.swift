import XCTest

@MainActor
final class NewFolderDialogTests: SolvrUITestCase {
    private var dialog: XCUIElement {
        app.descendants(matching: .any)[AccessibilityIdentifiers.newFolderDialog].firstMatch
    }

    private var folderRows: XCUIElementQuery {
        app.descendants(matching: .any).matching(identifier: AccessibilityIdentifiers.folderRow)
    }

    override func prepareInitialState() throws {
        try writeSheet("Notes", in: isolated)
    }

    override func prepareInterface() {
        let button = app.buttons[AccessibilityIdentifiers.newFolderButton].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        button.click()
        XCTAssertTrue(dialog.waitForExistence(timeout: 10))
    }

    func testTheCreateButtonCreatesAFolderWithTheTypedName() {
        app.typeText("Budgets")
        dialog.buttons["Create"].click()

        waitForDisappearance(of: dialog)
        XCTAssertTrue(folderRow("Budgets", in: app).waitForExistence(timeout: 10))
    }

    func testReturnCreatesOneFolder() {
        app.typeText("Budgets")
        app.typeKey(.return, modifierFlags: [])

        waitForDisappearance(of: dialog)
        XCTAssertTrue(folderRow("Budgets", in: app).waitForExistence(timeout: 10))
        XCTAssertEqual(folderRows.count, 1)
    }

    func testCancelCreatesNoFolder() {
        dialog.buttons["Cancel"].click()

        waitForDisappearance(of: dialog)
        XCTAssertEqual(folderRows.count, 0)
    }

    func testEscCreatesNoFolder() {
        app.typeKey(.escape, modifierFlags: [])

        waitForDisappearance(of: dialog)
        XCTAssertEqual(folderRows.count, 0)
    }

    func testReturnWithABlankNameKeepsTheDialogOpen() {
        app.typeText("   ")
        app.typeKey(.return, modifierFlags: [])

        XCTAssertTrue(dialog.exists)
        XCTAssertFalse(dialog.buttons["Create"].isEnabled)
        XCTAssertEqual(folderRows.count, 0)
    }

    func testCommandNCreatesNoSheet() {
        app.typeKey("n", modifierFlags: .command)
        app.typeKey(.escape, modifierFlags: [])

        waitForDisappearance(of: dialog)
        XCTAssertEqual(app.textFields["Title"].value as? String, "Notes")
        XCTAssertEqual(sheetRows(in: app).count, 1)
    }
}
