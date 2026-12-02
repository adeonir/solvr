import Core
import SwiftUI

private extension Color {
    init(_ value: ThemeColor) {
        self.init(.sRGB, red: value.red, green: value.green, blue: value.blue, opacity: value.alpha)
    }
}

private struct ActiveTheme: DynamicProperty {
    @Environment(\.colorScheme) private var colorScheme
    @AppStorage(AppearanceMode.key, store: LaunchData.current.defaults) private var modeName = AppearanceMode.auto.rawValue
    @AppStorage(AppearanceMode.lightThemeKey, store: LaunchData.current.defaults) private var lightThemeID = Theme.defaultLight.id
    @AppStorage(AppearanceMode.darkThemeKey, store: LaunchData.current.defaults) private var darkThemeID = Theme.defaultDark.id

    var theme: Theme {
        Theme.active(
            mode: AppearanceMode(stored: modeName),
            systemIsDark: colorScheme == .dark,
            lightID: lightThemeID,
            darkID: darkThemeID
        )
    }

    var isDefault: Bool {
        theme.id == Theme.defaultLight.id || theme.id == Theme.defaultDark.id
    }
}

private struct SettingsThemeModifier: ViewModifier {
    private let active = ActiveTheme()

    func body(content: Content) -> some View {
        if active.isDefault {
            content
        } else {
            let theme = active.theme
            content
                .scrollContentBackground(.hidden)
                .background(Color(theme.background))
                .tint(Color(theme.result))
        }
    }
}

private struct SettingsRowModifier: ViewModifier {
    private let active = ActiveTheme()

    func body(content: Content) -> some View {
        if active.isDefault {
            content
        } else {
            content
                .foregroundStyle(Color(active.theme.text), Color(active.theme.secondaryText))
                .listRowBackground(Color(active.theme.sidebar))
                .listRowSeparatorTint(Color(active.theme.border))
        }
    }
}

private struct SettingsHeaderModifier: ViewModifier {
    private let active = ActiveTheme()

    func body(content: Content) -> some View {
        if active.isDefault {
            content
        } else {
            content.foregroundStyle(Color(active.theme.text))
        }
    }
}

extension EnvironmentValues {
    @Entry var settingsFieldDrawsBorder = false
}

private struct SettingsFieldModifier: ViewModifier {
    let pointer: PointerStyle
    private let active = ActiveTheme()
    @FocusState private var isFocused: Bool

    func body(content: Content) -> some View {
        if active.isDefault {
            content.textFieldStyle(.roundedBorder)
        } else {
            let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
            content
                .environment(\.settingsFieldDrawsBorder, true)
                .textFieldStyle(.plain)
                .focused($isFocused)
                .padding(.horizontal, 6)
                .frame(height: 22)
                .background(
                    shape.fill(Color(active.theme.inputBackground))
                        .contentShape(shape)
                        .onTapGesture { isFocused = true }
                )
                .overlay(shape.strokeBorder(Color(active.theme.border)))
                .contentShape(shape)
                .pointerStyle(pointer)
        }
    }
}

extension View {
    func settingsThemed() -> some View {
        modifier(SettingsThemeModifier())
    }

    func settingsRow() -> some View {
        modifier(SettingsRowModifier())
    }

    func settingsHeader() -> some View {
        modifier(SettingsHeaderModifier())
    }

    func settingsField(pointer: PointerStyle = .horizontalText) -> some View {
        modifier(SettingsFieldModifier(pointer: pointer))
    }
}
