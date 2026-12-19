import FoodLookup
import Foundation
import MealAssistant
import NutritionCore
import Testing

struct StubSearchProvider: SearchProvider {
    let id: ProviderID
    let debounce: Duration = .zero
    let items: [SearchCandidate]
    var failsFor: String? = nil

    func search(_ query: String, page: Int) async throws(LookupError) -> SearchPage {
        let folded = SearchText.fold(query)
        if let failsFor, folded.contains(SearchText.fold(failsFor)) { throw .offline }
        return SearchPage(items: items.filter { SearchText.fold($0.name).contains(folded) })
    }
}

enum EngineFixture {
    static let calendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "UTC") ?? .gmt
        return calendar
    }()
    static let now = Date(timeIntervalSince1970: 1_797_595_200)
    static let diaryDay = now.addingTimeInterval(-2 * 86_400)
}

func engineCandidate(_ name: String, _ provider: ProviderID, kcal: Double = 200, servings: [Serving] = []) -> SearchCandidate {
    SearchCandidate(
        provider: provider, name: name, productId: name.lowercased().replacingOccurrences(of: " ", with: "-"),
        basis: .per100g, nutrients: Nutrients(kcal: kcal, fat: 5, carbs: 20, protein: 10), servings: servings)
}

let engineTestPhoto = EncodedPhoto(jpeg: Data([0xFF, 0xD8, 0xFF, 0xE0]) + Data(repeating: 0, count: 4_092))

func describeAnswer(_ kind: String, barcode: String? = nil, foods: [[String: Any]] = []) -> [String: Any] {
    ["kind": foods.isEmpty ? "none" : "foods", "photoKind": kind, "barcode": barcode.map { $0 as Any } ?? NSNull(), "foods": foods]
}

func describedEntry(_ name: String, query: String? = nil, description: String) -> [String: Any] {
    var entry = foodEntry(name, query: query, unit: "serving", grams: 320)
    entry["description"] = description
    return entry
}

func chatResponseBody(text: String, isError: Bool = false) -> Data {
    (try? JSONSerialization.data(withJSONObject: ["text": text, "is_error": isError])) ?? Data()
}

func chatResponseBody(answer: [String: Any], isError: Bool = false) -> Data {
    let data = (try? JSONSerialization.data(withJSONObject: answer, options: [.sortedKeys])) ?? Data()
    return chatResponseBody(text: String(decoding: data, as: UTF8.self), isError: isError)
}

func foodAnswer(_ foods: [[String: Any]]) -> [String: Any] { ["kind": "foods", "foods": foods] }

func noFoodAnswer() -> [String: Any] { ["kind": "none", "foods": []] }

func foodEntry(
    _ name: String, query: String? = nil, unit: String = "g", grams: Double = 100, meal: String? = nil,
    day: [String: Any] = ["kind": "none"], portionAssumed: Bool = true
) -> [String: Any] {
    [
        "displayName": name, "query": query ?? name.lowercased(), "altQueries": [String](),
        "quantity": unit == "g" ? grams : 1, "unit": unit, "grams": grams, "portionAssumed": portionAssumed,
        "meal": meal.map { $0 as Any } ?? NSNull(), "day": day,
    ]
}

func estimateAnswer(name: String = "Pasta al pomodoro", kcal: Double = 155) -> [String: Any] {
    ["name": name, "basis": "per100g", "per100": ["kcal": kcal, "protein": 5.2, "carbs": 28, "fat": 2.6], "portionGrams": 320]
}

func chooseAnswer(_ choices: [(index: Int, candidate: String?, alternatives: [String])]) -> [String: Any] {
    ["choices": choices.map { choice -> [String: Any] in
        ["foodIndex": choice.index, "candidateId": choice.candidate.map { $0 as Any } ?? NSNull(), "alternativeIds": choice.alternatives]
    }]
}

func unstatedServingEntry(_ name: String, query: String? = nil, quantity: Double) -> [String: Any] {
    var entry = foodEntry(name, query: query, unit: "serving")
    entry["quantity"] = quantity
    entry["grams"] = NSNull()
    return entry
}

func unstatedPieceEntry(_ name: String, quantity: Double = 1, query: String? = nil) -> [String: Any] {
    var entry = foodEntry(name, query: query, unit: "piece")
    entry["quantity"] = quantity
    entry["grams"] = NSNull()
    return entry
}

@MainActor
func drive(_ clock: TestClock, until task: Task<Void, Never>) async {
    let ticker = Task.detached {
        while !Task.isCancelled {
            for _ in 0..<2_000 { await Task.yield() }
            if clock.pendingSleepCount > 0 { clock.advance(by: .seconds(1)) }
        }
    }
    await task.value
    ticker.cancel()
}

@MainActor
struct EngineHarness {
    final class EngineLog {
        var clients = 0
        var stages: [RequestStage] = []
    }

    let clock: TestClock
    let transport: StubBridgeTransport
    let engine: AssistantEngine<TestClock>
    let log: EngineLog

    init(
        availability: AssistantAvailability = .available, library: [SearchCandidate] = [], openFoodFacts: [SearchCandidate] = [],
        yazio: [SearchCandidate] = [], openFoodFactsFailsFor: String? = nil, disabled: Set<ProviderID> = [], spend: Duration = .zero
    ) {
        let rig = BridgeRig()
        let log = EngineLog()
        let search = OneShotSearch(
            providers: [
                StubSearchProvider(id: .library, items: library), StubSearchProvider(id: .yazio, items: yazio),
                StubSearchProvider(id: .openFoodFacts, items: openFoodFacts, failsFor: openFoodFactsFailsFor),
            ],
            disabled: disabled, timeout: .seconds(5), clock: rig.clock)
        let engine = AssistantEngine(
            availability: availability,
            makeClient: {
                log.clients += 1
                return rig.client(spend: spend)
            },
            search: search, clock: rig.clock, calendar: EngineFixture.calendar, now: { EngineFixture.now })
        engine.stageObserver = { log.stages.append($0) }
        (clock, transport, self.engine, self.log) = (rig.clock, rig.transport, engine, log)
    }

    func script(_ step: StubBridgeTransport.Step) async { await transport.enqueue(step, forPath: "/chat") }

    func say(_ answers: [String: Any]..., delay: Duration = .zero) async {
        for answer in answers { await script(.respond(status: 200, body: chatResponseBody(answer: answer), delay: delay)) }
    }

    func say(text: String, delay: Duration = .zero) async { await script(.respond(status: 200, body: chatResponseBody(text: text), delay: delay)) }

    func run(_ text: String, meal: MealSlot = .dinner) -> Task<Void, Never> { engine.start(text: text, diaryDay: EngineFixture.diaryDay, screenMeal: meal) }

    func process(_ text: String, meal: MealSlot = .dinner) async { await drive(clock, until: run(text, meal: meal)) }

    func processPhoto(note: String? = nil) async {
        await drive(clock, until: engine.start(photo: engineTestPhoto, note: note, diaryDay: EngineFixture.diaryDay, screenMeal: .dinner))
    }

