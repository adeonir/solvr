import Foundation
import Network

struct ReceivedHTTPRequest: Sendable {
    let method: String
    let path: String
    let headers: [String: String]
    /// Without the compression that the Sentry SDK applies.
    let body: Data
}

final class LocalSentryReceiver: @unchecked Sendable {
    enum ReceiverError: Error {
        case listenerFailed
        case invalidRequest
        case timeout
    }

    private let listener: NWListener
    private var response: Data?
    private let queue = DispatchQueue(label: "dev.adeonir.labs.AppTests.LocalSentryReceiver")
    private let lock = NSLock()
    private var startContinuation: CheckedContinuation<UInt16, Error>?
    private var requests: [ReceivedHTTPRequest] = []
    private var isHolding = false
    private var closedConnections = 0
    private var waiters: [(id: UUID, continuation: CheckedContinuation<ReceivedHTTPRequest, Error>)] = []

    /// A receiver with no status closes the connection without an answer, as when the network fails.
    init(status: String? = "200 OK", headers: [String] = []) throws {
        response = Self.response(status: status, headers: headers)
        listener = try NWListener(using: .tcp, on: .any)
    }

    func answer(status: String?) {
        lock.withLock { response = Self.response(status: status, headers: []) }
    }

    /// Leaves the next requests open without an answer.
    func hold() {
        lock.withLock { isHolding = true }
    }

    /// Held requests that the client closed.
    var abandonedRequestCount: Int {
        lock.withLock { closedConnections }
    }

    private static func response(status: String?, headers: [String]) -> Data? {
        status.map {
            let lines = ["HTTP/1.1 \($0)", "Content-Length: 0", "Connection: close"] + headers
            return Data((lines.joined(separator: "\r\n") + "\r\n\r\n").utf8)
        }
    }

    func start() async throws -> UInt16 {
        try await withCheckedThrowingContinuation { continuation in
            lock.withLock { startContinuation = continuation }
            listener.stateUpdateHandler = { [weak self] state in
                guard let self else { return }
                switch state {
                case .ready:
                    guard let port = listener.port?.rawValue else { return }
                    let continuation = lock.withLock {
                        let continuation = startContinuation
                        startContinuation = nil
                        return continuation
                    }
                    continuation?.resume(returning: port)
                case .failed:
                    let continuation = lock.withLock {
                        let continuation = startContinuation
                        startContinuation = nil
                        return continuation
                    }
                    continuation?.resume(throwing: ReceiverError.listenerFailed)
                default:
                    break
                }
            }
            listener.newConnectionHandler = { [weak self] connection in
                self?.receive(connection)
            }
            listener.start(queue: queue)
        }
    }

    func nextRequest() async throws -> ReceivedHTTPRequest {
        let id = UUID()
        return try await withCheckedThrowingContinuation { continuation in
            let request = lock.withLock { () -> ReceivedHTTPRequest? in
                if !requests.isEmpty {
                    return requests.removeFirst()
                }
                waiters.append((id, continuation))
                return nil
            }
            if let request {
                continuation.resume(returning: request)
                return
            }
            queue.asyncAfter(deadline: .now() + 10) { [weak self] in
                guard let self else { return }
                let waiter = lock.withLock { () -> CheckedContinuation<ReceivedHTTPRequest, Error>? in
                    guard let index = waiters.firstIndex(where: { $0.id == id }) else { return nil }
                    return waiters.remove(at: index).continuation
                }
                waiter?.resume(throwing: ReceiverError.timeout)
            }
        }
    }

    var pendingRequestCount: Int {
        lock.withLock { requests.count }
    }

    func stop() {
        listener.cancel()
    }

    private func receive(_ connection: NWConnection) {
        var buffer = Data()
        connection.start(queue: queue)

        func waitForClose() {
            connection.receive(minimumIncompleteLength: 1, maximumLength: 1) { _, _, isComplete, error in
                guard isComplete || error != nil else { return waitForClose() }
                self.lock.withLock { self.closedConnections += 1 }
                connection.cancel()
            }
        }

        func receiveMore() {
            connection.receive(minimumIncompleteLength: 1, maximumLength: 65536) { data, _, isComplete, error in
                if let data {
                    buffer.append(data)
                }
                if let request = Self.parse(buffer) {
                    let (response, isHolding) = self.lock.withLock { (self.response, self.isHolding) }
                    self.record(request)
                    if isHolding { return waitForClose() }
                    guard let response else {
                        connection.cancel()
                        return
                    }
                    connection.send(content: response, completion: .contentProcessed { _ in
                        connection.cancel()
                    })
                } else if isComplete || error != nil {
                    connection.cancel()
                } else {
                    receiveMore()
                }
            }
        }
        receiveMore()
    }

    private func record(_ request: ReceivedHTTPRequest) {
        let waiter = lock.withLock { () -> CheckedContinuation<ReceivedHTTPRequest, Error>? in
            if waiters.isEmpty {
                requests.append(request)
                return nil
            }
            return waiters.removeFirst().continuation
        }
        waiter?.resume(returning: request)
    }

    private static func parse(_ data: Data) -> ReceivedHTTPRequest? {
        let delimiter = Data("\r\n\r\n".utf8)
        guard let headerRange = data.range(of: delimiter) else { return nil }
        let headerData = data[..<headerRange.lowerBound]
        guard let headerText = String(data: headerData, encoding: .utf8) else { return nil }
        var lines = headerText.components(separatedBy: "\r\n")
        let requestLine = lines.removeFirst().components(separatedBy: " ")
        guard requestLine.count >= 2 else { return nil }
        var headers: [String: String] = [:]
        for line in lines {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let name = line[..<colon].lowercased()
            let value = line[line.index(after: colon)...].trimmingCharacters(in: .whitespaces)
            headers[name] = value
        }
        let contentLength = headers["content-length"].flatMap(Int.init) ?? 0
        let bodyStart = headerRange.upperBound
        guard data.count >= bodyStart + contentLength else { return nil }
        var body = data.subdata(in: bodyStart ..< bodyStart + contentLength)
        if headers["content-encoding"] == "gzip" {
            // Foundation reads the compressed data without the 10-byte header and the 8-byte trailer of gzip.
            guard let plain = try? (body.dropFirst(10).dropLast(8) as NSData).decompressed(using: .zlib) else { return nil }
            body = plain as Data
        }
        return ReceivedHTTPRequest(
            method: requestLine[0],
            path: requestLine[1],
            headers: headers,
            body: body
        )
    }
}
