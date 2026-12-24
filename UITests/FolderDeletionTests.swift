import XCTest

@MainActor
final class FolderDeletionTests: SolvrUITestCase {
    private let budgets = UUID()
    private let trips = UUID()
    private let taxes = UUID()

    func testTheFolderMenuHoldsExactlyItsFourItems() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        try writeFolder("Budgets", budgets, in: isolated)
        isolated.launch()
        let app = isolated.app

        let folder = folderRow("Budgets", in: app)
        XCTAssertTrue(folder.waitForExistence(timeout: 10))
        folder.rightClick()
        let delete = app.windows.menuItems["Delete Folder"].firstMatch
        XCTAssertTrue(delete.waitForExistence(timeout: 10))

        let items = app.windows.menus.firstMatch.menuItems.allElementsBoundByIndex.map(\.title).filter { !$0.isEmpty }
        XCTAssertEqual(items, ["Rename Folder", "Delete Folder", "New Folder", "New Sheet in Folder"])
    }

    func testTheFirstFolderDeletionAsksAlsoForAnEmptyFolderAndAgainAfterCancel() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        try writeFolder("Budgets", budgets, in: isolated)
        try writeFolder("Trips", trips, in: isolated)
        try writeSheet("Rent", folder: budgets, in: isolated)
        isolated.launch()
        let app = isolated.app

        for name in ["Budgets", "Budgets", "Trips"] {
            chooseDeleteFolder(name, in: app)
            let alert = app.sheets.firstMatch
            XCTAssertTrue(alert.waitForExistence(timeout: 10))
            XCTAssertTrue(alert.staticTexts["Delete \"\(name)\"?"].exists)
            XCTAssertTrue(alert.staticTexts["This folder and its sheets will be removed permanently and cannot be recovered."].exists)
            XCTAssertTrue(alert.buttons["Delete"].exists)
            alert.buttons["Cancel"].click()
            waitForDisappearance(of: alert)
            XCTAssertTrue(folderRow(name, in: app).exists)
        }
        XCTAssertTrue(sheetRow("Rent", in: app).exists)
    }

    func testAConfirmedSheetDeletionDoesNotConfirmFolderDeletion() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        try writeFolder("Budgets", budgets, in: isolated)
        try writeSheet("Notes", in: isolated)
        try writeSheet("Other", in: isolated)
        isolated.launch()
        let app = isolated.app

        XCTAssertTrue(sheetRow("Notes", in: app).waitForExistence(timeout: 10))
        sheetRow("Notes", in: app).rightClick()
        app.windows.menuItems["Delete"].firstMatch.click()
        confirmDeletion(in: app)
        waitForDisappearance(of: sheetRow("Notes", in: app))
        chooseDeleteFolder("Budgets", in: app)

        XCTAssertTrue(app.sheets.firstMatch.staticTexts["Delete \"Budgets\"?"].waitForExistence(timeout: 10))
    }

    func testDeletedFoldersStayDeletedAndOnlyTheFirstDeletionAsks() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        try writeFolder("Budgets", budgets, in: isolated)
        try writeFolder("Taxes", taxes, in: isolated)
        try writeFolder("Trips", trips, in: isolated)
        try writeSheet("Rent", folder: budgets, in: isolated)
        try writeSheet("Lisbon", folder: trips, in: isolated)
        isolated.launch()
        let app = isolated.app

        chooseDeleteFolder("Budgets", in: app)
        confirmDeletion(in: app)
        waitForDisappearance(of: folderRow("Budgets", in: app))
        waitForDisappearance(of: sheetRow("Rent", in: app))
        chooseDeleteFolder("Taxes", in: app)
        waitForDisappearance(of: folderRow("Taxes", in: app))
        XCTAssertFalse(app.sheets.firstMatch.exists)
        quit(app)
        isolated.launch()

        XCTAssertTrue(sheetRow("Lisbon", in: app).waitForExistence(timeout: 10))
        XCTAssertFalse(folderRow("Budgets", in: app).exists)
        XCTAssertFalse(folderRow("Taxes", in: app).exists)
        XCTAssertFalse(sheetRow("Rent", in: app).exists)
        chooseDeleteFolder("Trips", in: app)
        waitForDisappearance(of: folderRow("Trips", in: app))
        XCTAssertFalse(app.sheets.firstMatch.exists)
    }

    func testDeletingTheFolderOfTheOpenSheetOpensTheMostRecentlyEditedSheet() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        try writeFolder("Budgets", budgets, in: isolated)
        try writeSheet("Newest", updated: "2026-03-01", in: isolated)
        try writeSheet("Rent", folder: budgets, updated: "2026-02-01", in: isolated)
        try writeSheet("Oldest", updated: "2026-01-01", in: isolated)
        isolated.launch()
        let app = isolated.app

        XCTAssertTrue(sheetRow("Rent", in: app).waitForExistence(timeout: 10))
        sheetRow("Rent", in: app).click()
        waitForValue(of: app.textFields["Title"], toBe: "Rent")
        chooseDeleteFolder("Budgets", in: app)
        confirmDeletion(in: app)

        waitForValue(of: app.textFields["Title"], toBe: "Newest")
    }

    func testDeletingTheLastSheetsOpensANewSheetInNoFolder() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        try writeFolder("Budgets", budgets, in: isolated)
        try writeSheet("Rent", folder: budgets, in: isolated)
        isolated.launch()
        let app = isolated.app

        chooseDeleteFolder("Budgets", in: app)
        confirmDeletion(in: app)

        XCTAssertTrue(sheetRow("Untitled", in: app).waitForExistence(timeout: 10))
        waitForValue(of: app.textFields["Title"], toBe: "Untitled")
        let sheets = isolated.folder.appending(path: "Sheets", directoryHint: .isDirectory)
        let files = try FileManager.default.contentsOfDirectory(at: sheets, includingPropertiesForKeys: nil)
        XCTAssertEqual(files.count, 1)
        XCTAssertFalse(try String(contentsOf: XCTUnwrap(files.first), encoding: .utf8).contains("folder:"))
    }

    func testAFolderDeletedInOneMainWindowDisappearsFromTheOther() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        try writeFolder("Budgets", budgets, in: isolated)
        isolated.launch()
        let app = isolated.app
        XCTAssertTrue(mainWindows(of: app).firstMatch.waitForExistence(timeout: 10))
        app.typeKey("n", modifierFlags: .command)
        XCTAssertTrue(mainWindows(of: app).element(boundBy: 1).waitForExistence(timeout: 10))

        chooseDeleteFolder("Budgets", in: app)
        confirmDeletion(in: app)

        for index in 0 ..< 2 {
            let row = mainWindows(of: app).element(boundBy: index)
                .descendants(matching: .any)[AccessibilityIdentifiers.folderRow]
            waitForDisappearance(of: row)
        }
    }

    private func chooseDeleteFolder(_ name: String, in app: XCUIApplication) {
        let folder = folderRow(name, in: app)
        XCTAssertTrue(folder.waitForExistence(timeout: 10))
        waitForHittability(of: folder, true)
        folder.rightClick()
        let item = app.windows.menuItems["Delete Folder"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10))
        item.click()
    }

    private func confirmDeletion(in app: XCUIApplication) {
        let delete = app.sheets.firstMatch.buttons["Delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: 10))
        delete.click()
    }

    private func folderRow(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(identifier: AccessibilityIdentifiers.folderRow)
            .matching(NSPredicate(format: "label == %@", name))
            .firstMatch
    }

    private func sheetRow(_ title: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons
            .matching(identifier: AccessibilityIdentifiers.sheetRow)
            .matching(NSPredicate(format: "label BEGINSWITH %@", title))
            .firstMatch
    }

    private func writeFolder(_ name: String, _ id: UUID, in isolated: IsolatedApp) throws {
        let folders = isolated.folder.appending(path: "Folders", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folders, withIntermediateDirectories: true)
        let record = ["name": name, "created": "2026-01-01T00:00:00.000Z"]
        try JSONEncoder().encode(record).write(to: folders.appending(path: "\(id.uuidString).json"))
    }

    private func writeSheet(_ title: String, folder: UUID? = nil, updated: String = "2026-01-01", in isolated: IsolatedApp) throws {
        let sheets = isolated.folder.appending(path: "Sheets", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: sheets, withIntermediateDirectories: true)
        let folderLine = folder.map { "\nfolder: \($0.uuidString)" } ?? ""
        let content = """
        ---
        title: "\(title)"
        created: 2026-01-01T00:00:00.000Z
        updated: \(updated)T00:00:00.000Z\(folderLine)
        ---

        """
        try content.write(to: sheets.appending(path: "\(UUID().uuidString).md"), atomically: true, encoding: .utf8)
    }
}
