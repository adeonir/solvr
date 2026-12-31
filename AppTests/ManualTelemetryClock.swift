import Foundation
@testable import Solvr

final class ManualTelemetryClock: TelemetryClock, @unchecked Sendable {
    private let lock = NSLock()
    private var current: Date
    private var sleepers: [UUID: (date: Date, continuation: CheckedContinuation<Void, Error>)] = [:]

    init(now: Date) {
        current = now
    }

    var now: Date {
        lock.withLock { current }
    }

    /// The time at which the first waiting task continues.
    var nextWake: Date? {
        lock.withLock { sleepers.values.map(\.date).min() }
    }

    func set(to date: Date) {
        let due = lock.withLock {
            current = date
            let due = sleepers.filter { $0.value.date <= date }
            for id in due.keys {
                sleepers[id] = nil
            }
            return due.values.map(\.continuation)
        }
        for continuation in due {
            continuation.resume()
        }
    }

    func sleep(until date: Date) async throws {
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { continuation in
                let result: Result<Void, Error>? = lock.withLock {
                    if Task.isCancelled { return .failure(CancellationError()) }
                    if date <= current { return .success(()) }
                    sleepers[id] = (date, continuation)
                    return nil
                }
                if let result { continuation.resume(with: result) }
            }
        } onCancel: {
            lock.withLock { sleepers.removeValue(forKey: id)?.continuation }?.resume(throwing: CancellationError())
        }
    }
}
