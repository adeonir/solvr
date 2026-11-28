import Core
import SwiftUI

struct PrecisionSettingsView: View {
    static let generalKey = "generalPrecision"
    static let cryptoKey = "cryptoPrecision"
    static let showInMenuBarKey = "showInMenuBar"

    @AppStorage(generalKey) private var generalPrecision = PrecisionSetting.generalDefault
    @AppStorage(cryptoKey) private var cryptoPrecision = PrecisionSetting.cryptoDefault
    @AppStorage(showInMenuBarKey) private var showInMenuBar = false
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
                Toggle("Show in Menu Bar", isOn: $showInMenuBar)
                    .frame(height: AppearanceSettingsView.rowHeight)
                    .settingsRow()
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
