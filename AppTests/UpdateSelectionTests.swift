import Foundation
@testable import Solvr
import Testing

struct UpdateSelectionTests {
    @Test func aDebugBuildUsesNoUpdater() {
        let selection = UpdaterSelection(isDebugBuild: true, environment: [:])

        #expect(!selection.usesSparkle)
    }

    @Test func aReleaseBuildLaunchedWithASeparateDataFolderUsesNoUpdater() {
        let selection = UpdaterSelection(
            isDebugBuild: false,
            environment: [LaunchData.folderVariable: "/tmp/SolvrTests"]
        )

        #expect(!selection.usesSparkle)
    }

    @Test func aReleaseBuildWithoutASeparateDataFolderUsesSparkle() {
        let selection = UpdaterSelection(isDebugBuild: false, environment: [:])

        #expect(selection.usesSparkle)
    }
}
