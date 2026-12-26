import XCTest

@MainActor
final class SheetMenuTests: SolvrUITestCase {
    private let trips = UUID()

    /// Trips is the last folder, so a sheet outside every folder is below its sheets.
    override func prepareInitialState() throws {
        try writeFolder("Trips", trips, in: isolated)
        try writeSheet("Rent", day: 2, in: isolated)
        try writeSheet("Lisbon", folder: trips, day: 1, in: isolated)
    }

    override func prepareInterface() {
        let rent = sheetRow("Rent", in: app)
        XCTAssertTrue(rent.waitForExistence(timeout: 10))
        rent.rightClick()
    }

    func testMoveToMovesTheSheetToTheChosenFolder() {
        let moveTo = app.menuItems["Move to"]
        XCTAssertTrue(moveTo.waitForExistence(timeout: 10))
        moveTo.hover()
        let folder = moveTo.menuItems["Trips"]
        XCTAssertTrue(folder.waitForExistence(timeout: 10))
        folder.click()

        XCTAssertTrue(waitUntil { isSheet("Rent", between: folderRow("Trips", in: app), and: sheetRow("Lisbon", in: app)) })
    }

    func testCancelKeepsTheSheet() {
        chooseFromOpenMenu("Delete")

        answerDeletion(of: "Rent", with: "Cancel")

        XCTAssertTrue(sheetRow("Rent", in: app).exists)
    }

    func testDeleteRemovesTheSheet() {
        chooseFromOpenMenu("Delete")

        answerDeletion(of: "Rent", with: "Delete")

        waitForDisappearance(of: sheetRow("Rent", in: app))
    }
}
