import Core
import SwiftUI

struct SheetMoveMenu: View {
    struct Destination: Identifiable {
        let title: String
        let folderID: UUID?

        var id: UUID? {
            folderID
        }
    }

    let sheet: StoredSheet
    let window: MainWindowSheets
    let folderList: FolderList

    var destinations: [Destination] {
        folderList.ordered(with: window.sheets).map { Destination(title: $0.name, folderID: $0.id) }
            + [Destination(title: "No Folder", folderID: nil)]
    }

    /// A disabled submenu stays enabled in a context menu, so a plain item stands in for it.
    var body: some View {
        if folderList.folders.isEmpty {
            Button("Move to") {}
                .disabled(true)
        } else {
            Menu("Move to") {
                ForEach(destinations) { destination in
                    if destination.folderID == nil {
                        Divider()
                    }
                    item(destination)
                }
            }
        }
    }

    private func item(_ destination: Destination) -> some View {
        Toggle(destination.title, isOn: Binding(
            get: { SheetActions.folderID(of: sheet, in: folderList.folders) == destination.folderID },
            set: { isOn in
                if isOn {
                    window.move(sheet.id, to: destination.folderID)
                }
            }
        ))
    }
}
