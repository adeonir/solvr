import Foundation
@testable import Solvr
import Testing

@MainActor
@Suite(.serialized)
final class CrashReportTests {
    private let suiteName = "dev.adeonir.labs.AppTests.CrashReport.\(UUID().uuidString)"
    private let defaults: UserDefaults
    private let folder = FileManager.default.temporaryDirectory.appending(path: "SolvrCrashes-\(UUID().uuidString)")
    private let pendingFolder = FileManager.default.temporaryDirectory
        .appending(path: "SolvrCrashes-Pending-\(UUID().uuidString)")
    private let receiver: LocalSentryReceiver

    init() throws {
        defaults = try #require(UserDefaults(suiteName: suiteName))
        receiver = try LocalSentryReceiver()
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    }

    deinit {
        receiver.stop()
        UserDefaults.standard.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: folder)
        try? FileManager.default.removeItem(at: pendingFolder)
    }

    /// Stands in for the next launch: crash reporting is ready to start, and nothing was sent yet.
    private func makeRecorder(
        sendingTo receiver: LocalSentryReceiver,
        modules: [String] = CrashDiagnostics.solvrModules
    ) async throws -> TelemetryRecorder {
        try await makeRecorder(port: receiver.start(), modules: modules)
    }

    private func makeRecorder(
        port: UInt16,
        modules: [String] = CrashDiagnostics.solvrModules
    ) throws -> TelemetryRecorder {
        let transport = try #require(SentryTelemetryTransport(dsn: "http://publickey@127.0.0.1:\(port)/42"))
        return TelemetryRecorder(
            defaults: defaults,
            transport: transport,
            pendingReports: pendingFolder,
            crashes: CrashDiagnostics(folder: folder, solvrVersion: "9.9.9", modules: modules)
        )
    }

    /// Ends the crash capture that the recorder started in the test host.
    private func finish(_ recorder: TelemetryRecorder) {
        recorder.setEnabled(false)
    }

    private func addRecord(_ text: String) throws {
        try Data(text.utf8).write(to: folder.appending(path: "\(UUID().uuidString).crash"))
    }

    private var recordCount: Int {
        get throws { try FileManager.default.contentsOfDirectory(atPath: folder.path(percentEncoded: false)).count }
    }

    private var pendingCount: Int {
        (try? FileManager.default.contentsOfDirectory(atPath: pendingFolder.path(percentEncoded: false)).count) ?? 0
    }

    private func waitForNoRecords() async throws {
        for _ in 0 ..< 100 where try recordCount > 0 {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(try recordCount == 0)
    }

    /// Returns the signal that ended the helper.
    private func runCrashHelper(_ arguments: String...) async throws -> Int32 {
        let helper = Process()
        helper.executableURL = Bundle.main.bundleURL.deletingLastPathComponent().appending(path: "CrashHelper")
        helper.arguments = [folder.path(percentEncoded: false), suiteName] + arguments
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
        #expect(helper.terminationReason == .uncaughtSignal)
        return helper.terminationStatus
    }

    private func event(in request: ReceivedHTTPRequest) throws -> [String: Any] {
        let lines = request.body.split(separator: 0x0A)
        try #require(lines.count == 3)
        return try #require(try JSONSerialization.jsonObject(with: lines[2]) as? [String: Any])
    }

    private func exception(in event: [String: Any]) throws -> (type: String?, frames: [[String: String]]) {
        let values = (event["exception"] as? [String: Any])?["values"] as? [[String: Any]]
        let exception = try #require(values?.first)
        let frames = (exception["stacktrace"] as? [String: Any])?["frames"] as? [[String: String]]
        return (exception["type"] as? String, frames ?? [])
    }

    @Test(arguments: [
        ("trap", SIGTRAP, "SIGTRAP", 2 ... 5),
        ("abort", SIGABRT, "SIGABRT", 2 ... 5),
        ("memory", SIGSEGV, "SIGSEGV", 2 ... 5),
        ("sent", SIGSEGV, "SIGSEGV", 2 ... 5),
        ("overflow", SIGSEGV, "SIGSEGV", 64 ... 64)
    ])
    func aCrashIsReportedOnTheNextLaunch(
        kind: String, signal: Int32, failure: String, frameCount: ClosedRange<Int>
    ) async throws {
        #expect(try await runCrashHelper(kind) == signal)
        #expect(try recordCount == 1)

        let recorder = try await makeRecorder(sendingTo: receiver, modules: ["CrashHelper"])
        defer { finish(recorder) }
        recorder.startCrashReporting()
        let request = try await receiver.nextRequest()
        let event = try event(in: request)
        let exception = try exception(in: event)

        #expect(event["release"] as? String == "0.0.7")
        #expect(exception.type == failure)
        #expect(frameCount.contains(exception.frames.count))
        #expect(exception.frames.allSatisfy { $0["module"] == "CrashHelper" })
        #expect(!String(decoding: request.body, as: UTF8.self).contains("salary"))
        try await waitForNoRecords()
    }

    @Test func aCrashOutsideTheMainThreadIsRecorded() async throws {
        #expect(try await runCrashHelper("trap", "background") == SIGTRAP)
        #expect(try recordCount == 1)
    }

    @Test func aCrashWhileTelemetryIsOffIsNeverReported() async throws {
        #expect(try await runCrashHelper("trap", "off") == SIGTRAP)
        #expect(try recordCount == 0)

        defaults.set(true, forKey: TelemetryRecorder.preferenceKey)
        let recorder = try await makeRecorder(sendingTo: receiver, modules: ["CrashHelper"])
        defer { finish(recorder) }
        recorder.startCrashReporting()
        try await Task.sleep(for: .milliseconds(300))
        #expect(receiver.pendingRequestCount == 0)
    }

    @Test func aRunThatStartsWithTelemetryOffRecordsNoCrash() async throws {
        defaults.set(false, forKey: TelemetryRecorder.preferenceKey)
        #expect(try await runCrashHelper("trap") == SIGTRAP)
        #expect(try recordCount == 0)
    }

    @Test func turningTelemetryBackOnRecordsLaterCrashes() async throws {
        #expect(try await runCrashHelper("trap", "off", "on") == SIGTRAP)
        #expect(try recordCount == 1)
    }

    @Test func aReportCarriesOnlyTheApprovedHeadersAndFields() async throws {
        try addRecord("""
        0.1.2
        26.1.0
        SIGTRAP
        Core 4660
        Core 12 /Users/ana/Sheets/Budget.sheet
        /Users/ana/Core 12
        Sparkle 99
        libswiftCore.dylib 77
        Core 0xdeadbeef
        x0 6052837899
        Fatal error: Index out of range
        salary = 1234
        Solvr 17
        """)
        let recorder = try await makeRecorder(sendingTo: receiver)
        defer { finish(recorder) }

        recorder.startCrashReporting()
        let request = try await receiver.nextRequest()

        #expect(request.method == "POST")
        #expect(request.path == "/api/42/envelope/")
        #expect(Set(request.headers.keys) == [
            "host", "accept", "accept-encoding", "accept-language", "connection",
            "content-length", "content-type", "user-agent", "x-sentry-auth"
        ])
        #expect(request.headers["user-agent"] == "Solvr")
        #expect(request.headers["accept-language"] == "*")
        #expect(String(decoding: request.body, as: UTF8.self) == """
        {}
        {"type":"event"}
        {"contexts":{"os":{"name":"macOS","version":"26.1.0"}},\
        "exception":{"values":[{"stacktrace":{"frames":[\
        {"function":"0x11","module":"Solvr"},{"function":"0x1234","module":"Core"}]},"type":"SIGTRAP"}]},\
        "level":"fatal","release":"0.1.2",\
        "sdk":{"name":"solvr","settings":{"infer_ip":"never"},"version":"1"}}
        """)
    }

    @Test(arguments: [
        "", "0.1.2\n26.1.0", "0.1.2\n26.1.0\nsalary = 1234", "/Users/ana\n26.1.0\nSIGTRAP", "0.1.2\nana's Mac\nSIGTRAP"
    ])
    func aRecordWithoutApprovedValuesIsDeletedAndNotSent(text: String) async throws {
        try addRecord(text)
        let recorder = try await makeRecorder(sendingTo: receiver)
        defer { finish(recorder) }

        recorder.startCrashReporting()
        try await Task.sleep(for: .milliseconds(300))

        #expect(receiver.pendingRequestCount == 0)
        #expect(try recordCount == 0)
    }

    @Test func disabledTelemetryKeepsACrashUnsentUntilTelemetryIsOnAgain() async throws {
        try addRecord("0.1.2\n26.1.0\nSIGTRAP\nCore 1\n")
        defaults.set(false, forKey: TelemetryRecorder.preferenceKey)
        let recorder = try await makeRecorder(sendingTo: receiver)
        defer { finish(recorder) }

        recorder.startCrashReporting()
        try await Task.sleep(for: .milliseconds(300))
        #expect(receiver.pendingRequestCount == 0)
        #expect(try recordCount == 1)

        recorder.setEnabled(true)
        let event = try await event(in: receiver.nextRequest())
        #expect(event["release"] as? String == "0.1.2")
        try await waitForNoRecords()
        #expect(receiver.pendingRequestCount == 0)
    }

    @Test func turningTelemetryOffCancelsACrashReportAndKeepsTheRecord() async throws {
        let silentReceiver = try LocalSentryReceiver(status: nil)
        defer { silentReceiver.stop() }
        try addRecord("0.1.2\n26.1.0\nSIGTRAP\nCore 1\n")
        let recorder = try await makeRecorder(sendingTo: silentReceiver)
        recorder.startCrashReporting()
        _ = try await silentReceiver.nextRequest()

        recorder.setEnabled(false)
        for _ in 0 ..< 100 where silentReceiver.abandonedRequestCount == 0 {
            try await Task.sleep(for: .milliseconds(20))
        }
        try await Task.sleep(for: .milliseconds(100))

        #expect(silentReceiver.abandonedRequestCount == 1)
        #expect(try recordCount == 1)
    }

    @Test func aFailedCrashReportIsRetriedAfterRelaunch() async throws {
        receiver.answer(status: "500 Internal Server Error")
        try addRecord("0.1.2\n26.1.0\nSIGTRAP\nCore 4660\nSolvr 17\n")
        let port = try await receiver.start()
        let failing = try makeRecorder(port: port)
        failing.startCrashReporting()
        failing.start()
        let first = try await receiver.nextRequest()
        try await waitForNoRecords()
        #expect(pendingCount == 1)
        finish(failing)
        defaults.set(true, forKey: TelemetryRecorder.preferenceKey)

        receiver.answer(status: "200 OK")
        let relaunched = try makeRecorder(port: port)
        defer { finish(relaunched) }
        relaunched.startCrashReporting()
        relaunched.start()
        let retry = try await receiver.nextRequest()

        #expect(retry.body == first.body)
        for _ in 0 ..< 100 where pendingCount > 0 {
            try await Task.sleep(for: .milliseconds(20))
        }
        #expect(pendingCount == 0)
        #expect(receiver.pendingRequestCount == 0)
    }

    @Test func aCrashRecordStaysWhenTheFailedReportCannotBeSaved() async throws {
        receiver.answer(status: "500 Internal Server Error")
        try addRecord("0.1.2\n26.1.0\nSIGTRAP\nCore 1\n")
        try Data().write(to: pendingFolder)
        let recorder = try await makeRecorder(sendingTo: receiver)
        defer { finish(recorder) }

        recorder.startCrashReporting()
        _ = try await receiver.nextRequest()
        try await Task.sleep(for: .milliseconds(300))

        #expect(try recordCount == 1)
    }
}
