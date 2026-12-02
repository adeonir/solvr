import AppKit
import SwiftUI

struct AccessMenu: View {
    let coordinator: AccessCoordinator

    var body: some View {
        Button("Open Solvr") {
            coordinator.openMainWindow()
        }
        Button("Settings…") {
            coordinator.openSettingsWindow()
        }
        Button("Quit Solvr") {
            NSApp.terminate(nil)
        }
    }
}
