import SwiftUI

struct UpdatesSettingsView: View {
    let model: UpdateModel

    var body: some View {
        Form {
            Section {
                HStack(alignment: .center, spacing: 16) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Solvr \(model.installedVersion)")
                            .accessibilityIdentifier(AccessibilityIdentifiers.updatesInstalledVersion)
                        stateView
                    }
                    Spacer(minLength: 0)
                    Button("Check for Updates…") {
                        model.checkForUpdates()
                    }
                    .disabled(!model.canCheckForUpdates)
                    .accessibilityIdentifier(AccessibilityIdentifiers.updatesCheckForUpdatesButton)
                }
                .frame(minHeight: AppearanceSettingsView.rowHeight)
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

    @ViewBuilder
    private var stateView: some View {
        switch model.state {
        case .idle, .checking:
            if model.state == .checking {
                Text("Checking for updates…")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier(AccessibilityIdentifiers.updatesState)
            }
        case .upToDate:
            Text("Solvr is up to date.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier(AccessibilityIdentifiers.updatesState)
        case let .needsNewerMacOS(version):
            Text("Solvr \(version) needs a newer version of macOS.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier(AccessibilityIdentifiers.updatesState)
        case let .failed(message):
            VStack(alignment: .leading, spacing: 2) {
                Text("Could not check for updates.")
                    .font(.caption)
                    .foregroundStyle(.red)
                    .accessibilityIdentifier(AccessibilityIdentifiers.updatesState)
                Text(message)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier(AccessibilityIdentifiers.updatesFailureReason)
            }
        case let .ready(version):
            Text("Solvr \(version) is ready to install.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier(AccessibilityIdentifiers.updatesState)
        }
    }
}
