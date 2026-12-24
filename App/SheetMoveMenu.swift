import Core
import SwiftUI

/// The Move to submenu of a sheet.
struct SheetMoveMenu: View {
    let folders: [StoredFolder]
    let current: UUID?
    let move: (UUID?) -> Void

    var body: some View {
        Menu("Move to") {
            ForEach(folders) { folder in
                item(folder.name, folder.id)
            }
            Divider()
            item("No Folder", nil)
        }
        .disabled(folders.isEmpty)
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
