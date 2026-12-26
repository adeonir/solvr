import XCTest

@MainActor
final class FolderDeletionTests: SolvrUITestCase {
    private let budgets = UUID()

    override func prepareInitialState() throws {
        try writeFolder("Budgets", budgets, in: isolated)
        try writeSheet("Rent", folder: budgets, in: isolated)
    }

    func testTheFolderMenuHoldsExactlyItsFourItems() {
        openFolderMenu("Budgets", in: app)
        XCTAssertTrue(app.windows.menuItems["Delete Folder"].firstMatch.waitForExistence(timeout: 10))

        let items = app.windows.menus.firstMatch.menuItems.allElementsBoundByIndex.map(\.title).filter { !$0.isEmpty }
        XCTAssertEqual(items, ["Rename Folder", "Delete Folder", "New Folder", "New Sheet in Folder"])
    }

    func testNewFolderInTheFolderMenuOpensTheDialog() {
        choose("New Folder")

        let dialog = app.descendants(matching: .any)[AccessibilityIdentifiers.newFolderDialog].firstMatch
        XCTAssertTrue(dialog.waitForExistence(timeout: 10))
    }

    func testCancelKeepsTheFolderAndDeleteRemovesItWithItsSheets() {
        choose("Delete Folder")
        let alert = app.sheets.firstMatch
        XCTAssertTrue(alert.staticTexts["Delete \"Budgets\"?"].waitForExistence(timeout: 10))
        alert.buttons["Cancel"].click()
        waitForDisappearance(of: alert)
        XCTAssertTrue(folderRow("Budgets", in: app).exists)
        XCTAssertTrue(sheetRow("Rent", in: app).exists)

        choose("Delete Folder")
        XCTAssertTrue(alert.waitForExistence(timeout: 10))
        alert.buttons["Delete"].click()
        waitForDisappearance(of: folderRow("Budgets", in: app))
        waitForDisappearance(of: sheetRow("Rent", in: app))
    }

    private func choose(_ command: String) {
        openFolderMenu("Budgets", in: app)
        let item = app.windows.menuItems[command].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10))
        item.click()
    }
}
