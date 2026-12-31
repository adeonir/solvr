@testable import Core
import Foundation
import Testing

struct RecentlyDeletedSheetStoreTests {
    private let root = FileManager.default.temporaryDirectory
        .appending(path: "RecentlyDeletedSheetStoreTests-\(UUID().uuidString)")
    private var store: SheetStore { SheetStore(folder: root.appending(path: "Sheets")) }
    private let deletionTime = Date(timeIntervalSince1970: 1_700_000_000)

    @Test func movingASheetKeepsItsIdentityDatesTextAndFolderAndRecordsTheDeletionTime() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let folderID = UUID()
        let created = Date(timeIntervalSince1970: 1_600_000_000)
        let updated = Date(timeIntervalSince1970: 1_650_000_000)
        let sheet = try store.create(title: "Rent", folderID: folderID, now: created)
        try store.write(sheet.id, text: "rent = 500", now: updated)
        let original = try #require(try store.list().sheets.first { $0.id == sheet.id })
        let originalFile = store.folder.appending(path: "\(sheet.id.uuidString).md")
        let originalContents = try String(contentsOf: originalFile, encoding: .utf8)

        try store.moveToRecentlyDeleted(sheet.id, deletedAt: deletionTime)

        let deletedFile = store.deletedFolder.appending(path: "\(sheet.id.uuidString).md")
        #expect(FileManager.default.fileExists(atPath: deletedFile.path))
        #expect(!FileManager.default.fileExists(atPath: originalFile.path))
        let listed = try store.listRecentlyDeleted().sheets
        #expect(listed == [original.recordingDeletion(at: deletionTime)])
        let moved = try #require(listed.first)
        #expect(moved.id == sheet.id)
        #expect(moved.title == "Rent")
        #expect(moved.text == "rent = 500")
        #expect(moved.created == created)
        #expect(moved.updated == updated)
        #expect(moved.folderID == folderID)
        #expect(moved.deletedAt == deletionTime)
        let raw = try String(contentsOf: deletedFile, encoding: .utf8)
        let iso = ISO8601DateFormatter.withFractionalSeconds.string(from: deletionTime)
        #expect(raw.contains("deleted: \(iso)"))
        #expect(raw.contains("folder: \(folderID.uuidString)"))
        #expect(raw.hasPrefix("---\n"))
        #expect(originalContents.contains("rent = 500"))
    }

    @Test func aMovedSheetIsAbsentFromTheActiveListAndPresentInTheDeletedList() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let sheet = try store.create(title: "Rent")

        try store.moveToRecentlyDeleted(sheet.id, deletedAt: deletionTime)

        #expect(try store.list().sheets.isEmpty)
        let deleted = try store.listRecentlyDeleted()
        #expect(deleted.sheets.map(\.id) == [sheet.id])
        #expect(deleted.sheets.first?.deletedAt == deletionTime)
        #expect(deleted.skipped.isEmpty)
    }

    @Test func aFailedMoveLeavesTheSheetActiveAndUnchangedWithNoCopyInRecentlyDeleted() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let sheet = try store.create(title: "Locked", now: Date(timeIntervalSince1970: 10))
        try store.write(sheet.id, text: "secret", now: Date(timeIntervalSince1970: 20))
        let file = store.folder.appending(path: "\(sheet.id.uuidString).md")
        let before = try Data(contentsOf: file)
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: file.path)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: file.path) }

        #expect(throws: (any Error).self) {
            try store.moveToRecentlyDeleted(sheet.id, deletedAt: deletionTime)
        }

        #expect(try Data(contentsOf: file) == before)
        #expect(try store.list().sheets.map(\.id) == [sheet.id])
        #expect(try store.listRecentlyDeleted().sheets.isEmpty)
        #expect(!FileManager.default.fileExists(
            atPath: store.deletedFolder.appending(path: "\(sheet.id.uuidString).md").path
        ))
    }

    @Test func theDeletedListOrdersSheetsByDeletionTimeNewestFirst() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let first = try store.create(title: "First")
        let second = try store.create(title: "Second")
        let third = try store.create(title: "Third")
        let t1 = Date(timeIntervalSince1970: 1000)
        let t2 = Date(timeIntervalSince1970: 2000)
        let t3 = Date(timeIntervalSince1970: 3000)

        try store.moveToRecentlyDeleted(first.id, deletedAt: t1)
        try store.moveToRecentlyDeleted(third.id, deletedAt: t2)
        try store.moveToRecentlyDeleted(second.id, deletedAt: t3)

        let listed = try store.listRecentlyDeleted().sheets
        #expect(listed.map(\.id) == [second.id, third.id, first.id])
        #expect(listed.map(\.deletedAt) == [t3, t2, t1])
    }

    @Test func aDeletedFileWithoutAValidDeletionTimeIsSkippedAndLeftUnchanged() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let valid = try store.create(title: "Valid")
        try store.moveToRecentlyDeleted(valid.id, deletedAt: deletionTime)
        try FileManager.default.createDirectory(at: store.deletedFolder, withIntermediateDirectories: true)

        let missingID = UUID()
        let missing = store.deletedFolder.appending(path: "\(missingID.uuidString).md")
        let missingContents = """
        ---
        title: "Missing"
        created: 2023-11-14T22:13:20.000Z
        updated: 2023-11-14T22:13:20.000Z
        ---
        body
        """
        try missingContents.write(to: missing, atomically: true, encoding: .utf8)

        let invalidID = UUID()
        let invalid = store.deletedFolder.appending(path: "\(invalidID.uuidString).md")
        let invalidContents = """
        ---
        title: "Invalid"
        created: 2023-11-14T22:13:20.000Z
        updated: 2023-11-14T22:13:20.000Z
        deleted: not-a-date
        ---
        body
        """
        try invalidContents.write(to: invalid, atomically: true, encoding: .utf8)

        let result = try store.listRecentlyDeleted()
        #expect(result.sheets.map(\.id) == [valid.id])
        #expect(Set(result.skipped.map(\.url.lastPathComponent)) == [
            "\(missingID.uuidString).md", "\(invalidID.uuidString).md"
        ])
        #expect(try String(contentsOf: missing, encoding: .utf8) == missingContents)
        #expect(try String(contentsOf: invalid, encoding: .utf8) == invalidContents)
    }

    @Test func recoveringADeletedSheetRemovesTheDeletionTimeAndKeepsEveryField() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let folderID = UUID()
        let created = Date(timeIntervalSince1970: 1_600_000_000)
        let sheet = try store.create(title: "Rent", folderID: folderID, now: created)
        try store.write(sheet.id, text: "rent = 500", now: Date(timeIntervalSince1970: 1_650_000_000))
        let original = try #require(try store.list().sheets.first { $0.id == sheet.id })
        try store.moveToRecentlyDeleted(sheet.id, deletedAt: deletionTime)

        let recovered = try store.recover(sheet.id)

        #expect(recovered == original)
        #expect(recovered.deletedAt == nil)
        #expect(try store.list().sheets.map(\.id) == [sheet.id])
        #expect(try store.listRecentlyDeleted().sheets.isEmpty)
        let activeFile = store.folder.appending(path: "\(sheet.id.uuidString).md")
        let raw = try String(contentsOf: activeFile, encoding: .utf8)
        #expect(!raw.contains("deleted:"))
        #expect(raw.contains("folder: \(folderID.uuidString)"))
        #expect(raw.contains("rent = 500"))
        #expect(!FileManager.default.fileExists(
            atPath: store.deletedFolder.appending(path: "\(sheet.id.uuidString).md").path
        ))
    }

    @Test func aFailedRecoveryLeavesTheSheetDeletedAndUnchangedWithNoActiveCopy() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let sheet = try store.create(title: "Locked")
        try store.moveToRecentlyDeleted(sheet.id, deletedAt: deletionTime)
        let deletedFile = store.deletedFolder.appending(path: "\(sheet.id.uuidString).md")
        let before = try Data(contentsOf: deletedFile)
        try FileManager.default.setAttributes([.immutable: true], ofItemAtPath: deletedFile.path)
        defer { try? FileManager.default.setAttributes([.immutable: false], ofItemAtPath: deletedFile.path) }

        #expect(throws: (any Error).self) { try store.recover(sheet.id) }

        #expect(try Data(contentsOf: deletedFile) == before)
        #expect(try store.listRecentlyDeleted().sheets.map(\.id) == [sheet.id])
        #expect(try store.list().sheets.isEmpty)
        #expect(!FileManager.default.fileExists(
            atPath: store.folder.appending(path: "\(sheet.id.uuidString).md").path
        ))
    }

    @Test func removingADeletedSheetPermanentlyDeletesItsFile() throws {
        defer { try? FileManager.default.removeItem(at: root) }
        let sheet = try store.create(title: "Rent")
        try store.moveToRecentlyDeleted(sheet.id, deletedAt: deletionTime)
        let deletedFile = store.deletedFolder.appending(path: "\(sheet.id.uuidString).md")

        try store.removePermanently(sheet.id)

        #expect(!FileManager.default.fileExists(atPath: deletedFile.path))
        #expect(try store.listRecentlyDeleted().sheets.isEmpty)
    }

    @Test func retentionIsExactly720Hours() {
        #expect(RecentlyDeletedRetention.duration == 30 * 24 * 60 * 60)
        #expect(RecentlyDeletedRetention.duration == 720 * 60 * 60)
    }

    @Test func aSheetIsNotExpiredBeforeTheDeadlineAndIsExpiredAtExactly720Hours() {
        let deletedAt = Date(timeIntervalSince1970: 1_700_000_000)
        #expect(!RecentlyDeletedRetention.isExpired(deletedAt: deletedAt, now: deletedAt.addingTimeInterval(720 * 3600 - 1)))
        #expect(RecentlyDeletedRetention.isExpired(deletedAt: deletedAt, now: deletedAt.addingTimeInterval(720 * 3600)))
        #expect(RecentlyDeletedRetention.isExpired(deletedAt: deletedAt, now: deletedAt.addingTimeInterval(720 * 3600 + 1)))
        let sheet = StoredSheet(
            id: UUID(), title: "Rent", created: deletedAt, updated: deletedAt, text: "",
            deletedAt: deletedAt
        )
        #expect(!sheet.isExpired(now: deletedAt.addingTimeInterval(720 * 3600 - 1)))
        #expect(sheet.isExpired(now: deletedAt.addingTimeInterval(720 * 3600)))
    }

    @Test(arguments: [(0, 30), (1, 30), (24, 29), (18 * 24, 12), (18 * 24 + 1, 12), (29 * 24, 1), (719, 1), (720, 0), (800, 0)])
    func theDaysLeftCountAStartedDayAndStopAtZero(hoursSinceDeletion: Int, daysLeft: Int) {
        let deletedAt = Date(timeIntervalSince1970: 1_700_000_000)
        let now = deletedAt.addingTimeInterval(TimeInterval(hoursSinceDeletion) * 3600)

        #expect(RecentlyDeletedRetention.daysLeft(deletedAt: deletedAt, now: now) == daysLeft)
    }

    @Test(arguments: ["UTC", "America/New_York", "Europe/London", "Australia/Sydney", "Asia/Kolkata"])
    func the720HourBoundaryHoldsInEveryTimeZone(identifier: String) throws {
        let zone = try #require(TimeZone(identifier: identifier))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zone
        let deletedAt = try #require(calendar.date(from: DateComponents(year: 2026, month: 6, day: 15, hour: 12)))

        #expect(!RecentlyDeletedRetention.isExpired(deletedAt: deletedAt, now: deletedAt.addingTimeInterval(720 * 3600 - 1)))
        #expect(RecentlyDeletedRetention.isExpired(deletedAt: deletedAt, now: deletedAt.addingTimeInterval(720 * 3600)))
    }

    @Test func theDeadlineDoesNotShiftAcrossTheSpringForwardChange() throws {
        let newYork = try #require(TimeZone(identifier: "America/New_York"))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = newYork
        let deletedAt = try #require(calendar.date(from: DateComponents(year: 2026, month: 3, day: 1, hour: 0)))
        let thirtyCalendarDays = try #require(calendar.date(byAdding: .day, value: 30, to: deletedAt))

        // The spring-forward day has 23 hours, so 30 calendar days span 719 continuous hours.
        #expect(thirtyCalendarDays.timeIntervalSince(deletedAt) == 719 * 3600)
        #expect(!RecentlyDeletedRetention.isExpired(deletedAt: deletedAt, now: thirtyCalendarDays))

        let deadline = deletedAt.addingTimeInterval(RecentlyDeletedRetention.duration)
        #expect(RecentlyDeletedRetention.isExpired(deletedAt: deletedAt, now: deadline))
        let wall = calendar.dateComponents([.month, .day, .hour], from: deadline)
        #expect(wall.month == 3)
        #expect(wall.day == 31)
        #expect(wall.hour == 1)
    }

    @Test func theDeadlineDoesNotShiftAcrossTheFallBackChange() throws {
        let newYork = try #require(TimeZone(identifier: "America/New_York"))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = newYork
        let deletedAt = try #require(calendar.date(from: DateComponents(year: 2026, month: 10, day: 15, hour: 0)))
        let thirtyCalendarDays = try #require(calendar.date(byAdding: .day, value: 30, to: deletedAt))

        // The fall-back day has 25 hours, so 30 calendar days span 721 continuous hours.
        #expect(thirtyCalendarDays.timeIntervalSince(deletedAt) == 721 * 3600)
        #expect(RecentlyDeletedRetention.isExpired(deletedAt: deletedAt, now: thirtyCalendarDays))

        let deadline = deletedAt.addingTimeInterval(RecentlyDeletedRetention.duration)
        #expect(RecentlyDeletedRetention.isExpired(deletedAt: deletedAt, now: deadline))
        let wall = calendar.dateComponents([.month, .day, .hour], from: deadline)
        #expect(wall.month == 11)
        #expect(wall.day == 13)
        #expect(wall.hour == 23)
    }
}