    func bodyJSON(_ index: Int) async throws -> [String: Any] {
        let body = try #require(await transport.requests[index].httpBody)
        return try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
    }

    func promptJSON(_ index: Int) async throws -> [String: Any] {
        let prompt = try #require(try await bodyJSON(index)["prompt"] as? String)
        return try #require(try JSONSerialization.jsonObject(with: Data(prompt.utf8)) as? [String: Any])
    }

    var failure: AssistantFailure? { engine.request?.failure }
}

typealias EngineOutcomeInput = (photo: Bool, library: String, steps: [StubBridgeTransport.Step], failure: AssistantFailure?, calls: Int?, stage: RequestStage? )
typealias PhotoRouteInput = (steps: [StubBridgeTransport.Step], note: String?, route: PhotoRoute, followUpText: String?)
typealias AlternativeInput = (search: Bool, afterProposal: [StubBridgeTransport.Step], pickId: String, portion: RequestedPortion?, fallback: PortionFallback?)
typealias EstimateRouteInput = (
    disabled: Set<ProviderID>, openFoodFactsFails: Bool, state: FoodCardState, automatic: Bool?, sources: Set<ProviderID>?, calls: Int )
typealias PortionOutcomeInput = (
    setup: PortionSetup, steps: [StubBridgeTransport.Step], portions: [RequestedPortion?], reasons: [String?], fallbacks: [PortionFallback?], calls: Int )

enum PortionSetup: Sendable {
    case kebab, kebabPair, kebabAndBeer, biscotteSlices, oddBiscotte, crackers, pastaStated, sofioStated, riceStated, milkStated
}

private func replyStep(_ answer: [String: Any], isError: Bool = false, delay: Duration = .zero) -> StubBridgeTransport.Step {
    .respond(status: 200, body: chatResponseBody(answer: answer, isError: isError), delay: delay)
}

private func textReplyStep(_ text: String, delay: Duration = .zero) -> StubBridgeTransport.Step {
    .respond(status: 200, body: chatResponseBody(text: text), delay: delay)
}

private func portionsStep(_ entries: [PortionEntry]) -> StubBridgeTransport.Step { replyStep(portionsAnswer(entries)) }

private func fixtureText(_ name: String) -> String { String(decoding: try! loadAssistantFixture(named: name), as: UTF8.self) }

private func portionSetup(_ setup: PortionSetup) -> [String: Any] {
    let setups = try! JSONSerialization.jsonObject(with: loadAssistantFixture(named: "portion-setups")) as! [String: [String: Any]]
    return setups["\(setup)"]!
}

private func portionSetupEntries(_ setup: PortionSetup) -> [[String: Any]] { portionSetup(setup)["entries"] as! [[String: Any]] }

private func portionSetupText(_ setup: PortionSetup) -> String { portionSetup(setup)["text"] as! String }

private func portionSetupLibrary(_ setup: PortionSetup) -> [SearchCandidate] {
    let milk = SearchCandidate(
        provider: .library, name: "Latte Demo", productId: "latte-demo", basis: .per100ml,
        nutrients: Nutrients(kcal: 46, fat: 1.6, carbs: 4.8, protein: 3.4), servings: [Serving(label: "bicchiere", grams: 200)])
    switch setup {
    case .kebab, .kebabPair: return [engineCandidate("Panino kebab", .library)]
    case .kebabAndBeer: return [engineCandidate("Panino kebab", .library), engineCandidate("Birra Demo", .library)]
    case .biscotteSlices: return [engineCandidate("Fette biscottate", .library, servings: [Serving(label: "fetta", grams: 7)])]
    case .oddBiscotte: return [engineCandidate("Fette biscottate", .library, servings: [Serving(label: "goccia", grams: 1)])]
    case .crackers:
        return [engineCandidate("Cracker Demo", .library, servings: [Serving(label: "fetta", grams: 7), Serving(label: "pezzo grande", grams: 20)])]
    case .pastaStated: return [engineCandidate("Pasta di grano", .library)]
    case .sofioStated: return [engineCandidate("Soffio Pistacchio", .library)]
    case .riceStated: return [engineCandidate("Riso Demo", .library, servings: [Serving(label: "porzione", grams: 90)])]
    case .milkStated: return [milk]
    }
}

private let pastaDescription = "Piatto di pasta al pomodoro."
private let noBody = Data()
private let emptyBridgeError = chatResponseBody(text: "", isError: true)
private let kebab = engineCandidate("Panino kebab", .library)
private let biscotti = engineCandidate("Biscotti Demo", .openFoodFacts)
private let biscottiCrema = engineCandidate("Biscotti Demo Crema", .openFoodFacts)
private let sofioNames = ["Soffio Pistacchio", "Soffio Nocciola", "Soffio Cacao", "Soffio Vaniglia", "Soffio Lime"]
private func pastaEntry() -> [String: Any] { foodEntry("Pasta al pomodoro", unit: "serving", grams: 320) }
private let kebabPiece = answerPortion(0, 1, "piece", 300, reason: "un panino kebab medio")
private let kebabEstimate = "un panino kebab medio, circa 300 g"
private func pastaPhotoAnswer() -> [String: Any] { describeAnswer("food", foods: [describedEntry("Pasta al pomodoro", description: pastaDescription)]) }

private func servedBiscotteEntry() -> [String: Any] { unstatedServingEntry("Biscotte", query: "biscotte", quantity: 2) }

private let engineOutcomeRows: [Row<EngineOutcomeInput>] = [
    Row("claude answers no food", (false, "Soffio Pistacchio", [replyStep(noFoodAnswer())], .noFood, 1, .failed(.noFood))),
    Row("unauthorized bridge", (false, "Soffio Pistacchio", [.respond(status: 401, body: noBody)], .unauthorized, 1, nil)),
    Row("bridge server error", (false, "Soffio Pistacchio", [.respond(status: 500, body: noBody)], .failed, 1, nil)),
    Row("bridge unreachable", (false, "Soffio Pistacchio", [.fail(.cannotConnectToHost)], .unreachable, 1, nil)),
    Row("bridge reports is_error", (false, "Soffio Pistacchio", [replyStep(foodAnswer([foodEntry("Soffio Pistacchio")]), isError: true)], .failed, 1, nil)),
    Row(
        "invalid answer is retried once and then accepted",
        (false, "Soffio Pistacchio",
            [textReplyStep("Sure, here is the answer."), replyStep(foodAnswer([foodEntry("Soffio Pistacchio")]))], nil, 2, .proposals)),
    Row(
        "invalid twice fails without a third call",
        (false, "Soffio Pistacchio", [textReplyStep("Sure, here is the answer."), textReplyStep("{\"kind\": \"foods\"")], .failed, 2, nil)),
    Row(
        "text timeout is never retried",
        (false, "Soffio Pistacchio", [replyStep(foodAnswer([foodEntry("Soffio Pistacchio")]), delay: .seconds(25))], .unreachable, 1, nil)),
    Row("describe answer within thirty seconds", (true, "Pasta al pomodoro", [replyStep(pastaPhotoAnswer(), delay: .seconds(25))], nil, nil, .proposals)),
    Row(
        "describe answer past thirty seconds is not retried",
        (true, "Pasta al pomodoro", [replyStep(pastaPhotoAnswer(), delay: .seconds(31))], .unreachable, 1, nil)),
    Row(
        "invalid describe answer is retried once and then fails",
        (true, "Pasta al pomodoro",
            [textReplyStep(fixtureText("describe-invalid-kind")), textReplyStep(fixtureText("describe-invalid-kind"))], .failed, 2, nil)),
    Row("food photo with no foods is nothing recognised", (true, "Soffio Pistacchio", [replyStep(describeAnswer("food"))], .noFood, 1, nil)),
]

