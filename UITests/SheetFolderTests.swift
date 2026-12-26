import XCTest

@MainActor
final class SheetFolderTests: SolvrUITestCase {
    private let budgets = UUID()
    private let trips = UUID()

    /// No sheet is outside a folder, so the area below the folders starts empty.
    override func prepareInitialState() throws {
        try writeFolder("Budgets", budgets, in: isolated)
        try writeFolder("Trips", trips, in: isolated)
        try writeSheet("Rent", folder: budgets, day: 2, in: isolated)
        try writeSheet("Lisbon", folder: trips, day: 1, in: isolated)
    }

    func testMoveToMovesTheSheetToTheChosenFolder() {
        sheetRow("Rent", in: app).rightClick()
        let moveTo = app.menuItems["Move to"]
        XCTAssertTrue(moveTo.waitForExistence(timeout: 10))
        moveTo.hover()
        let folder = moveTo.menuItems["Trips"]
        XCTAssertTrue(folder.waitForExistence(timeout: 10))
        folder.click()

        XCTAssertTrue(waitUntil { isInTrips("Rent") })
    }

    func testClickingAFolderClosesAndOpensIt() {
        let folder = folderRow("Budgets", in: app)

        folder.click()
        waitForDisappearance(of: sheetRow("Rent", in: app))
        waitForValue(of: folder, toBe: "closed")

        folder.click()
        XCTAssertTrue(sheetRow("Rent", in: app).waitForExistence(timeout: 10))
        waitForValue(of: folder, toBe: "open")
    }

    func testClickingASheetOpensIt() {
        for title in ["Lisbon", "Rent"] {
            sheetRow(title, in: app).click()
            waitForValue(of: app.textFields["Title"], toBe: title)
        }
    }

    func testNewSheetInFolderOpensANewSheetInTheClickedFolder() {
        openFolderMenu("Trips", in: app)
        app.menuItems["New Sheet in Folder"].click()

        waitForValue(of: app.textFields["Title"], toBe: "Untitled")
        XCTAssertTrue(waitUntil { isInTrips("Untitled") })
    }

    func testDraggingASheetOntoAFolderPutsItThere() {
        drag(sheetRow("Rent", in: app), to: folderRow("Trips", in: app))

        XCTAssertTrue(waitUntil { isInTrips("Rent") })
    }

    func testDraggingASheetBelowTheFoldersTakesItOutOfItsFolder() {
        drag(sheetRow("Rent", in: app), to: app.descendants(matching: .any)[AccessibilityIdentifiers.areaBelowFolders])

        XCTAssertTrue(waitUntil {
            let rent = sheetRow("Rent", in: app)
            return rent.exists && rent.frame.minY >= sheetRow("Lisbon", in: app).frame.maxY
        })
    }

    /// Trips is the last folder, so a sheet outside every folder is below its sheets.
    private func isInTrips(_ title: String) -> Bool {
        isSheet(title, between: folderRow("Trips", in: app), and: sheetRow("Lisbon", in: app))
    }
}
