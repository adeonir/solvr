/// A failed operation of a service that reads external data, as predefined values that carry
/// nothing about the request, the response, or the error.
public struct ExternalServiceFailure: Codable, Equatable, Sendable {
    public enum Source: String, Codable, Sendable {
        case exchangeRates, cityTimeZones
    }

    public enum Reason: String, Codable, Sendable {
        case requestFailed, invalidResponse, cacheWriteFailed
    }

    public let source: Source
    public let reason: Reason

    public init(source: Source, reason: Reason) {
        self.source = source
        self.reason = reason
    }
}
