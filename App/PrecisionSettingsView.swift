import Core
import SwiftUI

struct PrecisionSettingsView: View {
    static let generalKey = "generalPrecision"
    static let cryptoKey = "cryptoPrecision"
    static let showInMenuBarKey = "showInMenuBar"
    static let globalHotkeyKey = "globalHotkey"

    let access: AccessCoordinator

    @AppStorage(generalKey, store: LaunchData.current.defaults) private var generalPrecision = PrecisionSetting.generalDefault
    @AppStorage(cryptoKey, store: LaunchData.current.defaults) private var cryptoPrecision = PrecisionSetting.cryptoDefault
    @State private var generalText = ""
    @State private var cryptoText = ""
    @FocusState private var focused: Field?

    private enum Field {
        case general
        case crypto
    }

    private var generalValue: Int {
        PrecisionSetting.stored(generalPrecision, in: PrecisionSetting.generalRange, default: PrecisionSetting.generalDefault)
    }

    private var cryptoValue: Int {
        PrecisionSetting.stored(cryptoPrecision, in: PrecisionSetting.cryptoRange, default: PrecisionSetting.cryptoDefault)
    }

    private var hotkeyRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Global Hotkey")
                Spacer()
                ShortcutRecorder(title: access.hotkeyDisplayText, coordinator: access)
                    .frame(width: 140, height: 22)
                    .settingsField(pointer: .default)
            }
            .frame(height: AppearanceSettingsView.rowHeight)
            Text("Another app or macOS may already hold the combination. Solvr does not check.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .accessibilityIdentifier(AccessibilityIdentifiers.globalHotkeyNote)
            if let rejection = access.hotkeyRejection {
                Text(rejection.message)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .accessibilityIdentifier(AccessibilityIdentifiers.globalHotkeyMessage)
            }
            if access.isHotkeyInactive {
                Text("The shortcut is not active because macOS could not register it.")
                    .font(.caption)
                    .foregroundStyle(.red)
                    .accessibilityIdentifier(AccessibilityIdentifiers.globalHotkeyInactiveMessage)
            }
        }
        .settingsRow()
    }

    private var launchAtLoginRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle("Launch at Login", isOn: Binding(
                get: { access.isLaunchAtLoginOn },
                set: { access.setLaunchAtLogin($0) }
            ))
            .accessibilityIdentifier(AccessibilityIdentifiers.launchAtLoginToggle)
            .disabled(!access.isLaunchAtLoginAvailable)
            if !access.isLaunchAtLoginAvailable {
                Text("Solvr must run from /Applications to open at login.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier(AccessibilityIdentifiers.launchAtLoginExplanation)
            }
            if access.needsLaunchAtLoginApproval {
                HStack(spacing: 8) {
                    Text("Approve Solvr in Login Items to open it at login.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Button("Open Login Items") {
                        access.openLoginItemsSettings()
                    }
                }
            }
            if let failure = access.launchAtLoginFailure {
                Text(failure.message)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .settingsRow()
    }

    var body: some View {
        Form {
            Section {
                HStack {
                    Text("General precision")
                    Spacer()
                    TextField("", text: $generalText)
                        .settingsField()
                        .multilineTextAlignment(.trailing)
                        .frame(width: 64)
                        .focused($focused, equals: .general)
                }
                .frame(height: AppearanceSettingsView.rowHeight)
                .settingsRow()
                HStack {
                    Text("Crypto precision")
                    Spacer()
                    TextField("", text: $cryptoText)
                        .settingsField()
                        .multilineTextAlignment(.trailing)
                        .frame(width: 64)
                        .focused($focused, equals: .crypto)
                }
                .frame(height: AppearanceSettingsView.rowHeight)
                .settingsRow()
            } header: {
                Text("Calculation").settingsHeader()
            }
            Section {
                Toggle("Show in Menu Bar", isOn: Binding(
                    get: { access.isShowInMenuBarOn },
                    set: { access.setShowInMenuBar($0) }
                ))
                .accessibilityIdentifier(AccessibilityIdentifiers.showInMenuBarToggle)
                .frame(height: AppearanceSettingsView.rowHeight)
                .settingsRow()
                hotkeyRow
                launchAtLoginRow
            } header: {
                Text("Access").settingsHeader()
            }
        }
        .formStyle(.grouped)
        .settingsThemed()
        .frame(width: 500)
        .onAppear {
            generalText = String(generalValue)
            cryptoText = String(cryptoValue)
        }
        .onChange(of: generalText) { _, text in
            generalPrecision = PrecisionSetting.committed(text, in: PrecisionSetting.generalRange, lastValid: generalValue)
        }
        .onChange(of: cryptoText) { _, text in
            cryptoPrecision = PrecisionSetting.committed(text, in: PrecisionSetting.cryptoRange, lastValid: cryptoValue)
        }
        .onChange(of: focused) { previous, current in
            if previous == .general, current != .general {
                generalText = String(generalValue)
            }
            if previous == .crypto, current != .crypto {
                cryptoText = String(cryptoValue)
            }
        }
    }
}
