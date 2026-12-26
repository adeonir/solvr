import XCTest

@MainActor
final class SheetTitleTests: SolvrUITestCase {
    override func prepareInitialState() throws {
        try writeSheet("Rent", day: 2, in: isolated)
        try writeSheet("Notes", day: 1, in: isolated)
    }

    override func prepareInterface() {
        let field = app.textFields["Title"]
        field.click()
        app.typeKey("a", modifierFlags: .command)
        app.typeText("June")
        waitForValue(of: field, toBe: "June")
    }

    func testClickingAnotherSheetKeepsTheTypedTitle() {
        sheetRow("Notes", in: app).click()

        waitForValue(of: app.textFields["Title"], toBe: "Notes")
        XCTAssertTrue(sheetRow("June", in: app).waitForExistence(timeout: 10))
    }

    func testEscKeepsThePreviousTitle() {
        app.typeKey(.escape, modifierFlags: [])

        waitForValue(of: app.textFields["Title"], toBe: "Rent")
    }
}
