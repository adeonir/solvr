import Core
import Foundation
@testable import Solvr
import Testing

@MainActor
struct SheetMoveMenuTests {
    @Test func theFoldersComeInTheOrderOfTheSidebar() throws {
        let data = try TestData()
        defer { data.remove() }
        let budgets = try data.folders.create(name: "Budgets")
        _ = try data.folders.create(name: "Home")
        let trips = try data.folders.create(name: "Trips")
        let rent = try data.sheet("Rent", in: budgets)
        let (window, folderList) = data.launch()
        let menu = SheetMoveMenu(sheet: rent, window: window, folderList: folderList)
        #expect(menu.folders.map(\.title) == ["Budgets", "Home", "Trips"])

        folderList.choose(.manual, sheets: window.sheets)
        folderList.move(trips.id, onto: budgets.id, sheets: window.sheets)

        #expect(menu.folders.map(\.title) == ["Trips", "Budgets", "Home"])
    }
}
