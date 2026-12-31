import Foundation
import Sentry
import Synchronization

/// Only a Release build with the user's own data reports to the production project. Any other run
/// reports to the project named in its environment, or to none.
struct TelemetryDestination {
    static let dsnVariable = "SOLVR_SENTRY_DSN"
    static let productionDSN = "https://7e707407f64c277a5e86fbcae7b002e8@o4512692702478336.ingest.us.sentry.io/4512692751368193"

    let isDebugBuild: Bool
    let environment: [String: String]

    var dsn: String? {
        let isProduction = !isDebugBuild && environment[LaunchData.folderVariable] == nil
        return isProduction ? Self.productionDSN : environment[Self.dsnVariable].flatMap(Self.secure)
    }

    /// Plain HTTP is accepted only for a receiver on this Mac.
    private static func secure(_ dsn: String) -> String? {
        let url = URL(string: dsn)
        return url?.scheme == "https" || (url?.scheme == "http" && url?.host() == "127.0.0.1") ? dsn : nil
    }
}

/// Sends telemetry with the Sentry SDK, which also stores and retries the reports. `SentrySDK` is shared by the
/// whole process, so only one instance can be started at a time.
@MainActor
final class SentryTelemetry: TelemetryService {
    /// A Debug build keeps the code of the app in a separate library.
    static let solvrModules = ["Solvr", "Solvr.debug.dylib", "Core"]

    private let dsn: String
    private let folder: URL
    private let solvrVersion: String
    private let modules: [String]
    private let capturesCrashes: Bool
    private let sessionID = SentryId()
    private let session: URLSession
    private let gate = SendGate()

    init(
        dsn: String,
        folder: URL,
        solvrVersion: String,
        modules: [String] = solvrModules,
        capturesCrashes: Bool = true
    ) {
        self.dsn = dsn
        self.folder = folder
        self.solvrVersion = solvrVersion
        self.modules = modules
        self.capturesCrashes = capturesCrashes
        let configuration = URLSessionConfiguration.ephemeral
        configuration.httpCookieStorage = nil
        configuration.urlCredentialStorage = nil
        // URLSession otherwise adds the languages of the user.
        configuration.httpAdditionalHeaders = ["Accept-Language": "*"]
        session = URLSession(configuration: configuration, delegate: gate, delegateQueue: nil)
    }

    deinit {
        session.finishTasksAndInvalidate()
    }

    func start() {
        gate.open()
        SentrySDK.start(options: options())
    }

    func stop() {
        SentrySDK.close()
        // The SDK stops waiting for a request after 2 seconds, but does not cancel it.
        gate.close()
        session.getAllTasks { $0.forEach { $0.cancel() } }
    }

    func send(_ report: TelemetryActionReport) {
        SentrySDK.logger.info(report.action.rawValue, attributes: [TelemetryFilter.ordinal: report.ordinal])
    }

    func send(_ report: TelemetryFailureReport) {
        let operation = report.operation.rawValue
        let category = report.category.rawValue
        let event = Event(level: .error)
        event.message = SentryMessage(formatted: "\(operation): \(category)")
        event.tags = ["operation": operation, "category": category]
        event.fingerprint = [operation, category]
        SentrySDK.capture(event: event)
    }

    func send(_ report: TelemetryExternalFailureReport) {
        let source = report.failure.source.rawValue
        let reason = report.failure.reason.rawValue
        let event = Event(level: .error)
        event.eventId = SentryId(uuid: report.id)
        event.timestamp = report.hour
        event.message = SentryMessage(formatted: "\(source): \(reason)")
        event.tags = ["source": source, "reason": reason, "count": String(report.count)]
        event.fingerprint = [source, reason]
        SentrySDK.capture(event: event)
    }

    private func options() -> Options {
        let options = Options()
        options.dsn = dsn
        options.cacheDirectoryPath = folder.path(percentEncoded: false)
        options.releaseName = solvrVersion
        options.urlSession = session
        options.enableLogs = true
        options.enableCrashHandler = capturesCrashes
        let filter = TelemetryFilter(sessionID: sessionID, modules: modules)
        options.beforeSend = filter.approved
        options.beforeSendLog = filter.approved

        options.sendDefaultPii = false
        options.sendClientReports = false
        options.attachStacktrace = false
        options.maxBreadcrumbs = 0
        options.enableAutoSessionTracking = false
        options.enableWatchdogTerminationTracking = false
        options.enableAppHangTracking = false
        options.enableAutoPerformanceTracing = false
        options.enableAutoBreadcrumbTracking = false
        options.enableNetworkBreadcrumbs = false
        options.enableNetworkTracking = false
        options.enableCaptureFailedRequests = false
        options.enableFileIOTracing = false
        options.enableDataSwizzling = false
        options.enableCoreDataTracing = false
        options.enableSwizzling = false
        return options
    }
}

