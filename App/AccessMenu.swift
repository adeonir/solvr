import AppKit
import SwiftUI

struct AccessMenu: View {
    let coordinator: AccessCoordinator

    var body: some View {
        Button("Open Solvr") {
            coordinator.openMainWindowFromMenu()
        }
        Button("Settings…") {
            coordinator.openSettingsWindow()
        }
        Button("Quit Solvr") {
            NSApp.terminate(nil)
        }
    }
}
