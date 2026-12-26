import XCTest

@MainActor
final class FolderRenameTests: SolvrUITestCase {
    private var field: XCUIElement {
        app.textFields[AccessibilityIdentifiers.folderNameField].firstMatch
    }

    override func prepareInitialState() throws {
        try writeFolder("Budgets", UUID(), in: isolated)
    }

    override func prepareInterface() {
        openFolderMenu("Budgets", in: app)
        chooseFromOpenMenu("Rename Folder")
        waitForValue(of: field, toBe: "Budgets")
        app.typeText("Home")
        waitForValue(of: field, toBe: "Home")
    }

    func testReturnRenamesTheFolder() {
        app.typeKey(.return, modifierFlags: [])

        waitForDisappearance(of: field)
        XCTAssertTrue(folderRow("Home", in: app).waitForExistence(timeout: 10))
        XCTAssertFalse(folderRow("Budgets", in: app).exists)
    }

    func testEscKeepsThePreviousName() {
        app.typeKey(.escape, modifierFlags: [])

        waitForDisappearance(of: field)
        XCTAssertTrue(folderRow("Budgets", in: app).waitForExistence(timeout: 10))
    }
}
