import XCTest

@MainActor
final class DependentErrorTests: SolvrUITestCase {
    /// The first line causes the error, and the two lines below it depend on it.
    override func prepareInitialState() throws {
        try writeSheet("Bill split", text: "ratio = 1 / 0\nratio * 2\nratio * 3", day: 1, in: isolated)
    }

    func testHoveringOverTheIconOfADependentLineShowsItsMessage() {
        let icons = app.descendants(matching: .any).matching(identifier: AccessibilityIdentifiers.dependentErrorIcon)
        XCTAssertTrue(waitUntil { icons.count == 2 })
        XCTAssertLessThan(icons.element(boundBy: 0).frame.maxY, icons.element(boundBy: 1).frame.maxY)

        icons.element(boundBy: 0).hover()

        // macOS exposes the tooltip without its text, which the label of the icon repeats.
        XCTAssertTrue(app.helpTags.firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(icons.element(boundBy: 0).label, "Depends on an error")
    }
}
