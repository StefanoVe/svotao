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
        if let failsFor, folded.contains(SearchText.fold(failsFor)) {
            throw .offline
        }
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

func engineCandidate(
    _ name: String, _ provider: ProviderID, kcal: Double = 200, servings: [Serving] = []
) -> SearchCandidate {
    SearchCandidate(
        provider: provider, name: name, productId: name.lowercased().replacingOccurrences(of: " ", with: "-"),
        basis: .per100g, nutrients: Nutrients(kcal: kcal, fat: 5, carbs: 20, protein: 10), servings: servings)
}

let engineTestPhoto = EncodedPhoto(jpeg: Data([0xFF, 0xD8, 0xFF, 0xE0]) + Data(repeating: 0, count: 4_092))

func describeAnswer(
    _ kind: String, barcode: String? = nil, foods: [[String: Any]] = []
) -> [String: Any] {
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

func foodAnswer(_ foods: [[String: Any]]) -> [String: Any] {
    ["kind": "foods", "foods": foods]
}

func noFoodAnswer() -> [String: Any] {
    ["kind": "none", "foods": []]
}

func foodEntry(
    _ name: String, query: String? = nil, unit: String = "g", grams: Double = 100, meal: String? = nil,
    day: [String: Any] = ["kind": "none"], portionAssumed: Bool = true
) -> [String: Any] {
    [
        "displayName": name,
        "query": query ?? name.lowercased(),
        "altQueries": [String](),
        "quantity": unit == "g" ? grams : 1,
        "unit": unit,
        "grams": grams,
        "portionAssumed": portionAssumed,
        "meal": meal.map { $0 as Any } ?? NSNull(),
        "day": day,
    ]
}

func estimateAnswer(name: String = "Pasta al pomodoro", kcal: Double = 155) -> [String: Any] {
    [
        "name": name,
        "basis": "per100g",
        "per100": ["kcal": kcal, "protein": 5.2, "carbs": 28, "fat": 2.6],
        "portionGrams": 320,
    ]
}

func chooseAnswer(_ choices: [(index: Int, candidate: String?, alternatives: [String])]) -> [String: Any] {
    [
        "choices": choices.map { choice -> [String: Any] in
            [
                "foodIndex": choice.index,
                "candidateId": choice.candidate.map { $0 as Any } ?? NSNull(),
                "alternativeIds": choice.alternatives,
            ]
        }
    ]
}

@MainActor
func drive(_ clock: TestClock, until task: Task<Void, Never>) async {
    let ticker = Task.detached {
        while !Task.isCancelled {
            for _ in 0..<2_000 {
                await Task.yield()
            }
            if clock.pendingSleepCount > 0 {
                clock.advance(by: .seconds(1))
            }
        }
    }
    await task.value
    ticker.cancel()
}

@MainActor
struct EngineHarness {
    final class ClientCounter {
        var count = 0
    }

    final class StageRecorder {
        var stages: [RequestStage] = []
    }

    let clock: TestClock
    let transport: StubBridgeTransport
    let engine: AssistantEngine<TestClock>
    let clients: ClientCounter
    let stages: StageRecorder

    init(
        availability: AssistantAvailability = .available,
        library: [SearchCandidate] = [],
        openFoodFacts: [SearchCandidate] = [],
        yazio: [SearchCandidate] = [],
        openFoodFactsFailsFor: String? = nil,
        disabled: Set<ProviderID> = []
    ) {
        let clock = TestClock()
        let transport = StubBridgeTransport(clock: clock)
        let clients = ClientCounter()
        let search = OneShotSearch(
            providers: [
                StubSearchProvider(id: .library, items: library),
                StubSearchProvider(id: .yazio, items: yazio),
                StubSearchProvider(id: .openFoodFacts, items: openFoodFacts, failsFor: openFoodFactsFailsFor),
            ],
            disabled: disabled, timeout: .seconds(5), clock: clock)
        let address = try! BridgeAddress.parse("https://bridge.example")
        let engine = AssistantEngine(
            availability: availability,
            makeClient: {
                clients.count += 1
                return BridgeClient(
                    address: address, transport: transport, credentials: FakeCredentialSource(), clock: clock)
            },
            search: search, clock: clock, calendar: EngineFixture.calendar, now: { EngineFixture.now })
        let stages = StageRecorder()
        engine.stageObserver = { stages.stages.append($0) }
        self.clock = clock
        self.transport = transport
        self.engine = engine
        self.clients = clients
        self.stages = stages
    }

    func answer(_ body: Data, delay: Duration = .zero) async {
        await transport.enqueue(.respond(status: 200, body: body, delay: delay), forPath: "/chat")
    }

    func run(_ text: String, meal: MealSlot = .dinner) -> Task<Void, Never> {
        engine.start(text: text, diaryDay: EngineFixture.diaryDay, screenMeal: meal)
    }

    func runPhoto(note: String? = nil, meal: MealSlot = .dinner) -> Task<Void, Never> {
        engine.start(photo: engineTestPhoto, note: note, diaryDay: EngineFixture.diaryDay, screenMeal: meal)
    }

    func bodyJSON(_ index: Int) async throws -> [String: Any] {
        let requests = await transport.requests
        let body = try #require(requests[index].httpBody)
        return try #require(try JSONSerialization.jsonObject(with: body) as? [String: Any])
    }

    func promptJSON(_ index: Int) async throws -> [String: Any] {
        let prompt = try #require(try await bodyJSON(index)["prompt"] as? String)
        return try #require(try JSONSerialization.jsonObject(with: Data(prompt.utf8)) as? [String: Any])
    }

    var failure: AssistantFailure? {
        engine.request?.failure
    }
}

@MainActor
@Suite struct AssistantEngineTests {
    @Test func oneFoodFromTheLibraryIsProposedWithoutAChoiceRound() async throws {
        let soffio = engineCandidate("Soffio Pistacchio", .library)
        let harness = EngineHarness(library: [soffio])
        await harness.answer(chatResponseBody(answer: foodAnswer([foodEntry("Soffio Pistacchio", unit: "serving", grams: 30)])))
        let task = harness.run("una porzione di soffio pistacchio")
        await drive(harness.clock, until: task)

        let request = try #require(harness.engine.request)
        #expect(request.stage == .proposals)
        #expect(request.failure == nil)
        #expect(request.foods.count == 1)
        #expect(request.foods.first?.chosen == soffio)
        #expect(request.foods.first?.state == .proposed)
        #expect(await harness.transport.requests.count == 1)
    }

    @Test func twoFoodsKeepClaudesOrder() async throws {
        let apple = engineCandidate("Mela Verde", .library)
        let soffio = engineCandidate("Soffio Pistacchio", .library)
        let harness = EngineHarness(library: [soffio, apple])
        await harness.answer(chatResponseBody(answer: foodAnswer([
            foodEntry("Soffio Pistacchio"),
            foodEntry("Mela Verde"),
        ])))
        let task = harness.run("soffio pistacchio e una mela verde")
        await drive(harness.clock, until: task)

        let request = try #require(harness.engine.request)
        #expect(request.foods.map(\.displayName) == ["Soffio Pistacchio", "Mela Verde"])
        #expect(request.foods.map(\.index) == [0, 1])
        #expect(request.foods.map { $0.chosen } == [soffio, apple])
        #expect(request.stage == .proposals)
    }

    @Test func noFoodIsNotAnError() async throws {
        let harness = EngineHarness()
        await harness.answer(chatResponseBody(answer: noFoodAnswer()))
        let task = harness.run("ciao")
        await drive(harness.clock, until: task)

        #expect(harness.engine.request?.failure == .noFood)
        #expect(harness.engine.request?.stage == .failed(.noFood))
        #expect(harness.engine.request?.foods.isEmpty == true)
    }

    @Test func stagesAreReportedInOrderWhenClaudeChooses() async throws {
        let biscotti = engineCandidate("Biscotti Demo", .openFoodFacts)
        let crema = engineCandidate("Biscotti Demo Crema", .openFoodFacts)
        let harness = EngineHarness(openFoodFacts: [biscotti, crema])
        await harness.answer(chatResponseBody(answer: foodAnswer([foodEntry("Biscotti", query: "biscotti")])))
        await harness.answer(chatResponseBody(answer: chooseAnswer([(0, crema.id, [biscotti.id])])))
        let task = harness.run("biscotti")
        await drive(harness.clock, until: task)

        #expect(harness.stages.stages == [.understanding, .searching, .choosing, .proposals])
        #expect(harness.engine.request?.foods.first?.chosen == crema)
        #expect(harness.engine.request?.foods.first?.alternativeOrder == [biscotti.id])
    }

    @Test func stagesSkipChoosingWhenTheRankingIsDecisive() async throws {
        let soffio = engineCandidate("Soffio Pistacchio", .library)
        let harness = EngineHarness(library: [soffio])
        await harness.answer(chatResponseBody(answer: foodAnswer([foodEntry("Soffio Pistacchio")])))
        let task = harness.run("soffio pistacchio")
        await drive(harness.clock, until: task)

        #expect(harness.stages.stages == [.understanding, .searching, .proposals])
    }

    @Test func transportFailuresMapToTheirFailureKinds() async throws {
        let cases: [(StubBridgeTransport.Step, AssistantFailure)] = [
            (.respond(status: 401, body: Data()), .unauthorized),
            (.respond(status: 500, body: Data()), .failed),
            (.fail(.cannotConnectToHost), .unreachable),
            (.respond(status: 200, body: chatResponseBody(answer: foodAnswer([foodEntry("Soffio Pistacchio")]), isError: true)), .failed),
        ]
        for (step, expected) in cases {
            let harness = EngineHarness(library: [engineCandidate("Soffio Pistacchio", .library)])
            await harness.transport.enqueue(step, forPath: "/chat")
            let task = harness.run("soffio pistacchio")
            await drive(harness.clock, until: task)

            #expect(harness.failure == expected)
            #expect(await harness.transport.requests.count == 1)
        }
    }

    @Test func invalidAnswerIsRetriedOnceAndThenAccepted() async throws {
        let soffio = engineCandidate("Soffio Pistacchio", .library)
        let harness = EngineHarness(library: [soffio])
        await harness.answer(chatResponseBody(text: "Sure, here is the answer."))
        await harness.answer(chatResponseBody(answer: foodAnswer([foodEntry("Soffio Pistacchio")])))
        let task = harness.run("soffio pistacchio")
        await drive(harness.clock, until: task)

        #expect(harness.engine.request?.stage == .proposals)
        #expect(harness.engine.request?.foods.first?.chosen == soffio)
        #expect(await harness.transport.requests.count == 2)
    }

    @Test func invalidTwiceFailsWithoutAThirdCall() async throws {
        let harness = EngineHarness(library: [engineCandidate("Soffio Pistacchio", .library)])
        await harness.answer(chatResponseBody(text: "Sure, here is the answer."))
        await harness.answer(chatResponseBody(text: "{\"kind\": \"foods\""))
        let task = harness.run("soffio pistacchio")
        await drive(harness.clock, until: task)

        #expect(harness.failure == .failed)
        #expect(await harness.transport.requests.count == 2)
    }

    @Test func timeoutIsNeverRetried() async throws {
        let harness = EngineHarness(library: [engineCandidate("Soffio Pistacchio", .library)])
        await harness.answer(chatResponseBody(answer: foodAnswer([foodEntry("Soffio Pistacchio")])), delay: .seconds(25))
        let task = harness.run("soffio pistacchio")
        await drive(harness.clock, until: task)

        #expect(harness.failure == .unreachable)
        #expect(await harness.transport.requests.count == 1)
    }

    @Test func bridgeCallsAreCappedByTheRemainingActiveWorkBudget() async throws {
        let biscotti = engineCandidate("Biscotti Demo", .openFoodFacts)
        let crema = engineCandidate("Biscotti Demo Crema", .openFoodFacts)
        let harness = EngineHarness(openFoodFacts: [biscotti, crema])
        await harness.answer(chatResponseBody(text: "not json"), delay: .seconds(19))
        await harness.answer(chatResponseBody(answer: foodAnswer([foodEntry("Biscotti", query: "biscotti")])), delay: .seconds(19))
        await harness.answer(chatResponseBody(answer: chooseAnswer([(0, crema.id, [])])), delay: .seconds(25))
        let task = harness.run("biscotti")
        await drive(harness.clock, until: task)

        #expect(harness.failure == .unreachable)
        let budget = try #require(harness.engine.request?.budgetUsed)
        #expect(budget >= .seconds(58) && budget <= AssistantRequest.activeWorkBudget)
        #expect(await harness.transport.requests.count == 3)
    }

    @Test func cancelReturnsToClaudeModeSynchronouslyAndSavesNothing() async throws {
        let soffio = engineCandidate("Soffio Pistacchio", .library)
        let harness = EngineHarness(library: [soffio])
        await harness.answer(chatResponseBody(answer: foodAnswer([foodEntry("Soffio Pistacchio")])), delay: .seconds(100))
        let task = harness.run("soffio pistacchio")
        await harness.clock.waitUntilSleeping(count: 1)
        harness.engine.cancel()

        #expect(harness.engine.request?.stage == .cancelled)
        await drive(harness.clock, until: task)
        let request = try #require(harness.engine.request)
        #expect(request.stage == .cancelled)
        #expect(request.foods.isEmpty)
        #expect(request.failure == nil)
    }

    @Test func staleResultFromAnEarlierRequestIsDropped() async throws {
        let alpha = engineCandidate("Alpha Demo", .library)
        let beta = engineCandidate("Beta Demo", .library)
        let harness = EngineHarness(library: [alpha, beta])
        await harness.answer(chatResponseBody(answer: foodAnswer([foodEntry("Alpha Demo")])), delay: .seconds(100))
        await harness.answer(chatResponseBody(answer: foodAnswer([foodEntry("Beta Demo")])))
        let first = harness.run("alpha demo")
        await harness.clock.waitUntilSleeping(count: 1)
        let second = harness.run("beta demo")
        let secondId = harness.engine.request?.id
        await drive(harness.clock, until: second)
        await drive(harness.clock, until: first)

        let request = try #require(harness.engine.request)
        #expect(request.id == secondId)
        #expect(request.foods.map(\.displayName) == ["Beta Demo"])
        #expect(request.foods.first?.chosen == beta)
        #expect(request.stage == .proposals)
    }

    @Test func missingMealAndDayFallBackToTheScreenMealAndTheDiaryDay() async throws {
        let alpha = engineCandidate("Alpha Demo", .library)
        let beta = engineCandidate("Beta Demo", .library)
        let harness = EngineHarness(library: [alpha, beta])
        await harness.answer(chatResponseBody(answer: foodAnswer([
            foodEntry("Alpha Demo"),
            foodEntry("Beta Demo", meal: "breakfast", day: ["kind": "yesterday"]),
        ])))
        let task = harness.run("alpha demo e beta demo", meal: .lunch)
        await drive(harness.clock, until: task)

        let foods = try #require(harness.engine.request?.foods)
        #expect(foods[0].meal == .lunch)
        #expect(foods[0].day == EngineFixture.calendar.startOfDay(for: EngineFixture.diaryDay))
        #expect(foods[1].meal == .breakfast)
        #expect(foods[1].day == EngineFixture.calendar.startOfDay(for: EngineFixture.now.addingTimeInterval(-86_400)))
    }

    @Test func unavailableAssistantNeverCreatesAClient() async throws {
        let cases: [(AssistantAvailability, AssistantFailure)] = [
            (.off, .unreachable),
            (.notConfigured, .unauthorized),
        ]
        for (availability, expected) in cases {
            let harness = EngineHarness(availability: availability)
            let task = harness.run("soffio pistacchio")
            await task.value

            #expect(harness.clients.count == 0)
            #expect(harness.failure == expected)
            #expect(await harness.transport.requests.isEmpty)
        }
    }

    @Test func photoFoodIsProposedWithPhotoOriginAndItsDescription() async throws {
        let pasta = engineCandidate("Pasta al pomodoro", .library)
        let harness = EngineHarness(library: [pasta])
        await harness.answer(chatResponseBody(answer: describeAnswer("food", foods: [
            describedEntry("Pasta al pomodoro", description: "Piatto di pasta al pomodoro."),
        ])))
        let task = harness.runPhoto()
        await drive(harness.clock, until: task)

        let request = try #require(harness.engine.request)
        #expect(request.stage == .proposals)
        #expect(request.foods.first?.origin == .photo)
        #expect(request.foods.first?.description == "Piatto di pasta al pomodoro.")
        #expect(request.foods.first?.chosen == pasta)
        #expect(await harness.transport.requests.count == 1)
    }

    @Test func describeRoundSendsOneImageWithSonnetAndTheDescribeTask() async throws {
        let pasta = engineCandidate("Pasta al pomodoro", .library)
        let harness = EngineHarness(library: [pasta])
        await harness.answer(chatResponseBody(answer: describeAnswer("food", foods: [
            describedEntry("Pasta al pomodoro", description: "Piatto di pasta al pomodoro."),
        ])))
        let task = harness.runPhoto()
        await drive(harness.clock, until: task)

        let body = try await harness.bodyJSON(0)
        #expect(body["model"] as? String == "sonnet")
        let images = try #require(body["images"] as? [[String: Any]])
        #expect(images.count == 1)
        #expect(images.first?["media_type"] as? String == "image/jpeg")
        #expect(images.first?["data"] as? String == engineTestPhoto.jpeg.base64EncodedString())
        let prompt = try #require(body["prompt"] as? String)
        #expect(prompt.contains(#""task":"describe""#))
    }

    @Test func laterRoundsNeverCarryThePhotoAndUseTheDescriptions() async throws {
        let biscotti = engineCandidate("Biscotti Demo", .openFoodFacts)
        let crema = engineCandidate("Biscotti Demo Crema", .openFoodFacts)
        let harness = EngineHarness(openFoodFacts: [biscotti, crema])
        await harness.answer(chatResponseBody(answer: describeAnswer("food", foods: [
            describedEntry("Biscotti", query: "biscotti", description: "Due biscotti su un piatto."),
        ])))
        await harness.answer(chatResponseBody(answer: chooseAnswer([(0, crema.id, [biscotti.id])])))
        let task = harness.runPhoto()
        await drive(harness.clock, until: task)

        #expect(await harness.transport.requests.count == 2)
        let choose = try await harness.bodyJSON(1)
        #expect(choose["images"] == nil)
        let prompt = try #require(choose["prompt"] as? String)
        #expect(prompt.contains(#""descriptions""#))
        #expect(!prompt.contains(#""request""#))
        #expect(harness.engine.request?.stage == .proposals)
    }

    @Test func photoIsReleasedBeforeTheSearchStarts() async throws {
        let pasta = engineCandidate("Pasta al pomodoro", .library)
        let harness = EngineHarness(library: [pasta])
        await harness.answer(chatResponseBody(answer: describeAnswer("food", foods: [
            describedEntry("Pasta al pomodoro", description: "Piatto di pasta al pomodoro."),
        ])))
        var inputAtSearch: AssistantInput?
        var sawSearch = false
        harness.engine.stageObserver = { stage in
            if stage == .searching {
                sawSearch = true
                inputAtSearch = harness.engine.request?.input
            }
        }
        let task = harness.runPhoto()
        await drive(harness.clock, until: task)

        #expect(sawSearch)
        #expect(inputAtSearch == nil)
        #expect(harness.engine.request?.input == nil)
    }

    @Test func describeCallHasThirtySecondsWhereTextCallsHaveTwenty() async throws {
        let pasta = engineCandidate("Pasta al pomodoro", .library)
        let harness = EngineHarness(library: [pasta])
        await harness.answer(chatResponseBody(answer: describeAnswer("food", foods: [
            describedEntry("Pasta al pomodoro", description: "Piatto di pasta al pomodoro."),
        ])), delay: .seconds(25))
        let task = harness.runPhoto()
        await drive(harness.clock, until: task)

        #expect(harness.engine.request?.stage == .proposals)
        #expect(harness.failure == nil)
    }

    @Test func describeCallPastThirtySecondsIsUnreachableAndNotRetried() async throws {
        let pasta = engineCandidate("Pasta al pomodoro", .library)
        let harness = EngineHarness(library: [pasta])
        await harness.answer(chatResponseBody(answer: describeAnswer("food", foods: [
            describedEntry("Pasta al pomodoro", description: "Piatto di pasta al pomodoro."),
        ])), delay: .seconds(31))
        let task = harness.runPhoto()
        await drive(harness.clock, until: task)

        #expect(harness.failure == .unreachable)
        #expect(await harness.transport.requests.count == 1)
    }

    @Test func barcodeAnswerSwitchesToTheBarcodeRouteAndReleasesThePhoto() async throws {
        let harness = EngineHarness()
        await harness.answer(chatResponseBody(answer: describeAnswer("barcode", barcode: "8000500310427")))
        let task = harness.runPhoto()
        await drive(harness.clock, until: task)

        #expect(harness.engine.photoRoute == .barcode(digits: "8000500310427"))
        #expect(harness.engine.request?.input == nil)
        #expect(harness.failure == nil)
        #expect(await harness.transport.requests.count == 1)
    }

    @Test func barcodeAnswerWithoutReadableDigitsSwitchesToTheBarcodeRoute() async throws {
        let harness = EngineHarness()
        await harness.answer(chatResponseBody(answer: describeAnswer("barcode")))
        let task = harness.runPhoto()
        await drive(harness.clock, until: task)

        #expect(harness.engine.photoRoute == .barcode(digits: nil))
    }

    @Test func nutritionTableAnswerSwitchesToTheLabelRoute() async throws {
        let harness = EngineHarness()
        await harness.answer(chatResponseBody(answer: describeAnswer("nutritionTable")))
        let task = harness.runPhoto()
        await drive(harness.clock, until: task)

        #expect(harness.engine.photoRoute == .nutritionTable)
        #expect(harness.engine.request?.input == nil)
        #expect(await harness.transport.requests.count == 1)
    }

    @Test func foodPhotoWithNoFoodsIsNothingRecognised() async throws {
        let harness = EngineHarness()
        await harness.answer(chatResponseBody(answer: describeAnswer("food")))
        let task = harness.runPhoto()
        await drive(harness.clock, until: task)

        #expect(harness.failure == .noFood)
        #expect(harness.engine.photoRoute == nil)
    }

    @Test func noteCarriesTheBarcodeDigitsWhenPhotoStartsAfterAMiss() async throws {
        let harness = EngineHarness()
        await harness.answer(chatResponseBody(answer: describeAnswer("nutritionTable")))
        let task = harness.runPhoto(note: "8000500310427")
        await drive(harness.clock, until: task)

        let prompt = try #require(try await harness.bodyJSON(0)["prompt"] as? String)
        let object = try #require(try JSONSerialization.jsonObject(with: Data(prompt.utf8)) as? [String: Any])
        #expect(object["note"] as? String == "8000500310427")
    }

    @Test func invalidDescribeAnswerIsRetriedOnceAndThenFails() async throws {
        let harness = EngineHarness()
        let invalid = try loadAssistantFixture(named: "describe-invalid-kind")
        await harness.transport.enqueue(.respond(status: 200, body: chatResponseBody(text: String(decoding: invalid, as: UTF8.self))), forPath: "/chat")
        await harness.transport.enqueue(.respond(status: 200, body: chatResponseBody(text: String(decoding: invalid, as: UTF8.self))), forPath: "/chat")
        let task = harness.runPhoto()
        await drive(harness.clock, until: task)

        #expect(harness.failure == .failed)
        #expect(await harness.transport.requests.count == 2)
    }

    @Test func routeIsClearedWhenANewRequestStarts() async throws {
        let harness = EngineHarness()
        await harness.answer(chatResponseBody(answer: describeAnswer("nutritionTable")))
        let first = harness.runPhoto()
        await drive(harness.clock, until: first)
        #expect(harness.engine.photoRoute == .nutritionTable)

        let second = harness.run("ciao")
        #expect(harness.engine.photoRoute == nil)
        await drive(harness.clock, until: second)
    }

    private func sofioLibrary() -> [SearchCandidate] {
        ["Soffio Pistacchio", "Soffio Nocciola", "Soffio Cacao", "Soffio Vaniglia", "Soffio Lime"].map {
            engineCandidate($0, .library)
        }
    }

    private func runPistacchio(_ harness: EngineHarness) async {
        await harness.answer(chatResponseBody(answer: foodAnswer([foodEntry("Soffio Pistacchio", query: "soffio")])))
        await harness.answer(chatResponseBody(answer: chooseAnswer([(0, "library:soffio-pistacchio", [])])))
        await drive(harness.clock, until: harness.run("soffio pistacchio"))
    }

    @Test func noMovesTheProposalToAlternativesAndRecordsTheRejection() async throws {
        let harness = EngineHarness(library: sofioLibrary())
        await runPistacchio(harness)
        let pistacchio = try #require(harness.engine.request?.foods.first?.chosen)

        #expect(harness.engine.reject(foodIndex: 0))

        let food = try #require(harness.engine.request?.foods.first)
        #expect(food.state == .alternatives)
        #expect(food.chosen == nil)
        #expect(food.rejectedIds == [pistacchio.id])
        let alternatives = harness.engine.alternatives(forFood: 0)
        #expect(alternatives.count == 4)
        #expect(!alternatives.contains(pistacchio))
    }

    @Test func pickingAnAlternativeProposesThatRowAndKeepsTheRejection() async throws {
        let harness = EngineHarness(library: sofioLibrary())
        await runPistacchio(harness)
        let pistacchio = try #require(harness.engine.request?.foods.first?.chosen)
        let cacao = try #require(harness.engine.alternatives(forFood: 0).first { $0.name == "Soffio Cacao" })
        harness.engine.reject(foodIndex: 0)

        #expect(harness.engine.pickAlternative(foodIndex: 0, candidateId: cacao.id))

        let food = try #require(harness.engine.request?.foods.first)
        #expect(food.state == .proposed)
        #expect(food.chosen == cacao)
        #expect(food.rejectedIds == [pistacchio.id])
    }

    @Test func pickingAnIdThatIsNotAnAlternativeChangesNothing() async throws {
        let harness = EngineHarness(library: sofioLibrary())
        await runPistacchio(harness)
        harness.engine.reject(foodIndex: 0)

        #expect(!harness.engine.pickAlternative(foodIndex: 0, candidateId: "library:unknown"))
        #expect(harness.engine.request?.foods.first?.state == .alternatives)
        #expect(harness.engine.request?.foods.first?.chosen == nil)
    }

    @Test func searchAgainNeverProposesARejectedProductAgain() async throws {
        let harness = EngineHarness(library: sofioLibrary())
        await runPistacchio(harness)
        let pistacchio = try #require(harness.engine.request?.foods.first?.chosen)
        harness.engine.reject(foodIndex: 0)
        await harness.answer(chatResponseBody(answer: ["query": "soffio lime", "altQueries": []]))

        let task = harness.engine.searchAgain(foodIndex: 0, refine: "quello al lime")
        await drive(harness.clock, until: task)

        let food = try #require(harness.engine.request?.foods.first)
        #expect(food.state == .alternatives)
        #expect(harness.engine.alternatives(forFood: 0).map(\.name) == ["Soffio Lime"])
        #expect(food.rejectedIds == [pistacchio.id])
        #expect(food.alternativeOrder.isEmpty)
        let prompt = try await harness.promptJSON(2)
        #expect(prompt["task"] as? String == "requery")
        #expect(prompt["refine"] as? String == "quello al lime")
        #expect(prompt["rejectedNames"] as? [String] == ["Soffio Pistacchio"])
        #expect(try await harness.bodyJSON(2)["model"] as? String == "haiku")
    }

    @Test func searchAgainIsBusyWhileTheRoundRuns() async throws {
        let harness = EngineHarness(library: sofioLibrary())
        await runPistacchio(harness)
        harness.engine.reject(foodIndex: 0)
        await harness.answer(chatResponseBody(answer: ["query": "soffio lime", "altQueries": []]), delay: .seconds(5))

        let task = harness.engine.searchAgain(foodIndex: 0, refine: nil)
        await harness.clock.waitUntilSleeping(count: 1)
        #expect(harness.engine.request?.foods.first?.state == .busy)
        await drive(harness.clock, until: task)
        #expect(harness.engine.request?.foods.first?.state == .alternatives)
    }

    @Test func invalidRequeryAnswerTwiceMarksOnlyThatFoodAsError() async throws {
        let harness = EngineHarness(library: sofioLibrary() + [engineCandidate("Mela Verde", .library)])
        await harness.answer(chatResponseBody(answer: foodAnswer([
            foodEntry("Soffio Pistacchio", query: "soffio pistacchio"),
            foodEntry("Mela Verde", query: "mela verde"),
        ])))
        await drive(harness.clock, until: harness.run("soffio pistacchio e mela verde"))
        harness.engine.reject(foodIndex: 0)
        await harness.answer(chatResponseBody(text: "not json"))
        await harness.answer(chatResponseBody(text: "still not json"))

        let task = harness.engine.searchAgain(foodIndex: 0, refine: nil)
        await drive(harness.clock, until: task)

        let request = try #require(harness.engine.request)
        #expect(request.foods[0].state == .error)
        #expect(request.foods[1].state == .proposed)
        #expect(request.stage == .proposals)
        #expect(request.failure == nil)
        #expect(await harness.transport.requests.count == 3)
    }

    @Test func failingSourceDuringSearchAgainGivesErrorAndNoEstimate() async throws {
        let harness = EngineHarness(library: sofioLibrary(), openFoodFactsFailsFor: "zzz")
        await runPistacchio(harness)
        harness.engine.reject(foodIndex: 0)
        await harness.answer(chatResponseBody(answer: ["query": "soffio zzz", "altQueries": []]))

        let task = harness.engine.searchAgain(foodIndex: 0, refine: nil)
        await drive(harness.clock, until: task)

        let food = try #require(harness.engine.request?.foods.first)
        #expect(food.state == .error)
        #expect(food.chosen == nil)
        #expect(food.estimate == nil)
        #expect(harness.engine.request?.failure == nil)
    }

    @Test func removingARowLeavesTheOtherRowsUntouchedAndRestoreBringsItBack() async throws {
        let harness = EngineHarness(library: sofioLibrary() + [engineCandidate("Mela Verde", .library)])
        await harness.answer(chatResponseBody(answer: foodAnswer([
            foodEntry("Soffio Pistacchio", query: "soffio pistacchio"),
            foodEntry("Mela Verde", query: "mela verde"),
        ])))
        await drive(harness.clock, until: harness.run("soffio pistacchio e mela verde"))

        #expect(harness.engine.remove(foodIndex: 0))
        let removed = try #require(harness.engine.request?.foods)
        #expect(removed[0].state == .removed(previous: .proposed))
        #expect(removed[1].state == .proposed)
        #expect(harness.engine.canConfirmFoods)

        #expect(harness.engine.restore(foodIndex: 0))
        #expect(harness.engine.request?.foods[0].state == .proposed)
    }

    @Test func confirmationNeedsAtLeastOneRowAndNoRowInAlternatives() async throws {
        let harness = EngineHarness(library: sofioLibrary() + [engineCandidate("Mela Verde", .library)])
        await harness.answer(chatResponseBody(answer: foodAnswer([
            foodEntry("Soffio Pistacchio", query: "soffio pistacchio"),
            foodEntry("Mela Verde", query: "mela verde"),
        ])))
        await drive(harness.clock, until: harness.run("soffio pistacchio e mela verde"))

        harness.engine.reject(foodIndex: 1)
        #expect(!harness.engine.canConfirmFoods)
        harness.engine.remove(foodIndex: 1)
        #expect(harness.engine.canConfirmFoods)
        harness.engine.remove(foodIndex: 0)
        #expect(!harness.engine.canConfirmFoods)
    }

    @Test func aSingleFoodCannotBeRemoved() async throws {
        let harness = EngineHarness(library: sofioLibrary())
        await runPistacchio(harness)

        #expect(!harness.engine.remove(foodIndex: 0))
        #expect(harness.engine.request?.foods.first?.state == .proposed)
    }

    @Test func everySourceAnsweredEmptyEstimatesAutomatically() async throws {
        let harness = EngineHarness()
        await harness.answer(chatResponseBody(answer: foodAnswer([foodEntry("Pasta al pomodoro", unit: "serving", grams: 320)])))
        await harness.answer(chatResponseBody(answer: estimateAnswer()))
        let task = harness.run("pasta al pomodoro")
        await drive(harness.clock, until: task)

        let request = try #require(harness.engine.request)
        let food = try #require(request.foods.first)
        #expect(request.stage == .proposals)
        #expect(food.state == .estimate)
        #expect(food.chosen == nil)
        #expect(food.estimate == Estimate(
            name: "Pasta al pomodoro", basis: .per100g,
            per100: Nutrients(kcal: 155, fat: 2.6, carbs: 28, protein: 5.2), portionGrams: 320,
            automatic: true, sourcesAsked: [.library, .yazio, .openFoodFacts]))
        #expect(harness.stages.stages == [.understanding, .searching, .estimating, .proposals])
        #expect(await harness.transport.requests.count == 2)
        #expect(try await harness.bodyJSON(1)["model"] as? String == "haiku")
    }

    @Test func disabledYazioIsNeverNamedAsAskedInTheEstimate() async throws {
        let harness = EngineHarness(disabled: [.yazio])
        await harness.answer(chatResponseBody(answer: foodAnswer([foodEntry("Pasta al pomodoro")])))
        await harness.answer(chatResponseBody(answer: estimateAnswer()))
        let task = harness.run("pasta al pomodoro")
        await drive(harness.clock, until: task)

        let food = try #require(harness.engine.request?.foods.first)
        #expect(food.estimate?.automatic == true)
        #expect(food.estimate?.sourcesAsked == [.library, .openFoodFacts])
    }

    @Test func aFailedSourceGivesTheErrorStateAndNoAutomaticEstimate() async throws {
        let harness = EngineHarness(openFoodFactsFailsFor: "pasta")
        await harness.answer(chatResponseBody(answer: foodAnswer([foodEntry("Pasta al pomodoro")])))
        let task = harness.run("pasta al pomodoro")
        await drive(harness.clock, until: task)

        let request = try #require(harness.engine.request)
        #expect(request.stage == .proposals)
        #expect(request.failure == nil)
        #expect(request.foods.first?.state == .error)
        #expect(request.foods.first?.estimate == nil)
        #expect(!harness.stages.stages.contains(.estimating))
        #expect(await harness.transport.requests.count == 1)
    }

    @Test func stimaComunqueEstimatesAFoodThatHasACandidate() async throws {
        let soffio = engineCandidate("Soffio Pistacchio", .library)
        let harness = EngineHarness(library: [soffio])
        await harness.answer(chatResponseBody(answer: foodAnswer([foodEntry("Soffio Pistacchio", unit: "serving", grams: 30)])))
        await harness.answer(chatResponseBody(answer: estimateAnswer(name: "Soffio Pistacchio")))
        let proposal = harness.run("soffio pistacchio")
        await drive(harness.clock, until: proposal)
        let estimating = harness.engine.estimate(foodIndex: 0)
        await drive(harness.clock, until: estimating)

        let request = try #require(harness.engine.request)
        let food = try #require(request.foods.first)
        #expect(request.stage == .proposals)
        #expect(food.state == .estimate)
        #expect(food.chosen == soffio)
        #expect(food.estimate?.automatic == false)
        #expect(food.estimate?.sourcesAsked == [.library, .yazio])
    }

    @Test func stimaComunqueWorksFromTheErrorStateAfterAFailedSource() async throws {
        let harness = EngineHarness(openFoodFactsFailsFor: "pasta")
        await harness.answer(chatResponseBody(answer: foodAnswer([foodEntry("Pasta al pomodoro")])))
        await harness.answer(chatResponseBody(answer: estimateAnswer()))
        let proposal = harness.run("pasta al pomodoro")
        await drive(harness.clock, until: proposal)
        let estimating = harness.engine.estimate(foodIndex: 0)
        await drive(harness.clock, until: estimating)

        let food = try #require(harness.engine.request?.foods.first)
        #expect(food.state == .estimate)
        #expect(food.estimate?.automatic == false)
        #expect(food.estimate?.sourcesAsked == [.library, .yazio, .openFoodFacts])
    }

    @Test func estimateForAnUnknownFoodStartsNothing() async throws {
        let harness = EngineHarness()
        let task = harness.engine.estimate(foodIndex: 0)
        await drive(harness.clock, until: task)

        #expect(harness.engine.request == nil)
        #expect(await harness.transport.requests.isEmpty)
    }

    @Test func estimateInvalidTwiceFailsTheFoodWithoutAnEstimateOrARequestFailure() async throws {
        let harness = EngineHarness()
        await harness.answer(chatResponseBody(answer: foodAnswer([foodEntry("Pasta al pomodoro")])))
        await harness.answer(chatResponseBody(answer: estimateAnswer(kcal: 1200)))
        await harness.answer(chatResponseBody(answer: estimateAnswer(kcal: 1200)))
        let task = harness.run("pasta al pomodoro")
        await drive(harness.clock, until: task)

        let request = try #require(harness.engine.request)
        #expect(request.stage == .proposals)
        #expect(request.failure == nil)
        #expect(request.foods.first?.state == .error)
        #expect(request.foods.first?.estimate == nil)
        #expect(await harness.transport.requests.count == 3)
    }

    @Test func invalidEstimateAnswerIsRetriedOnceAndThenAccepted() async throws {
        let harness = EngineHarness()
        await harness.answer(chatResponseBody(answer: foodAnswer([foodEntry("Pasta al pomodoro")])))
        await harness.answer(chatResponseBody(answer: estimateAnswer(kcal: 1200)))
        await harness.answer(chatResponseBody(answer: estimateAnswer()))
        let task = harness.run("pasta al pomodoro")
        await drive(harness.clock, until: task)

        #expect(harness.engine.request?.foods.first?.state == .estimate)
        #expect(harness.engine.request?.foods.first?.estimate?.per100.kcal == 155)
        #expect(await harness.transport.requests.count == 3)
    }

    @Test func photoFoodEstimateUsesSonnetAndItsDescriptionWithoutTheImage() async throws {
        let harness = EngineHarness()
        await harness.answer(chatResponseBody(answer: describeAnswer(
            "food", foods: [describedEntry("Pasta al pomodoro", description: "Piatto fondo di spaghetti.")])))
        await harness.answer(chatResponseBody(answer: estimateAnswer()))
        let task = harness.runPhoto()
        await drive(harness.clock, until: task)

        #expect(harness.engine.request?.foods.first?.state == .estimate)
        #expect(harness.engine.request?.foods.first?.estimate?.automatic == true)
        let estimateBody = try await harness.bodyJSON(1)
        #expect(estimateBody["model"] as? String == "sonnet")
        #expect(estimateBody["images"] == nil || estimateBody["images"] is NSNull)
        let prompt = try await harness.promptJSON(1)
        #expect(prompt["description"] as? String == "Piatto fondo di spaghetti.")
    }

    @Test func mixedChooseAndAutomaticEstimateGoThroughChoosingToEstimating() async throws {
        let biscotti = engineCandidate("Biscotti Demo", .openFoodFacts)
        let crema = engineCandidate("Biscotti Demo Crema", .openFoodFacts)
        let harness = EngineHarness(openFoodFacts: [biscotti, crema])
        await harness.answer(chatResponseBody(answer: foodAnswer([
            foodEntry("Biscotti", query: "biscotti"),
            foodEntry("Pasta al pomodoro", query: "pasta al pomodoro", unit: "serving", grams: 320),
        ])))
        await harness.answer(chatResponseBody(answer: chooseAnswer([(0, crema.id, [biscotti.id])])))
        await harness.answer(chatResponseBody(answer: estimateAnswer()))
        let task = harness.run("biscotti e pasta al pomodoro")
        await drive(harness.clock, until: task)

        let request = try #require(harness.engine.request)
        #expect(request.stage == .proposals)
        #expect(request.foods.map(\.state) == [.proposed, .estimate])
        #expect(harness.stages.stages == [.understanding, .searching, .choosing, .estimating, .proposals])
    }

    @Test func invalidAnswerRetryCarriesTheInvalidAnswerLineOnlyOnTheRetry() async throws {
        let soffio = engineCandidate("Soffio Pistacchio", .library)
        let harness = EngineHarness(library: [soffio])
        await harness.answer(chatResponseBody(text: "Sure, here is the answer."))
        await harness.answer(chatResponseBody(answer: foodAnswer([foodEntry("Soffio Pistacchio")])))
        let task = harness.run("soffio pistacchio")
        await drive(harness.clock, until: task)

        let first = try await harness.promptJSON(0)
        let retry = try await harness.promptJSON(1)
        #expect(first["retry"] == nil)
        #expect(retry["retry"] as? String == AssistantPrompts.invalidAnswerNote)
        #expect(retry["task"] as? String == first["task"] as? String)
        #expect(retry["text"] as? String == first["text"] as? String)
    }
}
