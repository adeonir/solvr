import Core
import SwiftUI

struct FolderRow: View {
    let folder: StoredFolder
    let color: Color

    var body: some View {
        HStack(spacing: 4) {
            Text(folder.name)
                .font(.system(size: 12, weight: .semibold))
                .lineLimit(1)
            Image(systemName: "chevron.down")
                .font(.system(size: 9, weight: .semibold))
                .frame(width: 10, height: 10)
            Spacer(minLength: 0)
        }
        .foregroundStyle(color)
        .padding(.leading, 12)
        .padding(.trailing, 8)
        .frame(height: 24)
        .accessibilityElement(children: .ignore)
        .accessibilityAddTraits(.isStaticText)
        .accessibilityLabel(folder.name)
        .accessibilityValue("open")
        .accessibilityIdentifier(AccessibilityIdentifiers.folderRow)
    }
}