private let photoRouteRows: [Row<PhotoRouteInput>] = [
    Row("barcode with readable digits", ([replyStep(describeAnswer("barcode", barcode: "8000500310427"))], nil, .barcode(digits: "8000500310427"), nil)),
    Row("barcode without readable digits", ([replyStep(describeAnswer("barcode"))], nil, .barcode(digits: nil), nil)),
    Row("nutrition table switches to the label route", ([replyStep(describeAnswer("nutritionTable"))], nil, .nutritionTable, "ciao")),
    Row(
        "nutrition table after a barcode miss carries its digits as note",
        ([replyStep(describeAnswer("nutritionTable"))], "8000500310427", .nutritionTable, nil)),
]

private let alternativeRows: [Row<AlternativeInput>] = [
    Row(
        "picking an alternative decides the portion once for the new record",
        (false, [portionsStep([answerPortion(0, 2, "serving", 20, reason: "due fette da 10 g", served: "fetta", assumed: false)])], "library:biscotte-beta",
            RequestedPortion(quantity: 2, unit: .serving, grams: 20, portionAssumed: false, servingLabel: "fetta"), nil)),
    Row(
        "a searched alternative goes through the same portion decision",
        (true, [replyStep(["query": "biscotte gamma", "altQueries": []]), portionsStep([answerPortion(0, 2, "serving", 300, reason: "due porzioni medie")])],
            "library:biscotte-gamma", RequestedPortion(quantity: 2, unit: .serving, grams: 300, portionAssumed: true), nil)),
    Row(
        "invalid decision answer twice leaves the portion to set",
        (false, [textReplyStep("Sure, a biscotta is about 7 g."), textReplyStep("{\"kind\": \"portions\"")], "library:biscotte-beta", nil, .invalidAnswer)),
    Row("bridge failure leaves the portion to set", (false, [.respond(status: 500, body: noBody)], "library:biscotte-beta", nil, .bridgeUnavailable)),
]

private let estimateRouteRows: [Row<EstimateRouteInput>] = [
    Row("every source answered empty estimates automatically", ([], false, .estimate, true, [.library, .yazio, .openFoodFacts], 2)),
    Row("disabled yazio is never named as asked", ([.yazio], false, .estimate, true, [.library, .openFoodFacts], 2)),
    Row("a failed source gives the error state without an automatic estimate", ([], true, .error, nil, nil, 1)),
]

private let portionOutcomeRows: [Row<PortionOutcomeInput>] = [
    Row(
        "claude decides a piece of kebab",
        (.kebab, [portionsStep([answerPortion(0, 1, "piece", 300, reason: kebabEstimate)])],
            [RequestedPortion(quantity: 1, unit: .piece, grams: 300, portionAssumed: true)], [kebabEstimate], [nil], 1)),
    Row(
        "two pieces keep the answered total",
        (.kebabPair, [portionsStep([answerPortion(0, 2, "piece", 600, reason: "due panini kebab, circa 600 g")])],
            [RequestedPortion(quantity: 2, unit: .piece, grams: 600, portionAssumed: true)], ["due panini kebab, circa 600 g"], [nil], 1)),
    Row(
        "two foods share one portions call",
        (.kebabAndBeer, [portionsStep([kebabPiece, answerPortion(1, 1, "piece", 330, reason: "una lattina da 330 ml")])],
            [RequestedPortion(quantity: 1, unit: .piece, grams: 300, portionAssumed: true),
                RequestedPortion(quantity: 1, unit: .piece, grams: 330, portionAssumed: true)],
            ["un panino kebab medio", "una lattina da 330 ml"], [nil, nil], 1)),
    Row(
        "invalid portions answer is retried once and then accepted",
        (.kebab, [textReplyStep("Sure, a kebab is about 300 g."), portionsStep([kebabPiece])],
            [RequestedPortion(quantity: 1, unit: .piece, grams: 300, portionAssumed: true)], ["un panino kebab medio"], [nil], 2)),
    Row(
        "invalid portions answer twice leaves every food to set",
        (.kebabAndBeer, [textReplyStep("Sure, a kebab is about 300 g."), textReplyStep("{\"kind\": \"portions\"")], [nil, nil], [nil, nil],
            [.invalidAnswer, .invalidAnswer], 2)),
    Row("portions bridge 401 leaves the portion to set", (.kebab, [.respond(status: 401, body: noBody)], [nil], [nil], [.bridgeUnavailable], 1)),
    Row("portions bridge 500 leaves the portion to set", (.kebab, [.respond(status: 500, body: noBody)], [nil], [nil], [.bridgeUnavailable], 1)),
    Row("portions bridge unreachable leaves the portion to set", (.kebab, [.fail(.cannotConnectToHost)], [nil], [nil], [.bridgeUnavailable], 1)),
    Row("portions bridge is_error leaves the portion to set", (.kebab, [.respond(status: 200, body: emptyBridgeError)], [nil], [nil], [.bridgeUnavailable], 1)),
    Row(
        "served slices use the record weight not Claude's grams",
        (.biscotteSlices, [portionsStep([answerPortion(0, 2, "serving", 15, reason: "due fette da 7 g", served: "fetta", assumed: false)])],
            [RequestedPortion(quantity: 2, unit: .serving, grams: 14, portionAssumed: false, servingLabel: "fetta")], ["due fette da 7 g"], [nil], 1)),
    Row(
        "the serving Claude names is used when the record has several",
        (.crackers, [portionsStep([answerPortion(0, 1, "serving", 20, reason: "un pezzo grande", served: "Pezzo grande", assumed: false)])],
            [RequestedPortion(quantity: 1, unit: .serving, grams: 20, portionAssumed: false, servingLabel: "pezzo grande")], ["un pezzo grande"], [nil], 1)),
    Row(
        "an odd serving is ignored and leaves an assumed portion",
        (.oddBiscotte, [portionsStep([answerPortion(0, 2, "serving", 300, reason: "due fette medie")])],
            [RequestedPortion(quantity: 2, unit: .serving, grams: 300, portionAssumed: true)], ["due fette medie"], [nil], 1)),
    Row("stated pasta grams skip the call", (.pastaStated, [], [RequestedPortion(quantity: 80, unit: .g, grams: 80, portionAssumed: false)], [nil], [nil], 0)),
    Row(
        "stated soffio grams default to the hundred grams",
        (.sofioStated, [], [RequestedPortion(quantity: 100, unit: .g, grams: 100, portionAssumed: false)], [nil], [nil], 0)),
    Row(
        "stated rice grams win over a record serving",
        (.riceStated, [], [RequestedPortion(quantity: 80, unit: .g, grams: 80, portionAssumed: false)], [nil], [nil], 0)),
    Row(
        "a stated millilitre drink keeps ml and never calls Claude",
        (.milkStated, [], [RequestedPortion(quantity: 250, unit: .ml, grams: 250, portionAssumed: false)], [nil], [nil], 0)),
]

