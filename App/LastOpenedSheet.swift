import Core
import Foundation

struct LastOpenedSheet {
    private static let key = "lastOpenedSheetID"
    var defaults = UserDefaults.standard

    func record(_ id: UUID) {
        defaults.set(id.uuidString, forKey: Self.key)
    }

    func selection(in sheetIDs: [UUID]) -> UUID? {
        let lastOpened = defaults.string(forKey: Self.key).flatMap(UUID.init(uuidString:))
        return SheetLaunch.selection(in: sheetIDs, lastOpened: lastOpened)
    }
}
