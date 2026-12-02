import Foundation

struct LaunchData: @unchecked Sendable {
    static let folderVariable = "SOLVR_DATA_FOLDER"
    static let current = LaunchData(environment: ProcessInfo.processInfo.environment)

    let folder: URL
    let defaults: UserDefaults

    init(environment: [String: String]) {
        guard let path = environment[Self.folderVariable] else {
            let support = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            folder = support.appending(path: "Solvr", directoryHint: .isDirectory)
            defaults = .standard
            return
        }
        folder = URL(filePath: path, directoryHint: .isDirectory)
        defaults = UserDefaults(suiteName: Self.suiteName(for: folder)) ?? .standard
    }

    static func suiteName(for folder: URL) -> String {
        "dev.adeonir.labs.Solvr." + folder.standardizedFileURL.lastPathComponent
    }
}
