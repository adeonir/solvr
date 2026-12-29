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
                    Button(model.isReadyToInstall ? "Restart to Update" : "Check for Updates…") {
                        if model.isReadyToInstall {
                            model.restartToUpdate()
                        } else {
                            model.checkForUpdates()
                        }
                    }
                    .disabled(model.isReadyToInstall ? !model.canRestartToUpdate : !model.canCheckForUpdates)
                    .accessibilityIdentifier(AccessibilityIdentifiers.updatesCheckForUpdatesButton)
                }
                .frame(minHeight: AppearanceSettingsView.rowHeight)
                .settingsRow()
            } header: {
                Text("Version").settingsHeader()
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
            } header: {
                Text("Behavior").settingsHeader()
            } footer: {
                Text("Checks for a new version once a day, downloads it in the background, and installs it when you quit Solvr.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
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
            failure("Could not check for updates.", message)
        case let .ready(version):
            Text("Solvr \(version) is ready to install.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier(AccessibilityIdentifiers.updatesState)
        case let .installFailed(_, message):
            failure("Could not install the update.", message)
        }
    }

    private func failure(_ heading: String, _ message: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(heading)
                .font(.caption)
                .foregroundStyle(.red)
                .accessibilityIdentifier(AccessibilityIdentifiers.updatesState)
            Text(message)
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier(AccessibilityIdentifiers.updatesFailureReason)
        }
    }
}
