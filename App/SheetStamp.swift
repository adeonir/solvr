import Foundation

enum SheetStamp {
    private static let timeFormat = formatter("HH:mm")
    private static let dateFormat = formatter("dd/MM/yy")

    static func text(for date: Date) -> String {
        (Calendar.current.isDateInToday(date) ? timeFormat : dateFormat).string(from: date)
    }

    private static func formatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.dateFormat = format
        return formatter
    }
}
