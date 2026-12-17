import Foundation
import NutritionCore
import Testing
@testable import FoodLookup

// MARK: - Stubs

/// What a stub provider answers for the barcode.
enum StubReply: Sendable {
    case product(RemoteProduct)
    case notFound
    case failure(LookupError)
    /// Answers only after the caller's timeout has passed.
    case slow(RemoteProduct?)
}

private func respond(_ reply: StubReply) async throws(LookupError) -> RemoteProduct? {
    switch reply {
    case let .product(product):
        return product
    case .notFound:
        return nil
    case let .failure(error):
        throw error
    case let .slow(product):
        // Cancellation ends the sleep at once, like a cancelled URLSession request.
        try? await Task.sleep(for: .seconds(1))
        return product
    }
}

actor StubOFF: FoodLookupClient {
    private let reply: StubReply
    private(set) var calls = 0

    init(_ reply: StubReply) { self.reply = reply }

    func product(barcode: String) async throws(LookupError) -> RemoteProduct? {
        calls += 1
        return try await respond(reply)
    }

    func search(text: String, page: Int) async throws(LookupError) -> RemoteSearchPage {
        throw .offline
    }
}

actor StubYazio: YazioLookup {
    private let reply: StubReply
    private(set) var calls = 0

    init(_ reply: StubReply) { self.reply = reply }

    func product(barcode: String) async throws(LookupError) -> RemoteProduct? {
        calls += 1
        return try await respond(reply)
    }

    func search(text: String) async throws(LookupError) -> [SearchCandidate] {
        throw .offline
    }

    func product(id: String) async throws(LookupError) -> RemoteProduct {
        throw .offline
    }
}

// MARK: - Fixtures

let barcodeFixture = "8000500310427"

/// A product with the four required values present unless listed in `missing`.
func barcodeProduct(
    source: ProductSource,
    name: String = "Yogurt",
    kcal: Double = 100,
    fat: Double = 4,
    carbs: Double = 10,
    protein: Double = 5,
    sugars: Double? = nil,
    missing: Set<NutrientKey> = [],
    servings: [Serving] = []
) -> RemoteProduct {
    RemoteProduct(
        barcode: barcodeFixture,
        name: name,
        brand: "Brand",
        quantity: nil,
        servingSize: nil,
        servingGrams: nil,
        basis: .per100g,
        nutrients: Nutrients(kcal: kcal, fat: fat, carbs: carbs, sugars: sugars, protein: protein),
        missingFields: missing,
        source: source,
        sourceProductId: source == .openFoodFacts ? barcodeFixture : "yazio-id",
        servings: servings)
}

// MARK: - Table

@Suite("Barcode lookup: merge table")
struct BarcodeLookupTableTests {
    static let timeout: Duration = .seconds(5)

    @Test func offFoundAndYazioFoundMergesWithOffValues() async {
        let off = barcodeProduct(source: .openFoodFacts, name: "OFF name", kcal: 100)
        let yazio = barcodeProduct(source: .yazio, name: "YAZIO name", kcal: 101)
        let lookup = BarcodeLookup(off: StubOFF(.product(off)), yazio: StubYazio(.product(yazio)))

        let result = await lookup.lookup(barcodeFixture)

        guard case let .found(merged) = result else {
            Issue.record("expected a merged product, got \(result)")
            return
        }
        #expect(merged.name == "OFF name")
        #expect(merged.nutrients.kcal == 100)
        #expect(merged.source == .openFoodFacts)
        #expect(merged.secondarySource == .yazio)
        #expect(merged.conflicts.isEmpty)
    }

    @Test func offFoundAndYazioNotFoundReturnsOffProduct() async {
        let off = barcodeProduct(source: .openFoodFacts)
        let result = await BarcodeLookup(off: StubOFF(.product(off)), yazio: StubYazio(.notFound))
            .lookup(barcodeFixture)
        #expect(result == .found(off))
    }

    @Test func offFoundAndYazioFailedReturnsOffProduct() async {
        let off = barcodeProduct(source: .openFoodFacts)
        let result = await BarcodeLookup(off: StubOFF(.product(off)), yazio: StubYazio(.failure(.offline)))
            .lookup(barcodeFixture)
        #expect(result == .found(off))
    }

    @Test func offNotFoundAndYazioFoundReturnsYazioProduct() async {
        let yazio = barcodeProduct(source: .yazio)
        let result = await BarcodeLookup(off: StubOFF(.notFound), yazio: StubYazio(.product(yazio)))
            .lookup(barcodeFixture)
        #expect(result == .found(yazio))
        guard case let .found(product) = result else { return }
        #expect(product.source == .yazio)
    }

