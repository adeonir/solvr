import XCTest

@MainActor
final class SheetTitleTests: SolvrUITestCase {
    override func prepareInitialState() throws {
        try writeSheet("Rent", day: 2, in: isolated)
        try writeSheet("Notes", day: 1, in: isolated)
        isolated.setPreference("confirmedFirstSheetDeletion", to: "YES")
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

    func testDeletingTheSheetFromItsMenuKeepsTheTypedTitle() {
        sheetRow("Rent", in: app).rightClick()
        XCTAssertTrue(sheetRow("June", in: app).waitForExistence(timeout: 5))
        chooseFromOpenMenu("Delete")

        let toggle = app.buttons[AccessibilityIdentifiers.recentlyDeletedToggle].firstMatch
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        toggle.click()
        let row = app.buttons[AccessibilityIdentifiers.deletedSheetRow].firstMatch
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertTrue(row.label.hasPrefix("June"), row.label)
    }

    func testEscKeepsThePreviousTitle() {
        app.typeKey(.escape, modifierFlags: [])

        waitForValue(of: app.textFields["Title"], toBe: "Rent")
    }
}
