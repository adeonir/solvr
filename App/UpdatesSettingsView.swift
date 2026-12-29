import SwiftUI

struct UpdatesSettingsView: View {
    let model: UpdateModel

    var body: some View {
        Form {
            Section {
                HStack {
                    Text("Solvr \(model.installedVersion)")
                        .accessibilityIdentifier(AccessibilityIdentifiers.updatesInstalledVersion)
                    Spacer()
                    Button("Check for Updates…") {
                        model.checkForUpdates()
                    }
                    .disabled(!model.canCheckForUpdates)
                    .accessibilityIdentifier(AccessibilityIdentifiers.updatesCheckForUpdatesButton)
                }
                .frame(height: AppearanceSettingsView.rowHeight)
                .settingsRow()
                Divider()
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
