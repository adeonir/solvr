import XCTest

@MainActor
final class TestIsolationTests: SolvrUITestCase {
    func testRunLeavesTheUserDataUnchanged() throws {
        let preferencesBefore = try userPreferences()
        let sheetsBefore = try sheetsSnapshot()
        XCTAssertFalse(preferencesBefore.isEmpty)

        let isolated = try isolatedApp()
        defer { isolated.remove() }
        isolated.launch()
        XCTAssertTrue(isolated.app.windows[AccessibilityIdentifiers.mainWindow].waitForExistence(timeout: 10))
        isolated.app.buttons["New Sheet"].click()
        openSettings(of: isolated.app)
        let showInMenuBar = isolated.app.descendants(matching: .any)[AccessibilityIdentifiers.showInMenuBarToggle]
        let wasOn = isOn(showInMenuBar)
        showInMenuBar.click()
        XCTAssertEqual(isOn(showInMenuBar), !wasOn)
        isolated.app.terminate()

        for _ in 0 ..< 15 {
            XCTAssertTrue(try (userPreferences() as NSDictionary).isEqual(to: preferencesBefore))
            XCTAssertEqual(try sheetsSnapshot(), sheetsBefore)
            Thread.sleep(forTimeInterval: 0.2)
        }
    }

    private var userHome: URL {
        URL(filePath: String(cString: getpwuid(getuid())!.pointee.pw_dir))
    }

    private func userPreferences() throws -> [String: Any] {
        let url = userHome.appending(path: "Library/Preferences/dev.adeonir.labs.Solvr.plist")
        let data = try Data(contentsOf: url)
        let domain = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        // macOS keeps window frames and status item state in the app's domain, outside the app's preferences.
        return domain.filter { !$0.key.hasPrefix("NSStatusItem ") && !$0.key.hasPrefix("NSWindow Frame ") }
    }

    private func sheetsSnapshot() throws -> [String: Data] {
        let folder = userHome.appending(path: "Library/Application Support/Solvr")
        guard FileManager.default.fileExists(atPath: folder.path),
              let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: [.isRegularFileKey])
        else { return [:] }
        var snapshot: [String: Data] = [:]
        for case let file as URL in files {
            guard try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true else { continue }
            let path = file.path.replacingOccurrences(of: folder.path + "/", with: "")
            snapshot[path] = try Data(contentsOf: file)
        }
        return snapshot
    }
}
