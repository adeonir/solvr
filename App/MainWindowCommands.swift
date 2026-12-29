import AppKit
import SwiftUI

struct MainWindowCommands: Commands {
    let access: AccessCoordinator
    let updateModel: UpdateModel

    func checkForUpdates() {
        access.openSettingsWindow(on: .updates)
        updateModel.checkForUpdates()
    }

    var body: some Commands {
        CommandGroup(after: .appInfo) {
            Button("Check for Updates…") { checkForUpdates() }
        }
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
