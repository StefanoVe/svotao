import Foundation
import Testing
@testable import Svotao

@MainActor
final class ReloadCounter {
    private(set) var count = 0

    func increment() {
        count += 1
    }
}

@MainActor
struct WidgetRefresherTests {
    @Test func refresherCoalescesAndFlushes() async throws {
        let coalescing = ReloadCounter()
        let refresher = WidgetRefresher(delay: .seconds(60), reload: { coalescing.increment() })
        refresher.request()
        refresher.request()
        refresher.request()
        #expect(coalescing.count == 0)
        refresher.sceneResignedActive()
        #expect(coalescing.count == 1)
        refresher.sceneResignedActive()
        #expect(coalescing.count == 1)
        refresher.request()
        #expect(coalescing.count == 2)
        refresher.sceneBecameActive()
        refresher.request()
        #expect(coalescing.count == 2)
        refresher.sceneResignedActive()
        #expect(coalescing.count == 3)

        let cancelled = ReloadCounter()
        let shortDelay = WidgetRefresher(delay: .milliseconds(50), reload: { cancelled.increment() })
        shortDelay.request()
        shortDelay.sceneResignedActive()
        #expect(cancelled.count == 1)
        try await Task.sleep(for: .milliseconds(300))
        #expect(cancelled.count == 1)
    }
}
