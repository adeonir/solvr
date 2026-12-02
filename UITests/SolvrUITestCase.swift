import AppKit
import XCTest

@MainActor
class SolvrUITestCase: XCTestCase {
    func isolatedApp() throws -> IsolatedApp {
        try IsolatedApp()
    }

    func openSettings(of app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        app.activate()
        XCTAssertTrue(waitForFrontmost(Self.solvrBundleIdentifier), "Solvr is not frontmost", file: file, line: line)
        let settingsWindow = app.windows["com_apple_SwiftUI_Settings_window"]
        let appMenu = app.menuBars.menuBarItems["Solvr"]
        if appMenu.waitForExistence(timeout: 10) {
            appMenu.click()
            let settings = appMenu.menuItems["Settings…"]
            if settings.waitForExistence(timeout: 5) {
                settings.click()
            }
        }
        if !settingsWindow.waitForExistence(timeout: 5) {
            app.typeKey(",", modifierFlags: .command)
        }
        XCTAssertTrue(settingsWindow.waitForExistence(timeout: 10), file: file, line: line)
        // A click on a control of a window that is not key only makes the window key.
        settingsWindow.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.03)).click()
    }

    func isOn(_ control: XCUIElement) -> Bool {
        switch control.value {
        case let number as NSNumber: number.boolValue
        case let text as String: text == "1"
        default: false
        }
    }

    func globalHotkeyField(in app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)[AccessibilityIdentifiers.globalHotkeyField]
    }

    static let solvrBundleIdentifier = "dev.adeonir.labs.Solvr"
    static let finderBundleIdentifier = "com.apple.finder"

    func recordGlobalHotkey(
        _ key: XCUIKeyboardKey,
        _ modifiers: XCUIElement.KeyModifierFlags,
        showing shortcut: String,
        in app: XCUIApplication,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let field = globalHotkeyField(in: app)
        XCTAssertTrue(field.waitForExistence(timeout: 10), file: file, line: line)
        app.activate()
        XCTAssertTrue(waitForFrontmost(Self.solvrBundleIdentifier), "Solvr is not frontmost", file: file, line: line)
        field.click()
        waitForValue(of: field, toBe: "Type Shortcut", file: file, line: line)
        app.typeKey(key, modifierFlags: modifiers)
        waitForValue(of: field, toBe: shortcut, file: file, line: line)
    }

    func pressGlobalShortcut(
        _ key: XCUIKeyboardKey,
        _ modifiers: XCUIElement.KeyModifierFlags,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        let finder = XCUIApplication(bundleIdentifier: Self.finderBundleIdentifier)
        finder.activate()
        XCTAssertTrue(waitForFrontmost(Self.finderBundleIdentifier), "Finder is not frontmost", file: file, line: line)
        finder.typeKey(key, modifierFlags: modifiers)
    }

    /// Another app on the test machine can take the focus the shortcut grants, so the
    /// press is repeated before the test calls the shortcut broken. A shortcut that never
    /// brings Solvr to the front still fails.
    func assertTheGlobalShortcutBringsSolvrForward(
        _ key: XCUIKeyboardKey,
        _ modifiers: XCUIElement.KeyModifierFlags,
        app: XCUIApplication,
        file: StaticString = #filePath,
        line: UInt = #line
    ) {
        for _ in 0 ..< 3 {
            pressGlobalShortcut(key, modifiers, file: file, line: line)
            if waitForFrontmost(Self.solvrBundleIdentifier, timeout: 5) {
                XCTAssertTrue(
                    app.windows[AccessibilityIdentifiers.mainWindow].waitForExistence(timeout: 10),
                    file: file,
                    line: line
                )
                return
            }
        }
        XCTFail("Solvr did not come to the front", file: file, line: line)
    }

    func assertSolvrStaysInTheBackground(file: StaticString = #filePath, line: UInt = #line) {
        let deadline = Date().addingTimeInterval(3)
        while Date() < deadline {
            if frontmostBundleIdentifier() == Self.solvrBundleIdentifier {
                XCTFail("Solvr came to the front", file: file, line: line)
                return
            }
            Thread.sleep(forTimeInterval: 0.2)
        }
    }

    func frontmostBundleIdentifier() -> String? {
        NSWorkspace.shared.frontmostApplication?.bundleIdentifier
    }

    func waitForFrontmost(_ bundleIdentifier: String, timeout: TimeInterval = 10) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if frontmostBundleIdentifier() == bundleIdentifier {
                return true
            }
            Thread.sleep(forTimeInterval: 0.2)
        }
        return frontmostBundleIdentifier() == bundleIdentifier
    }

    func waitForValue(of element: XCUIElement, toBe value: String, file: StaticString = #filePath, line: UInt = #line) {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", value), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 10), .completed, file: file, line: line)
    }

    func waitForHittability(of element: XCUIElement, _ expected: Bool, file: StaticString = #filePath, line: UInt = #line) {
        let expectation = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "isHittable == %@", NSNumber(value: expected)),
            object: element
        )
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 10), .completed, file: file, line: line)
    }

    func waitForDisappearance(of element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let expectation = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: element)
        XCTAssertEqual(XCTWaiter.wait(for: [expectation], timeout: 10), .completed, file: file, line: line)
    }

    func closeFrontWindow(of app: XCUIApplication) {
        app.typeKey("w", modifierFlags: .command)
    }

    func quit(_ app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        app.activate()
        app.typeKey("q", modifierFlags: .command)
        XCTAssertTrue(app.wait(for: .notRunning, timeout: 10), file: file, line: line)
    }
}

@MainActor
struct IsolatedApp {
    let folder: URL
    let app: XCUIApplication

    init() throws {
        folder = FileManager.default.temporaryDirectory
            .appending(path: "SolvrUITests-\(UUID().uuidString)", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        app = XCUIApplication()
        app.launchArguments = ["-ApplePersistenceIgnoreState", "YES"]
        app.launchEnvironment[LaunchData.folderVariable] = folder.path
    }

    func launch() {
        app.launch()
    }

    func remove() {
        app.terminate()
        try? FileManager.default.removeItem(at: folder)
        let suite = LaunchData.suiteName(for: folder)
        let defaults = UserDefaults(suiteName: suite)
        defaults?.removePersistentDomain(forName: suite)
        defaults?.synchronize()
        let preferences = URL(filePath: NSHomeDirectory()).appending(path: "Library/Preferences/\(suite).plist")
        try? FileManager.default.removeItem(at: preferences)
    }
}
