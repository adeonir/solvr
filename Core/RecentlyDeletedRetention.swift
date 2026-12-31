import Foundation

/// The fixed time a deleted sheet stays in Recently Deleted. The deadline counts continuous
/// elapsed time, so it never shifts with calendar days, time zones, or daylight saving.
public enum RecentlyDeletedRetention {
    public static let duration: TimeInterval = 30 * 24 * 60 * 60

    public static func isExpired(deletedAt: Date, now: Date) -> Bool {
        now >= deletedAt.addingTimeInterval(duration)
    }

    /// The days until the deadline, with a started day counted whole. A sheet past its deadline, which
    /// stays only when its removal failed, has none.
    public static func daysLeft(deletedAt: Date, now: Date) -> Int {
        let remaining = deletedAt.addingTimeInterval(duration).timeIntervalSince(now)
        return max(0, Int((remaining / (24 * 60 * 60)).rounded(.up)))
    }
}
