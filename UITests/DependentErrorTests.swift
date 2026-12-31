import XCTest

@MainActor
final class DependentErrorTests: SolvrUITestCase {
    /// The first line causes the error, and the two lines below it depend on it.
    override func prepareInitialState() throws {
        try writeSheet("Bill split", text: "ratio = 1 / 0\nratio * 2\nratio * 3", day: 1, in: isolated)
    }

    func testHoveringOverTheIconOfADependentLineShowsItsMessage() {
        XCTAssertTrue(waitUntil { icons.count == 2 })
        XCTAssertLessThan(icons.element(boundBy: 0).frame.maxY, icons.element(boundBy: 1).frame.maxY)

        // The pointer can already be over the icon, and only entering it shows the tooltip.
        app.textFields["Title"].hover()
        icons.element(boundBy: 0).hover()

        // macOS exposes the tooltip without its text, which the label of the icon repeats.
        XCTAssertTrue(app.helpTags.firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(icons.element(boundBy: 0).label, "Depends on an error")
    }

    func testClickingTheIconOfADependentLineKeepsTheInsertionPointLikeAResult() {
        let page = app.textViews.firstMatch
        XCTAssertTrue(page.waitForExistence(timeout: 10))
        // The middle of the page is below the text, so the insertion point goes to the end of the last line.
        page.click()

        icons.element(boundBy: 0).click()
        app.typeText("1")

        XCTAssertTrue(waitUntil { (page.value as? String)?.contains("ratio * 2\nratio * 31") == true })
    }

    private var icons: XCUIElementQuery {
        app.descendants(matching: .any).matching(identifier: AccessibilityIdentifiers.dependentErrorIcon)
    }
}
