import Foundation
import SwiftData
import WidgetKit

@MainActor
final class WidgetRefresher {
    static let shared = WidgetRefresher()

    private let delay: Duration
    private let reload: @MainActor () -> Void
    private var pending: Task<Void, Never>?
    private var isActive = true
    private var isObservingSaves = false

    init(
        delay: Duration = .seconds(1),
        reload: @escaping @MainActor () -> Void = { WidgetCenter.shared.reloadAllTimelines() }
    ) {
        self.delay = delay
        self.reload = reload
    }

    func startObservingSaves() {
        guard !isObservingSaves else { return }
        isObservingSaves = true
        NotificationCenter.default.addObserver(forName: ModelContext.didSave, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { self.request() }
        }
    }

    func request() {
        guard isActive else {
            reload()
            return
        }
        guard pending == nil else { return }
        pending = Task {
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            pending = nil
            reload()
        }
    }

    func sceneBecameActive() {
        isActive = true
    }

    func sceneResignedActive() {
        isActive = false
        guard let task = pending else { return }
        task.cancel()
        pending = nil
        reload()
    }
}
