import Foundation

/// The fixed time a deleted sheet stays in Recently Deleted. The deadline counts continuous
/// elapsed time, so it never shifts with calendar days, time zones, or daylight saving.
public enum RecentlyDeletedRetention {
    public static let duration: TimeInterval = 30 * 24 * 60 * 60

    public static func isExpired(deletedAt: Date, now: Date) -> Bool {
        now >= deletedAt.addingTimeInterval(duration)
    }
}
