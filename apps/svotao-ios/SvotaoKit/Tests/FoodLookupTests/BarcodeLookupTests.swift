import Foundation
import NutritionCore
import Testing
@testable import FoodLookup

typealias BarcodeOutcome = (off: LookupStub, yazio: LookupStub, timeout: Duration, expected: BarcodeLookupResult)
typealias KcalConflictCase = (yazioKcal: Double, expectedConflicts: Set<NutrientKey>)
typealias KjCase = (offKcalMissing: Bool, expectedKcal: Double, expectedKj: Double?, expectedConflicts: Set<NutrientKey>)
typealias ServingsCase = (offServings: [Serving], yazioServings: [Serving], expected: [Serving])

enum LookupStub: Sendable {
    case product(RemoteProduct)
    case notFound
    case failure(LookupError)
    case slow(RemoteProduct?)
}

private func respond(_ reply: LookupStub) async throws(LookupError) -> RemoteProduct? {
    switch reply {
    case let .product(product): return product
    case .notFound: return nil
    case let .failure(error): throw error
    case let .slow(product):
        try? await Task.sleep(for: .seconds(1))
        return product
    }
}

actor StubOFF: FoodLookupClient {
    private let reply: LookupStub
    private(set) var calls = 0

    init(_ reply: LookupStub) { self.reply = reply }

    func product(barcode: String) async throws(LookupError) -> RemoteProduct? {
        calls += 1
        return try await respond(reply)
    }

    func search(text: String, page: Int) async throws(LookupError) -> RemoteSearchPage { throw .offline }
}

actor StubYazio: YazioLookup {
    private let reply: LookupStub
    private(set) var calls = 0

    init(_ reply: LookupStub) { self.reply = reply }

    func product(barcode: String) async throws(LookupError) -> RemoteProduct? {
        calls += 1
        return try await respond(reply)
    }

    func search(text: String) async throws(LookupError) -> [SearchCandidate] { throw .offline }

    func product(id: String) async throws(LookupError) -> RemoteProduct { throw .offline }
}

let barcodeFixture = "8000500310427"

func barcodeProduct(source: ProductSource, name: String = "Yogurt", kcal: Double = 100, kj: Double? = nil, fat: Double = 4,
    carbs: Double = 10, protein: Double = 5, sugars: Double? = nil, missing: Set<NutrientKey> = [],
    servings: [Serving] = [], barcode: String = barcodeFixture, brand: String? = "Brand"
) -> RemoteProduct {
    RemoteProduct(barcode: barcode, name: name, brand: brand, quantity: nil, servingSize: nil, servingGrams: nil,
        basis: .per100g, nutrients: Nutrients(kcal: kcal, kj: kj, fat: fat, carbs: carbs, sugars: sugars, protein: protein),
        missingFields: missing, source: source,
        sourceProductId: source == .openFoodFacts ? barcodeFixture : "yazio-id", servings: servings)
}

private func mergedBarcode(_ off: RemoteProduct, _ yazio: RemoteProduct) async -> RemoteProduct? {
    guard case let .found(product) = await BarcodeLookup(off: StubOFF(.product(off)), yazio: StubYazio(.product(yazio))
    ).lookup(barcodeFixture) else { return nil }
    return product
}

@Suite("Barcode lookup: behaviour")
struct BarcodeLookupBehaviourTests {
    static let defaultTimeout: Duration = .seconds(5)
    static let shortTimeout: Duration = .milliseconds(50)
    static let offYogurt = barcodeProduct(source: .openFoodFacts)
    static let yazioYogurt = barcodeProduct(source: .yazio)
    static let porzione = Serving(label: "porzione", grams: 125)
    static let vasetto = Serving(label: "vasetto", grams: 150)

    static let outcomeCases: [Row<BarcodeOutcome>] = [
        .init("OFF found and YAZIO not found returns OFF", (.product(offYogurt), .notFound, defaultTimeout, .found(offYogurt))),
        .init("OFF found and YAZIO failed returns OFF", (.product(offYogurt), .failure(.offline), defaultTimeout, .found(offYogurt))),
        .init("OFF not found and YAZIO found returns YAZIO", (.notFound, .product(yazioYogurt), defaultTimeout, .found(yazioYogurt))),
        .init("OFF failed and YAZIO found returns YAZIO", (.failure(.server(503)), .product(yazioYogurt), defaultTimeout, .found(yazioYogurt))),
        .init("both not found is not found", (.notFound, .notFound, defaultTimeout, .notFound)),
        .init("both failed is failed", (.failure(.offline), .failure(.timeout), defaultTimeout, .failed)),
        .init("OFF not found and YAZIO failed is failed", (.notFound, .failure(.offline), defaultTimeout, .failed)),
        .init("OFF failed and YAZIO not found is failed", (.failure(.offline), .notFound, defaultTimeout, .failed)),
        .init("OFF invalid barcode counts as not found", (.failure(.invalidBarcode), .notFound, defaultTimeout, .notFound)),
        .init("slow OFF counts as failed after timeout", (.slow(offYogurt), .product(yazioYogurt), shortTimeout, .found(yazioYogurt))),
        .init("slow YAZIO counts as failed after timeout", (.product(offYogurt), .slow(yazioYogurt), shortTimeout, .found(offYogurt))),
        .init("slow on both sides is failed after timeout", (.slow(nil), .slow(nil), shortTimeout, .failed)),
    ]

