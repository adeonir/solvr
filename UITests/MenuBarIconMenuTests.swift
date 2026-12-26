import XCTest

@MainActor
final class MenuBarIconMenuTests: SolvrUITestCase {
    override func prepareInitialState() throws {
        isolated.setPreference("showInMenuBar", to: "YES")
    }

    func testTheMenuBarIconMenuHoldsExactlyOpenSolvrSettingsAndQuitSolvr() {
        let icon = app.statusItems.firstMatch
        XCTAssertTrue(icon.waitForExistence(timeout: 10))
        icon.click()

        let items = icon.menuItems
        XCTAssertTrue(items["Open Solvr"].waitForExistence(timeout: 10))
        XCTAssertEqual(
            (0 ..< items.count).map { items.element(boundBy: $0).title },
            ["Open Solvr", "Settings…", "Quit Solvr"]
        )
    }

    func testQuitSolvrEndsTheAppAndRemovesTheMenuBarIcon() {
        chooseFromMenuBarIconMenu("Quit Solvr", of: app)

        XCTAssertTrue(app.wait(for: .notRunning, timeout: 15))
        XCTAssertFalse(app.statusItems.firstMatch.exists)
    }

    func testRemovingTheMenuBarIconTurnsShowInMenuBarOff() {
        let icon = app.statusItems.firstMatch
        XCTAssertTrue(icon.waitForExistence(timeout: 10))

        let dragStart = icon.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let dragEnd = dragStart.withOffset(CGVector(dx: 0, dy: 300))
        XCUIElement.perform(withKeyModifiers: .command) {
            dragStart.click(forDuration: 1, thenDragTo: dragEnd)
        }

        XCTAssertTrue(icon.waitForNonExistence(timeout: 10))
        openSettings(of: app)
        XCTAssertFalse(isOn(showInMenuBarToggle(of: app)))
    }
}
