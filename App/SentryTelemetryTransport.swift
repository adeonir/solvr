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

    func send(_ report: TelemetryCrashReport) async throws {
        try await post(envelope(for: report))
    }

    func send(_ report: TelemetryExternalFailureReport) async throws {
        try await post(envelope(for: report))
    }

    private func post(_ envelope: Data) async throws {
        var request = URLRequest(url: endpoint)
        request.httpMethod = "POST"
        request.httpBody = envelope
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
        return try envelope(item: item, payload: payload)
    }

    private func envelope(for report: TelemetryFailureReport) throws -> Data {
        let id = report.id.uuidString.replacingOccurrences(of: "-", with: "").lowercased()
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
        return try envelope(header: ["event_id": id], item: ["type": "event"], payload: event)
    }

    private func envelope(for report: TelemetryExternalFailureReport) throws -> Data {
        let id = report.id.uuidString.replacingOccurrences(of: "-", with: "").lowercased()
        let source = report.failure.source.rawValue
        let reason = report.failure.reason.rawValue
        let event: [String: Any] = [
            "event_id": id,
            // The start of the UTC hour. Without it, Sentry dates a late delivery on arrival.
            "timestamp": Int(report.hour.timeIntervalSince1970),
            "platform": "other",
            "level": "error",
            "message": "\(source): \(reason)",
            "tags": ["source": source, "reason": reason, "count": String(report.count)],
            "fingerprint": [source, reason],
            "sdk": ["name": "solvr", "version": "1", "settings": ["infer_ip": "never"]]
        ]
        return try envelope(header: ["event_id": id], item: ["type": "event"], payload: event)
    }

    private func envelope(for report: TelemetryCrashReport) throws -> Data {
        var exception: [String: Any] = ["type": report.failure.rawValue]
        if !report.frames.isEmpty {
            // Sentry reads frames from the outermost call to the crash. The offset takes the place of the
            // function name because Sentry requires one and groups crashes by it.
            exception["stacktrace"] = ["frames": report.frames.reversed().map {
                ["module": $0.module, "function": "0x" + String($0.offset, radix: 16)]
            }]
        }
        let payload: [String: Any] = [
            "level": "fatal",
            "release": report.solvrVersion,
            "contexts": ["os": ["name": "macOS", "version": report.macOSVersion]],
            "exception": ["values": [exception]],
            // Tells Sentry not to infer the IP address of the user from the connection.
            "sdk": ["name": "solvr", "version": "1", "settings": ["infer_ip": "never"]]
        ]
        return try envelope(item: ["type": "event"], payload: payload)
    }

    private func envelope(
        header: [String: Any] = [:],
        item: [String: Any],
        payload: [String: Any]
    ) throws -> Data {
        let lines = try [header, item, payload].map {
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
