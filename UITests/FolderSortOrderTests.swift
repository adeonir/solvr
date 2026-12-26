import XCTest

@MainActor
final class FolderSortOrderTests: SolvrUITestCase {
    private let home = UUID()
    private var rent: URL!

    /// Folders with no saved position come from the newest to the oldest in the manual sort order.
    override func prepareInitialState() throws {
        let budgets = UUID()
        try writeFolder("Budgets", budgets, day: 4, in: isolated)
        try writeFolder("Home", home, day: 3, in: isolated)
        try writeFolder("Trips", UUID(), day: 2, in: isolated)
        rent = try writeSheet("Rent", folder: budgets, in: isolated)
        isolated.setPreference("folderSortOrder", to: "manual")
    }

    func testTheSortOrderMenuHoldsTheThreeOrdersAndAppliesTheChosenOne() {
        waitForFolders(["Budgets", "Home", "Trips"])
        let menu = sortOrderMenu
        menu.click()
        let lastEdited = app.menuItems["Last Edited"]
        XCTAssertTrue(lastEdited.waitForExistence(timeout: 10))
        let titles = menu.menuItems.allElementsBoundByIndex.map(\.title).filter { !$0.isEmpty }
        XCTAssertEqual(titles, ["Alphabetical", "Last Edited", "Manual"])

        lastEdited.click()

        waitForValue(of: menu, toBe: "Last Edited")
        waitForFolders(["Home", "Trips", "Budgets"])
    }

    func testTheSortOrderMenuSitsClearOfTheWindowButtonsInTheNarrowestSidebar() {
        let menu = sortOrderMenu
        let sidebar = app.descendants(matching: .any)[AccessibilityIdentifiers.sidebar].firstMatch
        let edge = app.descendants(matching: .any)[AccessibilityIdentifiers.sidebarResizeHandle].firstMatch
        let start = edge.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))

        start.click(forDuration: 0.2, thenDragTo: start.withOffset(CGVector(dx: -300, dy: 0)))

        XCTAssertEqual(sidebar.frame.width, 200, accuracy: 1)
        let lastWindowButton = app.windows.firstMatch.buttons[XCUIIdentifierFullScreenWindow]
        XCTAssertGreaterThan(menu.frame.minX, lastWindowButton.frame.maxX)
        XCTAssertLessThanOrEqual(menu.frame.maxX, sidebar.frame.maxX)
    }

    func testDraggingAFolderInManualReordersIt() {
        drag(folderRow("Trips", in: app), to: folderRow("Budgets", in: app))

        waitForFolders(["Trips", "Budgets", "Home"])
    }

    func testDraggingASheetInManualMovesTheSheetAndNoFolder() {
        drag(sheetRow("Rent", in: app), to: folderRow("Home", in: app))

        XCTAssertTrue(waitUntil { content(of: rent).contains("folder: \(home.uuidString)") })
        waitForFolders(["Budgets", "Home", "Trips"])
    }

    private var sortOrderMenu: XCUIElement {
        let menu = app.descendants(matching: .any)[AccessibilityIdentifiers.sortOrderMenu].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 10))
        return menu
    }

    private func waitForFolders(_ names: [String], line: UInt = #line) {
        let rows = app.descendants(matching: .any).matching(identifier: AccessibilityIdentifiers.folderRow)
        var shown: [String] = []
        _ = waitUntil {
            shown = rows.allElementsBoundByIndex.sorted { $0.frame.minY < $1.frame.minY }.map(\.label)
            return shown == names
        }
        XCTAssertEqual(shown, names, line: line)
    }
}
