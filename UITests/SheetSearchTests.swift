import XCTest

@MainActor
final class SheetSearchTests: SolvrUITestCase {
    override func prepareInitialState() throws {
        let budgets = UUID()
        try writeFolder("Budgets", budgets, in: isolated)
        try writeSheet("Rent Estimate", text: "rent = 900", folder: budgets, in: isolated)
        try writeSheet("Monthly Costs", text: "rent = 1200", in: isolated)
        try writeSheet("Open Calculation", text: "1200 + 300", day: 2, in: isolated)
        for number in 1 ... 24 {
            try writeSheet("Archive \(number)", in: isolated)
        }
    }

    func testSearchFieldStaysBelowTheScrollingList() {
        let field = app.textFields["Search"]
        guard field.waitForExistence(timeout: 5) else {
            return XCTFail("The search field is missing")
        }
        let sidebar = app.descendants(matching: .any)[AccessibilityIdentifiers.sidebar].firstMatch
        let scrollView = sidebar.scrollViews.firstMatch
        let folder = folderRow("Budgets", in: app)
        let fieldFrame = field.frame
        let folderFrame = folder.frame

        XCTAssertGreaterThanOrEqual(fieldFrame.minY, scrollView.frame.maxY)
        XCTAssertTrue(sidebar.frame.contains(fieldFrame))
        scrollView.scroll(byDeltaX: 0, deltaY: -600)
        XCTAssertTrue(waitUntil { !folder.exists || folder.frame.minY < folderFrame.minY })
        XCTAssertTrue(field.isHittable)
        XCTAssertEqual(field.frame, fieldFrame)
    }

    func testTypingShowsFlatRowsAndUpdatesTheHeadingWithoutOpeningASheet() {
        let field = app.textFields["Search"]
        guard field.waitForExistence(timeout: 5) else {
            return XCTFail("The search field is missing")
        }
        let sidebar = app.descendants(matching: .any)[AccessibilityIdentifiers.sidebar].firstMatch
        let folder = folderRow("Budgets", in: app)
        folder.click()
        waitForDisappearance(of: sheetRow("Rent Estimate", in: app))
        field.click()
        field.typeText("rent")

        let heading = sidebar.staticTexts["2 Results"]
        XCTAssertTrue(heading.waitForExistence(timeout: 5))
        let filed = sheetRow("Rent Estimate", in: app)
        let unfiled = sheetRow("Monthly Costs", in: app)
        XCTAssertTrue(filed.isHittable)
        XCTAssertTrue(unfiled.isHittable)
        XCTAssertEqual(sheetRows(in: app).count, 2)
        XCTAssertFalse(folder.exists)
        XCTAssertGreaterThanOrEqual(filed.frame.minY, heading.frame.maxY)
        XCTAssertGreaterThanOrEqual(unfiled.frame.minY, heading.frame.maxY)
        waitForValue(of: app.textFields["Title"], toBe: "Open Calculation")

        field.typeText("x")
        XCTAssertTrue(sidebar.staticTexts["No Results"].waitForExistence(timeout: 5))
        XCTAssertEqual(sheetRows(in: app).count, 0)
        waitForValue(of: app.textFields["Title"], toBe: "Open Calculation")

        field.typeKey("a", modifierFlags: .command)
        field.typeText("   ")
        XCTAssertTrue(folder.waitForExistence(timeout: 5))
        XCTAssertFalse(filed.exists)
        XCTAssertTrue(app.descendants(matching: .any)[AccessibilityIdentifiers.areaBelowFolders].exists)
    }
}
