import XCTest

@MainActor
final class MenuBarIconMenuTests: SolvrUITestCase {
    func testTheMenuBarIconMenuHoldsExactlyOpenSolvrSettingsAndQuitSolvr() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        isolated.launch()
        XCTAssertTrue(mainWindows(of: isolated.app).firstMatch.waitForExistence(timeout: 10))
        showInMenuBarOn(isolated.app)

        let icon = isolated.app.statusItems.firstMatch
        XCTAssertTrue(icon.waitForExistence(timeout: 10))
        icon.click()

        let items = icon.menuItems
        XCTAssertTrue(items["Open Solvr"].waitForExistence(timeout: 10))
        XCTAssertEqual(
            (0 ..< items.count).map { items.element(boundBy: $0).title },
            ["Open Solvr", "Settings…", "Quit Solvr"]
        )
    }

    func testQuitSolvrEndsTheAppAndRemovesTheMenuBarIcon() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        isolated.launch()
        XCTAssertTrue(mainWindows(of: isolated.app).firstMatch.waitForExistence(timeout: 10))
        showInMenuBarOn(isolated.app)
        let icon = isolated.app.statusItems.firstMatch
        XCTAssertTrue(icon.waitForExistence(timeout: 10))

        chooseFromMenuBarIconMenu("Quit Solvr", of: isolated.app)

        XCTAssertTrue(isolated.app.wait(for: .notRunning, timeout: 15))
        XCTAssertFalse(icon.exists)
    }

    func testQuitSolvrKeepsTheTypedValueInTheSheet() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        isolated.launch()
        XCTAssertTrue(mainWindows(of: isolated.app).firstMatch.waitForExistence(timeout: 10))
        typeInSheet("2 + 3", of: isolated.app)
        showInMenuBarOn(isolated.app)

        chooseFromMenuBarIconMenu("Quit Solvr", of: isolated.app)
        XCTAssertTrue(isolated.app.wait(for: .notRunning, timeout: 15))

        isolated.launch()

        XCTAssertTrue(mainWindows(of: isolated.app).firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(sheetText(of: isolated.app), "2 + 3")
    }

    func testOpenSolvrWithNoMainWindowOpensOneOnTheLastOpenedSheet() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        isolated.launch()
        XCTAssertTrue(mainWindows(of: isolated.app).firstMatch.waitForExistence(timeout: 10))
        createSheet(in: isolated.app)
        typeInSheet("2 + 3", of: isolated.app)
        showInMenuBarOn(isolated.app)

        closeMainWindow(of: isolated.app)
        XCTAssertEqual(mainWindows(of: isolated.app).count, 0)
        XCTAssertNotEqual(isolated.app.state, .notRunning)

        chooseFromMenuBarIconMenu("Open Solvr", of: isolated.app)

        XCTAssertTrue(mainWindows(of: isolated.app).firstMatch.waitForExistence(timeout: 10))
        XCTAssertEqual(mainWindows(of: isolated.app).count, 1)
        XCTAssertEqual(sheetText(of: isolated.app), "2 + 3")
    }

    func testOpenSolvrBringsTheMainWindowBehindFinderToTheFront() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        isolated.launch()
        let window = mainWindows(of: isolated.app).firstMatch
        XCTAssertTrue(window.waitForExistence(timeout: 10))
        showInMenuBarOn(isolated.app)
        bringFinderToTheFront(of: isolated.app)

        chooseFromMenuBarIconMenu("Open Solvr", of: isolated.app)

        XCTAssertTrue(isolated.app.wait(for: .runningForeground, timeout: 10))
        XCTAssertEqual(mainWindows(of: isolated.app).count, 1)
        XCTAssertTrue(window.isHittable)
    }

    func testOpenSolvrRestoresTheMinimizedMainWindow() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        isolated.launch()
        let window = mainWindows(of: isolated.app).firstMatch
        XCTAssertTrue(window.waitForExistence(timeout: 10))
        window.click()
        isolated.app.typeKey("m", modifierFlags: .command)
        XCTAssertFalse(window.isHittable)
        showInMenuBarOn(isolated.app)
        bringFinderToTheFront(of: isolated.app)

        chooseFromMenuBarIconMenu("Open Solvr", of: isolated.app)

        XCTAssertTrue(isolated.app.wait(for: .runningForeground, timeout: 10))
        XCTAssertEqual(mainWindows(of: isolated.app).count, 1)
        XCTAssertTrue(window.isHittable)
    }

    func testSettingsFromTheMenuActivatesSolvrAndShowsTheSettingsWindowInFront() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        isolated.launch()
        XCTAssertTrue(mainWindows(of: isolated.app).firstMatch.waitForExistence(timeout: 10))
        showInMenuBarOn(isolated.app)
        bringFinderToTheFront(of: isolated.app)

        chooseFromMenuBarIconMenu("Settings…", of: isolated.app)

        XCTAssertTrue(isolated.app.wait(for: .runningForeground, timeout: 10))
        let settings = settingsWindow(of: isolated.app)
        XCTAssertTrue(settings.waitForExistence(timeout: 10))
        XCTAssertTrue(settings.isHittable)
    }
}
