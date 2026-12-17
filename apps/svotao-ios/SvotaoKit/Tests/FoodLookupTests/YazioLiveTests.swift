import Foundation
import Testing
@testable import FoodLookup

/// Runs against the real YAZIO API. Opt-in: set `YAZIO_LIVE_TESTS=1`.
@Suite(
    "YAZIO live",
    .enabled(if: ProcessInfo.processInfo.environment["YAZIO_LIVE_TESTS"] == "1")
)
struct YazioLiveTests {
    static let client = YazioClient(appVersion: "0.1.0", locale: Locale(identifier: "it_IT"))

    @Test func textSearchForNutellaReturnsCandidates() async throws {
        let results = try await Self.client.search(text: "nutella")
        #expect(!results.isEmpty)
    }

    @Test func barcodeOfNutellaReturnsProduct() async throws {
        let product = try #require(try await Self.client.product(barcode: "3017620422003"))
        #expect(product.barcode == "3017620422003")
    }
}