private func sofioLibrary() -> [SearchCandidate] {
    sofioNames.map { engineCandidate($0, .library) }
}

private func runPistacchio(_ harness: EngineHarness) async {
    await harness.say(foodAnswer([foodEntry("Soffio Pistacchio", query: "soffio")]))
    await harness.say(chooseAnswer([(0, "library:soffio-pistacchio", [])]))
    await harness.process("soffio pistacchio")
}

private func enqueueBiscotteProposal(_ harness: EngineHarness) async {
    await harness.say(foodAnswer([servedBiscotteEntry()]))
    await harness.say(chooseAnswer([(0, "library:biscotte-alfa", ["library:biscotte-beta"])]))
    await harness.say(portionsAnswer([answerPortion(0, 2, "serving", 14, reason: "due fette da 7 g", served: "fetta", assumed: false)]))
}

private func servedBiscotteLibrary() -> [SearchCandidate] {
    [
        engineCandidate("Biscotte Alfa", .library, servings: [Serving(label: "fetta", grams: 7)]),
        engineCandidate("Biscotte Beta", .library, servings: [Serving(label: "fetta", grams: 10)]),
        engineCandidate("Biscotte Gamma", .library), engineCandidate("Biscotte Delta", .library), engineCandidate("Biscotte Epsilon", .library),
    ]
}

struct FoodView: Equatable {
    let state: FoodCardState, chosen: Candidate?, portion: RequestedPortion?, fallback: PortionFallback?
}
extension RequestedFood { var view: FoodView { FoodView(state: state, chosen: chosen, portion: portion, fallback: portionFallback) } }

