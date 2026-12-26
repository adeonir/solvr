import Core
import Foundation
@testable import Solvr
import Testing

@MainActor
struct SheetStampTests {
    @Test func aMovedSheetStillShowsTheDayOfItsLastEdit() throws {
        let data = try TestData()
        defer { data.remove() }
        let budgets = try data.folders.create(name: "Budgets")
        let edited = try #require(Calendar.current.date(from: DateComponents(year: 2026, month: 1, day: 2, hour: 15)))
        let rent = try data.sheets.create(title: "Rent", now: edited)
        let (window, _) = data.launch()

        window.move(rent.id, to: budgets.id)

        #expect(window.sheets.map { SheetStamp.text(for: $0.updated) } == ["02/01/26"])
    }

    @Test func aSheetEditedTodayShowsTheTime() throws {
        let noon = try #require(Calendar.current.date(bySettingHour: 12, minute: 34, second: 0, of: Date()))

        #expect(SheetStamp.text(for: noon) == "12:34")
    }
}
