import AppKit
@testable import Solvr
import Testing

@MainActor
struct NewFolderDialogTests {
    @Test func theDialogOpensWithItsTitleAndTheDefaultName() {
        let dialog = HostedView(NewFolderDialog { _ in })

        #expect(dialog.first(NSTextField.self)?.stringValue == "New Folder")
        #expect(dialog.texts.filter { $0 == "New Folder" }.count == 2)
    }
}
