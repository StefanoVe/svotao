#if DEBUG
import Foundation
import FoodLookup
import MealAssistant
import NutritionCore
import Observation
import SwiftData
import SwiftUI

struct AssistantUITestScenario: Decodable {
    struct BridgeStep: Decodable {
        let status: Int?
        let text: String?
        let isError: Bool?
        let error: String?
    }

    struct Sources: Decodable {
        let library: SourceScript
        let yazio: SourceScript
        let openFoodFacts: SourceScript
    }

    let bridge: [BridgeStep]
    let sources: Sources
    let barcodeProduct: BarcodeProductFixture?
}

struct BarcodeProductFixture: Decodable, Sendable {
    let barcode: String
    let name: String
    let brand: String?
    let kcal: Double
    let protein: Double
    let carbs: Double
    let fat: Double

    var remoteProduct: RemoteProduct {
        RemoteProduct(
            barcode: barcode, name: name, brand: brand, quantity: nil, servingSize: nil, servingGrams: nil,
            basis: .per100g, nutrients: Nutrients(kcal: kcal, fat: fat, carbs: carbs, protein: protein),
            missingFields: [])
    }
}

struct ScriptedFoodLookup: FoodLookupClient {
    let scripted: RemoteProduct

    func product(barcode: String) async throws(LookupError) -> RemoteProduct? {
        barcode == scripted.barcode ? scripted : nil
    }

    func search(text: String, page: Int) async throws(LookupError) -> RemoteSearchPage {
        throw LookupError.offline
    }
}

struct CandidateFixture: Decodable, Sendable {
    let name: String
    let brand: String?
    let productId: String
    let kcal: Double
    let protein: Double
    let carbs: Double
    let fat: Double
    let matches: [String]?

    func answers(_ query: String) -> Bool {
        guard let matches else { return true }
        return matches.contains { query.localizedCaseInsensitiveContains($0) }
    }

    func candidate(provider: ProviderID) -> SearchCandidate {
        SearchCandidate(
            provider: provider, name: name, brand: brand, productId: productId, basis: .per100g,
            nutrients: Nutrients(kcal: kcal, fat: fat, carbs: carbs, protein: protein))
    }
}

enum SourceScript: Decodable, Sendable {
    case candidates([CandidateFixture])
    case failed

    init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        if let candidates = try? container.decode([CandidateFixture].self) {
            self = .candidates(candidates)
            return
        }
        let marker = try container.decode(FailureMarker.self)
        guard marker.failed else {
            throw DecodingError.dataCorruptedError(
                in: container, debugDescription: "a source must be a candidate list or {\"failed\": true}")
        }
        self = .failed
    }

    private struct FailureMarker: Decodable {
        let failed: Bool
    }
}

@MainActor @Observable
final class AssistantUITestRecorder {
    private(set) var callCount = 0

    func recordCall() {
        callCount += 1
    }
}

actor ScriptedBridgeTransport: BridgeTransport {
    private var steps: [AssistantUITestScenario.BridgeStep]
    private let recorder: AssistantUITestRecorder

    init(steps: [AssistantUITestScenario.BridgeStep], recorder: AssistantUITestRecorder) {
        self.steps = steps
        self.recorder = recorder
    }

    func send(_ request: URLRequest) async throws -> BridgeHTTPResponse {
        await recorder.recordCall()
        guard !steps.isEmpty else {
            return BridgeHTTPResponse(statusCode: 500, headers: [:], body: Data())
        }
        let step = steps.removeFirst()
        if step.error == "timeout" {
            throw URLError(.timedOut)
        }
        let status = step.status ?? 200
        return BridgeHTTPResponse(statusCode: status, headers: [:], body: Self.body(for: step, status: status))
    }

    private static func body(for step: AssistantUITestScenario.BridgeStep, status: Int) -> Data {
        guard status == 200, let text = step.text else { return Data() }
        let envelope: [String: Any] = ["text": text, "is_error": step.isError ?? false]
        return (try? JSONSerialization.data(withJSONObject: envelope)) ?? Data()
    }
}

struct ScriptedSearchProvider: SearchProvider {
    let id: ProviderID
    let script: SourceScript
    let debounce: Duration = .milliseconds(50)

    func search(_ query: String, page: Int) async throws(LookupError) -> SearchPage {
        guard page == 1 else { return SearchPage(items: [], hasMore: false) }
        switch script {
        case let .candidates(fixtures):
            let items = fixtures.filter { $0.answers(query) }.map { $0.candidate(provider: id) }
            return SearchPage(items: items, hasMore: false)
        case .failed:
            throw LookupError.server(500)
        }
    }
}

