import XCTest

@MainActor
final class LaunchAtLoginTests: SolvrUITestCase {
    func testLaunchAtLoginIsDisabledOutsideTheApplicationsFolder() throws {
        let isolated = try isolatedApp()
        defer { isolated.remove() }
        isolated.launch()
        openSettings(of: isolated.app)

        let launchAtLogin = isolated.app.descendants(matching: .any)[AccessibilityIdentifiers.launchAtLoginToggle]
        XCTAssertTrue(launchAtLogin.waitForExistence(timeout: 10))
        XCTAssertFalse(launchAtLogin.isEnabled)
        XCTAssertFalse(isOn(launchAtLogin))
        XCTAssertEqual(
            isolated.app.staticTexts[AccessibilityIdentifiers.launchAtLoginExplanation].value as? String,
            "Solvr must run from /Applications to open at login."
        )
    }
}
