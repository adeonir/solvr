import Core
import Foundation
import Testing

@MainActor
struct ExternalServiceFailureTests {
    private let instant = Date(timeIntervalSince1970: 1_793_524_800)
    private let cachedRates = ExchangeRateSnapshot(base: "USD", rates: ["BRL": 5], fetchedAt: .distantPast)
    private let cachedCities = CityTimeZoneSnapshot(entries: [
        "London": .found(CityRecord(name: "London", timeZoneIdentifier: "Europe/London"))
    ])
    private let rates = #"{"data":{"currency":"USD","rates":{"USD":"1","BRL":"6"}}}"#
    private let london = #"{"results":[{"name":"London","timezone":"Europe/Paris"}]}"#

    private func rateFailure(_ reason: ExternalServiceFailure.Reason) -> ExternalServiceFailure {
        ExternalServiceFailure(source: .exchangeRates, reason: reason)
    }

    private func cityFailure(_ reason: ExternalServiceFailure.Reason) -> ExternalServiceFailure {
        ExternalServiceFailure(source: .cityTimeZones, reason: reason)
    }

    private func rateSource(_ body: String, status: Int = 200) -> CoinbaseExchangeRateSource {
        CoinbaseExchangeRateSource { _ in (Data(body.utf8), status) }
    }

    private func citySource(_ body: String, status: Int = 200) -> OpenMeteoGeocodingSource {
        OpenMeteoGeocodingSource { _ in (Data(body.utf8), status) }
    }

    @Test func everyFailedExchangeRateRequestIsReportedWhileCachedRatesStayInUse() async {
        let log = FailureLog()
        let offline = CoinbaseExchangeRateSource { _ in throw URLError(.notConnectedToInternet) }
        let service = ExchangeRateService(source: offline, cache: RateCache(cachedRates), onFailure: log.add)

        await service.setForeground(true, now: instant)
        await service.refreshIfDue(now: instant.addingTimeInterval(1800))

        #expect(log.failures == [rateFailure(.requestFailed), rateFailure(.requestFailed)])
        #expect(service.snapshot == cachedRates)
    }

    @Test func anExchangeRateErrorStatusIsAFailedRequest() async {
        let log = FailureLog()
        let service = ExchangeRateService(
            source: rateSource(rates, status: 503), cache: RateCache(cachedRates), onFailure: log.add
        )
        await service.setForeground(true, now: instant)
        #expect(log.failures == [rateFailure(.requestFailed)])
    }

    @Test(arguments: [
        "not json",
        "{}",
        #"{"data":{"currency":"USD","rates":{"BRL":"five"}}}"#,
        #"{"data":{"currency":"USD","rates":{}}}"#
    ])
    func anUnusableExchangeRateResponseIsReportedAsInvalid(body: String) async {
        let log = FailureLog()
        let service = ExchangeRateService(source: rateSource(body), cache: RateCache(cachedRates), onFailure: log.add)
        await service.setForeground(true, now: instant)
        #expect(log.failures == [rateFailure(.invalidResponse)])
        #expect(service.snapshot == cachedRates)
    }

    @Test func aFailedExchangeRateCacheWriteIsReported() async {
        let log = FailureLog()
        let service = ExchangeRateService(
            source: rateSource(rates), cache: RateCache(cachedRates, refusesWrites: true), onFailure: log.add
        )
        await service.setForeground(true, now: instant)
        #expect(log.failures == [rateFailure(.cacheWriteFailed)])
        #expect(service.snapshot == cachedRates)
        #expect(service.lastUpdateFailed)
    }

    @Test func everyFailedCityLookupIsReportedWhileCachedCitiesStayInUse() async {
        let log = FailureLog()
        let service = CityTimeZoneService(
            source: citySource(london, status: 503), cache: CityCache(cachedCities), onFailure: log.add
        )
        await service.resolve(["London", "Berlin"], now: instant)
        #expect(log.failures == [cityFailure(.requestFailed), cityFailure(.requestFailed)])
        #expect(service.snapshot == cachedCities)
    }

    @Test func anUnreachableCitySourceIsAFailedRequest() async {
        let log = FailureLog()
        let offline = OpenMeteoGeocodingSource { _ in throw URLError(.timedOut) }
        let service = CityTimeZoneService(source: offline, cache: CityCache(cachedCities), onFailure: log.add)
        await service.resolve(["London"], now: instant)
        #expect(log.failures == [cityFailure(.requestFailed)])
    }

    @Test func anUnusableCityResponseIsReportedAsInvalid() async {
        let log = FailureLog()
        let service = CityTimeZoneService(
            source: citySource("not json"), cache: CityCache(cachedCities), onFailure: log.add
        )
        await service.resolve(["London"], now: instant)
        #expect(log.failures == [cityFailure(.invalidResponse)])
    }

    @Test func aFailedCityCacheWriteIsReported() async {
        let log = FailureLog()
        let service = CityTimeZoneService(
            source: citySource(london), cache: CityCache(cachedCities, refusesWrites: true), onFailure: log.add
        )
        await service.resolve(["London"], now: instant)
        #expect(log.failures == [cityFailure(.cacheWriteFailed)])
        #expect(service.snapshot == cachedCities)
    }

    @Test func successfulUpdatesAndUnknownCitiesReportNothing() async {
        let log = FailureLog()
        let exchangeRates = ExchangeRateService(source: rateSource(rates), cache: RateCache(), onFailure: log.add)
        await exchangeRates.setForeground(true, now: instant)
        let cities = CityTimeZoneService(source: citySource("{}"), cache: CityCache(), onFailure: log.add)
        await cities.resolve(["Atlantis"], now: instant)
        #expect(exchangeRates.snapshot.rates["BRL"] == 6)
        #expect(cities.snapshot.outcome(for: "Atlantis") == .unknown)
        #expect(log.failures.isEmpty)
    }
}

@MainActor
private final class FailureLog {
    private(set) var failures: [ExternalServiceFailure] = []

    func add(_ failure: ExternalServiceFailure) {
        failures.append(failure)
    }
}

private struct RefusedWrite: Error {}

private struct RateCache: ExchangeRateCache {
    let snapshot: ExchangeRateSnapshot?
    let refusesWrites: Bool

    init(_ snapshot: ExchangeRateSnapshot? = nil, refusesWrites: Bool = false) {
        self.snapshot = snapshot
        self.refusesWrites = refusesWrites
    }

    func load() throws -> ExchangeRateSnapshot? {
        snapshot
    }

    func save(_: ExchangeRateSnapshot) throws {
        if refusesWrites { throw RefusedWrite() }
    }
}

private struct CityCache: CityTimeZoneCache {
    let snapshot: CityTimeZoneSnapshot?
    let refusesWrites: Bool

    init(_ snapshot: CityTimeZoneSnapshot? = nil, refusesWrites: Bool = false) {
        self.snapshot = snapshot
        self.refusesWrites = refusesWrites
    }

    func load() throws -> CityTimeZoneSnapshot? {
        snapshot
    }

    func save(_: CityTimeZoneSnapshot) throws {
        if refusesWrites { throw RefusedWrite() }
    }
}
