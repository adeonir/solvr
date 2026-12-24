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
        attachScreenshot(of: app)
        // Typing with no click replaces the name only when the whole name is selected.
        app.typeText("Home\r")

        waitForDisappearance(of: field)
        XCTAssertTrue(folderRow("Home", in: app).waitForExistence(timeout: 10))
        XCTAssertGreaterThan(sheetRow(of: app).frame.minY, folderRow("Home", in: app).frame.minY)
        quit(app)
        isolated.launch()

        XCTAssertTrue(folderRow("Home", in: app).waitForExistence(timeout: 10))
        XCTAssertTrue(sheetRow(of: app).exists)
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

    func testAFolderRenamedInOneMainWindowShowsTheNewNameInTheOther() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        try writeFolder("Budgets", budgets, in: isolated)
        isolated.launch()
        let app = isolated.app
        XCTAssertTrue(mainWindows(of: app).firstMatch.waitForExistence(timeout: 10))
        app.typeKey("n", modifierFlags: .command)
        XCTAssertTrue(mainWindows(of: app).element(boundBy: 1).waitForExistence(timeout: 10))

        _ = startRenaming("Budgets", in: app)
        app.typeText("Home\r")

        for index in 0 ..< 2 {
            let row = mainWindows(of: app).element(boundBy: index)
                .descendants(matching: .any)[AccessibilityIdentifiers.folderRow]
            XCTAssertTrue(row.waitForExistence(timeout: 10))
            XCTAssertEqual(row.label, "Home")
        }
    }

    func testNewFolderInTheFolderMenuOpensTheDialog() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        try writeFolder("Budgets", budgets, in: isolated)
        isolated.launch()
        let app = isolated.app

        let folder = folderRow("Budgets", in: app)
        XCTAssertTrue(folder.waitForExistence(timeout: 10))
        folder.rightClick()
        // The File menu can hold items of its own, so the item is looked up outside the menu bar.
        let item = app.windows.menuItems["New Folder"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10))
        item.click()

        let dialog = app.descendants(matching: .any)[AccessibilityIdentifiers.newFolderDialog].firstMatch
        XCTAssertTrue(dialog.waitForExistence(timeout: 10))
        XCTAssertTrue(dialog.staticTexts["New Folder"].exists)
    }

    private func startRenaming(_ name: String, in app: XCUIApplication) -> XCUIElement {
        let folder = folderRow(name, in: app)
        XCTAssertTrue(folder.waitForExistence(timeout: 10))
        folder.rightClick()
        let item = app.menuItems["Rename Folder"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10))
        item.click()
        let field = app.textFields[AccessibilityIdentifiers.folderNameField].firstMatch
        XCTAssertTrue(field.waitForExistence(timeout: 10))
        return field
    }

    private func attachScreenshot(of app: XCUIApplication) {
        let attachment = XCTAttachment(screenshot: mainWindows(of: app).firstMatch.screenshot())
        attachment.name = "rename-folder"
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func folderRow(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(identifier: AccessibilityIdentifiers.folderRow)
            .matching(NSPredicate(format: "label == %@", name))
            .firstMatch
    }

    private func sheetRow(of app: XCUIApplication) -> XCUIElement {
        app.buttons[AccessibilityIdentifiers.sheetRow].firstMatch
    }

    private func writeFolder(_ name: String, _ id: UUID, in isolated: IsolatedApp) throws {
        let folders = isolated.folder.appending(path: "Folders", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folders, withIntermediateDirectories: true)
        let record = ["name": name, "created": "2026-01-01T00:00:00.000Z"]
        try JSONEncoder().encode(record).write(to: folders.appending(path: "\(id.uuidString).json"))
    }

    private func writeSheet(_ title: String, folder: UUID, in isolated: IsolatedApp) throws {
        let sheets = isolated.folder.appending(path: "Sheets", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: sheets, withIntermediateDirectories: true)
        let content = """
        ---
        title: "\(title)"
        created: 2026-01-01T00:00:00.000Z
        updated: 2026-01-01T00:00:00.000Z
        folder: \(folder.uuidString)
        ---

        """
        try content.write(to: sheets.appending(path: "\(UUID().uuidString).md"), atomically: true, encoding: .utf8)
    }
}
