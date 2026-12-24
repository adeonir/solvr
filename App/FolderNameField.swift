import SwiftUI

/// The text field that stands in for a folder row during a rename.
struct FolderNameField: View {
    struct Colors {
        let text: Color
        let background: Color
        let border: Color
    }

    let colors: Colors
    /// Called once, with the typed name, or with nil when the rename is cancelled.
    let finish: (String?) -> Void
    @State private var name: String
    @State private var selection: TextSelection?
    @State private var isFinished = false
    @FocusState private var focused: Bool

    init(name: String, colors: Colors, finish: @escaping (String?) -> Void) {
        self.colors = colors
        self.finish = finish
        _name = State(initialValue: name)
    }

    var body: some View {
        TextField("Name", text: $name, selection: $selection)
            .textFieldStyle(.plain)
            .font(.system(size: 11, weight: .semibold))
            .foregroundStyle(colors.text)
            .focused($focused)
            .accessibilityIdentifier(AccessibilityIdentifiers.folderNameField)
            .padding(.horizontal, 8)
            .frame(height: 24)
            .background(colors.background, in: RoundedRectangle(cornerRadius: 6))
            // The strokes sit outside the field, as a focus ring does.
            .overlay {
                RoundedRectangle(cornerRadius: 9.5)
                    .stroke(Color.accentColor.opacity(0.35), lineWidth: 3)
                    .padding(-2.5)
            }
            .overlay {
                RoundedRectangle(cornerRadius: 6.5)
                    .stroke(colors.border, lineWidth: 1)
                    .padding(-0.5)
            }
            .padding(.horizontal, 4)
            .onSubmit { end(with: name) }
            .onExitCommand { end(with: nil) }
            .onChange(of: focused) { _, isFocused in
                if !isFocused {
                    end(with: name)
                }
            }
            // In the update that adds the field, the focus request can be dropped and the
            // title field then keeps the keyboard.
            .task {
                focused = true
                selection = TextSelection(range: name.startIndex ..< name.endIndex)
            }
    }

    /// Ending the rename takes the focus away, which would end it a second time.
    private func end(with result: String?) {
        guard !isFinished else { return }
        isFinished = true
        finish(result)
    }
}
