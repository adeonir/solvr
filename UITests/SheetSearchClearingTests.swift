import XCTest

@MainActor
final class SheetSearchClearingTests: SolvrUITestCase {
    override func prepareInitialState() throws {
        let open = UUID()
        let closed = UUID()
        let destination = UUID()
        try writeFolder("A Open Folder", open, in: isolated)
        let current = try writeSheet("Current Calculation", text: "100 + 200", folder: open, day: 3, in: isolated)
        try writeFolder("B Closed Folder", closed, in: isolated)
        try writeSheet("Hidden Calculation", folder: closed, in: isolated)
        for number in 1 ... 18 {
            try writeFolder(String(format: "Filler %02d", number), UUID(), in: isolated)
        }
        try writeFolder("Z Travel Folder", destination, in: isolated)
        try writeSheet("Travel Budget", folder: destination, in: isolated)
        for number in 1 ... 12 {
            try writeSheet("Archive \(number)", in: isolated)
        }
        isolated.setPreference("lastOpenedSheetID", to: current.deletingPathExtension().lastPathComponent)
        isolated.setPreference("closedFolderIDs", to: "(\(closed.uuidString),\(destination.uuidString))")
    }

    func testClearButtonRestoresTheListAndKeepsSearchFocused() {
        let field = app.textFields["Search"]
        let clear = app.buttons["Clear Search"]
        let sidebar = app.descendants(matching: .any)[AccessibilityIdentifiers.sidebar].firstMatch
        let scrollView = sidebar.scrollViews.firstMatch
        let anchor = folderRow("Filler 05", in: app)
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertFalse(clear.exists)
        scrollView.scroll(byDeltaX: 0, deltaY: -180)
        XCTAssertTrue(waitUntil {
            anchor.exists && scrollView.frame.contains(anchor.frame) &&
                !scrollView.frame.contains(self.folderRow("A Open Folder", in: self.app).frame)
        })
        let previousY = anchor.frame.minY

        field.click()
        field.typeText("travel")
        guard clear.waitForExistence(timeout: 3) else { return XCTFail("Missing clear button") }
        clear.click()

        XCTAssertTrue(waitUntil { !clear.exists })
        XCTAssertTrue(waitUntil { anchor.exists && abs(anchor.frame.minY - previousY) < 1 })
        app.typeText("budget")
        waitForValue(of: field, toBe: "budget")
    }

    func testEscapeClearsTheFieldAndReturnsFocusToTheEditor() {
        let field = app.textFields["Search"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.click()
        field.typeText("travel")
        XCTAssertTrue(sheetRow("Travel Budget", in: app).waitForExistence(timeout: 5))

        field.typeKey(.escape, modifierFlags: [])
        XCTAssertTrue(waitUntil { self.folderRow("A Open Folder", in: self.app).exists })
        XCTAssertTrue(sheetRow("Current Calculation", in: app).isHittable)
        XCTAssertFalse(sheetRow("Hidden Calculation", in: app).exists)
        app.typeText("9")
        let editor = app.textViews.firstMatch
        XCTAssertTrue(waitUntil { (editor.value as? String)?.contains("9") == true })
    }

    func testClearRevealsTheOpenedResultBelowTheViewport() {
        let field = app.textFields["Search"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        XCTAssertFalse(sheetRow("Travel Budget", in: app).isHittable)
        field.click()
        field.typeText("travel")
        let target = sheetRow("Travel Budget", in: app)
        XCTAssertTrue(target.waitForExistence(timeout: 5))
        target.click()

        let clear = app.buttons["Clear Search"]
        guard clear.waitForExistence(timeout: 3) else { return XCTFail("Missing clear button") }
        clear.click()

        let sidebar = app.descendants(matching: .any)[AccessibilityIdentifiers.sidebar].firstMatch
        let scrollView = sidebar.scrollViews.firstMatch
        XCTAssertTrue(waitUntil { target.isHittable && scrollView.frame.contains(target.frame) })
        XCTAssertFalse(sheetRow("Hidden Calculation", in: app).exists)
    }
}
