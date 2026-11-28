import Foundation
@testable import Solvr
import Testing

struct LastOpenedSheetTests {
    @Test func aNewSheetWindowSelectsTheLastOpenedSheet() throws {
        let suiteName = "dev.adeonir.labs.AppTests.LastOpenedSheet"
        let defaults = try #require(UserDefaults(suiteName: suiteName))
        defaults.removePersistentDomain(forName: suiteName)
        defer { defaults.removePersistentDomain(forName: suiteName) }
        let sheetIDs = [UUID(), UUID(), UUID()]
        let earlierWindow = LastOpenedSheet(defaults: defaults)
        earlierWindow.record(sheetIDs[2])
        earlierWindow.record(sheetIDs[1])

        let newWindow = LastOpenedSheet(defaults: defaults)

        #expect(newWindow.selection(in: sheetIDs) == sheetIDs[1])
    }
}
