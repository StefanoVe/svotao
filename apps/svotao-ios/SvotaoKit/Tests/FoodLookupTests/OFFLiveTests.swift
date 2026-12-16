import Foundation
import Testing
@testable import FoodLookup

/// Runs against Open Food Facts staging. Opt-in: set `OFF_LIVE_TESTS=1`.
@Suite(
    "OFF live staging",
    .enabled(if: ProcessInfo.processInfo.environment["OFF_LIVE_TESTS"] == "1")
)
struct OFFLiveTests {
    static let client = OFFClient(
        configuration: OFFConfiguration(
            environment: .staging, appVersion: "0.1.0", contact: "https://github.com/StefanoVe/svotao"))

    @Test(arguments: ["3017620422003", "5449000000996"])
    func knownBarcodeIsFound(barcode: String) async throws {
        let product = try #require(try await Self.client.product(barcode: barcode))
        #expect(product.barcode == barcode)
        #expect(!product.name.isEmpty)
    }

    @Test func unknownBarcodeIsNotFound() async throws {
        #expect(try await Self.client.product(barcode: "0000000000017") == nil)
    }
}
