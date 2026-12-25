import SwiftUI

struct HeaderButton: View {
    let title: String
    let systemImage: String
    let color: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HeaderIcon(systemImage: systemImage)
        }
        .buttonStyle(.plain)
        .foregroundStyle(color)
        .help(title)
        .accessibilityLabel(title)
    }
}

struct HeaderIcon: View {
    let systemImage: String

    var body: some View {
        Image(systemName: systemImage)
            .font(.system(size: 15))
            .frame(width: 32, height: 28)
            .contentShape(Rectangle())
    }
}
