import Core
import Foundation
@testable import Solvr
import Testing

@MainActor
struct UserDataTests {
    /// The test holds the main actor from the first reading to the last, so the app that hosts it changes nothing in between.
    @Test func aRunWithItsOwnDataFolderLeavesTheUserDataUnchanged() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "SolvrUserData-\(UUID().uuidString)")
        let data = LaunchData(environment: [LaunchData.folderVariable: folder.path])
        defer {
            try? FileManager.default.removeItem(at: folder)
            data.defaults.removePersistentDomain(forName: LaunchData.suiteName(for: folder))
        }
        let preferencesBefore = userPreferences()
        let filesBefore = try userFiles()

        let folderList = Solvr.FolderList(store: FolderStore(folder: data.folder.appending(path: "Folders")), defaults: data.defaults)
        let window = MainWindowSheets(
            store: SheetStore(folder: data.folder.appending(path: "Sheets")),
            folderList: folderList,
            defaults: data.defaults,
            saveTimer: TestSaveTimer(),
            expiryTimer: TestSaveTimer(),
            notifications: NotificationCenter()
        )
        window.load()
        window.createSheetBesideOpenSheet()
        window.edit("2 + 3")
        window.saveOpenSheet()
        folderList.create(name: "Budgets")
        let access = AccessCoordinator(
            presentation: TestMainWindowPresentation(),
            hotkeys: TestHotkeyRegistration(),
            loginItem: TestLoginItem(),
            menuBarIcon: TestMenuBarIcon(),
            defaults: data.defaults
        )
        access.setShowInMenuBar(!access.isShowInMenuBarOn)

        #expect(window.sheets.count == 2)
        #expect(userPreferences() == preferencesBefore)
        #expect(try userFiles() == filesBefore)
    }

    private func userPreferences() -> NSDictionary {
        let domain = Bundle.main.bundleIdentifier.flatMap(UserDefaults.standard.persistentDomain(forName:)) ?? [:]
        return domain as NSDictionary
    }

    private func userFiles() throws -> [String: Data] {
        var files: [String: Data] = [:]
        for name in ["Sheets", "Folders"] {
            let folder = LaunchData(environment: [:]).folder.appending(path: name)
            guard FileManager.default.fileExists(atPath: folder.path) else { continue }
            for file in try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil) {
                files[name + "/" + file.lastPathComponent] = try Data(contentsOf: file)
            }
        }
        return files
    }
}
