import Core
import SwiftUI

struct NewFolderDialog: View {
    let create: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var name = "New Folder"
    @State private var selection: TextSelection?
    @FocusState private var nameFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("New Folder")
                .font(.system(size: 13, weight: .semibold))
            HStack(spacing: 8) {
                Text("Name:")
                    .font(.system(size: 13))
                TextField("Name", text: $name, selection: $selection)
                    .labelsHidden()
                    .textFieldStyle(.roundedBorder)
                    .focused($nameFocused)
                    .accessibilityIdentifier(AccessibilityIdentifiers.newFolderName)
            }
            HStack(spacing: 8) {
                Spacer()
                Button(role: .cancel) {
                    dismiss()
                } label: {
                    Text("Cancel").frame(minWidth: 48)
                }
                .keyboardShortcut(.cancelAction)
                Button {
                    create(name)
                    dismiss()
                } label: {
                    Text("Create").frame(minWidth: 48)
                }
                .keyboardShortcut(.defaultAction)
                .disabled(!FolderStore.isValid(name: name))
            }
            .controlSize(.large)
        }
        .padding(20)
        .frame(width: 360)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(AccessibilityIdentifiers.newFolderDialog)
        .onAppear {
            nameFocused = true
            selection = TextSelection(range: name.startIndex ..< name.endIndex)
        }
    }
}
