import XCTest

final class SheetTitleTests: SolvrUITestCase {
    func testOpeningAnotherSheetKeepsTheTypedTitle() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        try writeSheet("Rent", day: 2, in: isolated)
        try writeSheet("Notes", day: 1, in: isolated)
        isolated.launch()
        let app = isolated.app
        waitForValue(of: app.textFields["Title"], toBe: "Rent")

        typeTitle("June", in: app)
        sheetRow("Notes", in: app).click()
        waitForValue(of: app.textFields["Title"], toBe: "Notes")
        XCTAssertTrue(sheetRow("June", in: app).waitForExistence(timeout: 10))

        typeTitle("July", in: app)
        app.typeKey("n", modifierFlags: .command)
        waitForValue(of: app.textFields["Title"], toBe: "Untitled")
        XCTAssertTrue(sheetRow("July", in: app).waitForExistence(timeout: 10))
        XCTAssertFalse(sheetRow("Notes", in: app).exists)
    }

    func testClosingTheWindowOrQuittingKeepsTheTypedTitle() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        try writeSheet("Rent", in: isolated)
        isolated.launch()
        let app = isolated.app
        waitForValue(of: app.textFields["Title"], toBe: "Rent")

        typeTitle("June", in: app)
        closeFrontWindow(of: app)
        waitForDisappearance(of: mainWindows(of: app).firstMatch)
        openSolvrAgain()
        XCTAssertTrue(sheetRow("June", in: app).waitForExistence(timeout: 10))
        waitForValue(of: app.textFields["Title"], toBe: "June")

        typeTitle("July", in: app)
        quit(app)
        isolated.launch()
        XCTAssertTrue(sheetRow("July", in: app).waitForExistence(timeout: 10))
        waitForValue(of: app.textFields["Title"], toBe: "July")
    }

    func testEscAndABlankTitleKeepThePreviousTitle() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        try writeSheet("Rent", day: 2, in: isolated)
        try writeSheet("Notes", day: 1, in: isolated)
        isolated.launch()
        let app = isolated.app
        waitForValue(of: app.textFields["Title"], toBe: "Rent")

        typeTitle("June", in: app)
        app.typeKey(.escape, modifierFlags: [])
        waitForValue(of: app.textFields["Title"], toBe: "Rent")

        typeTitle("   ", in: app)
        sheetRow("Notes", in: app).click()
        waitForValue(of: app.textFields["Title"], toBe: "Notes")
        XCTAssertTrue(sheetRow("Rent", in: app).exists)
        XCTAssertFalse(sheetRow("June", in: app).exists)
    }

    private func typeTitle(_ title: String, in app: XCUIApplication) {
        let field = app.textFields["Title"]
        field.click()
        app.typeKey("a", modifierFlags: .command)
        app.typeText(title)
        waitForValue(of: field, toBe: title)
    }
}
