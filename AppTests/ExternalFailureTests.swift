import Core
import Foundation
@testable import Solvr
import Testing

@MainActor
@Suite(.serialized)
final class ExternalFailureTests {
    private let suiteName = "dev.adeonir.labs.AppTests.ExternalFailure.\(UUID().uuidString)"
    private let defaults: UserDefaults
    private let folder = FileManager.default.temporaryDirectory
        .appending(path: "ExternalFailureTests-\(UUID().uuidString)")
    /// 2026-12-30 14:20:00 UTC
    private let start = Date(timeIntervalSince1970: 1_798_640_400)
    /// 2026-12-30 15:00:00 UTC
    private let hourEnd = Date(timeIntervalSince1970: 1_798_642_800)
    private let clock: ManualTelemetryClock
    private let service = RecordedTelemetry()
    private var recorder: TelemetryRecorder?

    init() throws {
        defaults = try #require(UserDefaults(suiteName: suiteName))
        clock = ManualTelemetryClock(now: start)
    }

    deinit {
        UserDefaults.standard.removePersistentDomain(forName: suiteName)
        try? FileManager.default.removeItem(at: folder)
    }

    private struct Total: Hashable {
        let source: ExternalServiceFailure.Source
        let reason: ExternalServiceFailure.Reason
        let count: Int
        let hour: Date
    }

    private var files: [URL] {
        (try? FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)) ?? []
    }

    private func launch() {
        recorder = nil
        recorder = TelemetryRecorder(defaults: defaults, service: service, externalFailures: folder, clock: clock)
    }

    private var totals: [Total] {
        service.totals.map {
            Total(source: $0.failure.source, reason: $0.failure.reason, count: $0.count, hour: $0.hour)
        }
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
        launch()
        await failExchangeRates(times: 3)
        clock.set(to: hourEnd.addingTimeInterval(-1))
        await failExchangeRates()
        #expect(totals.isEmpty)

        clock.set(to: hourEnd)

        try await eventually { !totals.isEmpty }
        #expect(totals == [Total(
            source: .exchangeRates, reason: .requestFailed, count: 4, hour: hourEnd.addingTimeInterval(-3600)
        )])
        #expect(files.isEmpty)
    }

    @Test func eachSourceReasonAndHourHasItsOwnTotal() async throws {
        launch()
        await failExchangeRates(times: 2)
        await exchangeRates { _ in (Data("{}".utf8), 200) }.setForeground(true, now: clock.now)
        await cityTimeZones { _ in (Data(), 500) }.resolve(["London", "Berlin", "Lisbon"], now: clock.now)
        clock.set(to: hourEnd)
        try await eventually { totals.count == 3 }
        await failExchangeRates()
        clock.set(to: hourEnd.addingTimeInterval(3600))
        try await eventually { totals.count == 4 }

        let hour = hourEnd.addingTimeInterval(-3600)
        #expect(Set(totals.prefix(3)) == [
            Total(source: .exchangeRates, reason: .requestFailed, count: 2, hour: hour),
            Total(source: .exchangeRates, reason: .invalidResponse, count: 1, hour: hour),
            Total(source: .cityTimeZones, reason: .requestFailed, count: 3, hour: hour)
        ])
        #expect(totals.last == Total(source: .exchangeRates, reason: .requestFailed, count: 1, hour: hourEnd))
    }

    @Test func aRelaunchWithinTheHourContinuesTheTotal() async throws {
        launch()
        await failExchangeRates(times: 2)

        launch()
        await failExchangeRates()
        #expect(totals.isEmpty)
        clock.set(to: hourEnd)

        try await eventually { !totals.isEmpty }
        #expect(totals.map(\.count) == [3])
    }

    @Test func aTotalWhoseHourEndedBetweenRunsIsHandedOverOnce() async {
        launch()
        await failExchangeRates(times: 2)
        recorder = nil
        clock.set(to: hourEnd.addingTimeInterval(7200))

        launch()

        #expect(totals == [Total(
            source: .exchangeRates, reason: .requestFailed, count: 2, hour: hourEnd.addingTimeInterval(-3600)
        )])
        #expect(files.isEmpty)
        launch()
        #expect(totals.count == 1)
    }

    @Test func failuresWhileDisabledAreNotCounted() async throws {
        launch()
        await failExchangeRates()
        recorder?.setEnabled(false)
        await failExchangeRates(times: 5)
        recorder?.setEnabled(true)
        await failExchangeRates()
        clock.set(to: hourEnd)

        try await eventually { !totals.isEmpty }
        #expect(totals.map(\.count) == [2])
    }

    @Test func aTotalWhoseHourEndsWhileDisabledWaitsForTelemetryToBeOn() async {
        launch()
        await failExchangeRates()
        recorder?.setEnabled(false)
        clock.set(to: hourEnd)
        #expect(clock.nextWake == nil)
        #expect(files.count == 1)

        recorder?.setEnabled(true)

        #expect(totals.map(\.count) == [1])
        #expect(files.isEmpty)
    }

    @Test func aTotalThatCannotBeSavedIsStillHandedOver() async throws {
        try Data().write(to: folder)
        launch()
        await failExchangeRates(times: 2)
        clock.set(to: hourEnd)

        try await eventually { !totals.isEmpty }
        #expect(totals.map(\.count) == [2])
    }
}
