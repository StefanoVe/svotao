import Foundation
import Synchronization
import Testing
@testable import FoodLookup

/// A clock the test moves by hand.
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
    @Test func allowsCapacityThenReportsRetryAfter() async {
        let clock = FakeClock()
        let bucket = TokenBucket(capacity: 15, refillPer: .seconds(60), now: { clock.now })

        for _ in 0..<15 {
            #expect(await bucket.take() == nil)
        }
        let retryAfter = await bucket.take()
        // One token comes back every 4 s (15 per minute).
        #expect(retryAfter == .seconds(4))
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

    @Test func searchBucketRejectsEleventhRequest() async {
        let clock = FakeClock()
        let bucket = TokenBucket(capacity: 10, refillPer: .seconds(60), now: { clock.now })
        for _ in 0..<10 {
            #expect(await bucket.take() == nil)
        }
        #expect(await bucket.take() == .seconds(6))
    }

    @Test func clientRejectsSixteenthProductRequestWithoutCallingTransport() async throws {
        let clock = FakeClock()
        let transport = MockTransport(replies: Array(repeating: .init(status: 404, body: Data()), count: 15))
        let client = OFFClient(
            configuration: OFFConfiguration(environment: .production, appVersion: "0.1.0", contact: "test"),
            transport: transport,
            productBucket: TokenBucket(capacity: 15, refillPer: .seconds(60), now: { clock.now }),
            searchBucket: TokenBucket(capacity: 10, refillPer: .seconds(60), now: { clock.now }))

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
        let client = OFFClient(
            configuration: OFFConfiguration(environment: .production, appVersion: "0.1.0", contact: "test"),
            transport: transport,
            productBucket: TokenBucket(capacity: 15, refillPer: .seconds(60), now: { clock.now }),
            searchBucket: TokenBucket(capacity: 10, refillPer: .seconds(60), now: { clock.now }))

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
        // Valid: EAN-13, EAN-8, GTIN-14 and the zero-padded test code.
        #expect(BarcodeValidator.isValid("3017620422003"))
        #expect(BarcodeValidator.isValid("5449000000996"))
        #expect(BarcodeValidator.isValid("12345670"))
        #expect(BarcodeValidator.isValid("0000000000017"))
        #expect(BarcodeValidator.isValid("01234567890128"))

        // Invalid check digit.
        #expect(!BarcodeValidator.isValid("3017620422004"))
        #expect(!BarcodeValidator.isValid("12345671"))
        // Wrong shape.
        #expect(!BarcodeValidator.isValid("1234567"))
        #expect(!BarcodeValidator.isValid("123456789012345"))
        #expect(!BarcodeValidator.isValid("30176204A2003"))
        #expect(!BarcodeValidator.isValid(""))
        #expect(!BarcodeValidator.isValid(" 3017620422003"))
    }
}