struct InMemoryBridgeCredentials: BridgeCredentialSource {
    let storedPassword: String

    func password() -> String? {
        storedPassword
    }
}

struct AssistantCallCountLabel: View {
    var body: some View {
        Text("\(AssistantUITestSupport.callRecorder.callCount)")
            .font(.caption2)
            .frame(width: 1, height: 1)
            .allowsHitTesting(false)
            .accessibilityIdentifier("assistant.calls")
    }
}

extension View {
    func assistantCallCountOverlay() -> some View {
        overlay(alignment: .bottomLeading) {
            if AssistantUITestSupport.isUITesting(arguments: ProcessInfo.processInfo.arguments) {
                AssistantCallCountLabel()
            }
        }
    }
}

@MainActor
enum AssistantUITestSupport {
    static let uiTestingArgument = "-uiTesting"
    static let launchArgument = "-uiTestingAssistant"
    static let fakeAddress = "https://bridge.example"
    static let fakePassword = "fake-ui-test-password"
    static let callRecorder = AssistantUITestRecorder()

    static let cameraImageArgument = "-uiTestCameraImage"

    static func scenarioName(from arguments: [String]) -> String? {
        argumentValue(launchArgument, in: arguments)
    }

    static func isUITesting(arguments: [String]) -> Bool {
        arguments.contains(uiTestingArgument)
    }

    static func cameraPhoto(from arguments: [String] = ProcessInfo.processInfo.arguments) -> Data? {
        let name = argumentValue(cameraImageArgument, in: arguments)
            ?? argumentValue(LabelScanLaunch.imageArgument, in: arguments)
        guard let name, let url = imageURL(named: name) else { return nil }
        return try? Data(contentsOf: url)
    }

    private static func argumentValue(_ flag: String, in arguments: [String]) -> String? {
        guard let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else {
            return nil
        }
        return arguments[index + 1]
    }

    private static func imageURL(named name: String) -> URL? {
        Bundle.main.url(forResource: name, withExtension: "jpg")
            ?? Bundle.main.url(forResource: name, withExtension: "png")
    }

    static func install(scenarioName: String, into dependencies: AppDependencies, context: ModelContext) {
        let scenario = loadScenario(named: scenarioName)
        seedLibraryFoods(scenario.sources.library, in: context)
        dependencies.installUITestAssistant(
            address: fakeAddress,
            transport: ScriptedBridgeTransport(steps: scenario.bridge, recorder: callRecorder),
            credentials: InMemoryBridgeCredentials(storedPassword: fakePassword),
            searchProviders: [
                ScriptedSearchProvider(id: .library, script: scenario.sources.library),
                ScriptedSearchProvider(id: .openFoodFacts, script: scenario.sources.openFoodFacts),
                ScriptedSearchProvider(id: .yazio, script: scenario.sources.yazio),
            ],
            barcodeLookup: scenario.barcodeProduct.map { product in
                BarcodeLookup(off: ScriptedFoodLookup(scripted: product.remoteProduct), yazio: nil)
            })
    }

    private static func seedLibraryFoods(_ source: SourceScript, in context: ModelContext) {
        guard case let .candidates(fixtures) = source else { return }
        for fixture in fixtures {
            guard let id = UUID(uuidString: fixture.productId), !libraryFoodExists(id: id, in: context) else {
                continue
            }
            let food = Food(
                name: fixture.name, brand: fixture.brand,
                nutrients: Nutrients(kcal: fixture.kcal, fat: fixture.fat, carbs: fixture.carbs, protein: fixture.protein),
                source: .manual)
            food.id = id
            context.insert(food)
        }
        try? context.save()
    }

    private static func libraryFoodExists(id: UUID, in context: ModelContext) -> Bool {
        let matches = try? context.fetch(FetchDescriptor<Food>(predicate: #Predicate { $0.id == id }))
        return matches?.isEmpty == false
    }

    private static func loadScenario(named name: String) -> AssistantUITestScenario {
        let url = Bundle.main.url(
            forResource: name, withExtension: "json", subdirectory: "UITestFixtures/assistant")
            ?? Bundle.main.url(forResource: name, withExtension: "json")
        guard let url, let data = try? Data(contentsOf: url),
              let scenario = try? JSONDecoder().decode(AssistantUITestScenario.self, from: data)
        else {
            preconditionFailure("UI test scenario \(name) is missing or invalid")
        }
        return scenario
    }
}
#endif