@MainActor
@Suite struct AssistantEngineTests {
    @Test func oneFoodFromTheLibraryIsProposedWithoutAChoiceRound() async throws {
        let soffio = engineCandidate("Soffio Pistacchio", .library)
        let harness = EngineHarness(library: [soffio])
        await harness.say(
            foodAnswer([foodEntry("Soffio Pistacchio", unit: "serving", grams: 30)]),
            portionsAnswer([answerPortion(0, 1, "serving", 30, reason: "una porzione di soffio")]))
        await harness.process("una porzione di soffio pistacchio")
        let request = try #require(harness.engine.request)
        #expect((request.stage, request.failure) == (.proposals, nil))
        #expect(request.foods.map(\.view) == [FoodView(
            state: .proposed, chosen: soffio, portion: RequestedPortion(quantity: 1, unit: .serving, grams: 30, portionAssumed: true), fallback: nil)])
        #expect(await harness.transport.requests.count == 2)
    }

    @Test func twoFoodsKeepClaudesOrder() async throws {
        let apple = engineCandidate("Mela Verde", .library)
        let soffio = engineCandidate("Soffio Pistacchio", .library)
        let harness = EngineHarness(library: [soffio, apple])
        await harness.say(foodAnswer([foodEntry("Soffio Pistacchio"), foodEntry("Mela Verde")]))
        await harness.process("soffio pistacchio e una mela verde")
        let request = try #require(harness.engine.request)
        #expect(request.foods.map(\.displayName) == ["Soffio Pistacchio", "Mela Verde"])
        #expect(request.foods.map(\.index) == [0, 1])
        #expect(request.foods.map { $0.chosen } == [soffio, apple])
        #expect(request.stage == .proposals)
    }

    @Test func stagesAreReportedInOrderWhenClaudeChooses() async throws {
        let harness = EngineHarness(openFoodFacts: [biscotti, biscottiCrema])
        await harness.say(foodAnswer([foodEntry("Biscotti", query: "biscotti")]))
        await harness.say(chooseAnswer([(0, biscottiCrema.id, [biscotti.id])]))
        await harness.process("biscotti")
        #expect(harness.log.stages == [.understanding, .searching, .choosing, .proposals])
        #expect(harness.engine.request?.foods.first?.chosen == biscottiCrema)
        #expect(harness.engine.request?.foods.first?.alternativeOrder == [biscotti.id])
    }

    @Test(arguments: engineOutcomeRows) func engineOutcomesFollowTheRetryAndFailureRules(_ row: Row<EngineOutcomeInput>) async throws {
        let harness = EngineHarness(library: [engineCandidate(row.value.library, .library)])
        for step in row.value.steps { await harness.script(step) }
        if row.value.photo {
            await harness.processPhoto()
        } else { await harness.process(row.value.library.lowercased()) }
        #expect(harness.failure == row.value.failure)
        if let calls = row.value.calls { #expect(await harness.transport.requests.count == calls) }
        if let stage = row.value.stage { #expect(harness.engine.request?.stage == stage) }
    }

    @Test func bridgeBudgetsStopCallsWhenActiveWorkRunsOut() async throws {
        try await budgetCapsTextRetries()
        try await budgetLeavesPortionUnsetBeforeTimeout()
        try await budgetMakesNoPortionsCall()
    }

    private func budgetCapsTextRetries() async throws {
        let harness = EngineHarness(openFoodFacts: [biscotti, biscottiCrema])
        await harness.say(text: "not json", delay: .seconds(19))
        await harness.say(foodAnswer([foodEntry("Biscotti", query: "biscotti")]), delay: .seconds(19))
        await harness.say(chooseAnswer([(0, biscottiCrema.id, [])]), delay: .seconds(25))
        await harness.process("biscotti")
        #expect(harness.failure == .unreachable)
        let budget = try #require(harness.engine.request?.budgetUsed)
        #expect(budget >= .seconds(58) && budget <= AssistantRequest.activeWorkBudget)
        #expect(await harness.transport.requests.count == 3)
    }

    private func budgetLeavesPortionUnsetBeforeTimeout() async throws {
        let harness = EngineHarness(openFoodFacts: [biscotti, biscottiCrema])
        await harness.say(text: "not json", delay: .seconds(19))
        await harness.say(foodAnswer([unstatedPieceEntry("Biscotti", query: "biscotti")]), delay: .seconds(19))
        await harness.say(chooseAnswer([(0, biscottiCrema.id, [])]), delay: .seconds(2))
        await harness.say(portionsAnswer([answerPortion(0, 1, "piece", 60, reason: "un biscotto medio")]), delay: .seconds(25))
        await harness.process("due biscotti")
        let request = try #require(harness.engine.request)
        let food = try #require(request.foods.first)
        #expect((request.failure, request.stage) == (nil, .proposals))
        #expect(request.hasExhaustedBudget)
        #expect((food.portion, food.portionFallback) == (nil, .bridgeUnavailable))
        #expect(harness.engine.canConfirmFoods == false)
        #expect(await harness.transport.portionsCallCount() == 1)
    }

    private func budgetMakesNoPortionsCall() async throws {
        let harness = EngineHarness(library: [kebab], spend: AssistantRequest.activeWorkBudget)
        await harness.say(foodAnswer([unstatedPieceEntry("Panino kebab")]))
        await harness.process("ho mangiato un panino kebab")
        let request = try #require(harness.engine.request)
        let food = try #require(request.foods.first)
        #expect(request.hasExhaustedBudget)
        #expect((request.stage, request.failure) == (.proposals, nil))
        #expect((food.portion, food.portionFallback) == (nil, .bridgeUnavailable))
        #expect(food.state == .proposed)
        #expect(harness.engine.canConfirmFoods == false)
        #expect(await harness.transport.portionsCallCount() == 0)
        #expect(await harness.transport.requests.count == 1)
    }

    @Test func cancelReturnsToClaudeModeSynchronouslyAndSavesNothing() async throws {
        let harness = EngineHarness(library: [engineCandidate("Soffio Pistacchio", .library)])
        await harness.say(foodAnswer([foodEntry("Soffio Pistacchio")]), delay: .seconds(100))
        let task = harness.run("soffio pistacchio")
        await harness.clock.waitUntilSleeping(count: 1)
        harness.engine.cancel()
        #expect(harness.engine.request?.stage == .cancelled)
        await drive(harness.clock, until: task)
        let request = try #require(harness.engine.request)
        #expect((request.stage, request.foods.isEmpty, request.failure) == (.cancelled, true, nil))
        try await cancellingDuringThePortionsCallAppliesNothing()
    }

    private func cancellingDuringThePortionsCallAppliesNothing() async throws {
        let harness = EngineHarness(library: [kebab])
        await harness.say(foodAnswer([unstatedPieceEntry("Panino kebab")]))
        await harness.say(portionsAnswer([kebabPiece]), delay: .seconds(100))
        let task = harness.run("ho mangiato un panino kebab")
        await harness.clock.waitUntilSleeping(count: 1)
        harness.engine.cancel()
        await drive(harness.clock, until: task)
        let request = try #require(harness.engine.request)
        #expect((request.stage, request.failure) == (.cancelled, nil))
        #expect(request.foods.allSatisfy { $0.portion == nil })
    }

    @Test func staleResultFromAnEarlierRequestIsDropped() async throws {
        let alpha = engineCandidate("Alpha Demo", .library)
        let beta = engineCandidate("Beta Demo", .library)
        let harness = EngineHarness(library: [alpha, beta])
        await harness.say(foodAnswer([foodEntry("Alpha Demo")]), delay: .seconds(100))
        await harness.say(foodAnswer([foodEntry("Beta Demo")]))
        let first = harness.run("alpha demo")
        await harness.clock.waitUntilSleeping(count: 1)
        let second = harness.run("beta demo")
        let secondId = harness.engine.request?.id
        await drive(harness.clock, until: second)
        await drive(harness.clock, until: first)
        let request = try #require(harness.engine.request)
        #expect((request.id, request.stage) == (secondId, .proposals))
        #expect(request.foods.map(\.displayName) == ["Beta Demo"])
        #expect(request.foods.first?.chosen == beta)
    }

    @Test func missingMealAndDayFallBackToTheScreenMealAndTheDiaryDay() async throws {
        let harness = EngineHarness(library: [engineCandidate("Alpha Demo", .library), engineCandidate("Beta Demo", .library)])
        await harness.say(foodAnswer([foodEntry("Alpha Demo"), foodEntry("Beta Demo", meal: "breakfast", day: ["kind": "yesterday"])]))
        await harness.process("alpha demo e beta demo", meal: .lunch)
        let foods = try #require(harness.engine.request?.foods)
        #expect(foods[0].meal == .lunch)
        #expect(foods[0].day == EngineFixture.calendar.startOfDay(for: EngineFixture.diaryDay))
        #expect(foods[1].meal == .breakfast)
        #expect(foods[1].day == EngineFixture.calendar.startOfDay(for: EngineFixture.now.addingTimeInterval(-86_400)))
    }

    @Test func unavailableAssistantNeverCreatesAClient() async throws {
        let cases: [(AssistantAvailability, AssistantFailure)] = [(.off, .unreachable), (.notConfigured, .unauthorized)]
        for (availability, expected) in cases {
            let harness = EngineHarness(availability: availability)
            await harness.run("soffio pistacchio").value
            #expect(harness.log.clients == 0)
            #expect(harness.failure == expected)
            #expect(await harness.transport.requests.isEmpty)
        }
    }

    @Test func photoFoodIsProposedWithPhotoOriginAndItsDescriptionAndSendsOneImage() async throws {
        let pasta = engineCandidate("Pasta al pomodoro", .library)
        let harness = EngineHarness(library: [pasta])
        await harness.say(pastaPhotoAnswer())
        await harness.say(portionsAnswer([answerPortion(0, 1, "serving", 320, reason: "un piatto medio di pasta")]))
        var inputAtSearch: AssistantInput?
        var sawSearch = false
        harness.engine.stageObserver = { stage in
            if stage == .searching {
                sawSearch = true
                inputAtSearch = harness.engine.request?.input
            }
        }
        await harness.processPhoto()
        let request = try #require(harness.engine.request)
        #expect(request.stage == .proposals)
        #expect(request.foods.first?.origin == .photo)
        #expect(request.foods.first?.description == pastaDescription)
        #expect(request.foods.first?.chosen == pasta)
        #expect(await harness.transport.requests.count == 2)
        let images = try #require(try await harness.bodyJSON(0)["images"] as? [[String: Any]])
        #expect(images.count == 1)
        #expect(images.first?["data"] as? String == engineTestPhoto.jpeg.base64EncodedString())
        #expect(sawSearch)
        #expect(inputAtSearch == nil)
        #expect(harness.engine.request?.input == nil)
    }

    @Test func laterRoundsNeverCarryThePhotoAndUseTheDescriptions() async throws {
        let harness = EngineHarness(openFoodFacts: [biscotti, biscottiCrema])
        await harness.say(describeAnswer("food", foods: [describedEntry("Biscotti", query: "biscotti", description: "Due biscotti su un piatto.")]))
        await harness.say(chooseAnswer([(0, biscottiCrema.id, [biscotti.id])]))
        await harness.say(portionsAnswer([answerPortion(0, 1, "serving", 320, reason: "due biscotti")]))
        await harness.processPhoto()
        #expect(await harness.transport.requests.count == 3)
        let choose = try await harness.bodyJSON(1)
        #expect(choose["images"] == nil)
        let prompt = try #require(choose["prompt"] as? String)
        #expect(prompt.contains(#""descriptions""#))
        #expect(!prompt.contains(#""request""#))
        #expect(harness.engine.request?.stage == .proposals)
    }

    @Test(arguments: photoRouteRows) func photoAnswersSelectTheirRouteAndReleaseThePhoto(_ row: Row<PhotoRouteInput>) async throws {
        let harness = EngineHarness()
        for step in row.value.steps { await harness.script(step) }
        await harness.processPhoto(note: row.value.note)
        #expect(harness.engine.photoRoute == row.value.route)
        #expect(harness.engine.request?.input == nil)
        #expect(harness.failure == nil)
        #expect(await harness.transport.requests.count == 1)
        #expect(try await harness.promptJSON(0)["note"] as? String == row.value.note ?? "")
        if let followUp = row.value.followUpText {
            let second = harness.run(followUp)
            #expect(harness.engine.photoRoute == nil)
            await drive(harness.clock, until: second)
        }
    }

    @Test func rejectingProposesAlternativesAndPickingOneKeepsTheRejection() async throws {
        let harness = EngineHarness(library: sofioLibrary())
        await runPistacchio(harness)
        let pistacchio = try #require(harness.engine.request?.foods.first?.chosen)
        #expect(harness.engine.reject(foodIndex: 0))
        let rejected = try #require(harness.engine.request?.foods.first)
        #expect((rejected.state, rejected.chosen) == (.alternatives, nil))
        #expect(rejected.rejectedIds == [pistacchio.id])
        let alternatives = harness.engine.alternatives(forFood: 0)
        #expect(alternatives.count == 4)
        #expect(!alternatives.contains(pistacchio))
        let cacao = try #require(alternatives.first { $0.name == "Soffio Cacao" })
        #expect(harness.engine.pickAlternative(foodIndex: 0, candidateId: cacao.id) != nil)
        let picked = try #require(harness.engine.request?.foods.first)
        #expect((picked.state, picked.chosen) == (.proposed, cacao))
        #expect(picked.rejectedIds == [pistacchio.id])
        try await pickingAnIdChangesNothing()
    }

    private func pickingAnIdChangesNothing() async throws {
        let harness = EngineHarness(library: sofioLibrary())
        await runPistacchio(harness)
        harness.engine.reject(foodIndex: 0)
        #expect(harness.engine.pickAlternative(foodIndex: 0, candidateId: "library:unknown") == nil)
        #expect(harness.engine.request?.foods.first?.state == .alternatives)
        #expect(harness.engine.request?.foods.first?.chosen == nil)
    }

    @Test func searchAgainNeverProposesARejectedProductAgainAndIsBusyWhileItRuns() async throws {
        let harness = EngineHarness(library: sofioLibrary())
        await runPistacchio(harness)
        let pistacchio = try #require(harness.engine.request?.foods.first?.chosen)
        harness.engine.reject(foodIndex: 0)
        await harness.say(["query": "soffio lime", "altQueries": []], delay: .seconds(5))
        let task = harness.engine.searchAgain(foodIndex: 0, refine: "quello al lime")
        await harness.clock.waitUntilSleeping(count: 1)
        #expect(harness.engine.request?.foods.first?.state == .busy)
        await drive(harness.clock, until: task)
        let food = try #require(harness.engine.request?.foods.first)
        #expect(food.state == .alternatives)
        #expect(harness.engine.alternatives(forFood: 0).map(\.name) == ["Soffio Lime"])
        #expect(food.rejectedIds == [pistacchio.id])
        #expect(food.alternativeOrder.isEmpty)
    }

    @Test func invalidRequeryAnswerTwiceMarksOnlyThatFoodAsError() async throws {
        let harness = EngineHarness(library: sofioLibrary() + [engineCandidate("Mela Verde", .library)])
        await harness.say(foodAnswer([foodEntry("Soffio Pistacchio", query: "soffio pistacchio"), foodEntry("Mela Verde", query: "mela verde")]))
        await harness.process("soffio pistacchio e mela verde")
        harness.engine.reject(foodIndex: 0)
        await harness.say(text: "not json")
        await harness.say(text: "still not json")
        await drive(harness.clock, until: harness.engine.searchAgain(foodIndex: 0, refine: nil))
        let request = try #require(harness.engine.request)
        #expect(request.foods.map(\.state) == [.error, .proposed])
        #expect((request.stage, request.failure) == (.proposals, nil))
        #expect(await harness.transport.requests.count == 3)
    }

    @Test func failingSourceDuringSearchAgainGivesErrorAndNoEstimate() async throws {
        let harness = EngineHarness(library: sofioLibrary(), openFoodFactsFailsFor: "zzz")
        await runPistacchio(harness)
        harness.engine.reject(foodIndex: 0)
        await harness.say(["query": "soffio zzz", "altQueries": []])
        await drive(harness.clock, until: harness.engine.searchAgain(foodIndex: 0, refine: nil))
        let food = try #require(harness.engine.request?.foods.first)
        #expect((food.state, food.chosen) == (.error, nil))
        #expect(food.estimate == nil)
        #expect(harness.engine.request?.failure == nil)
    }

    @Test func removingRowsKeepsTheOthersConfirmationNeedsOneRowAndTheLastFoodCannotGo() async throws {
        let harness = EngineHarness(library: sofioLibrary() + [engineCandidate("Mela Verde", .library)])
        await harness.say(foodAnswer([foodEntry("Soffio Pistacchio", query: "soffio pistacchio"), foodEntry("Mela Verde", query: "mela verde")]))
        await harness.process("soffio pistacchio e mela verde")
        #expect(harness.engine.remove(foodIndex: 0))
        let removed = try #require(harness.engine.request?.foods)
        #expect(removed.map(\.state) == [.removed(previous: .proposed), .proposed])
        #expect(harness.engine.canConfirmFoods)
        #expect(harness.engine.restore(foodIndex: 0))
        #expect(harness.engine.request?.foods[0].state == .proposed)
        harness.engine.reject(foodIndex: 1)
        #expect(!harness.engine.canConfirmFoods)
        harness.engine.remove(foodIndex: 1)
        #expect(harness.engine.canConfirmFoods)
        harness.engine.remove(foodIndex: 0)
        #expect(!harness.engine.canConfirmFoods)
        let single = EngineHarness(library: sofioLibrary())
        await runPistacchio(single)
        #expect(!single.engine.remove(foodIndex: 0))
        #expect(single.engine.request?.foods.first?.state == .proposed)
    }

    @Test(arguments: estimateRouteRows) func automaticEstimateSourcesFollowTheAvailableProviders(_ row: Row<EstimateRouteInput>) async throws {
        let harness = EngineHarness(openFoodFactsFailsFor: row.value.openFoodFactsFails ? "pasta" : nil, disabled: row.value.disabled)
        await harness.say(foodAnswer([pastaEntry()]))
        await harness.say(estimateAnswer())
        await harness.process("pasta al pomodoro")
        let request = try #require(harness.engine.request)
        let food = try #require(request.foods.first)
        #expect((request.stage, request.failure) == (.proposals, nil))
        #expect(food.state == row.value.state)
        #expect(food.estimate?.automatic == row.value.automatic)
        #expect(food.estimate?.sourcesAsked == row.value.sources)
        #expect((food.estimate == nil) == (row.value.state == .error))
        #expect(harness.log.stages.contains(.estimating) == (row.value.state == .estimate))
        #expect(await harness.transport.requests.count == row.value.calls)
    }

    @Test func everySourceAnsweredEmptyEstimatesAutomaticallyWithTheExactEstimate() async throws {
        let harness = EngineHarness()
        await harness.say(foodAnswer([pastaEntry()]))
        await harness.say(estimateAnswer())
        await harness.process("pasta al pomodoro")
        let request = try #require(harness.engine.request)
        let food = try #require(request.foods.first)
        #expect(request.stage == .proposals)
        #expect((food.state, food.chosen) == (.estimate, nil))
        #expect(food.estimate == Estimate(
            name: "Pasta al pomodoro", basis: .per100g, per100: Nutrients(kcal: 155, fat: 2.6, carbs: 28, protein: 5.2), portionGrams: 320,
            automatic: true, sourcesAsked: [.library, .yazio, .openFoodFacts]))
        #expect(harness.log.stages == [.understanding, .searching, .estimating, .proposals])
        #expect(await harness.transport.requests.count == 2)
    }

    @Test func stimaComunqueEstimatesAFoodThatHasACandidate() async throws {
        let soffio = engineCandidate("Soffio Pistacchio", .library)
        let harness = EngineHarness(library: [soffio])
        await harness.say(
            foodAnswer([foodEntry("Soffio Pistacchio", unit: "serving", grams: 30)]),
            portionsAnswer([answerPortion(0, 1, "serving", 30, reason: "una porzione di soffio")]),
            estimateAnswer(name: "Soffio Pistacchio"))
        await harness.process("soffio pistacchio")
        await drive(harness.clock, until: harness.engine.estimate(foodIndex: 0))
        let request = try #require(harness.engine.request)
        let food = try #require(request.foods.first)
        #expect(request.stage == .proposals)
        #expect((food.state, food.chosen) == (.estimate, soffio))
        #expect(food.estimate?.automatic == false)
        #expect(food.estimate?.sourcesAsked == [.library, .yazio])
    }

    @Test func stimaComunqueWorksFromTheErrorStateAfterAFailedSource() async throws {
        let harness = EngineHarness(openFoodFactsFailsFor: "pasta")
        await harness.say(foodAnswer([foodEntry("Pasta al pomodoro")]), estimateAnswer())
        await harness.process("pasta al pomodoro")
        await drive(harness.clock, until: harness.engine.estimate(foodIndex: 0))
        let food = try #require(harness.engine.request?.foods.first)
        #expect(food.state == .estimate)
        #expect(food.estimate?.automatic == false)
        #expect(food.estimate?.sourcesAsked == [.library, .yazio, .openFoodFacts])
    }

    private func estimateForAnUnknownFoodStartsNothing() async throws {
        let harness = EngineHarness()
        await drive(harness.clock, until: harness.engine.estimate(foodIndex: 0))
        #expect(harness.engine.request == nil)
        #expect(await harness.transport.requests.isEmpty)
    }

    @Test func estimateAnswersRetryOnceAndFailOnlyTheFoodWhenInvalidTwice() async throws {
        let cases: [(String, [StubBridgeTransport.Step], FoodCardState, Int)] = [
            ("invalid twice", [replyStep(estimateAnswer(kcal: 1200)), replyStep(estimateAnswer(kcal: 1200))], .error, 3),
            ("invalid then valid", [replyStep(estimateAnswer(kcal: 1200)), replyStep(estimateAnswer())], .estimate, 3),
        ]
        for (label, replies, state, calls) in cases {
            let harness = EngineHarness()
            await harness.say(foodAnswer([foodEntry("Pasta al pomodoro")]))
            for reply in replies { await harness.script(reply) }
            await harness.process("pasta al pomodoro")
            let request = try #require(harness.engine.request)
            #expect(request.stage == .proposals, "\(label)")
            #expect(request.failure == nil, "\(label)")
            #expect(request.foods.first?.state == state, "\(label)")
            #expect(await harness.transport.requests.count == calls, "\(label)")
        }
        try await estimateForAnUnknownFoodStartsNothing()
    }

    @Test func photoFoodEstimateRunsAutomaticallyWithoutTheImage() async throws {
        let harness = EngineHarness()
        await harness.say(describeAnswer("food", foods: [describedEntry("Pasta al pomodoro", description: "Piatto fondo di spaghetti.")]))
        await harness.say(estimateAnswer())
        await harness.processPhoto()
        #expect(harness.engine.request?.foods.first?.state == .estimate)
        #expect(harness.engine.request?.foods.first?.estimate?.automatic == true)
        let estimateBody = try await harness.bodyJSON(1)
        #expect(estimateBody["images"] == nil || estimateBody["images"] is NSNull)
    }

    @Test func mixedChooseAndAutomaticEstimateGoThroughChoosingToEstimating() async throws {
        let harness = EngineHarness(openFoodFacts: [biscotti, biscottiCrema])
        await harness.say(foodAnswer([foodEntry("Biscotti", query: "biscotti"), pastaEntry()]))
        await harness.say(chooseAnswer([(0, biscottiCrema.id, [biscotti.id])]))
        await harness.say(estimateAnswer())
        await harness.process("biscotti e pasta al pomodoro")
        let request = try #require(harness.engine.request)
        #expect(request.stage == .proposals)
        #expect(request.foods.map(\.state) == [.proposed, .estimate])
        #expect(harness.log.stages == [.understanding, .searching, .choosing, .estimating, .proposals])
    }

    @Test func unmatchedFoodIsEstimatedWithItsPortionAndReason() async throws {
        let harness = EngineHarness()
        var estimate = estimateAnswer(name: "Zuppa Demo")
        estimate["reason"] = "una zuppa media, circa 320 g"
        await harness.say(foodAnswer([unstatedPieceEntry("Zuppa Demo")]), estimate)
        await harness.process("una zuppa demo")
        let request = try #require(harness.engine.request)
        let food = try #require(request.foods.first)
        #expect(request.stage == .proposals)
        #expect((food.state, food.portion) == (.estimate, RequestedPortion(quantity: 1, unit: .piece, grams: 320, portionAssumed: true)))
        #expect(food.portionReason == "una zuppa media, circa 320 g")
        #expect(food.estimate?.reason == "una zuppa media, circa 320 g")
        #expect(await harness.transport.portionsCallCount() == 0)
        #expect(harness.log.stages == [.understanding, .searching, .estimating, .proposals])
    }

    @Test(arguments: portionOutcomeRows) func portionDecisionsFollowTheRecordAndTheAnswer(_ row: Row<PortionOutcomeInput>) async throws {
        let harness = EngineHarness(library: portionSetupLibrary(row.value.setup))
        await harness.say(foodAnswer(portionSetupEntries(row.value.setup)))
        for step in row.value.steps { await harness.script(step) }
        await harness.process(portionSetupText(row.value.setup))
        let request = try #require(harness.engine.request)
        #expect((request.stage, request.failure) == (.proposals, nil))
        #expect(request.foods.map(\.portion) == row.value.portions)
        #expect(request.foods.map(\.portionReason) == row.value.reasons)
        #expect(request.foods.map(\.portionFallback) == row.value.fallbacks)
        #expect(request.foods.allSatisfy { $0.state == .proposed })
        #expect(harness.engine.canConfirmFoods == !row.value.portions.contains { $0 == nil })
        #expect(await harness.transport.portionsCallCount() == row.value.calls)
        #expect(await harness.transport.requests.count == 1 + row.value.calls)
        if row.value.setup == .kebab, row.value.calls > 0 {
            let prompt = try await harness.promptJSON(1)
            let sent = try #require((prompt["foods"] as? [[String: Any]])?.first)
            let record = try #require(sent["record"] as? [String: Any])
            #expect((record["servings"] as? [Any])?.isEmpty == true)
        }
    }

    @Test func mixedStatedAndUnstatedFoodsSendOnlyTheUnstatedOne() async throws {
        let pasta = engineCandidate("Pasta Demo", .library)
        let biscotte = engineCandidate("Fette biscottate", .library, servings: [Serving(label: "fetta", grams: 7)])
        let harness = EngineHarness(library: [pasta, biscotte])
        await harness.say(foodAnswer([foodEntry("Pasta Demo", query: "pasta", unit: "g", grams: 80), unstatedServingEntry("Fette biscottate", quantity: 2)]))
        await harness.say(portionsAnswer([answerPortion(1, 2, "serving", 14, reason: "due fette", served: "fetta", assumed: false)]))
        await harness.process("80 g di pasta demo e 2 fette biscottate")
        let prompt = try await harness.promptJSON(1)
        let sent = try #require(prompt["foods"] as? [[String: Any]])
        #expect(sent.map { $0["foodIndex"] as? Int } == [1])
        let foods = try #require(harness.engine.request?.foods)
        #expect(foods[0].portion == RequestedPortion(quantity: 80, unit: .g, grams: 80, portionAssumed: false))
        #expect(foods[1].portion?.grams == 14)
    }

    @Test func photoPortionsCallCarriesTheDescriptionsAndNeverTheImage() async throws {
        let biscotte = engineCandidate("Fette biscottate", .library, servings: [Serving(label: "fetta", grams: 7)])
        let harness = EngineHarness(library: [biscotte])
        await harness.say(describeAnswer(
            "food", foods: [describedEntry("Fette biscottate", query: "fette biscottate", description: "Due fette di pane biscottato.")]))
        await harness.say(portionsAnswer([answerPortion(0, 1, "serving", 7, reason: "una fetta", served: "fetta", assumed: false)]))
        await harness.processPhoto()
        let portions = try await harness.bodyJSON(1)
        #expect(portions["images"] == nil)
        let prompt = try #require(portions["prompt"] as? String)
        #expect(prompt.contains(#""descriptions""#))
        #expect(!prompt.contains(#""request""#))
        #expect(harness.engine.request?.foods.first?.portion?.grams == 7)
    }

    @Test(arguments: alternativeRows) func alternativesDecideThePortionForTheNewRecord(_ row: Row<AlternativeInput>) async throws {
        let harness = EngineHarness(library: servedBiscotteLibrary())
        await enqueueBiscotteProposal(harness)
        for step in row.value.afterProposal { await harness.script(step) }
        await harness.process("2 biscotte")
        #expect(harness.engine.request?.foods.first?.portion?.grams == 14)
        harness.engine.reject(foodIndex: 0)
        if row.value.search { await drive(harness.clock, until: harness.engine.searchAgain(foodIndex: 0, refine: "quella gamma")) }
        let pick = try #require(harness.engine.pickAlternative(foodIndex: 0, candidateId: row.value.pickId))
        await drive(harness.clock, until: pick)
        let request = try #require(harness.engine.request)
        let food = try #require(request.foods.first)
        #expect(food.chosen?.id == row.value.pickId)
        #expect((food.portion, food.portionFallback) == (row.value.portion, row.value.fallback))
        #expect(food.state == .proposed)
        #expect((request.stage, request.failure) == (.proposals, nil))
        #expect(harness.engine.canConfirmFoods == (row.value.portion != nil))
    }

    private func decidePortionIsRefusedWhenNothingNeedsOrAllowsADecision() async throws {
        let harness = EngineHarness(library: servedBiscotteLibrary())
        await enqueueBiscotteProposal(harness)
        await harness.process("2 biscotte")
        harness.engine.reject(foodIndex: 0)
        await drive(harness.clock, until: harness.engine.decidePortion(foodIndex: 0))
        await drive(harness.clock, until: harness.engine.decidePortion(foodIndex: 9))
        #expect(harness.engine.request?.stage == .proposals)
        #expect(harness.engine.request?.foods.first?.state == .alternatives)
        #expect(await harness.transport.portionsCallCount() == 1)
        #expect(await harness.transport.requests.count == 3)
    }

    @Test func portionStateTransitionsKeepTheReasonAndAssumedMarkConsistent() async throws {
        let decided = EngineHarness(library: [kebab])
        await decided.say(foodAnswer([unstatedPieceEntry("Panino kebab")]), portionsAnswer([kebabPiece]))
        await decided.process("ho mangiato un panino kebab")
        let proposed = try #require(decided.engine.request?.foods.first)
        let portion = try #require(proposed.portion)
        let edited = try #require(PortionResolver.edited(quantity: 2, unit: .piece, perUnitGrams: PortionResolver.perUnit(of: portion)))
        let updated = proposed.withEditedPortion(edited)
        #expect((updated.portion, updated.portionReason, updated.portionFallback)
            == (RequestedPortion(quantity: 2, unit: .piece, grams: 600, portionAssumed: false), nil, nil))
        let rejecting = EngineHarness(library: [kebab])
        await rejecting.say(foodAnswer([unstatedPieceEntry("Panino kebab")]), portionsAnswer([kebabPiece]))
        await rejecting.process("ho mangiato un panino kebab")
        rejecting.engine.reject(foodIndex: 0)
        let rejected = try #require(rejecting.engine.request?.foods.first)
        #expect((rejected.portion, rejected.portionReason, rejected.portionFallback, rejected.state) == (nil, nil, nil, .alternatives))
        let withoutPortion = RequestedFood(
            index: 0, query: "panino kebab", displayName: "Panino kebab", portion: nil,
            amount: RequestedAmount(quantity: 1, unit: .piece, quantityAssumed: true), meal: .dinner, day: EngineFixture.diaryDay, origin: .text,
            chosen: kebab, state: .proposed)
        let stated = try #require(PortionResolver.stated(quantity: 250, unit: .g))
        #expect(!AssistantEngine<TestClock>.canConfirm(foods: [withoutPortion]))
        #expect(AssistantEngine<TestClock>.canConfirm(foods: [withoutPortion.withEditedPortion(stated)]))
        try await decidePortionIsRefusedWhenNothingNeedsOrAllowsADecision()
    }
}
