import SwiftUI

struct SheetSearchRow {
    private static let maximumLeadingContext = 12
    private static let highlightBackground = Color(red: 1, green: 230 / 255, blue: 128 / 255)
    private static let highlightText = Color(red: 29 / 255, green: 29 / 255, blue: 31 / 255)

    let title: AttributedString
    let subtitle: AttributedString

    init(result: SheetSearchResult, folderName: String?) {
        title = Self.highlighted(result.sheet.title[...], ranges: result.titleRanges)
        let prefix = folderName.map { "\($0) · " } ?? ""
        subtitle = AttributedString(prefix) + Self.preview(of: result)
    }

    static func usualPreview(of text: String) -> Substring {
        text.split(separator: "\n", omittingEmptySubsequences: true)
            .first { !$0.trimmingCharacters(in: .whitespaces).isEmpty } ?? "No content"
    }

    private static func preview(of result: SheetSearchResult) -> AttributedString {
        let text = result.sheet.text
        guard let first = result.textRanges.first else {
            return AttributedString(usualPreview(of: text))
        }

        let lineStart = text[..<first.lowerBound].lastIndex(where: \.isNewline)
            .map { text.index(after: $0) } ?? text.startIndex
        let start = text.index(first.lowerBound, offsetBy: -maximumLeadingContext, limitedBy: lineStart) ?? lineStart
        let end = text[first.upperBound...].firstIndex(where: \.isNewline) ?? text.endIndex
        let prefix = start == lineStart ? "" : "…"
        return AttributedString(prefix) + highlighted(text[start ..< end], ranges: result.textRanges)
    }

    private static func highlighted(_ text: Substring, ranges: [Range<String.Index>]) -> AttributedString {
        var highlighted = AttributedString()
        var cursor = text.startIndex
        for range in ranges {
            if range.lowerBound >= text.endIndex { break }
            let start = max(cursor, range.lowerBound)
            let end = min(text.endIndex, range.upperBound)
            guard start < end else { continue }

            highlighted += AttributedString(text[cursor ..< start])
            var match = AttributedString(text[start ..< end])
            match.backgroundColor = highlightBackground
            match.foregroundColor = highlightText
            highlighted += match
            cursor = end
        }
        highlighted += AttributedString(text[cursor...])
        return highlighted
    }
}
