import SwiftUI

struct UpdatesSettingsView: View {
    let model: UpdateModel

    var body: some View {
        Form {
            Section {
                Text("Solvr \(model.installedVersion)")
                    .accessibilityIdentifier(AccessibilityIdentifiers.updatesInstalledVersion)
                    .frame(height: AppearanceSettingsView.rowHeight)
                    .settingsRow()
                Button("Check for Updates…") {
                    model.checkForUpdates()
                }
                .disabled(!model.canCheckForUpdates)
                .accessibilityIdentifier(AccessibilityIdentifiers.updatesCheckForUpdatesButton)
                .frame(height: AppearanceSettingsView.rowHeight)
                .settingsRow()
            }
            Section {
                Toggle("Automatic Updates", isOn: Binding(
                    get: { model.isAutomaticUpdatesOn },
                    set: { model.setAutomaticUpdates($0) }
                ))
                .disabled(!model.canSetAutomaticUpdates)
                .accessibilityIdentifier(AccessibilityIdentifiers.updatesAutomaticUpdatesToggle)
                .frame(height: AppearanceSettingsView.rowHeight)
                .settingsRow()
            }
        }
        .formStyle(.grouped)
        .settingsThemed()
        .frame(width: 500)
    }
}
