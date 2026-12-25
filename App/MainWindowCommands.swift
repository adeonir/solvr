import AppKit
import SwiftUI

extension FocusedValues {
    @Entry var createSheet: (() -> Void)?
}

struct MainWindowCommands: Commands {
    @FocusedValue(\.createSheet) private var createSheet

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Sheet") { createSheet?() }
                .keyboardShortcut("n")
                .disabled(createSheet == nil)
        }
        CommandGroup(replacing: .saveItem) {
            Button("Close") { NSApp.keyWindow?.performClose(nil) }
                .keyboardShortcut("w")
        }
    }
}
