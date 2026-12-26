import AppKit
import SwiftUI

struct MainWindowCommands: Commands {
    let access: AccessCoordinator

    var body: some Commands {
        CommandGroup(replacing: .newItem) {
            Button("New Sheet") { access.openNewSheet() }
                .keyboardShortcut("n")
        }
        CommandGroup(replacing: .saveItem) {
            Button("Close") { NSApp.keyWindow?.performClose(nil) }
                .keyboardShortcut("w")
        }
    }
}
