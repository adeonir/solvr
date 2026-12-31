import Core
import SwiftUI

struct SortOrderMenu: View {
    let order: FolderSortOrder
    let color: Color
    let choose: (FolderSortOrder) -> Void

    var body: some View {
        HeaderMenu(title: "Sort Order", systemImage: "arrow.up.arrow.down", color: color) {
            Picker("Sort Order", selection: Binding(get: { order }, set: { choose($0) })) {
                ForEach(FolderSortOrder.allCases, id: \.self) { order in
                    Text(Self.title(of: order)).tag(order)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        }
        .accessibilityValue(Self.title(of: order))
        .accessibilityIdentifier(AccessibilityIdentifiers.sortOrderMenu)
    }

    private static func title(of order: FolderSortOrder) -> String {
        switch order {
        case .alphabetical: "Alphabetical"
        case .lastEdited: "Last Edited"
        case .manual: "Manual"
        }
    }
}
