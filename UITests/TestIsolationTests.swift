import XCTest

@MainActor
final class TestIsolationTests: SolvrUITestCase {
    func testRunLeavesTheUserDataUnchanged() throws {
        let preferencesBefore = userPreferences()
        let sheetsBefore = try sheetsSnapshot()

        let isolated = try isolatedApp()
        defer { isolated.remove() }
        isolated.launch()
        openSettings(of: isolated.app)
        isolated.app.descendants(matching: .any)[AccessibilityIdentifiers.showInMenuBarToggle].click()
        isolated.app.terminate()

        XCTAssertTrue((userPreferences() as NSDictionary).isEqual(to: preferencesBefore))
        XCTAssertEqual(try sheetsSnapshot(), sheetsBefore)
    }

    private func userPreferences() -> [String: Any] {
        UserDefaults().persistentDomain(forName: "dev.adeonir.labs.Solvr") ?? [:]
    }

    private func sheetsSnapshot() throws -> [String: Data] {
        let folder = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appending(path: "Solvr", directoryHint: .isDirectory)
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
