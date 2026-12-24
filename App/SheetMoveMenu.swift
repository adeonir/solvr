import Core
import SwiftUI

/// The Move to submenu of a sheet.
struct SheetMoveMenu: View {
    let folders: [StoredFolder]
    let current: UUID?
    let move: (UUID?) -> Void

    /// A disabled submenu stays enabled in a context menu, so a plain item stands in for it.
    var body: some View {
        if folders.isEmpty {
            Button("Move to") {}
                .disabled(true)
        } else {
            Menu("Move to") {
                ForEach(folders) { folder in
                    item(folder.name, folder.id)
                }
                Divider()
                item("No Folder", nil)
            }
        }
    }

    /// Choosing the checked location moves nothing.
    private func item(_ title: String, _ folderID: UUID?) -> some View {
        Toggle(title, isOn: Binding(
            get: { current == folderID },
            set: { isOn in
                if isOn {
                    move(folderID)
                }
            }
        ))
    }
}
