import XCTest

@MainActor
final class SheetSearchOpeningTests: SolvrUITestCase {
    private let otherLines = String(repeating: "//\n", count: 75)

    override func prepareInitialState() throws {
        let text = otherLines + "// rent first\n" + otherLines + "// rent later"
        try writeSheet("Budget", text: text, in: isolated)
        try writeSheet("Open Calculation", text: "1200 + 300", day: 2, in: isolated)
    }

    func testClickOpensTheSheetAtTheFirstMatchWithTheEditorReadyToType() {
        let search = app.textFields["Search"]
        search.click()
        search.typeText("rent")

        let result = sheetRow("Budget", in: app)
        XCTAssertTrue(result.waitForExistence(timeout: 5))
        result.click()

        let title = app.textFields["Title"]
        waitForValue(of: title, toBe: "Budget")
        XCTAssertEqual(search.value as? String, "rent")
        XCTAssertTrue(result.isHittable)

        let editor = app.textViews.firstMatch
        XCTAssertTrue(waitUntil { editor.frame.minY < title.frame.minY }, "Opening the result should scroll the editor")
        app.typeText("X")
        XCTAssertTrue(waitUntil { (editor.value as? String)?.contains("// Xrent first\n") == true },
                      "Typing should insert text at the first match and keep the match intact")

        app.typeKey(.upArrow, modifierFlags: .command)
        app.typeText("Z")
        XCTAssertTrue(waitUntil { (editor.value as? String)?.hasPrefix("Z//\n") == true })
        XCTAssertGreaterThanOrEqual(editor.frame.minY, title.frame.maxY, "An edit should leave the editor at the top")

        result.click()
        XCTAssertTrue(waitUntil { editor.frame.minY < title.frame.minY }, "Clicking the open sheet again should scroll to the match")
        app.typeText("Y")
        XCTAssertTrue(waitUntil { (editor.value as? String)?.contains("// XYrent first\n") == true },
                      "Clicking again should place the insertion point at the first match")
    }
}
