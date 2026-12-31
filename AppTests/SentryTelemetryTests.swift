import Core
import Foundation
@testable import Solvr
import Testing

/// Every test that starts the Sentry SDK in the test host is in this suite, because the process has only one SDK.
@MainActor
@Suite(.serialized)
final class SentryTelemetryTests {
    private let suiteName = "dev.adeonir.labs.AppTests.SentryTelemetry.\(UUID().uuidString)"
    private let defaults: UserDefaults
    private let folder = FileManager.default.temporaryDirectory.appending(path: "SentryTelemetryTests-\(UUID().uuidString)")
    private let receiver: LocalSentryReceiver
    private var port: UInt16?

    init() throws {
        defaults = try #require(UserDefaults(suiteName: suiteName))
        receiver = try LocalSentryReceiver()
    }

    deinit {
        receiver.stop()
        UserDefaults.standard.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: folder)
    }

    private func dsn() async throws -> String {
        if port == nil {
            port = try await receiver.start()
        }
        return try "http://publickey@127.0.0.1:\(#require(port))/42"
    }

    /// Stands in for a launch. The crash handlers stay out of the test host.
    private func launch(clock: any TelemetryClock = SystemTelemetryClock()) async throws -> TelemetryRecorder {
        try await TelemetryRecorder(
            defaults: defaults,
            service: SentryTelemetry(
                dsn: dsn(),
                folder: folder.appending(path: "Sentry"),
                solvrVersion: "0.1.2",
                capturesCrashes: false
            ),
            externalFailures: folder.appending(path: "Telemetry"),
            clock: clock
        )
    }

    /// Ends the run, which hands the buffered usage records to the sender, and keeps the preference.
    private func quit(_ recorder: TelemetryRecorder) {
        recorder.setEnabled(false)
        defaults.removeObject(forKey: TelemetryRecorder.preferenceKey)
    }

    private var storedEnvelopeCount: Int {
        let files = FileManager.default.enumerator(at: folder, includingPropertiesForKeys: nil)?.allObjects as? [URL]
        return files?.count { $0.deletingLastPathComponent().lastPathComponent == "envelopes" } ?? 0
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

    private func lines(of request: ReceivedHTTPRequest) throws -> [[String: Any]] {
        try request.body.split(separator: 0x0A).map {
            try #require(try JSONSerialization.jsonObject(with: $0) as? [String: Any])
        }
    }

    private func logs(in request: ReceivedHTTPRequest) throws -> [[String: Any]] {
        let lines = try lines(of: request)
        try #require(lines.count == 3)
        #expect(lines[1]["type"] as? String == "log")
        return try #require(lines[2]["items"] as? [[String: Any]])
    }

    private func expectApprovedUsageRequest(_ request: ReceivedHTTPRequest) throws {
        #expect(request.method == "POST")
        #expect(request.path == "/api/42/envelope/")
        #expect(Set(request.headers.keys) == [
            "host", "accept", "accept-encoding", "accept-language", "connection",
            "content-encoding", "content-length", "content-type", "user-agent", "x-sentry-auth"
        ])
        #expect(request.headers["accept-language"] == "*")
        #expect(request.headers["user-agent"]?.hasPrefix("sentry.cocoa/") == true)
        #expect(try Set(lines(of: request)[0].keys).isSubset(of: ["sdk", "sent_at"]))
        #expect(try Set(lines(of: request)[2].keys) == ["items"])
    }

    private func isUUID(_ value: Any?) -> Bool {
        (value as? String)?.wholeMatch(of: /[0-9a-f]{32}/) != nil
    }

    /// Checks the envelope around an event and returns the event without its identifier and the version of the SDK.
    private func approvedEvent(in request: ReceivedHTTPRequest) throws -> [String: Any] {
        let lines = try lines(of: request)
        try #require(lines.count == 3)
        #expect(Set(lines[0].keys).isSubset(of: ["event_id", "sdk", "sent_at", "trace"]))
        // The SDK adds a trace to a crash. Its identifier is random and new in each run.
        if let trace = lines[0]["trace"] as? [String: String] {
            #expect(Set(trace.keys) == ["environment", "public_key", "release", "trace_id"])
        }
        #expect(lines[1]["type"] as? String == "event")
        var event = lines[2]
        #expect(isUUID(event["event_id"]))
        event["event_id"] = nil
        let sdk = try #require(event.removeValue(forKey: "sdk") as? [String: Any])
        #expect(Set(sdk.keys) == ["name", "version", "settings"])
        #expect(sdk["settings"] as? [String: String] == ["infer_ip": "never"])
        return event
    }

    @Test func aUsageRequestCarriesOnlyTheApprovedHeadersAndFields() async throws {
        let recorder = try await launch()
        let start = Date().timeIntervalSince1970
        recorder.record(.launch)
        recorder.record(.openSheet)
        let end = Date().timeIntervalSince1970
        quit(recorder)
        let request = try await receiver.nextRequest()

        try expectApprovedUsageRequest(request)
        let logs = try logs(in: request)
        #expect(logs.map { $0["body"] as? String } == ["launch", "openSheet"])
        for (index, log) in logs.enumerated() {
            #expect(Set(log.keys) == ["attributes", "body", "level", "severity_number", "timestamp", "trace_id"])
            #expect(log["attributes"] as? NSDictionary == ["ordinal": ["type": "integer", "value": index + 1]])
            let time = try #require(log["timestamp"] as? Double)
            #expect((start - 0.001 ... end + 0.001).contains(time))
        }
        try await expectNoRequest()
    }

    @Test func oneRunKeepsItsSessionTokenAndAnotherRunHasItsOwn() async throws {
        var tokens: [String] = []
        for _ in 0 ..< 2 {
            let recorder = try await launch()
            recorder.record(.launch)
            recorder.setEnabled(false)
            recorder.setEnabled(true)
            recorder.record(.openSheet)
            quit(recorder)
            for _ in 0 ..< 2 {
                let log = try await #require(logs(in: receiver.nextRequest()).first)
                #expect(isUUID(log["trace_id"]))
                try tokens.append(#require(log["trace_id"] as? String))
            }
        }

        #expect(tokens[0] == tokens[1])
        #expect(tokens[2] == tokens[3])
        #expect(tokens[0] != tokens[2])
    }

    @Test func aFailedSheetSaveSendsOnlyItsOperationAndCategory() async throws {
        let data = try TestData()
        defer { data.remove() }
        let budgets = try data.folders.create(name: "Private budgets")
        try data.sheet("Salary of Ana", in: budgets)
        let recorder = try await launch()
        defer { quit(recorder) }
        let (window, _) = data.launch(telemetry: recorder)
        for file in try FileManager.default.contentsOfDirectory(at: data.sheets.folder, includingPropertiesForKeys: nil) {
            try FileManager.default.removeItem(at: file)
        }

        window.edit("salary = 5000")
        window.saveText()
        let request = try await receiver.nextRequest()
        var event = try approvedEvent(in: request)

        #expect(event.removeValue(forKey: "timestamp") is Double)
        #expect(event as NSDictionary == [
            "platform": "cocoa",
            "level": "error",
            "message": ["formatted": "saveSheet: missingFile"],
            "tags": ["operation": "saveSheet", "category": "missingFile"],
            "fingerprint": ["saveSheet", "missingFile"]
        ])
    }

    @Test func anExternalFailureTotalSendsOnlyItsSourceReasonHourAndCount() async throws {
        // 2026-12-30 14:20:00 UTC
        let clock = ManualTelemetryClock(now: Date(timeIntervalSince1970: 1_798_640_400))
        let recorder = try await launch(clock: clock)
        defer { quit(recorder) }
        let service = CityTimeZoneService(
            source: OpenMeteoGeocodingSource(transport: { _ in (Data("PrivateBody".utf8), 200) }),
            cache: FileCityTimeZoneCache(url: folder.appending(path: "cities")),
            onFailure: { recorder.recordExternalFailure($0) }
        )
        await service.resolve(["PrivateCity"], now: clock.now)
        clock.set(to: Date(timeIntervalSince1970: 1_798_642_800))

        let event = try await approvedEvent(in: receiver.nextRequest())
        #expect(event as NSDictionary == [
            "timestamp": 1_798_639_200,
            "platform": "cocoa",
            "level": "error",
            "message": ["formatted": "cityTimeZones: invalidResponse"],
            "tags": ["source": "cityTimeZones", "reason": "invalidResponse", "count": "1"],
            "fingerprint": ["cityTimeZones", "invalidResponse"]
        ])
    }

    @Test func aReportWithoutAnAnswerIsSentUnchangedAfterRelaunch() async throws {
        receiver.answer(status: nil)
        let first = try await launch()
        first.record(.openSheet)
        quit(first)
        let failed = try await receiver.nextRequest()
        #expect(storedEnvelopeCount == 1)
        while receiver.pendingRequestCount > 0 {
            _ = try await receiver.nextRequest()
        }

        receiver.answer(status: "200 OK")
        let second = try await launch()
        defer { quit(second) }
        let retry = try await receiver.nextRequest()

        try expectApprovedUsageRequest(retry)
        // The SDK writes the time of each send in the envelope, which changes the compressed length.
        let fixedHeaders = [failed, retry].map { $0.headers.filter { $0.key != "content-length" } }
        #expect(fixedHeaders[0] == fixedHeaders[1])
        #expect(try Array(lines(of: retry).dropFirst()) as NSArray == Array(lines(of: failed).dropFirst()) as NSArray)
        try await eventually { storedEnvelopeCount == 0 }
        try await expectNoRequest()
    }

    @Test func aReportThatSentryRefusesIsNotSentAgain() async throws {
        receiver.answer(status: "500 Internal Server Error")
        let first = try await launch()
        first.recordFailure(of: .saveSheet, category: .diskFull)
        _ = try await receiver.nextRequest()
        try await eventually { storedEnvelopeCount == 0 }
        quit(first)

        let second = try await launch()
        defer { quit(second) }
        try await expectNoRequest()
    }

    @Test func aStoredReportWaitsWhileTelemetryIsOff() async throws {
        receiver.answer(status: nil)
        let recorder = try await launch()
        recorder.recordFailure(of: .saveSheet, category: .diskFull)
        _ = try await receiver.nextRequest()
        recorder.setEnabled(false)
        receiver.answer(status: "200 OK")
        while receiver.pendingRequestCount > 0 {
            _ = try await receiver.nextRequest()
        }
        recorder.recordFailure(of: .renameSheet, category: .diskFull)
        try await expectNoRequest()
        #expect(storedEnvelopeCount == 1)

        recorder.setEnabled(true)
        defer { quit(recorder) }
        #expect(try await approvedEvent(in: receiver.nextRequest())["tags"] as? [String: String]
            == ["operation": "saveSheet", "category": "diskFull"])
        try await expectNoRequest()
    }

    @Test func aCookieFromTheReceiverIsNotSentBack() async throws {
        let receiver = try LocalSentryReceiver(headers: ["Set-Cookie: visitor=1; Path=/"])
        defer { receiver.stop() }
        let telemetry = try await SentryTelemetry(
            dsn: "http://publickey@127.0.0.1:\(receiver.start())/42",
            folder: folder,
            solvrVersion: "0.1.2",
            capturesCrashes: false
        )
        telemetry.start()
        defer { telemetry.stop() }

        for _ in 0 ..< 2 {
            telemetry.send(TelemetryFailureReport(operation: .saveSheet, category: .diskFull))
            let request = try await receiver.nextRequest()
            #expect(request.headers["cookie"] == nil)
            // The SDK sends the next report only after the answer to this one.
            try await eventually { storedEnvelopeCount == 0 }
        }
    }

    @Test func turningTelemetryOffEndsASendThatHasNoAnswer() async throws {
        receiver.hold()
        let recorder = try await launch()
        recorder.recordFailure(of: .saveSheet, category: .diskFull)
        _ = try await receiver.nextRequest()
        #expect(receiver.abandonedRequestCount == 0)

        recorder.setEnabled(false)

        try await eventually { receiver.abandonedRequestCount == 1 }
        try await expectNoRequest()
        #expect(storedEnvelopeCount == 1)
    }

    // MARK: - Crashes, in a process of their own

    /// Returns the signal that ended the helper, or zero after a normal exit.
    private func runCrashHelper(_ arguments: String...) async throws -> Int32 {
        let helper = Process()
        helper.executableURL = Bundle.main.bundleURL.deletingLastPathComponent().appending(path: "CrashHelper")
        helper.arguments = try await [folder.path(percentEncoded: false), suiteName, dsn()] + arguments
        helper.standardOutput = FileHandle.nullDevice
        helper.standardError = FileHandle.nullDevice
        try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, Error>) in
            helper.terminationHandler = { _ in continuation.resume() }
            do {
                try helper.run()
            } catch {
                helper.terminationHandler = nil
                continuation.resume(throwing: error)
            }
        }
        return helper.terminationReason == .uncaughtSignal ? helper.terminationStatus : 0
    }

    @Test(arguments: [
        ("trap", SIGTRAP, "EXC_BREAKPOINT", 2 ... 5),
        ("abort", SIGABRT, "SIGABRT", 2 ... 5),
        ("memory", SIGSEGV, "EXC_BAD_ACCESS", 2 ... 5),
        ("sent", SIGSEGV, "SIGSEGV", 1 ... 5),
        ("overflow", SIGSEGV, "EXC_BAD_ACCESS", 50 ... 200),
        ("exception", SIGABRT, "Exception", 2 ... 5),
        ("exceptionNamedLikeASignal", SIGABRT, "Exception", 2 ... 5)
    ])
    func aCrashIsReportedOnTheNextLaunch(
        kind: String, signal: Int32, failure: String, frameCount: ClosedRange<Int>
    ) async throws {
        #expect(try await runCrashHelper(kind) == signal)
        #expect(receiver.pendingRequestCount == 0)

        #expect(try await runCrashHelper("send") == 0)
        let request = try await receiver.nextRequest()
        var event = try approvedEvent(in: request)

        #expect(event.removeValue(forKey: "timestamp") is Double)
        let exceptions = try #require(event.removeValue(forKey: "exception") as? [String: [[String: Any]]])
        let system = ProcessInfo.processInfo.operatingSystemVersion
        let contexts = try #require(event.removeValue(forKey: "contexts") as? [String: [String: String]])
        #expect(contexts.keys.sorted() == ["os"])
        #expect(contexts["os"]?.keys.sorted() == ["name", "version"])
        #expect(contexts["os"]?["version"]?.hasPrefix("\(system.majorVersion).\(system.minorVersion)") == true)
        #expect(event as NSDictionary == ["platform": "cocoa", "level": "fatal", "release": "0.0.7"])

        let exception = try #require(exceptions["values"]?.first)
        #expect(Set(exception.keys) == ["type", "stacktrace"])
        #expect(exception["type"] as? String == failure)
        let stacktrace = try #require(exception["stacktrace"] as? [String: Any])
        #expect(Array(stacktrace.keys) == ["frames"])
        let frames = try #require(stacktrace["frames"] as? [[String: String]])
        #expect(frameCount.contains(frames.count))
        for frame in frames {
            #expect(Set(frame.keys) == ["module", "function"])
            #expect(frame["module"] == "CrashHelper")
            #expect(frame["function"]?.wholeMatch(of: /0x[0-9a-f]+/) != nil)
        }
        #expect(!String(decoding: request.body, as: UTF8.self).contains("salary"))
        try await expectNoRequest()
    }

    @Test func aCrashOutsideTheMainThreadIsReported() async throws {
        #expect(try await runCrashHelper("trap", "background") == SIGTRAP)
        #expect(try await runCrashHelper("send") == 0)
        #expect(receiver.pendingRequestCount == 1)
    }

    @Test func aCrashWhileTelemetryIsOffIsNeverReported() async throws {
        #expect(try await runCrashHelper("trap", "off") == SIGTRAP)

        #expect(try await runCrashHelper("send", "on") == 0)
        #expect(receiver.pendingRequestCount == 0)
    }

    @Test func aRunThatStartsWithTelemetryOffReportsNoCrash() async throws {
        defaults.set(false, forKey: TelemetryRecorder.preferenceKey)
        #expect(try await runCrashHelper("trap") == SIGTRAP)

        #expect(try await runCrashHelper("send", "on") == 0)
        #expect(receiver.pendingRequestCount == 0)
    }

    @Test func turningTelemetryBackOnReportsLaterCrashes() async throws {
        #expect(try await runCrashHelper("trap", "off", "on") == SIGTRAP)

        #expect(try await runCrashHelper("send") == 0)
        #expect(receiver.pendingRequestCount == 1)
    }

    @Test func aCrashWaitsWhileTelemetryIsOff() async throws {
        #expect(try await runCrashHelper("trap") == SIGTRAP)
        defaults.set(false, forKey: TelemetryRecorder.preferenceKey)
        #expect(try await runCrashHelper("send") == 0)
        #expect(receiver.pendingRequestCount == 0)

        #expect(try await runCrashHelper("send", "on") == 0)
        #expect(receiver.pendingRequestCount == 1)
    }
}
