import Foundation
@testable import Solvr
import Testing

@MainActor
@Suite(.serialized)
final class TelemetryTests {
    private let suiteName = "dev.adeonir.labs.AppTests.Telemetry.\(UUID().uuidString)"
    private let defaults: UserDefaults
    private let folder = FileManager.default.temporaryDirectory.appending(path: "TelemetryTests-\(UUID().uuidString)")

    init() throws {
        defaults = try #require(UserDefaults(suiteName: suiteName))
    }

    deinit {
        UserDefaults.standard.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: folder)
    }

    private func makeRecorder(sendingTo receiver: LocalSentryReceiver) async throws -> TelemetryRecorder {
        let port = try await receiver.start()
        let transport = try #require(SentryTelemetryTransport(dsn: "http://publickey@127.0.0.1:\(port)/42"))
        // 2026-12-30 14:20:00 UTC
        let clock = ManualTelemetryClock(now: Date(timeIntervalSince1970: 1_798_640_400))
        return TelemetryRecorder(defaults: defaults, transport: transport, pendingReports: folder, clock: clock)
    }

    private func log(in request: ReceivedHTTPRequest) throws -> [String: Any] {
        let lines = request.body.split(separator: 0x0A)
        try #require(lines.count == 3)
        let payload = try #require(try JSONSerialization.jsonObject(with: lines[2]) as? [String: Any])
        return try #require((payload["items"] as? [[String: Any]])?.first)
    }

    private func ordinal(in log: [String: Any]) -> Int? {
        (log["attributes"] as? [String: [String: Any]])?["ordinal"]?["value"] as? Int
    }

    @Test func telemetryIsOnWithoutASavedPreference() {
        #expect(TelemetryRecorder(defaults: defaults, transport: nil, pendingReports: folder).isEnabled)
    }

    @Test func theSelectedSettingAppliesToTheNextRun() {
        TelemetryRecorder(defaults: defaults, transport: nil, pendingReports: folder).setEnabled(false)
        #expect(!TelemetryRecorder(defaults: defaults, transport: nil, pendingReports: folder).isEnabled)

        TelemetryRecorder(defaults: defaults, transport: nil, pendingReports: folder).setEnabled(true)
        #expect(TelemetryRecorder(defaults: defaults, transport: nil, pendingReports: folder).isEnabled)
    }

    @Test func aRequestCarriesOnlyTheApprovedHeadersAndFields() async throws {
        let receiver = try LocalSentryReceiver()
        defer { receiver.stop() }
        let recorder = try await makeRecorder(sendingTo: receiver)

        recorder.record(.launch)
        let request = try await receiver.nextRequest()

        #expect(request.method == "POST")
        #expect(request.path == "/api/42/envelope/")
        #expect(Set(request.headers.keys) == [
            "host", "accept", "accept-encoding", "accept-language", "connection",
            "content-length", "content-type", "user-agent", "x-sentry-auth"
        ])
        #expect(request.headers["user-agent"] == "Solvr")
        #expect(request.headers["accept-language"] == "*")
        #expect(request.headers["content-type"] == "application/x-sentry-envelope")
        #expect(request.headers["x-sentry-auth"] == "Sentry sentry_version=7,sentry_client=solvr/1,sentry_key=publickey")

        let token = try #require(try log(in: request)["trace_id"] as? String)
        #expect(token.wholeMatch(of: /[0-9a-f]{32}/) != nil)
        #expect(String(decoding: request.body, as: UTF8.self) == """
        {}
        {"content_type":"application\\/vnd.sentry.items.log+json","item_count":1,"type":"log"}
        {"items":[{"attributes":{"ordinal":{"type":"integer","value":1}},"body":"launch","level":"info",\
        "timestamp":1798640400,"trace_id":"\(token)"}],"version":2}
        """)
    }

    @Test func actionsOfOneRunShareASessionAndKeepTheirOrder() async throws {
        let receiver = try LocalSentryReceiver()
        defer { receiver.stop() }
        let recorder = try await makeRecorder(sendingTo: receiver)

        recorder.record(.launch)
        recorder.record(.openSheet)
        recorder.record(.openSheet)
        var logs: [[String: Any]] = []
        for _ in 0 ..< 3 {
            try await logs.append(log(in: receiver.nextRequest()))
        }
        logs.sort { (ordinal(in: $0) ?? 0) < (ordinal(in: $1) ?? 0) }

        #expect(logs.map { ordinal(in: $0) } == [1, 2, 3])
        #expect(logs.map { $0["body"] as? String } == ["launch", "openSheet", "openSheet"])
        #expect(Set(logs.map { $0["trace_id"] as? String }).count == 1)
    }

    @Test func separateRunsShareNoSessionToken() async throws {
        let first = try LocalSentryReceiver()
        let second = try LocalSentryReceiver()
        defer {
            first.stop()
            second.stop()
        }

        try await makeRecorder(sendingTo: first).record(.launch)
        let firstToken = try await log(in: first.nextRequest())["trace_id"] as? String
        try await makeRecorder(sendingTo: second).record(.launch)
        let secondToken = try await log(in: second.nextRequest())["trace_id"] as? String

        #expect(firstToken != secondToken)
    }

    @Test func disabledTelemetrySendsNothingAndReenablingSendsOnlyLaterActions() async throws {
        let receiver = try LocalSentryReceiver()
        defer { receiver.stop() }
        let recorder = try await makeRecorder(sendingTo: receiver)

        recorder.setEnabled(false)
        recorder.record(.launch)
        recorder.record(.openSheet)
        try await Task.sleep(for: .milliseconds(300))
        #expect(receiver.pendingRequestCount == 0)

        recorder.setEnabled(true)
        recorder.record(.openSheet)
        let log = try await log(in: receiver.nextRequest())
        try await Task.sleep(for: .milliseconds(300))

        #expect(log["body"] as? String == "openSheet")
        #expect(ordinal(in: log) == 1)
        #expect(receiver.pendingRequestCount == 0)
    }

    @Test func turningTelemetryOffCancelsARequestInProgress() async throws {
        let receiver = try LocalSentryReceiver(status: nil)
        defer { receiver.stop() }
        let recorder = try await makeRecorder(sendingTo: receiver)
        recorder.record(.launch)
        _ = try await receiver.nextRequest()
        #expect(receiver.abandonedRequestCount == 0)

        recorder.setEnabled(false)

        for _ in 0 ..< 100 where receiver.abandonedRequestCount == 0 {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(receiver.abandonedRequestCount == 1)
    }

    @Test func turningTelemetryOffCancelsASendThatHasNotStarted() async throws {
        let receiver = try LocalSentryReceiver()
        defer { receiver.stop() }
        let recorder = try await makeRecorder(sendingTo: receiver)

        recorder.record(.launch)
        recorder.setEnabled(false)
        try await Task.sleep(for: .milliseconds(300))

        #expect(receiver.pendingRequestCount == 0)
    }

    @Test(arguments: ["307 Temporary Redirect", "429 Too Many Requests", "500 Internal Server Error"])
    func aResponseOtherThanSuccessIsAFailureAndIsNotFollowed(status: String) async throws {
        let receiver = try LocalSentryReceiver(status: status, headers: ["Location: /elsewhere"])
        defer { receiver.stop() }
        let port = try await receiver.start()
        let transport = try #require(SentryTelemetryTransport(dsn: "http://publickey@127.0.0.1:\(port)/42"))

        await #expect(throws: TelemetryTransportError.notAcknowledged) {
            try await transport.send(TelemetryActionReport(sessionToken: "token", action: .launch, ordinal: 1, time: Date()))
        }
        #expect(receiver.pendingRequestCount == 1)
    }

    @Test func plainHTTPIsRefusedOutsideThisMac() {
        #expect(SentryTelemetryTransport(dsn: "http://publickey@sentry.example/42") == nil)
        #expect(SentryTelemetryTransport(dsn: TelemetryDestination.productionDSN) != nil)
    }

    @Test func onlyAReleaseBuildWithTheUsersDataReportsToTheProductionProject() {
        let receiver = "http://publickey@127.0.0.1:9/42"
        let folder = [LaunchData.folderVariable: "/tmp/SolvrTests"]
        let override = [TelemetryDestination.dsnVariable: receiver]

        #expect(TelemetryDestination(isDebugBuild: false, environment: override).dsn == TelemetryDestination.productionDSN)
        #expect(TelemetryDestination(isDebugBuild: false, environment: folder).dsn == nil)
        #expect(TelemetryDestination(isDebugBuild: true, environment: [:]).dsn == nil)
        #expect(TelemetryDestination(isDebugBuild: true, environment: override).dsn == receiver)
    }
}
