import XCTest

@MainActor
final class SheetSearchWarningTests: SolvrUITestCase {
    override func prepareInitialState() throws {
        let budgets = UUID()
        try writeFolder("Budgets", budgets, in: isolated)
        try writeSheet("Rent Estimate", folder: budgets, in: isolated)
        try writeSheet("Travel", in: isolated)
        let unreadable = try writeSheet("Broken", in: isolated)
        try Data("not frontmatter".utf8).write(to: unreadable)
    }

    func testUnreadableSheetShowsWarningBesideSearchHeading() {
        let sidebar = app.descendants(matching: .any)[AccessibilityIdentifiers.sidebar].firstMatch
        let field = sidebar.textFields["Search"]
        guard field.waitForExistence(timeout: 5) else {
            return XCTFail("The search field is missing")
        }
        let warning = sidebar.staticTexts["Some sheets couldn’t be read."]
        XCTAssertFalse(warning.exists)

        field.click()
        field.typeText("Rent")

        let heading = sidebar.staticTexts["1 Result"]
        XCTAssertTrue(heading.waitForExistence(timeout: 5))
        guard warning.waitForExistence(timeout: 5) else {
            return XCTFail("The search warning is missing")
        }
        XCTAssertTrue(warning.isHittable)
        XCTAssertGreaterThanOrEqual(warning.frame.minX, heading.frame.maxX)
        XCTAssertTrue(warning.frame.minY < heading.frame.maxY && heading.frame.minY < warning.frame.maxY)

        field.typeText("x")
        XCTAssertTrue(sidebar.staticTexts["No Results"].waitForExistence(timeout: 5))
        XCTAssertTrue(warning.isHittable)
    }
}
