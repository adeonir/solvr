import XCTest

@MainActor
final class SheetTitleTests: SolvrUITestCase {
    override func prepareInitialState() throws {
        try writeSheet("Rent", day: 2, in: isolated)
        try writeSheet("Notes", day: 1, in: isolated)
    }

    func testClickingAnotherSheetKeepsTheTypedTitle() {
        typeTitle("June")

        sheetRow("Notes", in: app).click()

        waitForValue(of: app.textFields["Title"], toBe: "Notes")
        XCTAssertTrue(sheetRow("June", in: app).waitForExistence(timeout: 10))
    }

    func testEscKeepsThePreviousTitle() {
        typeTitle("June")

        app.typeKey(.escape, modifierFlags: [])

        waitForValue(of: app.textFields["Title"], toBe: "Rent")
    }

    private func typeTitle(_ title: String) {
        let field = app.textFields["Title"]
        field.click()
        app.typeKey("a", modifierFlags: .command)
        app.typeText(title)
        waitForValue(of: field, toBe: title)
    }
}
