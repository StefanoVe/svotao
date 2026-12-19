import FoodLookup
import Foundation
import MealAssistant
import NutritionCore
import Synchronization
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
        await harness.answer(chatResponseBody(answer: portionsAnswer([
            PortionEntry(foodIndex: 0, quantity: 1, unit: "serving", grams: 30, reason: "una porzione di soffio"),
        ])))
        let task = harness.run("una porzione di soffio pistacchio")
        await drive(harness.clock, until: task)

        let request = try #require(harness.engine.request)
        #expect(request.stage == .proposals)
        #expect(request.failure == nil)
        #expect(request.foods.count == 1)
        #expect(request.foods.first?.chosen == soffio)
        #expect(request.foods.first?.state == .proposed)
        #expect(request.foods.first?.portion?.grams == 30)
        #expect(await harness.transport.requests.count == 2)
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
        await harness.answer(chatResponseBody(answer: portionsAnswer([
            PortionEntry(foodIndex: 0, quantity: 1, unit: "serving", grams: 320, reason: "un piatto medio di pasta"),
        ])))
        let task = harness.runPhoto()
        await drive(harness.clock, until: task)

        let request = try #require(harness.engine.request)
        #expect(request.stage == .proposals)
        #expect(request.foods.first?.origin == .photo)
        #expect(request.foods.first?.description == "Piatto di pasta al pomodoro.")
        #expect(request.foods.first?.chosen == pasta)
        #expect(await harness.transport.requests.count == 2)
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
        await harness.answer(chatResponseBody(answer: portionsAnswer([
            PortionEntry(foodIndex: 0, quantity: 1, unit: "serving", grams: 320, reason: "due biscotti"),
        ])))
        let task = harness.runPhoto()
        await drive(harness.clock, until: task)

        #expect(await harness.transport.requests.count == 3)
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

        #expect(harness.engine.pickAlternative(foodIndex: 0, candidateId: cacao.id) != nil)

        let food = try #require(harness.engine.request?.foods.first)
        #expect(food.state == .proposed)
        #expect(food.chosen == cacao)
        #expect(food.rejectedIds == [pistacchio.id])
    }

    @Test func pickingAnIdThatIsNotAnAlternativeChangesNothing() async throws {
        let harness = EngineHarness(library: sofioLibrary())
        await runPistacchio(harness)
        harness.engine.reject(foodIndex: 0)

        #expect(harness.engine.pickAlternative(foodIndex: 0, candidateId: "library:unknown") == nil)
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
        await harness.answer(chatResponseBody(answer: portionsAnswer([
            PortionEntry(foodIndex: 0, quantity: 1, unit: "serving", grams: 30, reason: "una porzione di soffio"),
        ])))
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

    @Test func paninoKebabWithoutServingsGetsAClaudeDecidedAssumedPortion() async throws {
        let kebab = engineCandidate("Panino kebab", .library)
        let harness = EngineHarness(library: [kebab])
        await harness.answer(chatResponseBody(answer: foodAnswer([unstatedPieceEntry("Panino kebab")])))
        await harness.answer(chatResponseBody(answer: portionsAnswer([
            PortionEntry(foodIndex: 0, quantity: 1, unit: "piece", grams: 300, reason: "un panino kebab medio, circa 300 g"),
        ])))
        let task = harness.run("ho mangiato un panino kebab")
        await drive(harness.clock, until: task)

        let request = try #require(harness.engine.request)
        let food = try #require(request.foods.first)
        #expect(request.stage == .proposals)
        #expect(request.failure == nil)
        #expect(food.portion == RequestedPortion(quantity: 1, unit: .piece, grams: 300, portionAssumed: true))
        #expect(food.portion?.grams != 100)
        #expect(food.portionReason == "un panino kebab medio, circa 300 g")
        #expect(food.portionFallback == nil)
        #expect(await harness.transport.portionsCallCount() == 1)
        let prompt = try await harness.promptJSON(1)
        #expect(prompt["request"] as? String == "ho mangiato un panino kebab")
        let sent = try #require((prompt["foods"] as? [[String: Any]])?.first)
        let record = try #require(sent["record"] as? [String: Any])
        #expect((record["servings"] as? [Any])?.isEmpty == true)
        #expect(harness.stages.stages == [.understanding, .searching, .decidingPortions, .proposals])
    }

    @Test func duePaniniKebabUsesTheQuantityAndTheAnsweredTotal() async throws {
        let kebab = engineCandidate("Panino kebab", .library)
        let harness = EngineHarness(library: [kebab])
        await harness.answer(chatResponseBody(answer: foodAnswer([unstatedPieceEntry("Panino kebab", quantity: 2)])))
        await harness.answer(chatResponseBody(answer: portionsAnswer([
            PortionEntry(foodIndex: 0, quantity: 2, unit: "piece", grams: 600, reason: "due panini kebab, circa 600 g"),
        ])))
        let task = harness.run("due panini kebab")
        await drive(harness.clock, until: task)

        let food = try #require(harness.engine.request?.foods.first)
        #expect(food.portion == RequestedPortion(quantity: 2, unit: .piece, grams: 600, portionAssumed: true))
        #expect(food.portionReason == "due panini kebab, circa 600 g")
    }

    @Test func twoFoodsShareOnePortionsCall() async throws {
        let kebab = engineCandidate("Panino kebab", .library)
        let beer = engineCandidate("Birra Demo", .library)
        let harness = EngineHarness(library: [kebab, beer])
        await harness.answer(chatResponseBody(answer: foodAnswer([
            unstatedPieceEntry("Panino kebab"),
            unstatedPieceEntry("Birra Demo"),
        ])))
        await harness.answer(chatResponseBody(answer: portionsAnswer([
            PortionEntry(foodIndex: 0, quantity: 1, unit: "piece", grams: 300, reason: "un panino kebab medio"),
            PortionEntry(foodIndex: 1, quantity: 1, unit: "piece", grams: 330, reason: "una lattina da 330 ml"),
        ])))
        let task = harness.run("un panino kebab e una birra demo")
        await drive(harness.clock, until: task)

        let request = try #require(harness.engine.request)
        #expect(request.stage == .proposals)
        #expect(request.foods.map(\.portion?.grams) == [300, 330])
        #expect(await harness.transport.portionsCallCount() == 1)
        #expect(await harness.transport.requests.count == 2)
    }

    @Test func statedGramsSkipTheCallEntirely() async throws {
        let pasta = engineCandidate("Pasta di grano", .library)
        let harness = EngineHarness(library: [pasta])
        await harness.answer(chatResponseBody(answer: foodAnswer([foodEntry("Pasta di grano", query: "pasta", unit: "g", grams: 80)])))
        let task = harness.run("80 g di pasta")
        await drive(harness.clock, until: task)

        let food = try #require(harness.engine.request?.foods.first)
        #expect(food.portion == RequestedPortion(quantity: 80, unit: .g, grams: 80, portionAssumed: false))
        #expect(food.portionReason == nil)
        #expect(await harness.transport.requests.count == 1)
        #expect(await harness.transport.portionsCallCount() == 0)
        #expect(!harness.stages.stages.contains(.decidingPortions))
    }

    @Test func unmatchedFoodIsEstimatedWithItsPortionAndReason() async throws {
        let harness = EngineHarness()
        var estimate = estimateAnswer(name: "Zuppa Demo")
        estimate["reason"] = "una zuppa media, circa 320 g"
        await harness.answer(chatResponseBody(answer: foodAnswer([unstatedPieceEntry("Zuppa Demo")])))
        await harness.answer(chatResponseBody(answer: estimate))
        let task = harness.run("una zuppa demo")
        await drive(harness.clock, until: task)

        let request = try #require(harness.engine.request)
        let food = try #require(request.foods.first)
        #expect(request.stage == .proposals)
        #expect(food.state == .estimate)
        #expect(food.portion == RequestedPortion(quantity: 1, unit: .piece, grams: 320, portionAssumed: true))
        #expect(food.portionReason == "una zuppa media, circa 320 g")
        #expect(food.estimate?.reason == "una zuppa media, circa 320 g")
        #expect(await harness.transport.portionsCallCount() == 0)
        #expect(harness.stages.stages == [.understanding, .searching, .estimating, .proposals])
    }

    @Test func invalidPortionsAnswerIsRetriedWithTheInvalidAnswerLine() async throws {
        let kebab = engineCandidate("Panino kebab", .library)
        let harness = EngineHarness(library: [kebab])
        await harness.answer(chatResponseBody(answer: foodAnswer([unstatedPieceEntry("Panino kebab")])))
        await harness.answer(chatResponseBody(text: "Sure, a kebab is about 300 g."))
        await harness.answer(chatResponseBody(answer: portionsAnswer([
            PortionEntry(foodIndex: 0, quantity: 1, unit: "piece", grams: 300, reason: "un panino kebab medio"),
        ])))
        let task = harness.run("ho mangiato un panino kebab")
        await drive(harness.clock, until: task)

        let food = try #require(harness.engine.request?.foods.first)
        #expect(food.portion?.grams == 300)
        #expect(food.portionFallback == nil)
        #expect(await harness.transport.portionsCallCount() == 2)
        let retry = try await harness.promptJSON(2)
        #expect(retry[AssistantPrompts.invalidAnswerKey] as? String == AssistantPrompts.invalidAnswerNote)
    }

    @Test func portionsAnswerInvalidTwiceLeavesEveryFoodToSetAndTheRequestContinues() async throws {
        let kebab = engineCandidate("Panino kebab", .library)
        let beer = engineCandidate("Birra Demo", .library)
        let harness = EngineHarness(library: [kebab, beer])
        await harness.answer(chatResponseBody(answer: foodAnswer([
            unstatedPieceEntry("Panino kebab"),
            unstatedPieceEntry("Birra Demo"),
        ])))
        await harness.answer(chatResponseBody(text: "Sure, a kebab is about 300 g."))
        await harness.answer(chatResponseBody(text: "{\"kind\": \"portions\""))
        let task = harness.run("un panino kebab e una birra demo")
        await drive(harness.clock, until: task)

        let request = try #require(harness.engine.request)
        #expect(request.stage == .proposals)
        #expect(request.failure == nil)
        #expect(request.foods.allSatisfy { $0.portion == nil })
        #expect(request.foods.allSatisfy { $0.portionFallback == .invalidAnswer })
        #expect(request.foods.allSatisfy { $0.state == .proposed })
        #expect(harness.engine.canConfirmFoods == false)
        #expect(await harness.transport.portionsCallCount() == 2)
    }

    @Test func portionsBridgeFailuresLeaveThePortionToSetWithoutFailingTheRequest() async throws {
        let cases: [(StubBridgeTransport.Step, String)] = [
            (.respond(status: 401, body: Data()), "unauthorized"),
            (.respond(status: 500, body: Data()), "failed"),
            (.fail(.cannotConnectToHost), "unreachable"),
            (.respond(status: 200, body: chatResponseBody(text: "", isError: true)), "is_error"),
        ]
        for (step, label) in cases {
            let kebab = engineCandidate("Panino kebab", .library)
            let harness = EngineHarness(library: [kebab])
            await harness.answer(chatResponseBody(answer: foodAnswer([unstatedPieceEntry("Panino kebab")])))
            await harness.transport.enqueue(step, forPath: "/chat")
            let task = harness.run("ho mangiato un panino kebab")
            await drive(harness.clock, until: task)

            let request = try #require(harness.engine.request)
            let food = try #require(request.foods.first)
            #expect(request.stage == .proposals, "\(label)")
            #expect(request.failure == nil, "\(label)")
            #expect(food.portion == nil, "\(label)")
            #expect(food.portionFallback == .bridgeUnavailable, "\(label)")
            #expect(food.state == .proposed, "\(label)")
            #expect(harness.engine.canConfirmFoods == false, "\(label)")
            #expect(await harness.transport.portionsCallCount() == 1, "\(label)")
        }
    }

    @Test func cancellingDuringThePortionsCallAppliesNothing() async throws {
        let kebab = engineCandidate("Panino kebab", .library)
        let harness = EngineHarness(library: [kebab])
        await harness.answer(chatResponseBody(answer: foodAnswer([unstatedPieceEntry("Panino kebab")])))
        await harness.answer(chatResponseBody(answer: portionsAnswer([
            PortionEntry(foodIndex: 0, quantity: 1, unit: "piece", grams: 300, reason: "un panino kebab medio"),
        ])), delay: .seconds(100))
        let task = harness.run("ho mangiato un panino kebab")
        await harness.clock.waitUntilSleeping(count: 1)
        harness.engine.cancel()
        await drive(harness.clock, until: task)

        let request = try #require(harness.engine.request)
        #expect(request.stage == .cancelled)
        #expect(request.failure == nil)
        #expect(request.foods.allSatisfy { $0.portion == nil })
    }

    @Test func exhaustedBudgetBeforeThePortionsTimeoutLeavesThePortionUnsetAndCompletes() async throws {
        let biscotti = engineCandidate("Biscotti Demo", .openFoodFacts)
        let crema = engineCandidate("Biscotti Demo Crema", .openFoodFacts)
        let harness = EngineHarness(openFoodFacts: [biscotti, crema])
        await harness.answer(chatResponseBody(text: "not json"), delay: .seconds(19))
        await harness.answer(
            chatResponseBody(answer: foodAnswer([unstatedPieceEntry("Biscotti", query: "biscotti")])), delay: .seconds(19))
        await harness.answer(chatResponseBody(answer: chooseAnswer([(0, crema.id, [])])), delay: .seconds(2))
        await harness.answer(chatResponseBody(answer: portionsAnswer([
            PortionEntry(foodIndex: 0, quantity: 1, unit: "piece", grams: 60, reason: "un biscotto medio"),
        ])), delay: .seconds(25))
        let task = harness.run("due biscotti")
        await drive(harness.clock, until: task)

        let request = try #require(harness.engine.request)
        let food = try #require(request.foods.first)
        #expect(request.failure == nil)
        #expect(request.stage == .proposals)
        #expect(request.hasExhaustedBudget)
        #expect(food.portion == nil)
        #expect(food.portionFallback == .bridgeUnavailable)
        #expect(harness.engine.canConfirmFoods == false)
        #expect(await harness.transport.portionsCallCount() == 1)
    }

    @Test func exhaustedBudgetMakesNoPortionsCallAndLeavesFoodsToSetWithBridgeUnavailable() async throws {
        let kebab = engineCandidate("Panino kebab", .library)
        let base = TestClock()
        let elapsing = ElapsingClock(base: base)
        let transport = StubBridgeTransport(clock: base)
        let spending = BudgetSpendingTransport(inner: transport, clock: elapsing, spend: AssistantRequest.activeWorkBudget)
        let search = OneShotSearch(
            providers: [
                StubSearchProvider(id: .library, items: [kebab]),
                StubSearchProvider(id: .yazio, items: []),
                StubSearchProvider(id: .openFoodFacts, items: []),
            ],
            disabled: [], timeout: .seconds(5), clock: base)
        let address = try BridgeAddress.parse("https://bridge.example")
        let engine = AssistantEngine(
            availability: .available,
            makeClient: {
                BridgeClient(address: address, transport: spending, credentials: FakeCredentialSource(), clock: base)
            },
            search: search, clock: elapsing, calendar: EngineFixture.calendar, now: { EngineFixture.now })
        await transport.enqueue(
            .respond(status: 200, body: chatResponseBody(answer: foodAnswer([unstatedPieceEntry("Panino kebab")]))),
            forPath: "/chat")
        let task = engine.start(text: "ho mangiato un panino kebab", diaryDay: EngineFixture.diaryDay, screenMeal: .dinner)
        await drive(base, until: task)

        let request = try #require(engine.request)
        let food = try #require(request.foods.first)
        #expect(request.hasExhaustedBudget)
        #expect(request.stage == .proposals)
        #expect(request.failure == nil)
        #expect(food.portion == nil)
        #expect(food.portionFallback == .bridgeUnavailable)
        #expect(food.state == .proposed)
        #expect(engine.canConfirmFoods == false)
        #expect(await transport.portionsCallCount() == 0)
        #expect(await transport.requests.count == 1)
    }

    @Test func twoSlicesUseTheRecordServingWeightNotClaudesGrams() async throws {
        let biscotte = engineCandidate("Fette biscottate", .library, servings: [Serving(label: "fetta", grams: 7)])
        let harness = EngineHarness(library: [biscotte])
        await harness.answer(chatResponseBody(answer: foodAnswer([unstatedServingEntry("Fette biscottate", quantity: 2)])))
        await harness.answer(chatResponseBody(answer: portionsAnswer([
            PortionEntry(foodIndex: 0, quantity: 2, unit: "serving", grams: 15, servingUsed: "fetta", portionAssumed: false, reason: "due fette da 7 g"),
        ])))
        let task = harness.run("2 fette biscottate")
        await drive(harness.clock, until: task)

        let food = try #require(harness.engine.request?.foods.first)
        #expect(food.portion == RequestedPortion(quantity: 2, unit: .serving, grams: 14, portionAssumed: false, servingLabel: "fetta"))
        #expect(food.portionFallback == nil)
        #expect(await harness.transport.portionsCallCount() == 1)
    }

    @Test func theServingClaudeNamesIsUsedWhenTheRecordHasSeveral() async throws {
        let cracker = engineCandidate(
            "Cracker Demo", .library,
            servings: [Serving(label: "fetta", grams: 7), Serving(label: "pezzo grande", grams: 20)])
        let harness = EngineHarness(library: [cracker])
        await harness.answer(chatResponseBody(answer: foodAnswer([unstatedServingEntry("Cracker Demo", quantity: 1)])))
        await harness.answer(chatResponseBody(answer: portionsAnswer([
            PortionEntry(foodIndex: 0, quantity: 1, unit: "serving", grams: 20, servingUsed: "Pezzo grande", portionAssumed: false, reason: "un pezzo grande"),
        ])))
        let task = harness.run("un cracker demo")
        await drive(harness.clock, until: task)

        let food = try #require(harness.engine.request?.foods.first)
        #expect(food.portion == RequestedPortion(quantity: 1, unit: .serving, grams: 20, portionAssumed: false, servingLabel: "pezzo grande"))
    }

    @Test func anOddServingClaudeIgnoresLeavesAnAssumedPortion() async throws {
        let biscotte = engineCandidate("Fette biscottate", .library, servings: [Serving(label: "goccia", grams: 1)])
        let harness = EngineHarness(library: [biscotte])
        await harness.answer(chatResponseBody(answer: foodAnswer([unstatedServingEntry("Fette biscottate", quantity: 2)])))
        await harness.answer(chatResponseBody(answer: portionsAnswer([
            PortionEntry(foodIndex: 0, quantity: 2, unit: "serving", grams: 300, reason: "due fette medie"),
        ])))
        let task = harness.run("2 fette biscottate")
        await drive(harness.clock, until: task)

        let food = try #require(harness.engine.request?.foods.first)
        #expect(food.portion == RequestedPortion(quantity: 2, unit: .serving, grams: 300, portionAssumed: true))
        #expect(food.portion?.servingLabel == nil)
    }

    @Test func statedRiceGramsWinOverARecordServingWithoutAClaudeCall() async throws {
        let rice = engineCandidate("Riso Demo", .library, servings: [Serving(label: "porzione", grams: 90)])
        let harness = EngineHarness(library: [rice])
        await harness.answer(chatResponseBody(answer: foodAnswer([foodEntry("Riso Demo", query: "riso", unit: "g", grams: 80)])))
        let task = harness.run("ottanta grammi di riso")
        await drive(harness.clock, until: task)

        let food = try #require(harness.engine.request?.foods.first)
        #expect(food.portion == RequestedPortion(quantity: 80, unit: .g, grams: 80, portionAssumed: false))
        #expect(await harness.transport.portionsCallCount() == 0)
        #expect(await harness.transport.requests.count == 1)
    }

    @Test func aStatedMillilitreDrinkKeepsMlAndNeverCallsClaude() async throws {
        let milk = SearchCandidate(
            provider: .library, name: "Latte Demo", productId: "latte-demo", basis: .per100ml,
            nutrients: Nutrients(kcal: 46, fat: 1.6, carbs: 4.8, protein: 3.4), servings: [Serving(label: "bicchiere", grams: 200)])
        let harness = EngineHarness(library: [milk])
        var entry = foodEntry("Latte Demo", query: "latte", unit: "ml", grams: 250)
        entry["quantity"] = 250
        await harness.answer(chatResponseBody(answer: foodAnswer([entry])))
        let task = harness.run("250 ml di latte demo")
        await drive(harness.clock, until: task)

        let food = try #require(harness.engine.request?.foods.first)
        #expect(food.portion == RequestedPortion(quantity: 250, unit: .ml, grams: 250, portionAssumed: false))
        #expect(await harness.transport.portionsCallCount() == 0)
    }

    @Test func mixedStatedAndUnstatedFoodsSendOnlyTheUnstatedOne() async throws {
        let pasta = engineCandidate("Pasta Demo", .library)
        let biscotte = engineCandidate("Fette biscottate", .library, servings: [Serving(label: "fetta", grams: 7)])
        let harness = EngineHarness(library: [pasta, biscotte])
        await harness.answer(chatResponseBody(answer: foodAnswer([
            foodEntry("Pasta Demo", query: "pasta", unit: "g", grams: 80),
            unstatedServingEntry("Fette biscottate", quantity: 2),
        ])))
        await harness.answer(chatResponseBody(answer: portionsAnswer([
            PortionEntry(foodIndex: 1, quantity: 2, unit: "serving", grams: 14, servingUsed: "fetta", portionAssumed: false, reason: "due fette"),
        ])))
        let task = harness.run("80 g di pasta demo e 2 fette biscottate")
        await drive(harness.clock, until: task)

        let prompt = try await harness.promptJSON(1)
        let sent = try #require(prompt["foods"] as? [[String: Any]])
        #expect(sent.count == 1)
        #expect(sent.first?["foodIndex"] as? Int == 1)
        let foods = try #require(harness.engine.request?.foods)
        #expect(foods[0].portion == RequestedPortion(quantity: 80, unit: .g, grams: 80, portionAssumed: false))
        #expect(foods[1].portion?.grams == 14)
    }

    @Test func photoPortionsCallCarriesTheDescriptionsAndNeverTheImage() async throws {
        let biscotte = engineCandidate("Fette biscottate", .library, servings: [Serving(label: "fetta", grams: 7)])
        let harness = EngineHarness(library: [biscotte])
        await harness.answer(chatResponseBody(answer: describeAnswer("food", foods: [
            describedEntry("Fette biscottate", query: "fette biscottate", description: "Due fette di pane biscottato."),
        ])))
        await harness.answer(chatResponseBody(answer: portionsAnswer([
            PortionEntry(foodIndex: 0, quantity: 1, unit: "serving", grams: 7, servingUsed: "fetta", portionAssumed: false, reason: "una fetta"),
        ])))
        let task = harness.runPhoto()
        await drive(harness.clock, until: task)

        let portions = try await harness.bodyJSON(1)
        #expect(portions["images"] == nil)
        let prompt = try #require(portions["prompt"] as? String)
        #expect(prompt.contains(#""descriptions""#))
        #expect(!prompt.contains(#""request""#))
        #expect(harness.engine.request?.foods.first?.portion?.grams == 7)
    }

    private func servedBiscotteLibrary() -> [SearchCandidate] {
        [
            engineCandidate("Biscotte Alfa", .library, servings: [Serving(label: "fetta", grams: 7)]),
            engineCandidate("Biscotte Beta", .library, servings: [Serving(label: "fetta", grams: 10)]),
            engineCandidate("Biscotte Gamma", .library),
            engineCandidate("Biscotte Delta", .library),
            engineCandidate("Biscotte Epsilon", .library),
        ]
    }

    private func enqueueBiscotteProposal(_ harness: EngineHarness) async {
        await harness.answer(chatResponseBody(answer: foodAnswer([unstatedServingEntry("Biscotte", query: "biscotte", quantity: 2)])))
        await harness.answer(chatResponseBody(answer: chooseAnswer([(0, "library:biscotte-alfa", ["library:biscotte-beta"])])))
        await harness.answer(chatResponseBody(answer: portionsAnswer([
            PortionEntry(foodIndex: 0, quantity: 2, unit: "serving", grams: 14, servingUsed: "fetta", portionAssumed: false, reason: "due fette da 7 g"),
        ])))
    }

    @Test func pickingAnAlternativeDecidesThePortionOnceForTheNewRecord() async throws {
        let harness = EngineHarness(library: servedBiscotteLibrary())
        await enqueueBiscotteProposal(harness)
        await harness.answer(chatResponseBody(answer: portionsAnswer([
            PortionEntry(foodIndex: 0, quantity: 2, unit: "serving", grams: 20, servingUsed: "fetta", portionAssumed: false, reason: "due fette da 10 g"),
        ])))
        await drive(harness.clock, until: harness.run("2 biscotte"))
        #expect(harness.engine.request?.foods.first?.portion?.grams == 14)

        harness.engine.reject(foodIndex: 0)
        let pick = try #require(harness.engine.pickAlternative(foodIndex: 0, candidateId: "library:biscotte-beta"))
        await drive(harness.clock, until: pick)

        let request = try #require(harness.engine.request)
        let food = try #require(request.foods.first)
        #expect(food.chosen?.id == "library:biscotte-beta")
        #expect(food.portion == RequestedPortion(quantity: 2, unit: .serving, grams: 20, portionAssumed: false, servingLabel: "fetta"))
        #expect(food.state == .proposed)
        #expect(request.stage == .proposals)
        #expect(await harness.transport.portionsCallCount() == 2)
        let prompt = try await harness.promptJSON(3)
        let sent = try #require(prompt["foods"] as? [[String: Any]])
        #expect(sent.count == 1)
        let record = try #require(sent.first?["record"] as? [String: Any])
        #expect(record["id"] as? String == "library:biscotte-beta")
    }

    @Test func cercaAncoraCandidatePicksGoThroughTheSamePortionDecision() async throws {
        let library = servedBiscotteLibrary()
        let harness = EngineHarness(library: library)
        await enqueueBiscotteProposal(harness)
        await harness.answer(chatResponseBody(answer: ["query": "biscotte gamma", "altQueries": []]))
        await harness.answer(chatResponseBody(answer: portionsAnswer([
            PortionEntry(foodIndex: 0, quantity: 2, unit: "serving", grams: 300, reason: "due porzioni medie"),
        ])))
        await drive(harness.clock, until: harness.run("2 biscotte"))
        harness.engine.reject(foodIndex: 0)
        await drive(harness.clock, until: harness.engine.searchAgain(foodIndex: 0, refine: "quella gamma"))

        let gamma = try #require(harness.engine.alternatives(forFood: 0).first { $0.name == "Biscotte Gamma" })
        let pick = try #require(harness.engine.pickAlternative(foodIndex: 0, candidateId: gamma.id))
        await drive(harness.clock, until: pick)

        let food = try #require(harness.engine.request?.foods.first)
        #expect(food.chosen == gamma)
        #expect(food.portion == RequestedPortion(quantity: 2, unit: .serving, grams: 300, portionAssumed: true))
        #expect(food.state == .proposed)
        #expect(await harness.transport.portionsCallCount() == 2)
    }

    @Test func aFailedAlternativeDecisionLeavesThePortionToSetAndTheRecordProposed() async throws {
        let cases: [(StubBridgeTransport.Step, PortionFallback)] = [
            (.respond(status: 200, body: chatResponseBody(text: "not json")), .invalidAnswer),
            (.respond(status: 500, body: Data()), .bridgeUnavailable),
        ]
        for (step, fallback) in cases {
            let harness = EngineHarness(library: servedBiscotteLibrary())
            await enqueueBiscotteProposal(harness)
            await drive(harness.clock, until: harness.run("2 biscotte"))
            harness.engine.reject(foodIndex: 0)
            if fallback == .invalidAnswer {
                await harness.answer(chatResponseBody(text: "not json"))
                await harness.answer(chatResponseBody(text: "not json"))
            } else {
                await harness.transport.enqueue(step, forPath: "/chat")
            }
            let pick = try #require(harness.engine.pickAlternative(foodIndex: 0, candidateId: "library:biscotte-beta"))
            await drive(harness.clock, until: pick)

            let request = try #require(harness.engine.request)
            let food = try #require(request.foods.first)
            #expect(request.stage == .proposals, "\(fallback)")
            #expect(request.failure == nil, "\(fallback)")
            #expect(food.chosen?.id == "library:biscotte-beta", "\(fallback)")
            #expect(food.portion == nil, "\(fallback)")
            #expect(food.portionFallback == fallback, "\(fallback)")
            #expect(food.state == .proposed, "\(fallback)")
            #expect(harness.engine.canConfirmFoods == false, "\(fallback)")
        }
    }

    @Test func decidePortionIsRefusedWhenNothingNeedsOrAllowsADecision() async throws {
        let harness = EngineHarness(library: servedBiscotteLibrary())
        await enqueueBiscotteProposal(harness)
        await drive(harness.clock, until: harness.run("2 biscotte"))
        harness.engine.reject(foodIndex: 0)

        await drive(harness.clock, until: harness.engine.decidePortion(foodIndex: 0))
        await drive(harness.clock, until: harness.engine.decidePortion(foodIndex: 9))

        #expect(harness.engine.request?.stage == .proposals)
        #expect(harness.engine.request?.foods.first?.state == .alternatives)
        #expect(await harness.transport.portionsCallCount() == 1)
        #expect(await harness.transport.requests.count == 3)
    }

    @Test func editingADecidedPieceScalesItAndClearsTheReasonAndTheAssumedMark() async throws {
        let harness = EngineHarness(library: [engineCandidate("Panino kebab", .library)])
        await harness.answer(chatResponseBody(answer: foodAnswer([unstatedPieceEntry("Panino kebab")])))
        await harness.answer(chatResponseBody(answer: portionsAnswer([
            PortionEntry(foodIndex: 0, quantity: 1, unit: "piece", grams: 300, reason: "un panino kebab medio, circa 300 g"),
        ])))
        await drive(harness.clock, until: harness.run("ho mangiato un panino kebab"))
        let proposed = try #require(harness.engine.request?.foods.first)
        let portion = try #require(proposed.portion)
        let edited = try #require(PortionResolver.edited(quantity: 2, unit: .piece, perUnitGrams: PortionResolver.perUnit(of: portion)))

        let updated = proposed.withEditedPortion(edited)

        #expect(updated.portion == RequestedPortion(quantity: 2, unit: .piece, grams: 600, portionAssumed: false))
        #expect(updated.portionReason == nil)
        #expect(updated.portionFallback == nil)
    }

    @Test func rejectingTheChosenRecordClearsThePortionReasonAndFallback() async throws {
        let harness = EngineHarness(library: [engineCandidate("Panino kebab", .library)])
        await harness.answer(chatResponseBody(answer: foodAnswer([unstatedPieceEntry("Panino kebab")])))
        await harness.answer(chatResponseBody(answer: portionsAnswer([
            PortionEntry(foodIndex: 0, quantity: 1, unit: "piece", grams: 300, reason: "un panino kebab medio, circa 300 g"),
        ])))
        await drive(harness.clock, until: harness.run("ho mangiato un panino kebab"))

        harness.engine.reject(foodIndex: 0)

        let food = try #require(harness.engine.request?.foods.first)
        #expect(food.portion == nil)
        #expect(food.portionReason == nil)
        #expect(food.portionFallback == nil)
        #expect(food.state == .alternatives)
    }

    @Test func foodWithoutAPortionBlocksConfirmationUntilAPortionIsSet() throws {
        let kebab = engineCandidate("Panino kebab", .library)
        let food = RequestedFood(
            index: 0, query: "panino kebab", displayName: "Panino kebab", portion: nil,
            amount: RequestedAmount(quantity: 1, unit: .piece, quantityAssumed: true),
            meal: .dinner, day: EngineFixture.diaryDay, origin: .text, chosen: kebab, state: .proposed)
        let portion = try #require(PortionResolver.stated(quantity: 250, unit: .g))

        #expect(!AssistantEngine<TestClock>.canConfirm(foods: [food]))
        #expect(AssistantEngine<TestClock>.canConfirm(foods: [food.withEditedPortion(portion)]))
    }
}

