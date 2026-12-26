import XCTest

@MainActor
final class ClosedMainWindowTests: SolvrUITestCase {
    private var notes: URL!

    override func prepareInitialState() throws {
        notes = try writeSheet("Notes", text: "2 + 3", in: isolated)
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

    func testOpeningSolvrAgainOpensOneWindowOnTheSheetAsItsFileIsNow() throws {
        let saved = try String(contentsOf: notes, encoding: .utf8)
        try saved.replacing("2 + 3", with: "4 + 5").write(to: notes, atomically: true, encoding: .utf8)

        openSolvrAgain()

        assertOneMainWindowIsOpen()
        XCTAssertTrue(waitUntil { sheetText(of: app) == "4 + 5" })
    }

    private func assertOneMainWindowIsOpen(line: UInt = #line) {
        XCTAssertTrue(mainWindows(of: app).firstMatch.waitForExistence(timeout: 10), line: line)
        XCTAssertEqual(mainWindows(of: app).count, 1, line: line)
    }
}
