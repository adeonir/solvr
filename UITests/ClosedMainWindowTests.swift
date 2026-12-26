import XCTest

@MainActor
final class ClosedMainWindowTests: SolvrUITestCase {
    override func prepareInitialState() throws {
        try writeSheet("Notes", text: "2 + 3", in: isolated)
        isolated.setPreference("showInMenuBar", to: "YES")
    }

    override func prepareInterface() {
        closeFrontWindow(of: app)
        waitForDisappearance(of: mainWindows(of: app).firstMatch)
        XCTAssertNotEqual(app.state, .notRunning)
    }

    func testCommandNOpensTheWindowOnANewSheet() {
        app.typeKey("n", modifierFlags: .command)

        assertOneMainWindowIsOpen()
        assertANewSheetIsOpen(besides: 1)
    }

    func testOpenSolvrInTheMenuBarIconMenuOpensOneWindow() {
        chooseFromMenuBarIconMenu("Open Solvr", of: app)

        assertOneMainWindowIsOpen()
    }

    func testOpeningSolvrAgainOpensOneWindowOnTheSheet() {
        openSolvrAgain()

        assertOneMainWindowIsOpen()
        XCTAssertTrue(waitUntil { sheetText(of: app) == "2 + 3" })
    }

    private func assertOneMainWindowIsOpen(line: UInt = #line) {
        XCTAssertTrue(mainWindows(of: app).firstMatch.waitForExistence(timeout: 10), line: line)
        XCTAssertEqual(mainWindows(of: app).count, 1, line: line)
    }
}
