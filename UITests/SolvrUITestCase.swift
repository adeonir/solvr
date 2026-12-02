import XCTest

@MainActor
class SolvrUITestCase: XCTestCase {
    func isolatedApp() throws -> IsolatedApp {
        try IsolatedApp()
    }

    func openSettings(of app: XCUIApplication) {
        app.activate()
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
        XCTAssertTrue(settingsWindow.waitForExistence(timeout: 10))
    }

    func isOn(_ control: XCUIElement) -> Bool {
        switch control.value {
        case let number as NSNumber: number.boolValue
        case let text as String: text == "1"
        default: false
        }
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
