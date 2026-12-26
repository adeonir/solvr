import SwiftUI

struct HotkeySettingsRow: View {
    let access: AccessCoordinator

    var body: some View {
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
}
