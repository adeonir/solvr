import Core
import SwiftUI

struct FolderRow: View {
    let folder: StoredFolder
    let color: Color
    let isOpen: Bool
    let isDraggable: Bool
    let toggle: () -> Void
    let newSheet: () -> Void

    var body: some View {
        Button(action: toggle) {
            label
        }
        .buttonStyle(.plain)
        .modifier(FolderDragSource(id: folder.id, isEnabled: isDraggable))
        .contextMenu {
            Button("New Sheet in Folder", action: newSheet)
        }
        .accessibilityLabel(folder.name)
        .accessibilityValue(isOpen ? "open" : "closed")
        .accessibilityIdentifier(AccessibilityIdentifiers.folderRow)
    }

    private var label: some View {
        HStack(spacing: 4) {
            Text(folder.name)
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(1)
            Image(systemName: isOpen ? "chevron.down" : "chevron.right")
                .font(.system(size: 9, weight: .semibold))
                .frame(width: 10, height: 10)
            Spacer(minLength: 0)
        }
        .foregroundStyle(color)
        .padding(.leading, 12)
        .padding(.trailing, 8)
        .frame(height: 24)
        .contentShape(Rectangle())
    }
}

/// `draggable` has no way to be turned off, so a row that cannot be dragged goes without it.
private struct FolderDragSource: ViewModifier {
    let id: UUID
    let isEnabled: Bool

    func body(content: Content) -> some View {
        if isEnabled {
            content.draggable(SidebarItem.folder(id))
        } else {
            content
        }
    }
}
