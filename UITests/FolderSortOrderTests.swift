import XCTest

@MainActor
final class FolderSortOrderTests: SolvrUITestCase {
    private let budgets = UUID()
    private let trips = UUID()

    func testTheSortOrderMenuStartsAlphabeticalAndSitsClearOfTheWindowButtons() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        isolated.launch()
        let app = isolated.app

        let menu = sortOrderMenu(of: app)
        XCTAssertEqual(menu.value as? String, "Alphabetical")
        menu.click()
        XCTAssertTrue(app.menuItems["Manual"].waitForExistence(timeout: 10))
        let titles = menu.menuItems.allElementsBoundByIndex.map(\.title).filter { !$0.isEmpty }
        XCTAssertEqual(titles, ["Alphabetical", "Last Edited", "Manual"])
        attachScreenshot(named: "sort-order-menu")
        app.typeKey(.escape, modifierFlags: [])

        let sidebar = app.descendants(matching: .any)[AccessibilityIdentifiers.sidebar].firstMatch
        let edge = app.descendants(matching: .any)[AccessibilityIdentifiers.sidebarResizeHandle].firstMatch
        let start = edge.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        start.click(forDuration: 0.2, thenDragTo: start.withOffset(CGVector(dx: -300, dy: 0)))
        XCTAssertEqual(sidebar.frame.width, 200, accuracy: 1)
        let lastWindowButton = app.windows.firstMatch.buttons[XCUIIdentifierFullScreenWindow]
        XCTAssertGreaterThan(menu.frame.minX, lastWindowButton.frame.maxX)
        XCTAssertLessThanOrEqual(menu.frame.maxX, sidebar.frame.maxX)
        attachScreenshot(named: "sidebar-at-minimum")
    }

    func testTheChosenSortOrderOrdersTheFoldersAndMoveToAndOutlivesTheApp() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        try writeFolder("Budgets", budgets, day: 1, in: isolated)
        try writeFolder("Trips", trips, day: 2, in: isolated)
        try writeSheet("Rent", folder: budgets, day: 3, in: isolated)
        try writeSheet("Lisbon", folder: trips, day: 4, in: isolated)
        isolated.launch()
        let app = isolated.app
        waitForFolders(["Budgets", "Trips"], in: app)

        choose("Last Edited", in: app)
        waitForFolders(["Trips", "Budgets"], in: app)
        sheetRow("Rent", in: app).click()
        typeInSheet("rent = 500", of: app)
        waitForFolders(["Budgets", "Trips"], in: app)

        choose("Manual", in: app)
        waitForFolders(["Budgets", "Trips"], in: app)
        createFolder("Home", in: app)
        waitForFolders(["Home", "Budgets", "Trips"], in: app)
        XCTAssertEqual(sortOrderMenu(of: app).value as? String, "Manual")

        sheetRow("Rent", in: app).rightClick()
        let moveTo = app.menuItems["Move to"]
        XCTAssertTrue(moveTo.waitForExistence(timeout: 10))
        moveTo.hover()
        XCTAssertTrue(moveTo.menuItems["No Folder"].waitForExistence(timeout: 10))
        let destinations = moveTo.menuItems.allElementsBoundByIndex.map(\.title).filter { !$0.isEmpty }
        XCTAssertEqual(destinations, ["Home", "Budgets", "Trips", "No Folder"])
        app.typeKey(.escape, modifierFlags: [])
        app.typeKey(.escape, modifierFlags: [])

        quit(app)
        isolated.launch()

        waitForFolders(["Home", "Budgets", "Trips"], in: app)
        XCTAssertEqual(sortOrderMenu(of: app).value as? String, "Manual")
        choose("Alphabetical", in: app)
        waitForFolders(["Budgets", "Home", "Trips"], in: app)
        choose("Manual", in: app)
        waitForFolders(["Home", "Budgets", "Trips"], in: app)
    }

    func testDraggingAFolderInManualReordersItAndMovesNoSheet() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        let home = UUID()
        try writeFolder("Budgets", budgets, day: 1, in: isolated)
        try writeFolder("Home", home, day: 2, in: isolated)
        try writeFolder("Trips", trips, day: 3, in: isolated)
        try writeSheet("Rent", folder: budgets, day: 4, in: isolated)
        try writeSheet("Lisbon", folder: trips, day: 5, in: isolated)
        isolated.launch()
        let app = isolated.app
        choose("Manual", in: app)
        waitForFolders(["Budgets", "Home", "Trips"], in: app)
        let sheets = try sheetContents(in: isolated)

        drag(folderRow("Trips", in: app), to: folderRow("Budgets", in: app))

        waitForFolders(["Trips", "Budgets", "Home"], in: app)
        XCTAssertEqual(try sheetContents(in: isolated), sheets)
        choose("Alphabetical", in: app)
        waitForFolders(["Budgets", "Home", "Trips"], in: app)
        choose("Manual", in: app)
        waitForFolders(["Trips", "Budgets", "Home"], in: app)
        quit(app)
        isolated.launch()
        waitForFolders(["Trips", "Budgets", "Home"], in: app)

        folderRow("Home", in: app).click()
        waitForValue(of: folderRow("Home", in: app), toBe: "closed")
        drag(sheetRow("Rent", in: app), to: folderRow("Home", in: app))
        waitForDisappearance(of: sheetRow("Rent", in: app))
        XCTAssertTrue(try sheetContents(in: isolated).contains { $0.contains("folder: \(home.uuidString)") && $0.contains("\"Rent\"") })
    }

    func testDraggingAFolderChangesNothingOutsideManual() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        try writeFolder("Budgets", budgets, day: 1, in: isolated)
        try writeFolder("Trips", trips, day: 2, in: isolated)
        try writeSheet("Lisbon", folder: trips, day: 5, in: isolated)
        isolated.launch()
        let app = isolated.app
        choose("Manual", in: app)
        drag(folderRow("Trips", in: app), to: folderRow("Budgets", in: app))
        waitForFolders(["Trips", "Budgets"], in: app)

        choose("Alphabetical", in: app)
        waitForFolders(["Budgets", "Trips"], in: app)
        drag(folderRow("Trips", in: app), to: folderRow("Budgets", in: app))
        waitForFolders(["Budgets", "Trips"], in: app)

        choose("Last Edited", in: app)
        waitForFolders(["Trips", "Budgets"], in: app)
        drag(folderRow("Budgets", in: app), to: folderRow("Trips", in: app))
        waitForFolders(["Trips", "Budgets"], in: app)

        choose("Manual", in: app)
        waitForFolders(["Trips", "Budgets"], in: app)
    }

    private func folderRow(_ name: String, in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)
            .matching(identifier: AccessibilityIdentifiers.folderRow)
            .matching(NSPredicate(format: "label == %@", name))
            .firstMatch
    }

    private func drag(_ source: XCUIElement, to target: XCUIElement) {
        XCTAssertTrue(source.waitForExistence(timeout: 10))
        XCTAssertTrue(target.waitForExistence(timeout: 10))
        // Released on arrival, the drop can reach the app seconds later.
        source.click(forDuration: 0.5, thenDragTo: target, withVelocity: .default, thenHoldForDuration: 0.5)
    }

    private func sheetContents(in isolated: IsolatedApp) throws -> Set<String> {
        let folder = isolated.folder.appending(path: "Sheets", directoryHint: .isDirectory)
        let files = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        return try Set(files.map { try String(contentsOf: $0, encoding: .utf8) })
    }

    private func sortOrderMenu(of app: XCUIApplication) -> XCUIElement {
        let menu = app.descendants(matching: .any)[AccessibilityIdentifiers.sortOrderMenu].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        return menu
    }

    private func choose(_ order: String, in app: XCUIApplication) {
        sortOrderMenu(of: app).click()
        let item = app.menuItems[order]
        XCTAssertTrue(item.waitForExistence(timeout: 10))
        item.click()
        waitForValue(of: sortOrderMenu(of: app), toBe: order)
    }

    private func createFolder(_ name: String, in app: XCUIApplication) {
        app.buttons[AccessibilityIdentifiers.newFolderButton].firstMatch.click()
        let dialog = app.descendants(matching: .any)[AccessibilityIdentifiers.newFolderDialog].firstMatch
        XCTAssertTrue(dialog.waitForExistence(timeout: 10))
        app.typeText(name)
        app.typeKey(.return, modifierFlags: [])
        waitForDisappearance(of: dialog)
    }

    /// Waits for the folder names, read from the top of the sidebar down.
    private func waitForFolders(_ names: [String], in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        let rows = app.descendants(matching: .any).matching(identifier: AccessibilityIdentifiers.folderRow)
        var shown: [String] = []
        let deadline = Date().addingTimeInterval(10)
        repeat {
            shown = rows.allElementsBoundByIndex.sorted { $0.frame.minY < $1.frame.minY }.map(\.label)
        } while shown != names && Date() < deadline
        XCTAssertEqual(shown, names, file: file, line: line)
    }

    private func sheetRow(_ title: String, in app: XCUIApplication) -> XCUIElement {
        app.buttons
            .matching(identifier: AccessibilityIdentifiers.sheetRow)
            .matching(NSPredicate(format: "label BEGINSWITH %@", title))
            .firstMatch
    }

    private func attachScreenshot(named name: String) {
        let attachment = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
    }

    private func writeFolder(_ name: String, _ id: UUID, day: Int, in isolated: IsolatedApp) throws {
        let folders = isolated.folder.appending(path: "Folders", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folders, withIntermediateDirectories: true)
        let record = ["name": name, "created": "2026-01-0\(day)T00:00:00.000Z"]
        try JSONEncoder().encode(record).write(to: folders.appending(path: "\(id.uuidString).json"))
    }

    private func writeSheet(_ title: String, folder: UUID, day: Int, in isolated: IsolatedApp) throws {
        let sheets = isolated.folder.appending(path: "Sheets", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: sheets, withIntermediateDirectories: true)
        let content = """
        ---
        title: "\(title)"
        created: 2026-01-0\(day)T00:00:00.000Z
        updated: 2026-01-0\(day)T00:00:00.000Z
        folder: \(folder.uuidString)
        ---

        """
        try content.write(to: sheets.appending(path: "\(UUID().uuidString).md"), atomically: true, encoding: .utf8)
    }
}