    @Test func offFailedAndYazioFoundReturnsYazioProduct() async {
        let yazio = barcodeProduct(source: .yazio)
        let result = await BarcodeLookup(off: StubOFF(.failure(.server(503))), yazio: StubYazio(.product(yazio)))
            .lookup(barcodeFixture)
        #expect(result == .found(yazio))
    }

    @Test func bothNotFoundReturnsNotFound() async {
        let result = await BarcodeLookup(off: StubOFF(.notFound), yazio: StubYazio(.notFound))
            .lookup(barcodeFixture)
        #expect(result == .notFound)
    }

    @Test func bothFailedReturnsFailed() async {
        let result = await BarcodeLookup(off: StubOFF(.failure(.offline)), yazio: StubYazio(.failure(.timeout)))
            .lookup(barcodeFixture)
        #expect(result == .failed)
    }

    @Test func offNotFoundAndYazioFailedReturnsFailed() async {
        let result = await BarcodeLookup(off: StubOFF(.notFound), yazio: StubYazio(.failure(.offline)))
            .lookup(barcodeFixture)
        #expect(result == .failed)
    }

    @Test func offFailedAndYazioNotFoundReturnsFailed() async {
        let result = await BarcodeLookup(off: StubOFF(.failure(.offline)), yazio: StubYazio(.notFound))
            .lookup(barcodeFixture)
        #expect(result == .failed)
    }

    @Test func offInvalidBarcodeCountsAsNotFound() async {
        let result = await BarcodeLookup(
            off: StubOFF(.failure(.invalidBarcode)), yazio: StubYazio(.notFound)
        ).lookup(barcodeFixture)
        #expect(result == .notFound)
    }
}

// MARK: - Behaviour

@Suite("Barcode lookup: behaviour")
struct BarcodeLookupBehaviourTests {
    @Test func disabledYazioIsNeverQueriedAndOffAloneAnswers() async {
        // The YAZIO source is disabled by passing nil, so no YAZIO stub exists to be called.
        let off = barcodeProduct(source: .openFoodFacts)
        let offStub = StubOFF(.product(off))
        let result = await BarcodeLookup(off: offStub, yazio: nil).lookup(barcodeFixture)

        #expect(result == .found(off))
        #expect(await offStub.calls == 1)
    }

    @Test func disabledYazioWithOffNotFoundIsNotFound() async {
        let result = await BarcodeLookup(off: StubOFF(.notFound), yazio: nil).lookup(barcodeFixture)
        #expect(result == .notFound)
    }

    @Test func mergeFillsMissingOffFieldAndListsKcalConflict() async {
        // OFF has no fat and no sugars; YAZIO fills both. kcal 100 vs 130 differs by more than 5 %.
        let off = barcodeProduct(source: .openFoodFacts, kcal: 100, fat: 0, missing: [.fat])
        let yazio = barcodeProduct(source: .yazio, kcal: 130, fat: 12, sugars: 3)
        let lookup = BarcodeLookup(off: StubOFF(.product(off)), yazio: StubYazio(.product(yazio)))

        guard case let .found(merged) = await lookup.lookup(barcodeFixture) else {
            Issue.record("expected a merged product")
            return
        }
        #expect(merged.nutrients.fat == 12)
        #expect(merged.missingFields.isEmpty)
        #expect(merged.nutrients.sugars == 3)
        #expect(merged.nutrients.kcal == 100)
        #expect(merged.conflicts == [.kcal])
    }

    @Test func kcalWithinFivePercentIsNotAConflict() async {
        // 100 vs 104: difference 4 % of the larger value.
        let off = barcodeProduct(source: .openFoodFacts, kcal: 100)
        let yazio = barcodeProduct(source: .yazio, kcal: 104)
        guard case let .found(merged) = await BarcodeLookup(
            off: StubOFF(.product(off)), yazio: StubYazio(.product(yazio))
        ).lookup(barcodeFixture) else {
            Issue.record("expected a merged product")
            return
        }
        #expect(merged.conflicts.isEmpty)
    }

    @Test func kjIsNotMixedFromYazioWhenKcalStaysFromOff() async {
        // OFF has kcal but no kJ. YAZIO's kJ belongs to its own kcal (130), so it must not be copied.
        let off = barcodeProduct(source: .openFoodFacts, kcal: 100)
        let yazio = RemoteProduct(
            barcode: "", name: "Yogurt", brand: nil, quantity: nil, servingSize: nil,
            servingGrams: nil, basis: .per100g,
            nutrients: Nutrients(kcal: 130, kj: 543.92, fat: 4, carbs: 10, protein: 5),
            missingFields: [], source: .yazio, sourceProductId: "yazio-id")
        guard case let .found(merged) = await BarcodeLookup(
            off: StubOFF(.product(off)), yazio: StubYazio(.product(yazio))
        ).lookup(barcodeFixture) else {
            Issue.record("expected a merged product")
            return
        }
        #expect(merged.nutrients.kcal == 100)
        #expect(merged.nutrients.kj == nil)
        #expect(merged.conflicts == [.kcal])
    }

