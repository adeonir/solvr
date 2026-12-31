import Foundation
@testable import Solvr
import Testing

@MainActor
@Suite(.serialized)
final class TelemetryDeliveryTests {
    private static let failure = "500 Internal Server Error"
    private static let success = "200 OK"

    private let suiteName = "dev.adeonir.labs.AppTests.TelemetryDelivery.\(UUID().uuidString)"
    private let defaults: UserDefaults
    private let folder = FileManager.default.temporaryDirectory
        .appending(path: "TelemetryDeliveryTests-\(UUID().uuidString)")
    /// 2026-12-30 14:20:00 UTC
    private let start = Date(timeIntervalSince1970: 1_798_640_400)
    private let clock: ManualTelemetryClock
    private let receiver: LocalSentryReceiver
    private var recorder: TelemetryRecorder?

    private var deadline: Date { start.addingTimeInterval(24 * 60 * 60) }

    init() throws {
        defaults = try #require(UserDefaults(suiteName: suiteName))
        clock = ManualTelemetryClock(now: start)
        receiver = try LocalSentryReceiver(status: Self.failure)
    }

    deinit {
        receiver.stop()
        UserDefaults.standard.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: folder)
    }

    private var pendingFiles: [URL] {
        let files = try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
        return files ?? []
    }

    private func launch(port: UInt16) throws -> TelemetryRecorder {
        recorder = nil
        let transport = try #require(SentryTelemetryTransport(dsn: "http://publickey@127.0.0.1:\(port)/42"))
        let recorder = TelemetryRecorder(defaults: defaults, transport: transport, pendingReports: folder, clock: clock)
        self.recorder = recorder
        recorder.start()
        return recorder
    }

    private func eventually(
        _ condition: () -> Bool,
        sourceLocation: SourceLocation = #_sourceLocation
    ) async throws {
        for _ in 0 ..< 250 where !condition() {
            try await Task.sleep(for: .milliseconds(20))
        }
        try #require(condition(), sourceLocation: sourceLocation)
    }

    private func expectNoRequest(sourceLocation: SourceLocation = #_sourceLocation) async throws {
        try await Task.sleep(for: .milliseconds(300))
        #expect(receiver.pendingRequestCount == 0, sourceLocation: sourceLocation)
    }

    /// Leaves one report pending whose first failure was at `start`.
    private func failOnce(port: UInt16) async throws -> ReceivedHTTPRequest {
        try launch(port: port).record(.openSheet)
        let request = try await receiver.nextRequest()
        try await eventually { pendingFiles.count == 1 }
        return request
    }

    @Test func aFailedReportSurvivesRelaunchAndLeavesOnceAcknowledged() async throws {
        let port = try await receiver.start()
        let first = try await failOnce(port: port)
        receiver.answer(status: Self.success)

        _ = try launch(port: port)
        let retry = try await receiver.nextRequest()

        #expect(retry.body == first.body)
        try await eventually { pendingFiles.isEmpty }
        _ = try launch(port: port)
        try await expectNoRequest()
    }

    @Test func aRetryHoursLaterKeepsTheTimeOfTheAction() async throws {
        let port = try await receiver.start()
        _ = try await failOnce(port: port)
        recorder = nil
        clock.set(to: start.addingTimeInterval(3 * 60 * 60))

        _ = try launch(port: port)
        let retry = try await receiver.nextRequest()

        let line = try #require(retry.body.split(separator: 0x0A).last)
        let payload = try #require(try JSONSerialization.jsonObject(with: line) as? [String: Any])
        let log = try #require((payload["items"] as? [[String: Any]])?.first)
        #expect(log["timestamp"] as? Double == start.timeIntervalSince1970)
    }

    @Test func aFailureReportRetriedAfterRelaunchKeepsItsEventIdentifier() async throws {
        let port = try await receiver.start()
        try launch(port: port).recordFailure(of: .saveSheet, category: .diskFull)
        let first = try await receiver.nextRequest()
        try await eventually { pendingFiles.count == 1 }
        receiver.answer(status: Self.success)

        _ = try launch(port: port)
        let retry = try await receiver.nextRequest()

        #expect(retry.body == first.body)
        try await eventually { pendingFiles.isEmpty }
    }

    @Test func failedReportsAreRetriedWithGrowingWaitsUpToAnHour() async throws {
        let port = try await receiver.start()
        _ = try await failOnce(port: port)

        var last = start
        for minutes in [1, 2, 4, 8, 16, 32, 60, 60] {
            let next = last.addingTimeInterval(Double(minutes) * 60)
            try await eventually { clock.nextWake == next }
            clock.set(to: next)
            _ = try await receiver.nextRequest()
            last = next
        }

        #expect(pendingFiles.count == 1)
        #expect(receiver.pendingRequestCount == 0)
    }

    @Test func aRejectedReportDoesNotHoldBackTheOthers() async throws {
        let port = try await receiver.start()
        let recorder = try launch(port: port)
        recorder.record(.launch)
        recorder.record(.openSheet)
        let failed = try await [receiver.nextRequest().body, receiver.nextRequest().body]
        try await eventually { pendingFiles.count == 2 }

        clock.set(to: start.addingTimeInterval(60))
        let retried = try await [receiver.nextRequest().body, receiver.nextRequest().body]

        #expect(Set(retried) == Set(failed))
        #expect(pendingFiles.count == 2)
    }

    @Test func disablingStopsRetriesAndReenablingBeforeTheDeadlineResumesThem() async throws {
        let port = try await receiver.start()
        _ = try await failOnce(port: port)
        let recorder = try #require(recorder)
        let saved = try Data(contentsOf: #require(pendingFiles.first))

        recorder.setEnabled(false)
        clock.set(to: start.addingTimeInterval(60 * 60))
        try await expectNoRequest()
        _ = try launch(port: port)
        try await expectNoRequest()
        #expect(try Data(contentsOf: #require(pendingFiles.first)) == saved)

        receiver.answer(status: Self.success)
        clock.set(to: deadline.addingTimeInterval(-1))
        self.recorder?.setEnabled(true)
        _ = try await receiver.nextRequest()
        try await eventually { pendingFiles.isEmpty }
    }

    @Test func disablingDuringARetryKeepsTheReport() async throws {
        let port = try await receiver.start()
        _ = try await failOnce(port: port)
        receiver.answer(status: nil)
        clock.set(to: start.addingTimeInterval(60))
        _ = try await receiver.nextRequest()

        recorder?.setEnabled(false)
        try await eventually { receiver.abandonedRequestCount == 1 }
        #expect(pendingFiles.count == 1)

        receiver.answer(status: Self.success)
        recorder?.setEnabled(true)
        _ = try await receiver.nextRequest()
        try await eventually { pendingFiles.isEmpty }
    }

    @Test func laterFailuresAndRelaunchesDoNotExtendTheDeadline() async throws {
        let port = try await receiver.start()
        _ = try await failOnce(port: port)
        clock.set(to: deadline.addingTimeInterval(-1))
        _ = try await receiver.nextRequest()
        _ = try launch(port: port)
        _ = try await receiver.nextRequest()
        #expect(pendingFiles.count == 1)

        clock.set(to: deadline)

        try await eventually { pendingFiles.isEmpty }
        try await expectNoRequest()
    }

    @Test func aRetryInProgressIsCancelledAtTheDeadline() async throws {
        let port = try await receiver.start()
        _ = try await failOnce(port: port)
        receiver.answer(status: nil)
        clock.set(to: deadline.addingTimeInterval(-1))
        _ = try await receiver.nextRequest()

        clock.set(to: deadline)

        try await eventually { receiver.abandonedRequestCount == 1 }
        #expect(pendingFiles.isEmpty)
    }

    @Test func expiredReportsAreDeletedWhileDisabled() async throws {
        let port = try await receiver.start()
        _ = try await failOnce(port: port)
        recorder?.setEnabled(false)
        #expect(pendingFiles.count == 1)

        clock.set(to: deadline)

        try await eventually { pendingFiles.isEmpty }
    }

    @Test func aReportThatExpiredBetweenRunsIsDeletedAtLaunch() async throws {
        let port = try await receiver.start()
        _ = try await failOnce(port: port)
        recorder?.setEnabled(false)
        recorder = nil
        clock.set(to: deadline)
        #expect(pendingFiles.count == 1)

        _ = try launch(port: port)
        #expect(pendingFiles.isEmpty)

        recorder?.setEnabled(true)
        try await expectNoRequest()
    }

    @Test func aFileThatCannotBeReadAsAReportIsDeletedAtLaunch() async throws {
        let port = try await receiver.start()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data("{}".utf8).write(to: folder.appending(path: "damaged.json"))

        _ = try launch(port: port)

        #expect(pendingFiles.isEmpty)
    }

    @Test func aRetryCarriesNothingThatTheFirstSendDidNot() async throws {
        let port = try await receiver.start()
        let first = try await failOnce(port: port)
        recorder = nil
        let file = try #require(pendingFiles.first)
        var entry = try #require(try JSONSerialization.jsonObject(with: Data(contentsOf: file)) as? [String: Any])
        var report = try #require(entry["report"] as? [String: Any])
        var action = try #require(report["action"] as? [String: Any])
        var fields = try #require(action["_0"] as? [String: Any])
        entry["user"] = "Ada"
        fields["sheet"] = "rent = 1200"
        action["_0"] = fields
        report["action"] = action
        entry["report"] = report
        try JSONSerialization.data(withJSONObject: entry).write(to: file)

        _ = try launch(port: port)
        let retry = try await receiver.nextRequest()

        #expect(retry.path == first.path)
        #expect(retry.headers == first.headers)
        #expect(retry.body == first.body)
    }

    @Test func aFailedDeliveryAddsNoReportOfItsOwn() async throws {
        let port = try await receiver.start()
        let first = try await failOnce(port: port)

        for minutes in [1, 3, 7] {
            let next = start.addingTimeInterval(Double(minutes) * 60)
            try await eventually { clock.nextWake == next }
            clock.set(to: next)
            #expect(try await receiver.nextRequest().body == first.body)
        }

        try await expectNoRequest()
        #expect(pendingFiles.count == 1)
    }
}
