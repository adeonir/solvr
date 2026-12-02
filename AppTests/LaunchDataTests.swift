import Foundation
@testable import Solvr
import Testing

struct LaunchDataTests {
    @Test func aDataFolderFromTheEnvironmentNamesTheDefaultsSuite() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "SolvrLaunchData-\(UUID().uuidString)")
        let suiteName = "dev.adeonir.labs.Solvr." + folder.lastPathComponent
        let suite = try #require(UserDefaults(suiteName: suiteName))
        suite.removePersistentDomain(forName: suiteName)
        defer { suite.removePersistentDomain(forName: suiteName) }

        let data = LaunchData(environment: ["SOLVR_DATA_FOLDER": folder.path])
        data.defaults.set("1", forKey: "showInMenuBar")

        #expect(data.folder.path == folder.path)
        #expect(suite.string(forKey: "showInMenuBar") == "1")
    }

    @Test func theSameDataFolderKeepsItsPreferencesAcrossLaunches() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "SolvrLaunchData-\(UUID().uuidString)")
        let suiteName = "dev.adeonir.labs.Solvr." + folder.lastPathComponent
        let suite = try #require(UserDefaults(suiteName: suiteName))
        suite.removePersistentDomain(forName: suiteName)
        defer { suite.removePersistentDomain(forName: suiteName) }
        LaunchData(environment: ["SOLVR_DATA_FOLDER": folder.path]).defaults.set("1", forKey: "showInMenuBar")

        let relaunch = LaunchData(environment: ["SOLVR_DATA_FOLDER": folder.path])

        #expect(relaunch.defaults.string(forKey: "showInMenuBar") == "1")
    }

    @Test func withoutADataFolderTheAppKeepsApplicationSupportAndTheStandardDefaults() {
        let data = LaunchData(environment: [:])
        let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]

        #expect(data.folder == support.appending(path: "Solvr", directoryHint: .isDirectory))
        #expect(data.defaults === UserDefaults.standard)
    }
}