    @Test func kjComesFromYazioWhenKcalIsFilledFromYazio() async {
        let off = RemoteProduct(
            barcode: barcodeFixture, name: "Yogurt", brand: nil, quantity: nil, servingSize: nil,
            servingGrams: nil, basis: .per100g,
            nutrients: Nutrients(kcal: 0, fat: 4, carbs: 10, protein: 5), missingFields: [.kcal],
            source: .openFoodFacts, sourceProductId: barcodeFixture)
        let yazio = RemoteProduct(
            barcode: "", name: "Yogurt", brand: nil, quantity: nil, servingSize: nil,
            servingGrams: nil, basis: .per100g,
            nutrients: Nutrients(kcal: 130, kj: 543.92, fat: 4, carbs: 10, protein: 5),
            missingFields: [], source: .yazio, sourceProductId: "yazio-id")
        guard case let .found(merged) = await BarcodeLookup(
            off: StubOFF(.product(off)), yazio: StubYazio(.product(yazio))
        ).lookup(barcodeFixture) else {
            Issue.record("expected a merged product")
            return
        }
        #expect(merged.nutrients.kcal == 130)
        #expect(merged.nutrients.kj == 543.92)
        #expect(merged.missingFields.isEmpty)
    }

    @Test func conflictThresholdIsRelativeToTheLargerValue() async {
        // 100 vs 105.2: 5.2 is under 5 % of 105.2 (5.26), so it is not a conflict. Against OFF's 100 it would be.
        let off = barcodeProduct(source: .openFoodFacts, kcal: 100)
        let yazio = barcodeProduct(source: .yazio, kcal: 105.2)
        guard case let .found(merged) = await BarcodeLookup(
            off: StubOFF(.product(off)), yazio: StubYazio(.product(yazio))
        ).lookup(barcodeFixture) else {
            Issue.record("expected a merged product")
            return
        }
        #expect(merged.conflicts.isEmpty)
    }

    @Test func servingsComeFromYazioWhenOffHasNone() async {
        let off = barcodeProduct(source: .openFoodFacts)
        let yazio = barcodeProduct(source: .yazio, servings: [Serving(label: "porzione", grams: 125)])
        guard case let .found(merged) = await BarcodeLookup(
            off: StubOFF(.product(off)), yazio: StubYazio(.product(yazio))
        ).lookup(barcodeFixture) else {
            Issue.record("expected a merged product")
            return
        }
        #expect(merged.servings == [Serving(label: "porzione", grams: 125)])
    }

    @Test func servingsStayFromOffWhenOffHasSome() async {
        let off = barcodeProduct(source: .openFoodFacts, servings: [Serving(label: "vasetto", grams: 150)])
        let yazio = barcodeProduct(source: .yazio, servings: [Serving(label: "porzione", grams: 125)])
        guard case let .found(merged) = await BarcodeLookup(
            off: StubOFF(.product(off)), yazio: StubYazio(.product(yazio))
        ).lookup(barcodeFixture) else {
            Issue.record("expected a merged product")
            return
        }
        #expect(merged.servings == [Serving(label: "vasetto", grams: 150)])
    }

    @Test func slowOffCountsAsFailedAfterTimeout() async {
        let yazio = barcodeProduct(source: .yazio)
        let result = await BarcodeLookup(
            off: StubOFF(.slow(barcodeProduct(source: .openFoodFacts))),
            yazio: StubYazio(.product(yazio)),
            timeout: .milliseconds(50)
        ).lookup(barcodeFixture)
        #expect(result == .found(yazio))
    }

    @Test func slowYazioCountsAsFailedAfterTimeout() async {
        let off = barcodeProduct(source: .openFoodFacts)
        let result = await BarcodeLookup(
            off: StubOFF(.product(off)),
            yazio: StubYazio(.slow(barcodeProduct(source: .yazio))),
            timeout: .milliseconds(50)
        ).lookup(barcodeFixture)
        #expect(result == .found(off))
    }

    @Test func slowBothSidesFailedAfterTimeout() async {
        let result = await BarcodeLookup(
            off: StubOFF(.slow(nil)),
            yazio: StubYazio(.slow(nil)),
            timeout: .milliseconds(50)
        ).lookup(barcodeFixture)
        #expect(result == .failed)
    }
}