    static let kcalConflictCases: [Row<KcalConflictCase>] = [
        .init("kcal within 5 percent is not a conflict", (104, [])),
        .init("kcal at the 5 percent edge is not a conflict", (105.2, [])),
        .init("kcal 30 percent apart is a conflict", (130, [.kcal])),
    ]

    static let kjCases: [Row<KjCase>] = [
        .init("kj is not mixed from YAZIO when kcal stays from OFF", (false, 100, nil, [.kcal])),
        .init("kj comes from YAZIO when kcal is filled from YAZIO", (true, 130, 543.92, [])),
    ]

    static let servingsCases: [Row<ServingsCase>] = [
        .init("servings come from YAZIO when OFF has none", ([], [porzione], [porzione])),
        .init("servings stay from OFF when OFF has some", ([vasetto], [porzione], [vasetto])),
    ]

    @Test(arguments: outcomeCases)
    func outcomeMatrix(_ testCase: Row<BarcodeOutcome>) async {
        let lookup = BarcodeLookup(off: StubOFF(testCase.value.off), yazio: StubYazio(testCase.value.yazio), timeout: testCase.value.timeout)
        #expect(await lookup.lookup(barcodeFixture) == testCase.value.expected)
    }

    @Test func offAndYazioFoundMergesWithOffValues() async {
        let off = barcodeProduct(source: .openFoodFacts, name: "OFF name", kcal: 100)
        let yazio = barcodeProduct(source: .yazio, name: "YAZIO name", kcal: 101)
        let lookup = BarcodeLookup(off: StubOFF(.product(off)), yazio: StubYazio(.product(yazio)))
        guard case let .found(merged) = await lookup.lookup(barcodeFixture) else {
            Issue.record("expected a merged product")
            return
        }
        #expect(merged.name == "OFF name")
        #expect(merged.nutrients.kcal == 100)
        #expect(merged.source == .openFoodFacts)
        #expect(merged.secondarySource == .yazio)
        #expect(merged.conflicts.isEmpty)
    }

    @Test func mergeFillsMissingOffFieldAndListsKcalConflict() async throws {
        let off = barcodeProduct(source: .openFoodFacts, kcal: 100, fat: 0, missing: [.fat])
        let yazio = barcodeProduct(source: .yazio, kcal: 130, fat: 12, sugars: 3)
        let merged = try #require(await mergedBarcode(off, yazio))
        #expect(merged.nutrients.fat == 12)
        #expect(merged.missingFields.isEmpty)
        #expect(merged.nutrients.sugars == 3)
        #expect(merged.nutrients.kcal == 100)
        #expect(merged.conflicts == [.kcal])
    }

    @Test(arguments: kcalConflictCases)
    func kcalConflictIsRelativeToTheLargerValue(_ testCase: Row<KcalConflictCase>) async throws {
        let merged = try #require(await mergedBarcode(
            barcodeProduct(source: .openFoodFacts, kcal: 100), barcodeProduct(source: .yazio, kcal: testCase.value.yazioKcal)))
        #expect(merged.conflicts == testCase.value.expectedConflicts)
    }

    @Test(arguments: kjCases)
    func kjFollowsTheKcalSource(_ testCase: Row<KjCase>) async throws {
        let off = barcodeProduct(source: .openFoodFacts, kcal: testCase.value.offKcalMissing ? 0 : 100,
            missing: testCase.value.offKcalMissing ? [.kcal] : [], brand: nil)
        let yazio = barcodeProduct(source: .yazio, kcal: 130, kj: 543.92, barcode: "", brand: nil)
        let merged = try #require(await mergedBarcode(off, yazio))
        #expect(merged.nutrients.kcal == testCase.value.expectedKcal)
        #expect(merged.nutrients.kj == testCase.value.expectedKj)
        #expect(merged.conflicts == testCase.value.expectedConflicts)
        #expect(merged.missingFields.isEmpty)
    }

    @Test(arguments: servingsCases)
    func servingsComeFromOffUnlessOffHasNone(_ testCase: Row<ServingsCase>) async throws {
        let merged = try #require(await mergedBarcode(barcodeProduct(source: .openFoodFacts, servings: testCase.value.offServings),
            barcodeProduct(source: .yazio, servings: testCase.value.yazioServings)))
        #expect(merged.servings == testCase.value.expected)
    }

    @Test func disabledYazioIsNeverQueriedAndOffAloneAnswers() async {
        let off = barcodeProduct(source: .openFoodFacts)
        let offStub = StubOFF(.product(off))
        let result = await BarcodeLookup(off: offStub, yazio: nil).lookup(barcodeFixture)
        #expect(result == .found(off))
        #expect(await offStub.calls == 1)
        #expect(await BarcodeLookup(off: StubOFF(.notFound), yazio: nil).lookup(barcodeFixture) == .notFound)
    }
}
