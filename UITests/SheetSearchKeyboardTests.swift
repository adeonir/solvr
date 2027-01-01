import XCTest

@MainActor
final class SheetSearchKeyboardTests: SolvrUITestCase {
    override func prepareInitialState() throws {
        let folder = UUID()
        try writeFolder("Finances", folder, in: isolated)
        try writeSheet("Rent Estimate", text: "rent = 900", folder: folder, in: isolated)
        let otherLines = String(repeating: "//\n", count: 75)
        try writeSheet("Budget", text: otherLines + "// rent first\n" + otherLines + "// rent later", in: isolated)
        try writeSheet("Open Calculation", text: "1200 + 300", day: 2, in: isolated)
    }

    func testArrowKeysBrowseResultsWithoutOpeningAndReturnOpensSelectedAtFirstMatch() {
        let search = app.textFields["Search"]
        search.click()
        search.typeText("rent")
        XCTAssertTrue(sheetRow("Budget", in: app).waitForExistence(timeout: 5))
        let title = app.textFields["Title"]

        for key in [XCUIKeyboardKey.downArrow, .downArrow, .upArrow, .downArrow, .downArrow] as [XCUIKeyboardKey] {
            app.typeKey(key, modifierFlags: [])
            XCTAssertEqual(title.value as? String, "Open Calculation")
        }

        app.typeKey(.return, modifierFlags: [])

        waitForValue(of: title, toBe: "Budget")
        XCTAssertEqual(search.value as? String, "rent")
        XCTAssertTrue(sheetRow("Budget", in: app).isHittable)
        let editor = app.textViews.firstMatch
        XCTAssertTrue(waitUntil { editor.frame.minY < title.frame.minY }, "Return should scroll the editor")
        app.typeText("X")
        XCTAssertTrue(waitUntil { (editor.value as? String)?.contains("// Xrent first\n") == true },
                      "Typing after Return should insert at the first match without selecting it")
    }

    func testUpAsFirstPressSelectsFirstResultAndReturnWithoutArrowsOpensFirst() {
        let search = app.textFields["Search"]
        search.click()
        search.typeText("rent")
        XCTAssertTrue(sheetRow("Rent Estimate", in: app).waitForExistence(timeout: 5))
        let title = app.textFields["Title"]

        app.typeKey(.upArrow, modifierFlags: [])
        XCTAssertEqual(title.value as? String, "Open Calculation")
        app.typeKey(.return, modifierFlags: [])
        waitForValue(of: title, toBe: "Rent Estimate")

        search.click()
        search.typeKey("a", modifierFlags: .command)
        search.typeText("budget")
        XCTAssertTrue(sheetRow("Budget", in: app).waitForExistence(timeout: 5))
        app.typeKey(.return, modifierFlags: [])
        waitForValue(of: title, toBe: "Budget")
    }

    func testChangingQueryResetsArrowSelection() {
        let search = app.textFields["Search"]
        search.click()
        search.typeText("rent")
        XCTAssertTrue(sheetRow("Budget", in: app).waitForExistence(timeout: 5))
        let title = app.textFields["Title"]

        app.typeKey(.downArrow, modifierFlags: [])
        app.typeKey(.downArrow, modifierFlags: [])
        XCTAssertEqual(title.value as? String, "Open Calculation")

        search.typeKey("a", modifierFlags: .command)
        search.typeText("ren")
        XCTAssertTrue(sheetRow("Budget", in: app).waitForExistence(timeout: 5))
        app.typeKey(.return, modifierFlags: [])

        waitForValue(of: title, toBe: "Rent Estimate")
    }

    func testReturnWithNoResultsKeepsTheOpenSheetAndSearchFocus() throws {
        let search = app.textFields["Search"]
        search.click()
        search.typeText("unmatched")
        XCTAssertTrue(app.staticTexts["No Results"].waitForExistence(timeout: 5))
        let queryBeforeReturn = try XCTUnwrap(search.value as? String)

        app.typeKey(.return, modifierFlags: [])

        waitForValue(of: app.textFields["Title"], toBe: "Open Calculation")
        app.typeText("z")
        XCTAssertTrue(waitUntil { search.value as? String == queryBeforeReturn + "z" })
    }
}