private func unstatedServingEntry(_ name: String, query: String? = nil, quantity: Double) -> [String: Any] {
    var entry = foodEntry(name, query: query, unit: "serving")
    entry["quantity"] = quantity
    entry["grams"] = NSNull()
    return entry
}

private func unstatedPieceEntry(_ name: String, quantity: Double = 1, query: String? = nil) -> [String: Any] {
    var entry = foodEntry(name, query: query, unit: "piece")
    entry["quantity"] = quantity
    entry["grams"] = NSNull()
    return entry
}

final class ElapsingClock: Clock, Sendable {
    typealias Instant = TestClock.Instant

    private let base: TestClock
    private let skew = Mutex(Duration.zero)

    init(base: TestClock) {
        self.base = base
    }

    var now: Instant {
        base.now.advanced(by: skew.withLock { $0 })
    }

    var minimumResolution: Duration { base.minimumResolution }

    func sleep(until deadline: Instant, tolerance: Duration? = nil) async throws {
        try await base.sleep(until: deadline, tolerance: tolerance)
    }

    func elapse(by duration: Duration) {
        skew.withLock { $0 += duration }
    }
}

struct BudgetSpendingTransport: BridgeTransport {
    let inner: StubBridgeTransport
    let clock: ElapsingClock
    let spend: Duration

    func send(_ request: URLRequest) async throws -> BridgeHTTPResponse {
        let response = try await inner.send(request)
        clock.elapse(by: spend)
        return response
    }
}
