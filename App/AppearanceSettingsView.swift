import Core
import SwiftUI

extension AppearanceMode {
    static let key = "appearanceMode"
    static let lightThemeKey = "lightThemeID"
    static let darkThemeKey = "darkThemeID"

    var appearance: NSAppearance? {
        switch self {
        case .light: NSAppearance(named: .aqua)
        case .dark: NSAppearance(named: .darkAqua)
        case .auto: nil
        }
    }
}

struct AppearanceSettingsView: View {
    static let familyKey = "sheetFontFamily"
    static let sizeKey = "sheetFontSize"
    static let lineHeightKey = "sheetLineHeight"
    static let rowHeight: CGFloat = 24

    let telemetry: TelemetryRecorder

    @Environment(\.colorScheme) private var colorScheme
    @AppStorage private var modeName: String
    @AppStorage private var lightThemeID: String
    @AppStorage private var darkThemeID: String
    @AppStorage private var family: String
    @AppStorage private var storedSize: Int
    @AppStorage private var storedLineHeight: Double
    @State private var sizeText = ""
    @State private var lineHeightText = ""
    @State private var sizeBaseline = PreferenceBaseline<Int>()
    @State private var lineHeightBaseline = PreferenceBaseline<Double>()
    @FocusState private var focused: Field?

    private enum Field {
        case size
        case lineHeight
    }

    init(telemetry: TelemetryRecorder, defaults: UserDefaults = LaunchData.current.defaults) {
        self.telemetry = telemetry
        _modeName = AppStorage(wrappedValue: AppearanceMode.auto.rawValue, AppearanceMode.key, store: defaults)
        _lightThemeID = AppStorage(wrappedValue: Theme.defaultLight.id, AppearanceMode.lightThemeKey, store: defaults)
        _darkThemeID = AppStorage(wrappedValue: Theme.defaultDark.id, AppearanceMode.darkThemeKey, store: defaults)
        _family = AppStorage(wrappedValue: SheetTypography.defaultFamily, Self.familyKey, store: defaults)
        _storedSize = AppStorage(wrappedValue: TypographySetting.sizeDefault, Self.sizeKey, store: defaults)
        _storedLineHeight = AppStorage(wrappedValue: TypographySetting.lineHeightDefault, Self.lineHeightKey, store: defaults)
    }

    private var size: Int {
        TypographySetting.storedSize(storedSize)
    }

    private var lineHeight: Double {
        TypographySetting.storedLineHeight(storedLineHeight)
    }

    private var kind: Theme.Kind {
        Theme.active(mode: AppearanceMode(stored: modeName), systemIsDark: colorScheme == .dark, lightID: nil, darkID: nil).kind
    }

    private var defaultTheme: Theme {
        kind == .light ? .defaultLight : .defaultDark
    }

    private var themeID: Binding<String> {
        Binding(
            get: {
                let kept = kind == .light ? lightThemeID : darkThemeID
                return Theme.list(for: kind).first { $0.id == kept }?.id ?? defaultTheme.id
            },
            set: { kind == .light ? (lightThemeID = $0) : (darkThemeID = $0) }
        )
    }

    /// A picker commits its choice at once. A choice of the value already shown changes nothing.
    private func recorded(_ choice: Binding<String>) -> Binding<String> {
        Binding(
            get: { choice.wrappedValue },
            set: {
                guard $0 != choice.wrappedValue else { return }
                choice.wrappedValue = $0
                telemetry.record(.changePreference)
            }
        )
    }

    var body: some View {
        Form {
            Section {
                Picker("Mode", selection: recorded($modeName)) {
                    ForEach(AppearanceMode.allCases, id: \.rawValue) { mode in
                        Text(mode.rawValue).tag(mode.rawValue)
                    }
                }
                .pickerStyle(.segmented)
                .frame(height: Self.rowHeight)
                .settingsRow()
                Picker("Theme", selection: recorded(themeID)) {
                    Text("Default").tag(defaultTheme.id)
                    Divider()
                    ForEach(Theme.list(for: kind).dropFirst()) { theme in
                        Text(theme.name).tag(theme.id)
                    }
                }
                .frame(height: Self.rowHeight)
                .settingsRow()
            } header: {
                Text("Colors").settingsHeader()
            }
            Section {
                Picker("Font", selection: recorded($family)) {
                    ForEach(SheetFonts.monospacedFamilies(in: InstalledFonts.faces), id: \.self) { name in
                        Text(name).tag(name)
                    }
                }
                .frame(height: Self.rowHeight)
                .settingsRow()
                HStack {
                    Text("Size")
                    Spacer()
                    HStack(spacing: 8) {
                        TextField("", text: $sizeText)
                            .settingsField()
                            .multilineTextAlignment(.trailing)
                            .frame(width: 64)
                            .focused($focused, equals: .size)
                            .onSubmit(recordChanges)
                        Text("px")
                            .foregroundStyle(.secondary)
                            .frame(width: 20, alignment: .leading)
                    }
                }
                .frame(height: AppearanceSettingsView.rowHeight)
                .settingsRow()
                HStack {
                    Text("Line Height")
                    Spacer()
                    HStack(spacing: 8) {
                        TextField("", text: $lineHeightText)
                            .settingsField()
                            .multilineTextAlignment(.trailing)
                            .frame(width: 64)
                            .focused($focused, equals: .lineHeight)
                            .onSubmit(recordChanges)
                        Color.clear
                            .frame(width: 20, height: 1)
                    }
                }
                .frame(height: AppearanceSettingsView.rowHeight)
                .settingsRow()
            } header: {
                Text("Typography").settingsHeader()
            }
        }
        .formStyle(.grouped)
        .settingsThemed()
        .frame(width: 500)
        .onAppear {
            family = SheetFonts.resolvedFamily(family, in: InstalledFonts.faces)
            sizeText = String(size)
            lineHeightText = Self.format(lineHeight)
            startBaselines()
        }
        // A change made while Telemetry was off is never reported, also when its edit ends later.
        .onChange(of: telemetry.isEnabled) { startBaselines() }
        .onDisappear(perform: recordChanges)
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.willCloseNotification)) { _ in
            recordChanges()
        }
        .onChange(of: sizeText) { _, text in
            if let size = TypographySetting.validSize(of: text) {
                storedSize = size
            }
        }
        .onChange(of: lineHeightText) { _, text in
            if let lineHeight = TypographySetting.validLineHeight(of: text) {
                storedLineHeight = lineHeight
            }
        }
        .onChange(of: focused) { previous, current in
            if previous == .size, current != .size {
                storedSize = TypographySetting.committedSize(sizeText, lastValid: size)
                sizeText = String(size)
            }
            if previous == .lineHeight, current != .lineHeight {
                storedLineHeight = TypographySetting.committedLineHeight(lineHeightText, lastValid: lineHeight)
                lineHeightText = Self.format(lineHeight)
            }
            if previous != nil {
                recordChanges()
            }
        }
    }

    private func startBaselines() {
        sizeBaseline.start(at: size)
        lineHeightBaseline.start(at: lineHeight)
    }

    private func recordChanges() {
        if sizeBaseline.commit(size) {
            telemetry.record(.changePreference)
        }
        if lineHeightBaseline.commit(lineHeight) {
            telemetry.record(.changePreference)
        }
    }

    private static func format(_ value: Double) -> String {
        value == value.rounded() ? String(Int(value)) : String(value)
    }
}
