import XCTest

@MainActor
final class FolderRenameTests: SolvrUITestCase {
    private let budgets = UUID()

    func testRenamingAFolderKeepsItsSheetsAndTheNameAfterTheNextLaunch() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        try writeFolder("Budgets", budgets, in: isolated)
        try writeSheet("Rent", folder: budgets, in: isolated)
        isolated.launch()
        let app = isolated.app

        let field = startRenaming("Budgets", in: app)
        XCTAssertEqual(field.value as? String, "Budgets")
        app.typeText("Home\r")

        waitForDisappearance(of: field)
        XCTAssertTrue(folderRow("Home", in: app).waitForExistence(timeout: 10))
        folderRow("Home", in: app).click()
        waitForDisappearance(of: sheetRow("Rent", in: app))
        folderRow("Home", in: app).click()
        XCTAssertTrue(sheetRow("Rent", in: app).waitForExistence(timeout: 10))
        quit(app)
        isolated.launch()

        XCTAssertTrue(folderRow("Home", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(sheetRow("Rent", in: app).exists)
        XCTAssertFalse(folderRow("Budgets", in: app).exists)
    }

    func testEscAndABlankNameKeepThePreviousName() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        try writeFolder("Budgets", budgets, in: isolated)
        isolated.launch()
        let app = isolated.app

        var field = startRenaming("Budgets", in: app)
        app.typeText("Home")
        app.typeKey(.escape, modifierFlags: [])
        waitForDisappearance(of: field)
        XCTAssertTrue(folderRow("Budgets", in: app).waitForExistence(timeout: 10))

        field = startRenaming("Budgets", in: app)
        app.typeKey(.delete, modifierFlags: [])
        app.typeText("\r")
        waitForDisappearance(of: field)
        XCTAssertTrue(folderRow("Budgets", in: app).waitForExistence(timeout: 10))

        field = startRenaming("Budgets", in: app)
        app.typeText("   \r")
        waitForDisappearance(of: field)
        XCTAssertTrue(folderRow("Budgets", in: app).waitForExistence(timeout: 10))
    }

    func testClosingTheWindowOrQuittingDuringARenameKeepsTheTypedName() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        try writeFolder("Budgets", budgets, in: isolated)
        isolated.launch()
        let app = isolated.app

        _ = startRenaming("Budgets", in: app)
        app.typeText("Home")
        closeFrontWindow(of: app)
        waitForDisappearance(of: mainWindows(of: app).firstMatch)
        openSolvrAgain()
        XCTAssertTrue(folderRow("Home", in: app).waitForExistence(timeout: 10))

        _ = startRenaming("Home", in: app)
        app.typeText("Trips")
        quit(app)
        isolated.launch()
        XCTAssertTrue(folderRow("Trips", in: app).waitForExistence(timeout: 10))
    }

    func testNewFolderInTheFolderMenuOpensTheDialog() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        try writeFolder("Budgets", budgets, in: isolated)
        isolated.launch()
        let app = isolated.app

        openFolderMenu("Budgets", in: app)
        let item = app.windows.menuItems["New Folder"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10))
        item.click()

        let dialog = app.descendants(matching: .any)[AccessibilityIdentifiers.newFolderDialog].firstMatch
        XCTAssertTrue(dialog.waitForExistence(timeout: 10))
        XCTAssertTrue(dialog.staticTexts["New Folder"].exists)
    }

    private func startRenaming(_ name: String, in app: XCUIApplication) -> XCUIElement {
        openFolderMenu(name, in: app)
        let item = app.menuItems["Rename Folder"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10))
        item.click()
        let field = app.textFields[AccessibilityIdentifiers.folderNameField].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        return field
    }
}
