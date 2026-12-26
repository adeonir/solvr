import XCTest

@MainActor
final class MinimizedMainWindowTests: SolvrUITestCase {
    override func prepareInitialState() throws {
        isolated.setPreference("showInMenuBar", to: "YES")
    }

    override func prepareInterface() {
        let window = mainWindows(of: app).firstMatch
        window.click()
        app.typeKey("m", modifierFlags: .command)
        waitForHittability(of: window, false)
        bringFinderToTheFront(of: app)
    }

    func testOpenSolvrInTheMenuBarIconMenuRestoresTheMainWindow() {
        chooseFromMenuBarIconMenu("Open Solvr", of: app)

        assertTheMainWindowIsInFront()
    }
}
