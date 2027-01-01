import Core
import Foundation

struct SheetSearchResult: Identifiable {
    let sheet: StoredSheet
    let titleRanges: [Range<String.Index>]
    let textRanges: [Range<String.Index>]
    var id: UUID { sheet.id }

    static func matches(_ query: String, in sheets: [StoredSheet]) -> [Self]? {
        let terms = query.split(whereSeparator: \.isWhitespace)
        guard !terms.isEmpty else { return nil }

        var titles: [Self] = []
        var others: [Self] = []
        nextSheet: for sheet in sheets {
            var titleRanges: [Range<String.Index>] = []
            var textRanges: [Range<String.Index>] = []
            var allInTitle = true
            for term in terms {
                let title = occurrences(of: term, in: sheet.title)
                let text = occurrences(of: term, in: sheet.text)
                guard !title.isEmpty || !text.isEmpty else { continue nextSheet }
                if title.isEmpty { allInTitle = false }
                titleRanges += title
                textRanges += text
            }
            let result = Self(
                sheet: sheet,
                titleRanges: titleRanges.sorted { $0.lowerBound < $1.lowerBound },
                textRanges: textRanges.sorted { $0.lowerBound < $1.lowerBound }
            )
            if allInTitle {
                titles.append(result)
            } else {
                others.append(result)
            }
        }
        func later(_ lhs: Self, _ rhs: Self) -> Bool {
            StoredSheet.isEditedLater(lhs.sheet, rhs.sheet)
        }
        return titles.sorted(by: later) + others.sorted(by: later)
    }

    private static func occurrences(of term: Substring, in source: String) -> [Range<String.Index>] {
        var ranges: [Range<String.Index>] = []
        var start = source.startIndex
        while start < source.endIndex, let range = source.range(
            of: term,
            options: [.caseInsensitive, .diacriticInsensitive],
            range: start ..< source.endIndex
        ), !range.isEmpty {
            ranges.append(range)
            start = source.index(after: range.lowerBound)
        }
        return ranges
    }
}
