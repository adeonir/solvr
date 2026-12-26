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

    func chooseFromMenuBarIconMenu(_ title: String, of app: XCUIApplication) {
        let icon = app.statusItems.firstMatch
        XCTAssertTrue(icon.waitForExistence(timeout: 10))
        icon.click()
        let item = icon.menuItems[title]
        XCTAssertTrue(item.waitForExistence(timeout: 10))
        item.click()
    }

    func typeInSheet(_ text: String, of app: XCUIApplication) {
        let editor = sheetEditor(of: app)
        XCTAssertTrue(editor.waitForExistence(timeout: 10))
        editor.click()
        app.typeText(text)
        XCTAssertEqual(editor.value as? String, text)
    }

    func sheetText(of app: XCUIApplication) -> String? {
        sheetEditor(of: app).value as? String
    }

    private func sheetEditor(of app: XCUIApplication) -> XCUIElement {
        app.windows[AccessibilityIdentifiers.mainWindow].textViews.firstMatch
    }

    func closeMainWindow(of app: XCUIApplication) {
        let window = app.windows[AccessibilityIdentifiers.mainWindow]
        window.buttons[XCUIIdentifierCloseWindow].click()
        XCTAssertTrue(window.waitForNonExistence(timeout: 10))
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
