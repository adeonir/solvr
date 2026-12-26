import XCTest

@MainActor
final class FolderRenameTests: SolvrUITestCase {
    private let budgets = UUID()

    override func prepareInitialState() throws {
        try writeFolder("Budgets", budgets, in: isolated)
    }

    func testReturnRenamesTheFolder() {
        let field = startRenaming()
        XCTAssertEqual(field.value as? String, "Budgets")

        app.typeText("Home\r")

        waitForDisappearance(of: field)
        XCTAssertTrue(folderRow("Home", in: app).waitForExistence(timeout: 10))
        XCTAssertFalse(folderRow("Budgets", in: app).exists)
    }

    func testEscKeepsThePreviousName() {
        let field = startRenaming()
        app.typeText("Home")

        app.typeKey(.escape, modifierFlags: [])

        waitForDisappearance(of: field)
        XCTAssertTrue(folderRow("Budgets", in: app).waitForExistence(timeout: 10))
    }

    func testClosingTheWindowDuringARenameSavesTheTypedName() {
        _ = startRenaming()
        app.typeText("Home")

        closeFrontWindow(of: app)

        waitForDisappearance(of: mainWindows(of: app).firstMatch)
        XCTAssertTrue(waitUntil { content(of: folderFile).contains("\"Home\"") })
    }

    func testQuittingDuringARenameSavesTheTypedName() {
        _ = startRenaming()
        app.typeText("Trips")

        quit(app)

        XCTAssertTrue(content(of: folderFile).contains("\"Trips\""))
    }

    private var folderFile: URL {
        isolated.folder.appending(path: "Folders/\(budgets.uuidString).json")
    }

    private func startRenaming() -> XCUIElement {
        openFolderMenu("Budgets", in: app)
        let item = app.menuItems["Rename Folder"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10))
        item.click()
        let field = app.textFields[AccessibilityIdentifiers.folderNameField].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        return field
    }
}
