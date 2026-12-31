import Foundation

/// Only a Release build with the user's own data reports to the production project. Any other run
/// reports to the project named in its environment, or to none.
struct TelemetryDestination {
    static let dsnVariable = "SOLVR_SENTRY_DSN"
    static let productionDSN = "https://7e707407f64c277a5e86fbcae7b002e8@o4512692702478336.ingest.us.sentry.io/4512692751368193"

    let isDebugBuild: Bool
    let environment: [String: String]

    var dsn: String? {
        let isProduction = !isDebugBuild && environment[LaunchData.folderVariable] == nil
        return isProduction ? Self.productionDSN : environment[Self.dsnVariable]
    }
}

enum TelemetryTransportError: Error {
    case notAcknowledged
}

final class SentryTelemetryTransport: TelemetryTransport {
    private let endpoint: URL
    private let publicKey: String
    private let session: URLSession
    private let now: @Sendable () -> Date

    /// Plain HTTP is accepted only for a receiver on this Mac.
    init?(dsn: String, now: @escaping @Sendable () -> Date = { Date() }) {
        guard var components = URLComponents(string: dsn),
              let publicKey = components.user, !publicKey.isEmpty,
              components.scheme == "https" || (components.scheme == "http" && components.host == "127.0.0.1"),
              let projectID = components.path.split(separator: "/").last
        else { return nil }
        components.user = nil
        components.password = nil
        components.path = "/api/\(projectID)/envelope/"
        guard let endpoint = components.url else { return nil }
        self.endpoint = endpoint
        self.publicKey = publicKey
        self.now = now
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        configuration.urlCache = nil
        session = URLSession(configuration: configuration, delegate: RedirectRefusal(), delegateQueue: nil)
    }

    deinit {
        session.invalidateAndCancel()
    }

    func send(_ report: TelemetryActionReport) async throws {
        try await post(envelope(for: report))
    }

    func send(_ report: TelemetryFailureReport) async throws {
        try await post(envelope(for: report))
    }

    private func post(_ body: Data) async throws {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.httpBody = body
        request.setValue("application/x-sentry-envelope", forHTTPHeaderField: "Content-Type")
        request.setValue(
            "Sentry sentry_version=7,sentry_client=solvr/1,sentry_key=\(publicKey)",
            forHTTPHeaderField: "X-Sentry-Auth"
        )
        // URLSession otherwise adds the versions of the app and macOS and the languages of the user.
        request.setValue("Solvr", forHTTPHeaderField: "User-Agent")
        request.setValue("*", forHTTPHeaderField: "Accept-Language")
        let (_, response) = try await session.data(for: request)
        guard let status = (response as? HTTPURLResponse)?.statusCode, 200 ..< 300 ~= status else {
            throw TelemetryTransportError.notAcknowledged
        }
    }

    private func envelope(for report: TelemetryActionReport) throws -> Data {
        // Sentry drops a log without a timestamp. The start of the UTC day keeps the time of the action out.
        let secondsPerDay = 86400.0
        let day = (now().timeIntervalSince1970 / secondsPerDay).rounded(.down) * secondsPerDay
        let log: [String: Any] = [
            "timestamp": Int(day),
            "trace_id": report.sessionToken,
            "level": "info",
            "body": report.action.rawValue,
            "attributes": ["ordinal": ["type": "integer", "value": report.ordinal]]
        ]
        // Version 2 without ingest settings tells Sentry not to infer the IP address or the user agent.
        let payload: [String: Any] = ["version": 2, "items": [log]]
        let item: [String: Any] = [
            "type": "log",
            "item_count": 1,
            "content_type": "application/vnd.sentry.items.log+json"
        ]
        return try lines([[:], item, payload])
    }

    private func envelope(for report: TelemetryFailureReport) throws -> Data {
        let id = UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        let operation = report.operation.rawValue
        let category = report.category.rawValue
        // No timestamp: Sentry dates the event on arrival.
        let event: [String: Any] = [
            "event_id": id,
            "platform": "other",
            "level": "error",
            "message": "\(operation): \(category)",
            "tags": ["operation": operation, "category": category],
            "fingerprint": [operation, category],
            "sdk": ["name": "solvr", "version": "1", "settings": ["infer_ip": "never"]]
        ]
        return try lines([["event_id": id], ["type": "event"], event])
    }

    private func lines(_ objects: [[String: Any]]) throws -> Data {
        let lines = try objects.map {
            try JSONSerialization.data(withJSONObject: $0, options: .sortedKeys)
        }
        return Data(lines.joined(separator: Data("\n".utf8)))
    }
}

private final class RedirectRefusal: NSObject, URLSessionTaskDelegate {
    func urlSession(
        _: URLSession,
        task _: URLSessionTask,
        willPerformHTTPRedirection _: HTTPURLResponse,
        newRequest _: URLRequest
    ) async -> URLRequest? {
        nil
    }
}
