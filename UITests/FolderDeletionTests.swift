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

        openFolderMenu("Budgets", in: app)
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
        try writeSheet("Newest", day: 3, in: isolated)
        try writeSheet("Rent", folder: budgets, day: 2, in: isolated)
        try writeSheet("Oldest", day: 1, in: isolated)
        isolated.launch()
        let app = isolated.app

        XCTAssertTrue(sheetRow("Rent", in: app).waitForExistence(timeout: 10))
        sheetRow("Rent", in: app).click()
        waitForValue(of: app.textFields["Title"], toBe: "Rent")
        chooseDeleteFolder("Budgets", in: app)
        confirmDeletion(in: app)

        waitForValue(of: app.textFields["Title"], toBe: "Newest")
    }

    func testDeletingTheOpenSheetOpensAnotherSheetOfItsFolder() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        try writeFolder("Budgets", budgets, in: isolated)
        try writeSheet("Rent", folder: budgets, day: 3, in: isolated)
        try writeSheet("Notes", day: 2, in: isolated)
        try writeSheet("Food", folder: budgets, day: 1, in: isolated)
        isolated.launch()
        let app = isolated.app

        waitForValue(of: app.textFields["Title"], toBe: "Rent")
        sheetRow("Rent", in: app).rightClick()
        app.windows.menuItems["Delete"].firstMatch.click()
        confirmDeletion(in: app)

        waitForValue(of: app.textFields["Title"], toBe: "Food")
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

    private func chooseDeleteFolder(_ name: String, in app: XCUIApplication) {
        openFolderMenu(name, in: app)
        let item = app.windows.menuItems["Delete Folder"].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 10))
        item.click()
    }

    private func confirmDeletion(in app: XCUIApplication) {
        let delete = app.sheets.firstMatch.buttons["Delete"]
        XCTAssertTrue(delete.waitForExistence(timeout: 10))
        delete.click()
    }
}
