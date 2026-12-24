import Core
import SwiftUI

/// The menu that sets the sort order of the folders.
struct SortOrderMenu: View {
    let order: FolderSortOrder
    let color: Color
    let choose: (FolderSortOrder) -> Void

    var body: some View {
        Menu {
            Picker("Sort Order", selection: Binding(get: { order }, set: { choose($0) })) {
                ForEach(FolderSortOrder.allCases, id: \.self) { order in
                    Text(Self.title(of: order)).tag(order)
                }
            }
            .pickerStyle(.inline)
            .labelsHidden()
        } label: {
            HeaderIcon(systemImage: "arrow.up.arrow.down")
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .foregroundStyle(color)
        .help("Sort Order")
        .accessibilityLabel("Sort Order")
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
