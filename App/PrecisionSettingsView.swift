import Core
import SwiftUI

struct PrecisionSettingsView: View {
    static let generalKey = "generalPrecision"
    static let cryptoKey = "cryptoPrecision"
    static let showInMenuBarKey = "showInMenuBar"
    static let globalHotkeyKey = "globalHotkey"

    let access: AccessCoordinator
    let telemetry: TelemetryRecorder

    @AppStorage private var generalPrecision: Int
    @AppStorage private var cryptoPrecision: Int
    @State private var generalText = ""
    @State private var cryptoText = ""
    @State private var generalBaseline = PreferenceBaseline<Int>()
    @State private var cryptoBaseline = PreferenceBaseline<Int>()
    @FocusState private var focused: Field?

    private enum Field {
        case general
        case crypto
    }

    init(access: AccessCoordinator, telemetry: TelemetryRecorder, defaults: UserDefaults = LaunchData.current.defaults) {
        self.access = access
        self.telemetry = telemetry
        _generalPrecision = AppStorage(wrappedValue: PrecisionSetting.generalDefault, Self.generalKey, store: defaults)
        _cryptoPrecision = AppStorage(wrappedValue: PrecisionSetting.cryptoDefault, Self.cryptoKey, store: defaults)
    }

    private var generalValue: Int {
        PrecisionSetting.stored(generalPrecision, in: PrecisionSetting.generalRange, default: PrecisionSetting.generalDefault)
    }

    private var cryptoValue: Int {
        PrecisionSetting.stored(cryptoPrecision, in: PrecisionSetting.cryptoRange, default: PrecisionSetting.cryptoDefault)
    }

    private var launchAtLoginRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle("Launch at Login", isOn: Binding(
                get: { access.isLaunchAtLoginOn },
                set: { access.setLaunchAtLogin($0) }
            ))
            .accessibilityIdentifier(AccessibilityIdentifiers.launchAtLoginToggle)
            .disabled(!access.isLaunchAtLoginAvailable)
            if let explanation = access.launchAtLoginExplanation {
                Text(explanation)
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
    }

    private var telemetryRow: some View {
        VStack(alignment: .leading, spacing: 6) {
            Toggle("Telemetry", isOn: Binding(
                get: { telemetry.isEnabled },
                set: { telemetry.setEnabled($0) }
            ))
            .accessibilityIdentifier(AccessibilityIdentifiers.telemetryToggle)
            Text("Sends crash reports, errors, and usage data.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    var body: some View {
        Form {
            Section {
                HStack {
                    Text("General precision")
                    Spacer()
                    TextField("", text: $generalText)
                        .textFieldStyle(.roundedBorder)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 64)
                        .focused($focused, equals: .general)
                        .onSubmit(recordChanges)
                }
                .frame(height: AppearanceSettingsView.rowHeight)
                HStack {
                    Text("Crypto precision")
                    Spacer()
                    TextField("", text: $cryptoText)
                        .textFieldStyle(.roundedBorder)
                        .multilineTextAlignment(.trailing)
                        .frame(width: 64)
                        .focused($focused, equals: .crypto)
                        .onSubmit(recordChanges)
                }
                .frame(height: AppearanceSettingsView.rowHeight)
            } header: {
                Text("Calculation")
            }
            Section {
                Toggle("Show in Menu Bar", isOn: Binding(
                    get: { access.isShowInMenuBarOn },
                    set: { access.setShowInMenuBar($0) }
                ))
                .accessibilityIdentifier(AccessibilityIdentifiers.showInMenuBarToggle)
                .frame(height: AppearanceSettingsView.rowHeight)
                HotkeySettingsRow(access: access)
                launchAtLoginRow
            } header: {
                Text("Access")
            }
            Section {
                telemetryRow
            } header: {
                Text("Privacy")
            }
        }
        .formStyle(.grouped)
        .frame(width: 500)
        .onAppear {
            generalText = String(generalValue)
            cryptoText = String(cryptoValue)
            startBaselines()
        }
        // A change made while Telemetry was off is never reported, also when its edit ends later.
        .onChange(of: telemetry.isEnabled) { startBaselines() }
        .onDisappear(perform: recordChanges)
        .background(WindowCloseObserver(onClose: recordChanges))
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
            if previous != nil {
                recordChanges()
            }
        }
    }

    private func startBaselines() {
        generalBaseline.start(at: generalValue)
        cryptoBaseline.start(at: cryptoValue)
    }

    private func recordChanges() {
        if generalBaseline.commit(generalValue) {
            telemetry.record(.changePreference)
        }
        if cryptoBaseline.commit(cryptoValue) {
            telemetry.record(.changePreference)
        }
    }
}