/// Copies the approved values into the report that is stored and sent. Everything else that the SDK collects,
/// such as an installation identifier, device details, and the message of a crash, stays on the Mac.
struct TelemetryFilter: @unchecked Sendable {
    static let ordinal = "ordinal"
    private static let failures = [
        "SIGABRT", "SIGBUS", "SIGFPE", "SIGILL", "SIGPIPE", "SIGSEGV", "SIGSYS", "SIGTRAP",
        "EXC_ARITHMETIC", "EXC_BAD_ACCESS", "EXC_BAD_INSTRUCTION", "EXC_BREAKPOINT", "EXC_CRASH",
        "EXC_EMULATION", "EXC_GUARD", "EXC_RESOURCE", "EXC_SOFTWARE", "EXC_SYSCALL"
    ]

    let sessionID: SentryId
    let modules: [String]

    func approved(_ log: SentryLog) -> SentryLog? {
        log.attributes = log.attributes.filter { $0.key == Self.ordinal }
        log.traceId = sessionID
        log.spanId = nil
        return log
    }

    func approved(_ event: Event) -> Event? {
        let report = Event(level: event.level)
        report.eventId = event.eventId
        report.timestamp = event.timestamp
        report.sdk = [
            "name": event.sdk?["name"] ?? "",
            "version": event.sdk?["version"] ?? "",
            // Tells Sentry not to infer the IP address of the user from the connection.
            "settings": ["infer_ip": "never"]
        ]
        if let exception = event.exceptions?.first {
            report.releaseName = event.releaseName
            let system = event.context?["os"]
            report.context = ["os": ["name": "macOS", "version": system?["version"] ?? ""]]
            report.exceptions = [approved(exception)]
        } else if event.level == .error, event.tags != nil {
            report.message = event.message
            report.tags = event.tags
            report.fingerprint = event.fingerprint
        } else {
            return nil
        }
        return report
    }

    private func approved(_ exception: Exception) -> Exception {
        // The name of an exception that code raises can be any text.
        let type = Self.failures.first { $0 == exception.type } ?? "Exception"
        let report = Exception(value: nil, type: type)
        let frames = exception.stacktrace?.frames.compactMap(approved) ?? []
        if !frames.isEmpty {
            report.stacktrace = SentryStacktrace(frames: frames, registers: [:])
        }
        return report
    }

    private func approved(_ frame: Frame) -> Frame? {
        guard let image = frame.package.map({ URL(filePath: $0).lastPathComponent }),
              let module = modules.first(where: { $0 == image }),
              let instruction = address(frame.instructionAddress),
              let start = address(frame.imageAddress),
              instruction >= start
        else { return nil }
        let report = Frame()
        report.module = module
        // Sentry requires a function name and groups crashes by it.
        report.function = "0x" + String(instruction - start, radix: 16)
        return report
    }

    private func address(_ text: String?) -> UInt64? {
        text.flatMap { UInt64($0.dropFirst(2), radix: 16) }
    }
}

/// Refuses redirects, and every request that the SDK creates while telemetry is off. An invalidated session is not
/// an option, because it raises an exception when the SDK creates a request in it.
private final class SendGate: NSObject, URLSessionTaskDelegate {
    private let isOpen = Mutex(false)

    func open() {
        isOpen.withLock { $0 = true }
    }

    func close() {
        isOpen.withLock { $0 = false }
    }

    func urlSession(_: URLSession, didCreateTask task: URLSessionTask) {
        if !isOpen.withLock({ $0 }) {
            task.cancel()
        }
    }

    func urlSession(
        _: URLSession,
        task _: URLSessionTask,
        willPerformHTTPRedirection _: HTTPURLResponse,
        newRequest _: URLRequest
    ) async -> URLRequest? {
        nil
    }
}
