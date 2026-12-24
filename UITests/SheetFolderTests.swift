import XCTest

@MainActor
final class SheetFolderTests: SolvrUITestCase {
    private let budgets = UUID()
    private let trips = UUID()

    func testMoveToListsTheFoldersInSidebarOrderThenNoFolder() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        try writeFolder("Trips", trips, in: isolated)
        try writeFolder("Budgets", budgets, in: isolated)
        try writeSheet("Rent", in: isolated)
        isolated.launch()
        let app = isolated.app

        let moveTo = openMoveTo(for: "Rent", in: app)
        let items = moveTo.menuItems.allElementsBoundByIndex.filter { !$0.title.isEmpty }
        XCTAssertEqual(items.map(\.title), ["Budgets", "Trips", "No Folder"])
        items[0].click()

        XCTAssertTrue(isInFolder("Rent", "Budgets", before: "Trips", in: app))
    }

    func testMoveToIsDisabledWithNoFolders() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        try writeSheet("Rent", in: isolated)
        isolated.launch()
        let app = isolated.app

        let row = sheetRow("Rent", in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.rightClick()
        let moveTo = app.menuItems["Move to"]
        XCTAssertTrue(moveTo.waitForExistence(timeout: 10))
        XCTAssertFalse(moveTo.isEnabled)
    }

    func testMovingASheetBetweenFoldersAndOutOfThem() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        try writeFolder("Budgets", budgets, in: isolated)
        try writeFolder("Trips", trips, in: isolated)
        let file = try writeSheet("Rent", folder: trips, in: isolated)
        isolated.launch()
        let app = isolated.app

        move("Rent", to: "Budgets", in: app)
        XCTAssertTrue(isInFolder("Rent", "Budgets", before: "Trips", in: app))
        folderRow("Trips", in: app).click()
        XCTAssertTrue(sheetRow("Rent", in: app).exists)

        move("Rent", to: "No Folder", in: app)
        XCTAssertGreaterThan(sheetRow("Rent", in: app).frame.minY, folderRow("Trips", in: app).frame.maxY)
        folderRow("Budgets", in: app).click()
        XCTAssertTrue(sheetRow("Rent", in: app).exists)
        XCTAssertFalse(try String(contentsOf: file, encoding: .utf8).contains("folder:"))
    }

    func testMovingTheOpenSheetKeepsItOpenWithTheTextJustTyped() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        try writeFolder("Budgets", budgets, in: isolated)
        let file = try writeSheet("Rent", in: isolated)
        isolated.launch()
        let app = isolated.app

        typeInSheet("rent = 500", of: app)
        move("Rent", to: "Budgets", in: app)

        XCTAssertEqual(sheetText(of: app), "rent = 500")
        XCTAssertEqual(app.textFields["Title"].value as? String, "Rent")
        let content = try String(contentsOf: file, encoding: .utf8)
        XCTAssertTrue(content.contains("folder: \(budgets.uuidString)"))
        XCTAssertTrue(content.hasSuffix("\n---\nrent = 500"))
    }

    func testClickingAFolderClosesAndOpensIt() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        try writeFolder("Budgets", budgets, in: isolated)
        try writeSheet("Rent", folder: budgets, in: isolated)
        isolated.launch()
        let app = isolated.app

        let folder = folderRow("Budgets", in: app)
        XCTAssertTrue(sheetRow("Rent", in: app).waitForExistence(timeout: 10))
        XCTAssertEqual(folder.value as? String, "open")
        folder.click()
        waitForDisappearance(of: sheetRow("Rent", in: app))
        XCTAssertEqual(folder.value as? String, "closed")
        folder.click()
        XCTAssertTrue(sheetRow("Rent", in: app).waitForExistence(timeout: 10))
        XCTAssertEqual(folder.value as? String, "open")
    }

    func testClosedFoldersStayClosedAfterTheNextLaunchAlsoWithTheOpenSheetInside() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        try writeFolder("Budgets", budgets, in: isolated)
        try writeFolder("Trips", trips, in: isolated)
        try writeSheet("Rent", folder: budgets, in: isolated)
        try writeSheet("Lisbon", folder: trips, in: isolated)
        isolated.launch()
        let app = isolated.app

        XCTAssertTrue(sheetRow("Lisbon", in: app).waitForExistence(timeout: 10))
        sheetRow("Lisbon", in: app).click()
        folderRow("Trips", in: app).click()
        waitForDisappearance(of: sheetRow("Lisbon", in: app))
        quit(app)
        isolated.launch()

        XCTAssertTrue(sheetRow("Rent", in: app).waitForExistence(timeout: 10))
        XCTAssertEqual(folderRow("Budgets", in: app).value as? String, "open")
        XCTAssertEqual(folderRow("Trips", in: app).value as? String, "closed")
        XCTAssertFalse(sheetRow("Lisbon", in: app).exists)
        XCTAssertEqual(app.textFields["Title"].value as? String, "Lisbon")
    }

    func testNewSheetGoesToTheFolderOfTheOpenSheetAndOpensThatFolder() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        try writeFolder("Budgets", budgets, in: isolated)
        try writeFolder("Trips", trips, in: isolated)
        try writeSheet("Rent", folder: budgets, in: isolated)
        isolated.launch()
        let app = isolated.app

        open("Rent", in: app)
        folderRow("Budgets", in: app).click()
        waitForDisappearance(of: sheetRow("Rent", in: app))
        app.buttons["New Sheet"].click()

        XCTAssertTrue(sheetRow("Untitled", in: app).waitForExistence(timeout: 10))
        waitForValue(of: app.textFields["Title"], toBe: "Untitled")
        XCTAssertEqual(folderRow("Budgets", in: app).value as? String, "open")
        XCTAssertTrue(isInFolder("Untitled", "Budgets", before: "Trips", in: app))
    }

    func testNewSheetBesideASheetInNoFolderBelongsToNoFolder() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        try writeFolder("Budgets", budgets, in: isolated)
        try writeSheet("Rent", folder: budgets, in: isolated)
        try writeSheet("Notes", in: isolated)
        isolated.launch()
        let app = isolated.app

        open("Notes", in: app)
        app.buttons["New Sheet"].click()

        XCTAssertTrue(sheetRow("Untitled", in: app).waitForExistence(timeout: 10))
        waitForValue(of: app.textFields["Title"], toBe: "Untitled")
        // The sheets of no folder start below the last sheet of the last folder.
        XCTAssertGreaterThan(sheetRow("Untitled", in: app).frame.minY, sheetRow("Rent", in: app).frame.maxY)
    }

    func testNewSheetInFolderCreatesTheSheetInTheClickedFolderAndOpensIt() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        try writeFolder("Budgets", budgets, in: isolated)
        try writeFolder("Trips", trips, in: isolated)
        try writeSheet("Rent", folder: budgets, in: isolated)
        isolated.launch()
        let app = isolated.app

        open("Rent", in: app)
        folderRow("Trips", in: app).click()
        waitForValue(of: folderRow("Trips", in: app), toBe: "closed")
        folderRow("Trips", in: app).rightClick()
        app.menuItems["New Sheet in Folder"].click()

        XCTAssertTrue(sheetRow("Untitled", in: app).waitForExistence(timeout: 10))
        waitForValue(of: app.textFields["Title"], toBe: "Untitled")
        XCTAssertEqual(folderRow("Trips", in: app).value as? String, "open")
        XCTAssertGreaterThan(sheetRow("Untitled", in: app).frame.minY, folderRow("Trips", in: app).frame.maxY)
    }

    func testDraggingASheetOntoAnOpenFolderPutsItThereAndKeepsItsDate() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        try writeFolder("Budgets", budgets, in: isolated)
        try writeFolder("Trips", trips, in: isolated)
        let file = try writeSheet("Rent", folder: trips, in: isolated)
        isolated.launch()
        let app = isolated.app

        drag("Rent", to: folderRow("Budgets", in: app), in: app)

        waitForContent(of: file) { [budgets] in $0.contains("folder: \(budgets.uuidString)") }
        XCTAssertTrue(try String(contentsOf: file, encoding: .utf8).contains("updated: 2026-01-01T00:00:00.000Z"))
        XCTAssertTrue(isInFolder("Rent", "Budgets", before: "Trips", in: app))
        // The row stamps the date in the time zone of the machine.
        let formatter = DateFormatter()
        formatter.dateFormat = "dd/MM/yy"
        let edited = try Date("2026-01-01T00:00:00Z", strategy: .iso8601)
        XCTAssertTrue(sheetRow("Rent", in: app).label.contains(formatter.string(from: edited)))
    }

    func testDraggingASheetOntoAClosedFolderPutsItThereAndKeepsTheFolderClosed() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        try writeFolder("Budgets", budgets, in: isolated)
        let file = try writeSheet("Rent", in: isolated)
        isolated.launch()
        let app = isolated.app
        let folder = folderRow("Budgets", in: app)
        XCTAssertTrue(folder.waitForExistence(timeout: 10))
        folder.click()

        drag("Rent", to: folder, in: app)

        waitForContent(of: file) { [budgets] in $0.contains("folder: \(budgets.uuidString)") }
        waitForDisappearance(of: sheetRow("Rent", in: app))
        XCTAssertEqual(folder.value as? String, "closed")
        folder.click()
        XCTAssertTrue(sheetRow("Rent", in: app).waitForExistence(timeout: 10))
    }

    func testDraggingTheOnlySheetBelowTheFoldersTakesItOutOfItsFolder() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        try writeFolder("Budgets", budgets, in: isolated)
        let file = try writeSheet("Rent", folder: budgets, in: isolated)
        isolated.launch()
        let app = isolated.app

        drag("Rent", to: app.descendants(matching: .any)[AccessibilityIdentifiers.areaBelowFolders], in: app)

        waitForContent(of: file) { !$0.contains("folder:") }
        folderRow("Budgets", in: app).click()
        XCTAssertTrue(sheetRow("Rent", in: app).exists)
    }

    func testClickingASheetStillOpensIt() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        try writeFolder("Budgets", budgets, in: isolated)
        try writeSheet("Rent", folder: budgets, in: isolated)
        try writeSheet("Lisbon", in: isolated)
        isolated.launch()
        let app = isolated.app

        for title in ["Rent", "Lisbon", "Rent"] {
            XCTAssertTrue(sheetRow(title, in: app).waitForExistence(timeout: 10))
            sheetRow(title, in: app).click()
            waitForValue(of: app.textFields["Title"], toBe: title)
        }
    }

    private func open(_ title: String, in app: XCUIApplication) {
        XCTAssertTrue(sheetRow(title, in: app).waitForExistence(timeout: 10))
        sheetRow(title, in: app).click()
        waitForValue(of: app.textFields["Title"], toBe: title)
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

    private func isInFolder(_ title: String, _ folder: String, before next: String, in app: XCUIApplication) -> Bool {
        let row = sheetRow(title, in: app).frame
        return row.minY >= folderRow(folder, in: app).frame.maxY && row.maxY <= folderRow(next, in: app).frame.minY
    }

    private func openMoveTo(for title: String, in app: XCUIApplication) -> XCUIElement {
        let row = sheetRow(title, in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        row.rightClick()
        let moveTo = app.menuItems["Move to"]
        XCTAssertTrue(moveTo.waitForExistence(timeout: 10))
        moveTo.hover()
        XCTAssertTrue(moveTo.menuItems["No Folder"].waitForExistence(timeout: 10))
        return moveTo
    }

    private func move(_ title: String, to destination: String, in app: XCUIApplication) {
        openMoveTo(for: title, in: app).menuItems[destination].click()
    }

    private func drag(_ title: String, to target: XCUIElement, in app: XCUIApplication) {
        let row = sheetRow(title, in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        XCTAssertTrue(target.waitForExistence(timeout: 10))
        row.click(forDuration: 0.5, thenDragTo: target)
    }

    private func waitForContent(of file: URL, _ matches: @escaping (String) -> Bool) {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate { _, _ in (try? String(contentsOf: file, encoding: .utf8)).map(matches) ?? false },
            object: nil
        )
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 10), .completed)
    }

    private func writeFolder(_ name: String, _ id: UUID, in isolated: IsolatedApp) throws {
        let folders = isolated.folder.appending(path: "Folders", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folders, withIntermediateDirectories: true)
        let record = ["name": name, "created": "2026-01-01T00:00:00.000Z"]
        try JSONEncoder().encode(record).write(to: folders.appending(path: "\(id.uuidString).json"))
    }

    @discardableResult
    private func writeSheet(_ title: String, folder: UUID? = nil, in isolated: IsolatedApp) throws -> URL {
        let sheets = isolated.folder.appending(path: "Sheets", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: sheets, withIntermediateDirectories: true)
        let file = sheets.appending(path: "\(UUID().uuidString).md")
        let folderLine = folder.map { "\nfolder: \($0.uuidString)" } ?? ""
        let content = """
        ---
        title: "\(title)"
        created: 2026-01-01T00:00:00.000Z
        updated: 2026-01-01T00:00:00.000Z\(folderLine)
        ---

        """
        try content.write(to: file, atomically: true, encoding: .utf8)
        return file
    }
}
