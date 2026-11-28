import AppKit
import SwiftUI

struct AccessMenu: View {
    let coordinator: AccessCoordinator
    @Environment(\.openSettings) private var openSettings

    var body: some View {
        Button("Open Solvr") {
            coordinator.openSheetWindow()
        }
        Button("Settings…") {
            coordinator.openSettingsWindow { openSettings() }
        }
        Button("Quit Solvr") {
            NSApp.terminate(nil)
        }
    }
}
