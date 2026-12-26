import XCTest

@MainActor
final class FolderMenuTests: SolvrUITestCase {
    private let trips = UUID()

    /// Trips is the last folder, so a sheet outside every folder is below its sheets.
    override func prepareInitialState() throws {
        try writeFolder("Trips", trips, in: isolated)
        try writeSheet("Lisbon", folder: trips, in: isolated)
    }

    override func prepareInterface() {
        openFolderMenu("Trips", in: app)
    }

    func testTheFolderMenuHoldsExactlyItsFourItems() {
        XCTAssertTrue(app.windows.menuItems["Delete Folder"].firstMatch.waitForExistence(timeout: 10))

        let items = app.windows.menus.firstMatch.menuItems.allElementsBoundByIndex.map(\.title).filter { !$0.isEmpty }
        XCTAssertEqual(items, ["Rename Folder", "Delete Folder", "New Folder", "New Sheet in Folder"])
    }

    func testNewFolderOpensTheDialog() {
        chooseFromOpenMenu("New Folder")

        let dialog = app.descendants(matching: .any)[AccessibilityIdentifiers.newFolderDialog].firstMatch
        XCTAssertTrue(dialog.waitForExistence(timeout: 10))
    }

    func testNewSheetInFolderOpensANewSheetInTheClickedFolder() {
        chooseFromOpenMenu("New Sheet in Folder")

        waitForValue(of: app.textFields["Title"], toBe: "Untitled")
        XCTAssertTrue(waitUntil { isSheet("Untitled", between: folderRow("Trips", in: app), and: sheetRow("Lisbon", in: app)) })
    }

    func testCancelKeepsTheFolderAndItsSheets() {
        chooseFromOpenMenu("Delete Folder")

        answerDeletion(of: "Trips", with: "Cancel")

        XCTAssertTrue(folderRow("Trips", in: app).exists)
        XCTAssertTrue(sheetRow("Lisbon", in: app).exists)
    }

    func testDeleteRemovesTheFolderAndItsSheets() {
        chooseFromOpenMenu("Delete Folder")

        answerDeletion(of: "Trips", with: "Delete")

        waitForDisappearance(of: folderRow("Trips", in: app))
        waitForDisappearance(of: sheetRow("Lisbon", in: app))
    }
}
