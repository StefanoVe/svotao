import Foundation
import Synchronization
import Testing
@testable import FoodLookup

final class FakeClock: Sendable {
    private let base = ContinuousClock.now
    private let offset = Mutex<Duration>(.zero)

    var now: ContinuousClock.Instant {
        base.advanced(by: offset.withLock { $0 })
    }

    func advance(by duration: Duration) {
        offset.withLock { $0 += duration }
    }
}

@Suite("Token bucket")
struct RateLimiterTests {
    static let capacityCases: [Row<(capacity: Int, retryAfter: Duration)>] = [
        .init("capacity 15 reports retry after 4 seconds", (15, .seconds(4))),
        .init("capacity 10 reports retry after 6 seconds", (10, .seconds(6))),
    ]

    static func offClient(_ transport: MockTransport, _ clock: FakeClock) -> OFFClient {
        OFFClient(configuration: OFFConfiguration(environment: .production, appVersion: "0.1.0", contact: "test"), transport: transport,
            productBucket: TokenBucket(capacity: 15, refillPer: .seconds(60), now: { clock.now }),
            searchBucket: TokenBucket(capacity: 10, refillPer: .seconds(60), now: { clock.now }))
    }

    @Test(arguments: capacityCases)
    func allowsCapacityThenReportsRetryAfter(_ testCase: Row<(capacity: Int, retryAfter: Duration)>) async {
        let clock = FakeClock()
        let bucket = TokenBucket(capacity: testCase.value.capacity, refillPer: .seconds(60), now: { clock.now })
        for _ in 0..<testCase.value.capacity {
            #expect(await bucket.take() == nil)
        }
        #expect(await bucket.take() == testCase.value.retryAfter)
    }

    @Test func refillsContinuouslyWithInjectedClock() async {
        let clock = FakeClock()
        let bucket = TokenBucket(capacity: 15, refillPer: .seconds(60), now: { clock.now })
        for _ in 0..<15 { _ = await bucket.take() }
        clock.advance(by: .seconds(3))
        #expect(await bucket.take() != nil)
        clock.advance(by: .seconds(1))
        #expect(await bucket.take() == nil)
        #expect(await bucket.take() != nil)
    }

    @Test func fullRefillAfterOneWindow() async {
        let clock = FakeClock()
        let bucket = TokenBucket(capacity: 10, refillPer: .seconds(60), now: { clock.now })
        for _ in 0..<10 { _ = await bucket.take() }
        #expect(await bucket.take() != nil)
        clock.advance(by: .seconds(120))
        for _ in 0..<10 {
            #expect(await bucket.take() == nil)
        }
        #expect(await bucket.take() != nil)
    }

    @Test func clientRejectsSixteenthProductRequestWithoutCallingTransport() async throws {
        let clock = FakeClock()
        let transport = MockTransport(replies: Array(repeating: .init(status: 404, body: Data()), count: 15))
        let client = Self.offClient(transport, clock)
        for _ in 0..<15 {
            let product = try await client.product(barcode: "3017620422003")
            #expect(product == nil)
        }
        let thrown = await #expect(throws: LookupError.self) {
            _ = try await client.product(barcode: "3017620422003")
        }
        #expect(thrown == .rateLimited(retryAfter: .seconds(4)))
        #expect(await transport.requests.count == 15)
    }

    @Test func clientRejectsEleventhSearchWithoutCallingTransport() async throws {
        let clock = FakeClock()
        let page = #"{"hits":[],"count":0,"page":1,"page_count":1}"#
        let transport = MockTransport(replies: Array(repeating: .init(status: 200, body: Data(page.utf8)), count: 10))
        let client = Self.offClient(transport, clock)
        for _ in 0..<10 {
            _ = try await client.search(text: "pasta", page: 1)
        }
        let thrown = await #expect(throws: LookupError.self) {
            _ = try await client.search(text: "pasta", page: 1)
        }
        #expect(thrown == .rateLimited(retryAfter: .seconds(6)))
        #expect(await transport.requests.count == 10)
    }

    @Test func barcodeCheckDigits() {
        #expect(["3017620422003", "5449000000996", "12345670", "0000000000017", "01234567890128"].allSatisfy(BarcodeValidator.isValid))
        #expect(!["3017620422004", "12345671", "1234567", "123456789012345", "30176204A2003", "", " 3017620422003"].contains(where: BarcodeValidator.isValid))
    }
}
