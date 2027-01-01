import AppKit
import XCTest

@MainActor
final class SheetSearchPreviewTests: SolvrUITestCase {
    override func prepareInitialState() throws {
        let finances = UUID()
        try writeFolder("Finances", finances, in: isolated)
        try writeSheet("Café CAFÉ", text: "Earlier notes\nCafé café CAFÉ", folder: finances, in: isolated)
        try writeSheet("Café menu", text: "Usual preview\nLater notes", in: isolated)
    }

    func testSearchRowsRenderThePreviewAndHighlightEveryVisibleMatch() throws {
        let field = app.textFields["Search"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.click()
        field.typeText("cafe")

        let filed = sheetRow("Café CAFÉ", in: app)
        let unfiled = sheetRow("Café menu", in: app)
        XCTAssertTrue(filed.waitForExistence(timeout: 5))
        XCTAssertTrue(unfiled.waitForExistence(timeout: 5))
        XCTAssertTrue(filed.label.contains("Finances · Café café CAFÉ"), filed.label)
        XCTAssertTrue(unfiled.label.contains("Usual preview"), unfiled.label)

        let image = try XCTUnwrap(NSBitmapImageRep(data: filed.screenshot().pngRepresentation))
        let middle = image.pixelsHigh / 2
        let scale = CGFloat(image.pixelsWide) / filed.frame.width
        XCTAssertEqual(highlightCount(in: image, rows: 0 ..< middle, scale: scale), 2, "Title highlights")
        XCTAssertEqual(highlightCount(in: image, rows: middle ..< image.pixelsHigh, scale: scale), 3, "Preview highlights")
    }

    private func highlightCount(in image: NSBitmapImageRep, rows: Range<Int>, scale: CGFloat) -> Int {
        var highlightedColumns = IndexSet()
        var previous: Int?
        for x in 0 ..< image.pixelsWide {
            let columnIsHighlighted = rows.contains { y in
                guard let color = image.colorAt(x: x, y: y)?.usingColorSpace(.sRGB) else { return false }
                return color.redComponent > 0.85 && color.greenComponent > 0.75
                    && color.greenComponent - color.blueComponent > 0.2
            }
            guard columnIsHighlighted else { continue }
            if let previous, x - previous <= Int(2 * scale) + 1 {
                highlightedColumns.insert(integersIn: previous ..< (x + 1))
            } else {
                highlightedColumns.insert(x)
            }
            previous = x
        }
        return highlightedColumns.rangeView.count { $0.count >= Int(8 * scale) }
    }
}
