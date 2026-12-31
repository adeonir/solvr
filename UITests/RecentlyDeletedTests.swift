import XCTest

@MainActor
final class RecentlyDeletedTests: SolvrUITestCase {
    private let trips = UUID()

    /// One active sheet outside folders, and one deleted sheet whose folder was deleted with it.
    override func prepareInitialState() throws {
        try writeSheet("Budget", text: "100 + 20", day: 2, in: isolated)
        try writeHiddenFolder("Trips", trips, in: isolated)
        try writeDeletedSheet("Trip", text: "50 + 25", folder: trips, in: isolated)
    }

    func testRecentlyDeletedStartsCollapsed() {
        let toggle = recentlyDeletedToggle
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        XCTAssertFalse(deletedRow("Trip").exists)
    }

    func testExpandingRecentlyDeletedShowsTheDeletedSheetRow() {
        let toggle = recentlyDeletedToggle
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        waitForHittability(of: toggle, true)

        toggle.click()

        let row = deletedRow("Trip")
        XCTAssertTrue(row.waitForExistence(timeout: 10))
    }

    func testSelectingTheDeletedSheetShowsTheReadOnlyPageWithItsMenuInTheToolbar() {
        XCTAssertFalse(deletedSheetMenu.exists)

        openDeletedSheet("Trip")

        XCTAssertTrue(app.staticTexts[AccessibilityIdentifiers.sheetTitle].waitForExistence(timeout: 10))
        XCTAssertFalse(app.textFields["Title"].exists)
        XCTAssertTrue(deletedSheetMenu.waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["Recover"].exists)
    }

    func testRecoverInTheToolbarMenuReturnsToTheActiveSheetPageInsideTheRestoredFolder() {
        openDeletedSheet("Trip")
        openToolbarMenu()
        assertRecoverIsAboveDeletePermanently()

        chooseFromOpenMenu("Recover")

        assertTripIsRecovered()
    }

    func testRecoverInTheContextMenuReturnsToTheActiveSheetPageInsideTheRestoredFolder() {
        openDeletedSheet("Trip")
        deletedRow("Trip").rightClick()
        assertRecoverIsAboveDeletePermanently()

        chooseFromOpenMenu("Recover")

        assertTripIsRecovered()
    }

    func testDeletePermanentlyInTheToolbarMenuPresentsTheConfirmationAlert() {
        openDeletedSheet("Trip")
        openToolbarMenu()

        chooseFromOpenMenu("Delete Permanently…")

        assertThePermanentDeletionAsks()
    }

    func testDeletePermanentlyInTheContextMenuPresentsTheConfirmationAlert() {
        openDeletedSheet("Trip")
        deletedRow("Trip").rightClick()

        chooseFromOpenMenu("Delete Permanently…")

        assertThePermanentDeletionAsks()
    }

    func testCommandNCreatesNoSheetWhileThePermanentDeletionAsks() {
        openDeletedSheet("Trip")
        openToolbarMenu()
        chooseFromOpenMenu("Delete Permanently…")
        let alert = app.sheets.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 10))

        app.typeKey("n", modifierFlags: .command)
        alert.buttons["Cancel"].click()

        waitForDisappearance(of: alert)
        XCTAssertEqual(sheetRows(in: app).count, 1)
        XCTAssertTrue(app.staticTexts[AccessibilityIdentifiers.sheetTitle].exists)
    }

    func testDroppingASheetOnRecentlyDeletedAsksToDeleteIt() {
        drag(sheetRow("Budget", in: app), to: recentlyDeletedToggle)

        answerDeletion(of: "Budget", with: "Delete")

        waitForDisappearance(of: sheetRow("Budget", in: app))
        recentlyDeletedToggle.click()
        XCTAssertTrue(deletedRow("Budget").waitForExistence(timeout: 10))
    }

    private var recentlyDeletedToggle: XCUIElement {
        app.buttons[AccessibilityIdentifiers.recentlyDeletedToggle].firstMatch
    }

    private var deletedSheetMenu: XCUIElement {
        app.descendants(matching: .any)[AccessibilityIdentifiers.deletedSheetMenu].firstMatch
    }

    private func openToolbarMenu() {
        XCTAssertTrue(deletedSheetMenu.waitForExistence(timeout: 10))
        deletedSheetMenu.click()
    }

    private func assertRecoverIsAboveDeletePermanently(line: UInt = #line) {
        let recover = app.windows.menuItems["Recover"].firstMatch
        let delete = app.windows.menuItems["Delete Permanently…"].firstMatch
        XCTAssertTrue(recover.waitForExistence(timeout: 10), line: line)
        XCTAssertTrue(delete.exists, line: line)
        // The divider keeps the two items apart.
        XCTAssertGreaterThan(delete.frame.minY, recover.frame.maxY, line: line)
    }

    private func assertTripIsRecovered(line: UInt = #line) {
        waitForValue(of: app.textFields["Title"], toBe: "Trip", line: line)
        let restored = folderRow("Trips", in: app)
        XCTAssertTrue(restored.waitForExistence(timeout: 10), line: line)
        XCTAssertTrue(waitUntil { isSheet("Trip", between: restored, and: sheetRow("Budget", in: app)) }, line: line)
        waitForDisappearance(of: recentlyDeletedToggle, line: line)
    }

    private func assertThePermanentDeletionAsks(line: UInt = #line) {
        let alert = app.sheets.firstMatch
        XCTAssertTrue(alert.staticTexts["Delete \"Trip\" Permanently?"].waitForExistence(timeout: 10), line: line)
        XCTAssertTrue(alert.buttons["Delete Permanently"].exists, line: line)
        XCTAssertTrue(alert.buttons["Cancel"].exists, line: line)
    }

    private func deletedRow(_ title: String) -> XCUIElement {
        app.buttons
            .matching(identifier: AccessibilityIdentifiers.deletedSheetRow)
            .matching(NSPredicate(format: "label BEGINSWITH %@", title))
            .firstMatch
    }

    private func openDeletedSheet(_ title: String) {
        let toggle = recentlyDeletedToggle
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        waitForHittability(of: toggle, true)
        toggle.click()
        let row = deletedRow(title)
        XCTAssertTrue(row.waitForExistence(timeout: 10))
        waitForHittability(of: row, true)
        row.click()
    }

    private func writeHiddenFolder(_ name: String, _ id: UUID, in isolated: IsolatedApp) throws {
        let folders = isolated.folder.appending(path: "Deleted Folders", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folders, withIntermediateDirectories: true)
        let record = ["name": name, "created": "2026-01-01T00:00:00.000Z"]
        try JSONEncoder().encode(record).write(to: folders.appending(path: "\(id.uuidString).json"))
    }

    private func writeDeletedSheet(
        _ title: String,
        text: String,
        folder: UUID,
        in isolated: IsolatedApp
    ) throws {
        let deleted = isolated.folder.appending(path: "Recently Deleted", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: deleted, withIntermediateDirectories: true)
        let file = deleted.appending(path: "\(UUID().uuidString).md")
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        let deletedAt = formatter.string(from: Date())
        let content = """
        ---
        title: "\(title)"
        created: 2026-01-01T00:00:00.000Z
        updated: 2026-01-01T00:00:00.000Z
        deleted: \(deletedAt)
        folder: \(folder.uuidString)
        ---
        \(text)
        """
        try content.write(to: file, atomically: true, encoding: .utf8)
    }
}
