import XCTest

@MainActor
final class SheetFolderTests: SolvrUITestCase {
    private let budgets = UUID()
    private let trips = UUID()
    private var rent: URL!

    /// No sheet is outside a folder, so the area below the folders starts empty.
    override func prepareInitialState() throws {
        try writeFolder("Budgets", budgets, in: isolated)
        try writeFolder("Trips", trips, in: isolated)
        rent = try writeSheet("Rent", folder: budgets, day: 2, in: isolated)
        try writeSheet("Lisbon", folder: trips, day: 1, in: isolated)
    }

    func testMoveToListsTheFoldersThenNoFolderAndMovesTheSheet() {
        sheetRow("Rent", in: app).rightClick()
        let moveTo = app.menuItems["Move to"]
        XCTAssertTrue(moveTo.waitForExistence(timeout: 10))
        moveTo.hover()
        XCTAssertTrue(moveTo.menuItems["No Folder"].waitForExistence(timeout: 10))
        let items = moveTo.menuItems.allElementsBoundByIndex.filter { !$0.title.isEmpty }
        XCTAssertEqual(items.map(\.title), ["Budgets", "Trips", "No Folder"])

        items[1].click()

        XCTAssertTrue(waitUntil { isBelow("Rent", folder: "Trips") })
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
        XCTAssertTrue(waitUntil { isBelow("Untitled", folder: "Trips") })
    }

    func testDraggingASheetOntoAFolderPutsItThere() {
        drag(sheetRow("Rent", in: app), to: folderRow("Trips", in: app))

        XCTAssertTrue(waitUntil { content(of: rent).contains("folder: \(trips.uuidString)") })
        XCTAssertTrue(waitUntil { isBelow("Rent", folder: "Trips") })
    }

    func testDraggingASheetBelowTheFoldersTakesItOutOfItsFolder() {
        drag(sheetRow("Rent", in: app), to: app.descendants(matching: .any)[AccessibilityIdentifiers.areaBelowFolders])

        XCTAssertTrue(waitUntil { !content(of: rent).contains("folder:") })
        XCTAssertTrue(waitUntil {
            sheetRow("Rent", in: app).frame.minY >= sheetRow("Lisbon", in: app).frame.maxY
        })
    }

    private func isBelow(_ title: String, folder: String) -> Bool {
        let row = sheetRow(title, in: app)
        return row.exists && row.frame.minY >= folderRow(folder, in: app).frame.maxY
    }
}
