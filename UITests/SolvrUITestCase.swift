import AppKit
import XCTest

@MainActor
class SolvrUITestCase: XCTestCase {
    private(set) var isolated: IsolatedApp!

    var app: XCUIApplication {
        isolated.app
    }

    override func setUp() async throws {
        isolated = try IsolatedApp()
        try prepareInitialState()
        isolated.launch()
        XCTAssertTrue(mainWindows(of: app).firstMatch.waitForExistence(timeout: 10))
    }

    override func tearDown() async throws {
        isolated?.remove()
    }

    /// Writes the files and the preferences that every test of the suite finds at launch.
    func prepareInitialState() throws {}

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

    let controlOption: XCUIElement.KeyModifierFlags = [.control, .option]
    /// Control (1) and Option (2) held with the S key, whose key code is 1.
    let controlOptionSPreference = "3:1"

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
        XCTAssertFalse(waitForFrontmost(Self.solvrBundleIdentifier, timeout: 3), "Solvr came to the front", file: file, line: line)
    }

    func waitForFrontmost(_ bundleIdentifier: String, timeout: TimeInterval = 10) -> Bool {
        waitUntil(timeout: timeout) {
            NSWorkspace.shared.frontmostApplication?.bundleIdentifier == bundleIdentifier
        }
    }

    /// Checks the condition every 0.1 seconds, because `XCTNSPredicateExpectation` checks it once a second.
    func waitUntil(timeout: TimeInterval = 10, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while !condition() {
            guard Date() < deadline else { return false }
            RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        }
        return true
    }

    func waitForValue(of element: XCUIElement, toBe value: String, file: StaticString = #filePath, line: UInt = #line) {
        let isReached = waitUntil { element.exists && element.value as? String == value }
        XCTAssertTrue(isReached, "The value is not \(value)", file: file, line: line)
    }

    func waitForHittability(of element: XCUIElement, _ expected: Bool, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(waitUntil { element.isHittable == expected }, file: file, line: line)
    }

    func waitForDisappearance(of element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(waitUntil { !element.exists }, file: file, line: line)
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
        // macOS saves the window frame outside the defaults suite of the run, so a test would open at the size
        // the test before it left. The value holds the frame of the window and then the frame of its screen.
        setPreference("NSWindow Frame mainWindow", to: "\"200 300 648 498 0 0 1800 1130 \"")
        app.launchEnvironment[LaunchData.folderVariable] = folder.path
    }

    /// The runner is sandboxed and cannot write to the defaults of the app, so a preference travels as a
    /// launch argument, which `UserDefaults` reads in place of a stored value.
    func setPreference(_ key: String, to value: String) {
        app.launchArguments += ["-\(key)", value]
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
