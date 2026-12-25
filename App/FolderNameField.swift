import AppKit
import SwiftUI

/// The text field that stands in for a folder row during a rename.
struct FolderNameField: View {
    struct Colors {
        let text: Color
        let background: Color
        let border: Color
    }

    let name: String
    let colors: Colors
    /// Called once, with the typed name, or with nil when the rename is cancelled.
    let finish: (String?) -> Void

    var body: some View {
        NameTextField(name: name, textColor: NSColor(colors.text), finish: finish)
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
    }
}

/// An AppKit field, because a focus request through FocusState can be dropped while
/// the title field has the keyboard.
private struct NameTextField: NSViewRepresentable {
    let name: String
    let textColor: NSColor
    let finish: (String?) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(finish: finish)
    }

    func makeNSView(context: Context) -> FocusingTextField {
        let field = FocusingTextField(string: name)
        field.isBordered = false
        field.drawsBackground = false
        field.focusRingType = .none
        field.font = .systemFont(ofSize: 11, weight: .semibold)
        field.cell?.isScrollable = true
        field.cell?.wraps = false
        field.delegate = context.coordinator
        field.setAccessibilityLabel("Name")
        field.setAccessibilityIdentifier(AccessibilityIdentifiers.folderNameField)
        return field
    }

    func updateNSView(_ field: FocusingTextField, context: Context) {
        field.textColor = textColor
        context.coordinator.finish = finish
    }

    @MainActor
    final class Coordinator: NSObject, NSTextFieldDelegate {
        var finish: (String?) -> Void
        private var isFinished = false

        init(finish: @escaping (String?) -> Void) {
            self.finish = finish
        }

        func control(_ control: NSControl, textView _: NSTextView, doCommandBy command: Selector) -> Bool {
            switch command {
            case #selector(NSResponder.insertNewline(_:)):
                end(with: control.stringValue)
            case #selector(NSResponder.cancelOperation(_:)):
                end(with: nil)
            default:
                return false
            }
            return true
        }

        func controlTextDidEndEditing(_ notification: Notification) {
            guard let field = notification.object as? NSTextField else { return }
            end(with: field.stringValue)
        }

        /// Ending the rename takes the focus away, which would end it a second time.
        private func end(with result: String?) {
            guard !isFinished else { return }
            isFinished = true
            finish(result)
        }
    }
}

/// Takes the keyboard, with its whole text selected, when it enters a window.
private final class FocusingTextField: NSTextField {
    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard window != nil else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            window?.makeFirstResponder(self)
        }
    }
}
