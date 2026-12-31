import Core
import Foundation

enum SheetStamp {
    private static let timeFormat = formatter("HH:mm")
    private static let dateFormat = formatter("dd/MM/yy")

    static func text(for date: Date) -> String {
        (Calendar.current.isDateInToday(date) ? timeFormat : dateFormat).string(from: date)
    }

    static func timeLeft(deletedAt: Date, now: Date) -> String {
        let days = RecentlyDeletedRetention.daysLeft(deletedAt: deletedAt, now: now)
        return days == 1 ? "1 day left" : "\(days) days left"
    }

    private static func formatter(_ format: String) -> DateFormatter {
        let formatter = DateFormatter()
        formatter.dateFormat = format
        return formatter
    }
}
