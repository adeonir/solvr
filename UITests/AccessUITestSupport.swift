import AppKit
import XCTest

@MainActor
extension SolvrUITestCase {
    func mainWindows(of app: XCUIApplication) -> XCUIElementQuery {
        app.windows.matching(identifier: AccessibilityIdentifiers.mainWindow)
    }

    func settingsWindow(of app: XCUIApplication) -> XCUIElement {
        app.windows["com_apple_SwiftUI_Settings_window"]
    }

    func showInMenuBarToggle(of app: XCUIApplication) -> XCUIElement {
        let toggle = app.descendants(matching: .any)[AccessibilityIdentifiers.showInMenuBarToggle]
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        return toggle
    }

    func telemetryToggle(of app: XCUIApplication) -> XCUIElement {
        let toggle = app.descendants(matching: .any)[AccessibilityIdentifiers.telemetryToggle]
        XCTAssertTrue(toggle.waitForExistence(timeout: 10))
        return toggle
    }

    func chooseFromMenuBarIconMenu(_ title: String, of app: XCUIApplication) {
        let icon = app.statusItems.firstMatch
        XCTAssertTrue(icon.waitForExistence(timeout: 10))
        icon.click()
        let item = icon.menuItems[title]
        XCTAssertTrue(item.waitForExistence(timeout: 10))
        item.click()
    }

    func sheetText(of app: XCUIApplication) -> String? {
        app.windows[AccessibilityIdentifiers.mainWindow].textViews.firstMatch.value as? String
    }

    func assertTheMainWindowIsInFront(line: UInt = #line) {
        XCTAssertTrue(app.wait(for: .runningForeground, timeout: 10), line: line)
        XCTAssertEqual(mainWindows(of: app).count, 1, line: line)
        waitForHittability(of: mainWindows(of: app).firstMatch, true, line: line)
    }

    /// Puts Finder in front and checks that the app under test moved to the background behind it.
    func bringFinderToTheFront(of app: XCUIApplication) {
        let finder = XCUIApplication(bundleIdentifier: Self.finderBundleIdentifier)
        finder.activate()
        XCTAssertTrue(finder.wait(for: .runningForeground, timeout: 10))
        XCTAssertTrue(app.wait(for: .runningBackground, timeout: 10))
    }

    /// Opens the app under test again, the way Finder does when someone double-clicks it.
    func openSolvrAgain() {
        XCTAssertTrue(NSWorkspace.shared.open(appUnderTestURL))
    }

    /// The UI test bundle runs inside the runner app that the test build places next to the app under test.
    private var appUnderTestURL: URL {
        Bundle(for: SolvrUITestCase.self).bundleURL
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appending(path: "Solvr.app", directoryHint: .isDirectory)
    }
}
