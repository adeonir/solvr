import XCTest

@MainActor
final class FolderTests: SolvrUITestCase {
    func testNewFolderDialogCreatesAFolderWithTheTypedName() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        isolated.launch()
        let app = isolated.app

        let dialog = openNewFolderDialog(in: app)
        XCTAssertTrue(dialog.staticTexts["New Folder"].exists)
        XCTAssertEqual(nameField(of: app).value as? String, "New Folder")
        XCTAssertTrue(dialog.buttons["Cancel"].exists)
        // Typing with no click replaces the name only when the whole name is selected.
        app.typeText("Budgets")
        XCTAssertEqual(nameField(of: app).value as? String, "Budgets")
        dialog.buttons["Create"].click()

        waitForDisappearance(of: dialog)
        XCTAssertTrue(folderRows(of: app).firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(folderNames(of: app), ["Budgets"])
        XCTAssertEqual(folderRows(of: app).firstMatch.value as? String, "open")
    }

    func testPressingReturnCreatesOneFolderThatIsStillThereAfterTheNextLaunch() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        isolated.launch()
        let app = isolated.app

        createFolder("Budgets", in: app)
        XCTAssertEqual(folderNames(of: app), ["Budgets"])
        createFolder("Budgets", in: app)
        XCTAssertEqual(folderNames(of: app), ["Budgets", "Budgets"])

        quit(app)
        isolated.launch()

        XCTAssertTrue(folderRows(of: app).firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(folderNames(of: app), ["Budgets", "Budgets"])
    }

    func testCancelAndEscCreateNoFolder() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        isolated.launch()
        let app = isolated.app

        var dialog = openNewFolderDialog(in: app)
        dialog.buttons["Cancel"].click()
        waitForDisappearance(of: dialog)

        dialog = openNewFolderDialog(in: app)
        app.typeKey(.escape, modifierFlags: [])
        waitForDisappearance(of: dialog)

        XCTAssertEqual(folderRows(of: app).count, 0)
    }

    func testABlankNameCannotBeCreated() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        isolated.launch()
        let app = isolated.app

        let dialog = openNewFolderDialog(in: app)
        let create = dialog.buttons["Create"]
        app.typeKey(.delete, modifierFlags: [])
        XCTAssertFalse(create.isEnabled)
        app.typeText("   ")
        XCTAssertFalse(create.isEnabled)
        app.typeKey(.return, modifierFlags: [])
        XCTAssertTrue(dialog.exists)
        app.typeText("a")
        XCTAssertTrue(create.isEnabled)
        XCTAssertEqual(folderRows(of: app).count, 0)
    }

    func testFoldersAppearInAlphabeticalOrderAboveTheSheets() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        try writeFolders(["Folder 10", "folder 2", "Budget", "Água"], in: isolated)
        isolated.launch()
        let app = isolated.app

        XCTAssertTrue(folderRows(of: app).firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(folderNames(of: app), ["Água", "Budget", "folder 2", "Folder 10"])
        let lastFolder = folderRows(of: app).element(boundBy: 3)
        let sheet = app.buttons[AccessibilityIdentifiers.sheetRow]
        XCTAssertTrue(sheet.waitForExistence(timeout: 10))
        XCTAssertGreaterThan(sheet.frame.minY, lastFolder.frame.maxY)
    }

    func testAFolderCreatedInOneMainWindowAppearsInTheOther() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        isolated.launch()
        let app = isolated.app
        XCTAssertTrue(mainWindows(of: app).firstMatch.waitForExistence(timeout: 10))
        app.typeKey("n", modifierFlags: .command)
        XCTAssertTrue(mainWindows(of: app).element(boundBy: 1).waitForExistence(timeout: 10))

        createFolder("Budgets", in: app)

        for index in 0 ..< 2 {
            let row = mainWindows(of: app).element(boundBy: index)
                .descendants(matching: .any)[AccessibilityIdentifiers.folderRow]
            XCTAssertTrue(row.waitForExistence(timeout: 10))
            XCTAssertEqual(row.label, "Budgets")
        }
    }

    private func openNewFolderDialog(in app: XCUIApplication) -> XCUIElement {
        let button = app.buttons[AccessibilityIdentifiers.newFolderButton].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 10))
        button.click()
        let dialog = app.descendants(matching: .any)[AccessibilityIdentifiers.newFolderDialog].firstMatch
        XCTAssertTrue(dialog.waitForExistence(timeout: 10))
        return dialog
    }

    private func createFolder(_ name: String, in app: XCUIApplication) {
        let dialog = openNewFolderDialog(in: app)
        app.typeText(name)
        app.typeKey(.return, modifierFlags: [])
        waitForDisappearance(of: dialog)
    }

    private func nameField(of app: XCUIApplication) -> XCUIElement {
        app.textFields[AccessibilityIdentifiers.newFolderName]
    }

    private func folderRows(of app: XCUIApplication) -> XCUIElementQuery {
        app.descendants(matching: .any).matching(identifier: AccessibilityIdentifiers.folderRow)
    }

    /// The folder names from the top of the sidebar down.
    private func folderNames(of app: XCUIApplication) -> [String] {
        folderRows(of: app).allElementsBoundByIndex
            .sorted { $0.frame.minY < $1.frame.minY }
            .map(\.label)
    }

    private func writeFolders(_ names: [String], in isolated: IsolatedApp) throws {
        let folders = isolated.folder.appending(path: "Folders", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folders, withIntermediateDirectories: true)
        for (index, name) in names.enumerated() {
            let record = ["name": name, "created": "2026-01-0\(index + 1)T00:00:00.000Z"]
            try JSONEncoder().encode(record).write(to: folders.appending(path: "\(UUID().uuidString).json"))
        }
    }
}
