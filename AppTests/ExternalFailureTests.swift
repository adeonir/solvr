import Core
import Foundation
@testable import Solvr
import Testing

@MainActor
@Suite(.serialized)
final class ExternalFailureTests {
    private static let failure = "500 Internal Server Error"

    private let suiteName = "dev.adeonir.labs.AppTests.ExternalFailure.\(UUID().uuidString)"
    private let defaults: UserDefaults
    private let folder = FileManager.default.temporaryDirectory
        .appending(path: "ExternalFailureTests-\(UUID().uuidString)")
    /// 2026-12-30 14:20:00 UTC
    private let start = Date(timeIntervalSince1970: 1_798_640_400)
    /// 2026-12-30 15:00:00 UTC
    private let hourEnd = Date(timeIntervalSince1970: 1_798_642_800)
    private let clock: ManualTelemetryClock
    private let receiver: LocalSentryReceiver
    private var recorder: TelemetryRecorder?

    init() throws {
        defaults = try #require(UserDefaults(suiteName: suiteName))
        clock = ManualTelemetryClock(now: start)
        receiver = try LocalSentryReceiver()
    }

    deinit {
        receiver.stop()
        UserDefaults.standard.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: folder)
    }

    private struct Total: Hashable {
        let source: String
        let reason: String
        let count: String
        let hour: Date
    }

    private var files: [URL] {
        (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
    }

    private func launch(port: UInt16) throws {
        recorder = nil
        let clock = clock
        let transport = try #require(SentryTelemetryTransport(dsn: "http://publickey@127.0.0.1:\(port)/42") { clock.now })
        recorder = TelemetryRecorder(defaults: defaults, transport: transport, pendingReports: folder, clock: clock)
        recorder?.start()
    }

    private func lines(of request: ReceivedHTTPRequest) throws -> [[String: Any]] {
        try request.body.split(separator: 0x0A).map {
            try #require(try JSONSerialization.jsonObject(with: $0) as? [String: Any])
        }
    }

    private func nextTotal() async throws -> Total {
        let event = try #require(try await lines(of: receiver.nextRequest()).last)
        let tags = try #require(event["tags"] as? [String: String])
        return try Total(
            source: #require(tags["source"]),
            reason: #require(tags["reason"]),
            count: #require(tags["count"]),
            hour: Date(timeIntervalSince1970: #require(event["timestamp"] as? Double))
        )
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

    private var exchangeRates: ExchangeRateService {
        exchangeRates { _ in throw URLError(.notConnectedToInternet) }
    }

    private func exchangeRates(_ transport: @escaping CoinbaseExchangeRateSource.Transport) -> ExchangeRateService {
        ExchangeRateService(
            source: CoinbaseExchangeRateSource(transport: transport),
            cache: FileExchangeRateCache(url: folder.appending(path: "cache/rates")),
            onFailure: { [weak self] in self?.recorder?.recordExternalFailure($0) }
        )
    }

    private func cityTimeZones(_ transport: @escaping OpenMeteoGeocodingSource.Transport) -> CityTimeZoneService {
        CityTimeZoneService(
            source: OpenMeteoGeocodingSource(transport: transport),
            cache: FileCityTimeZoneCache(url: folder.appending(path: "cache/cities")),
            onFailure: { [weak self] in self?.recorder?.recordExternalFailure($0) }
        )
    }

    private func failExchangeRates(times: Int = 1) async {
        for _ in 0 ..< times {
            await exchangeRates.setForeground(true, now: clock.now)
        }
    }

    @Test func repeatedFailuresOfOneHourBecomeOneTotalWhenTheHourEnds() async throws {
        try await launch(port: receiver.start())
        await failExchangeRates(times: 3)
        clock.set(to: hourEnd.addingTimeInterval(-1))
        await failExchangeRates()
        try await expectNoRequest()

        clock.set(to: hourEnd)

        #expect(try await nextTotal() == Total(
            source: "exchangeRates", reason: "requestFailed", count: "4", hour: hourEnd.addingTimeInterval(-3600)
        ))
        try await expectNoRequest()
        #expect(files.isEmpty)
    }

    @Test func eachSourceReasonAndHourHasItsOwnTotal() async throws {
        try await launch(port: receiver.start())
        await failExchangeRates(times: 2)
        await exchangeRates { _ in (Data("{}".utf8), 200) }.setForeground(true, now: clock.now)
        await cityTimeZones { _ in (Data(), 500) }.resolve(["London", "Berlin", "Lisbon"], now: clock.now)
        clock.set(to: hourEnd)
        let first = try await [nextTotal(), nextTotal(), nextTotal()]
        await failExchangeRates()
        clock.set(to: hourEnd.addingTimeInterval(3600))

        let hour = hourEnd.addingTimeInterval(-3600)
        #expect(Set(first) == [
            Total(source: "exchangeRates", reason: "requestFailed", count: "2", hour: hour),
            Total(source: "exchangeRates", reason: "invalidResponse", count: "1", hour: hour),
            Total(source: "cityTimeZones", reason: "requestFailed", count: "3", hour: hour)
        ])
        #expect(try await nextTotal() == Total(
            source: "exchangeRates", reason: "requestFailed", count: "1", hour: hourEnd
        ))
        try await expectNoRequest()
    }

    @Test func aRelaunchWithinTheHourContinuesTheTotal() async throws {
        let port = try await receiver.start()
        try launch(port: port)
        await failExchangeRates(times: 2)

        try launch(port: port)
        await failExchangeRates()
        try await expectNoRequest()
        clock.set(to: hourEnd)

        #expect(try await nextTotal().count == "3")
        try await expectNoRequest()
    }

    @Test func aTotalWhoseHourEndedBetweenRunsIsSentOnce() async throws {
        let port = try await receiver.start()
        try launch(port: port)
        await failExchangeRates(times: 2)
        recorder = nil
        clock.set(to: hourEnd.addingTimeInterval(7200))

        try launch(port: port)

        #expect(try await nextTotal() == Total(
            source: "exchangeRates", reason: "requestFailed", count: "2", hour: hourEnd.addingTimeInterval(-3600)
        ))
        try await eventually { files.isEmpty }
        try launch(port: port)
        try await expectNoRequest()
    }

    @Test func aRelaunchAfterAFailedSendRepeatsTheSameTotal() async throws {
        let port = try await receiver.start()
        receiver.answer(status: Self.failure)
        try launch(port: port)
        await failExchangeRates(times: 2)
        clock.set(to: hourEnd)
        let first = try await receiver.nextRequest()
        try await eventually { clock.nextWake == hourEnd.addingTimeInterval(60) }
        receiver.answer(status: "200 OK")

        try launch(port: port)

        #expect(try await receiver.nextRequest().body == first.body)
        try await eventually { files.isEmpty }
        try await expectNoRequest()
    }

    @Test func aTotalExpiresADayAfterItsFirstFailedSend() async throws {
        let port = try await receiver.start()
        receiver.answer(status: Self.failure)
        try launch(port: port)
        await failExchangeRates()
        recorder = nil
        let firstSend = hourEnd.addingTimeInterval(30 * 3600)
        clock.set(to: firstSend)
        try launch(port: port)
        _ = try await receiver.nextRequest()
        try await eventually { clock.nextWake == firstSend.addingTimeInterval(60) }
        recorder?.setEnabled(false)

        clock.set(to: firstSend.addingTimeInterval(24 * 3600 - 1))
        try await expectNoRequest()
        #expect(files.count == 1)
        clock.set(to: firstSend.addingTimeInterval(24 * 3600))

        try await eventually { files.isEmpty }
    }

    @Test func failuresWhileDisabledAreNotCounted() async throws {
        try await launch(port: receiver.start())
        await failExchangeRates()
        recorder?.setEnabled(false)
        await failExchangeRates(times: 5)
        recorder?.setEnabled(true)
        await failExchangeRates()
        clock.set(to: hourEnd)

        #expect(try await nextTotal().count == "2")
        try await expectNoRequest()
    }

    @Test func aTotalWhoseHourEndsWhileDisabledWaitsForTelemetryToBeOn() async throws {
        try await launch(port: receiver.start())
        await failExchangeRates()
        recorder?.setEnabled(false)
        clock.set(to: hourEnd)
        try await expectNoRequest()

        recorder?.setEnabled(true)

        #expect(try await nextTotal().count == "1")
        try await eventually { files.isEmpty }
    }

    @Test func aTotalThatCannotBeSavedIsStillSent() async throws {
        try Data().write(to: folder)
        try await launch(port: receiver.start())
        await failExchangeRates(times: 2)
        clock.set(to: hourEnd)

        #expect(try await nextTotal().count == "2")
        try await expectNoRequest()
    }

    @Test func aReportHoldsOnlyTheSourceTheReasonTheHourAndTheCount() async throws {
        try await launch(port: receiver.start())
        let body = "PrivateBody"
        await cityTimeZones { _ in (Data(body.utf8), 200) }.resolve(["PrivateCity"], now: clock.now)
        clock.set(to: hourEnd)
        let request = try await receiver.nextRequest()

        let lines = try lines(of: request)
        try #require(lines.count == 3)
        let eventID = try #require(lines[0]["event_id"] as? String)
        #expect(eventID.wholeMatch(of: /[0-9a-f]{32}/) != nil)
        #expect(lines[0].count == 1)
        #expect(lines[1] as NSDictionary == ["type": "event"])
        #expect(lines[2] as NSDictionary == [
            "event_id": eventID,
            "timestamp": 1_798_639_200,
            "platform": "other",
            "level": "error",
            "message": "cityTimeZones: invalidResponse",
            "tags": ["source": "cityTimeZones", "reason": "invalidResponse", "count": "1"],
            "fingerprint": ["cityTimeZones", "invalidResponse"],
            "sdk": ["name": "solvr", "version": "1", "settings": ["infer_ip": "never"]]
        ])
        let sent = "\(request.path) \(request.headers) \(String(decoding: request.body, as: UTF8.self))"
        for text in ["PrivateCity", body, "open-meteo"] {
            #expect(!sent.contains(text))
        }
    }
}
