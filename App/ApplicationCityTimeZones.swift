import AppKit
import Core

@MainActor
final class ApplicationCityTimeZones {
    static let shared = ApplicationCityTimeZones()
    let service: CityTimeZoneService

    private init() {
        service = CityTimeZoneService(
            source: OpenMeteoGeocodingSource(),
            cache: FileCityTimeZoneCache(url: LaunchData.current.folder.appending(path: "city-time-zones.json")),
            onFailure: { SolvrApplicationDelegate.telemetry.recordExternalFailure($0) }
        )
    }

    func resolve(_ cities: Set<String>) {
        guard !cities.isEmpty else { return }
        Task {
            await service.resolve(cities, now: Date())
        }
    }
}
