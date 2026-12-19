import Foundation
import MealAssistant
import Synchronization

enum StubBridgeError: Error {
    case unscripted(String)
}

actor StubBridgeTransport: BridgeTransport {
    enum Step: Sendable {
        case respond(status: Int, body: Data, headers: [String: String] = [:], delay: Duration = .zero)
        case fail(URLError.Code, delay: Duration = .zero)
    }

    private(set) var requests: [URLRequest] = []
    private var scripts: [String: [Step]] = [:]
    private let clock: any Clock<Duration>

    init(clock: any Clock<Duration>) {
        self.clock = clock
    }

    func enqueue(_ step: Step, forPath path: String) {
        scripts[path, default: []].append(step)
    }

    func send(_ request: URLRequest) async throws -> BridgeHTTPResponse {
        requests.append(request)
        let path = request.url?.path ?? ""
        guard var queue = scripts[path], !queue.isEmpty else {
            throw StubBridgeError.unscripted(path)
        }
        let step = queue.removeFirst()
        scripts[path] = queue
        switch step {
        case let .respond(status, body, headers, delay):
            try await wait(delay)
            return BridgeHTTPResponse(statusCode: status, headers: headers, body: body)
        case let .fail(code, delay):
            try await wait(delay)
            throw URLError(code)
        }
    }

    private func wait(_ delay: Duration) async throws {
        guard delay > .zero else { return }
        try await clock.sleep(for: delay)
    }
}

final class TestClock: Clock, Sendable {
    typealias Instant = ContinuousClock.Instant

    private struct Sleeper {
        let deadline: Instant
        let continuation: CheckedContinuation<Void, any Error>
    }

    private struct State {
        var now: Instant = ContinuousClock.now
        var sleepers: [UUID: Sleeper] = [:]
        var cancelled: Set<UUID> = []
    }

    private let state = Mutex(State())

    var now: Instant {
        state.withLock { $0.now }
    }

    var minimumResolution: Duration { .zero }

    var pendingSleepCount: Int {
        state.withLock { $0.sleepers.count }
    }

    func advance(by duration: Duration) {
        let due: [CheckedContinuation<Void, any Error>] = state.withLock { state in
            state.now = state.now.advanced(by: duration)
            let ready = state.sleepers.filter { $0.value.deadline <= state.now }
            for id in ready.keys {
                state.sleepers.removeValue(forKey: id)
            }
            return ready.values.map(\.continuation)
        }
        for continuation in due {
            continuation.resume()
        }
    }

    func waitUntilSleeping(count: Int) async {
        while pendingSleepCount < count {
            await Task.yield()
        }
    }

    func sleep(until deadline: Instant, tolerance: Duration? = nil) async throws {
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                let immediate: Result<Void, any Error>? = state.withLock { state in
                    if state.cancelled.remove(id) != nil {
                        return .failure(CancellationError())
                    }
                    if deadline <= state.now {
                        return .success(())
                    }
                    state.sleepers[id] = Sleeper(deadline: deadline, continuation: continuation)
                    return nil
                }
                if let immediate {
                    continuation.resume(with: immediate)
                }
            }
        } onCancel: {
            state.withLock { state in
                if let sleeper = state.sleepers.removeValue(forKey: id) {
                    sleeper.continuation.resume(throwing: CancellationError())
                } else {
                    state.cancelled.insert(id)
                }
            }
        }
    }
}
