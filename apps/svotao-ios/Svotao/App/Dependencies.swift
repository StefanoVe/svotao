import FoodLookup
import Foundation
import MealAssistant
import Network
import Observation
import SwiftData
import SwiftUI

enum LookupOutcome: Equatable, Sendable {
    case found(RemoteProduct)
    case notFound
    case offline
    case failed(LookupError)
}

enum SearchOutcome: Equatable, Sendable {
    case page(RemoteSearchPage)
    case offline
    case failed(LookupError)
}

@MainActor
@Observable
final class ConnectivityMonitor {
    private(set) var isOnline = true
    private let monitor = NWPathMonitor()

    init() {
        monitor.pathUpdateHandler = { [weak self] path in
            let online = path.status == .satisfied
            Task { @MainActor in self?.isOnline = online }
        }
        monitor.start(queue: DispatchQueue(label: "app.svotao.connectivity"))
    }
}

@MainActor
final class AppDependencies {
    static let shared = AppDependencies()

    let connectivity: ConnectivityMonitor
    let appVersion: String
    let environment: OFFConfiguration.Environment
    let contact: String
    let foodLookup: any FoodLookupClient
    let yazio: any YazioLookup
    private(set) var bridgeTransport: any BridgeTransport
    private(set) var bridgeCredentials: any BridgeCredentialSource
    private let defaults: UserDefaults
    #if DEBUG
    private(set) var uiTestAssistantAddress: String?
    private(set) var uiTestSearchProviders: [any SearchProvider]?
    private(set) var uiTestBarcodeLookup: BarcodeLookup?
    #endif

    static let yazioSearchEnabledKey = "search.yazioEnabled"
    static let waterTrackerEnabledKey = "tracker.waterEnabled"
    static let assistantEnabledKey = "assistant.claudeEnabled"
    static let bridgeAddressKey = "assistant.bridgeURL"

    var isOnline: Bool { connectivity.isOnline }

    var yazioSearchEnabled: Bool {
        get { defaults.object(forKey: Self.yazioSearchEnabledKey) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Self.yazioSearchEnabledKey) }
    }

    var assistantEnabled: Bool {
        #if DEBUG
        if uiTestAssistantAddress != nil { return true }
        #endif
        return defaults.bool(forKey: Self.assistantEnabledKey)
    }

    var bridgeAddressText: String {
        #if DEBUG
        if let uiTestAssistantAddress { return uiTestAssistantAddress }
        #endif
        return defaults.string(forKey: Self.bridgeAddressKey) ?? ""
    }

    var assistantAvailability: AssistantAvailability {
        AssistantAvailability.resolve(
            isSwitchOn: assistantEnabled, addressText: bridgeAddressText, credentials: bridgeCredentials)
    }

    init(
        bundle: Bundle = .main,
        bridgeTransport: any BridgeTransport = URLSessionBridgeTransport(),
        bridgeCredentials: any BridgeCredentialSource = BridgeCredentialStore()
    ) {
        connectivity = ConnectivityMonitor()
        appVersion = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        environment = Self.environment(from: bundle.object(forInfoDictionaryKey: "OFFEnvironment") as? String)
        contact = Self.contact(from: bundle.object(forInfoDictionaryKey: "OFFContact") as? String)
        foodLookup = OFFClient(configuration: OFFConfiguration(
            environment: environment, appVersion: appVersion, contact: contact))
        yazio = YazioClient(appVersion: appVersion)
        self.bridgeTransport = bridgeTransport
        self.bridgeCredentials = bridgeCredentials
        defaults = UserDefaults(suiteName: PersistenceController.appGroupIdentifier) ?? .standard
    }

    #if DEBUG
    func installUITestAssistant(
        address: String, transport: any BridgeTransport, credentials: any BridgeCredentialSource,
        searchProviders: [any SearchProvider], barcodeLookup: BarcodeLookup?
    ) {
        uiTestAssistantAddress = address
        bridgeTransport = transport
        bridgeCredentials = credentials
        uiTestSearchProviders = searchProviders
        uiTestBarcodeLookup = barcodeLookup
    }
    #endif

    func makeBridgeClient() -> BridgeClient? {
        guard assistantAvailability == .available,
              let address = try? BridgeAddress.parse(bridgeAddressText)
        else {
            return nil
        }
        return BridgeClient(
            address: address, transport: bridgeTransport, credentials: bridgeCredentials,
            clock: ContinuousClock())
    }

    func makeMergedSearch(context: ModelContext) -> MergedSearch {
        let search = MergedSearch(providers: searchProviders(context: context), clock: ContinuousClock())
        search.setEnabled(.yazio, yazioSearchEnabled)
        return search
    }

    func makeOneShotSearch(context: ModelContext) -> OneShotSearch {
        OneShotSearch(
            providers: searchProviders(context: context),
            disabled: yazioSearchEnabled ? [] : [.yazio],
            timeout: .seconds(5),
            clock: ContinuousClock())
    }

    func makeAssistantEngine(context: ModelContext) -> AssistantEngine<ContinuousClock>? {
        guard let client = makeBridgeClient() else { return nil }
        return AssistantEngine(
            availability: .available,
            makeClient: { client },
            search: makeOneShotSearch(context: context),
            clock: ContinuousClock(),
            calendar: .current,
            now: { .now })
    }

    private func searchProviders(context: ModelContext) -> [any SearchProvider] {
        #if DEBUG
        if let uiTestSearchProviders { return uiTestSearchProviders }
        #endif
        let library = LibrarySearchProvider(fetch: { text in
            LibrarySearchProvider.candidates(
                from: (try? FoodRepository(context: context).search(text, limit: 30)) ?? [])
        })
        return [library, OFFSearchProvider(client: foodLookup), YazioSearchProvider(lookup: yazio)]
    }

    func makeBarcodeLookup() -> BarcodeLookup {
        #if DEBUG
        if let uiTestBarcodeLookup { return uiTestBarcodeLookup }
        #endif
        return BarcodeLookup(off: foodLookup, yazio: yazioSearchEnabled ? yazio : nil)
    }

    func lookup(barcode: String) async -> LookupOutcome {
        guard isOnline else { return .offline }
        do {
            guard let product = try await foodLookup.product(barcode: barcode) else { return .notFound }
            return .found(product)
        } catch {
            if error == .offline { return .offline }
            return .failed(error)
        }
    }

    func search(text: String, page: Int) async -> SearchOutcome {
        guard isOnline else { return .offline }
        do {
            return .page(try await foodLookup.search(text: text, page: page))
        } catch {
            if error == .offline { return .offline }
            return .failed(error)
        }
    }

    private static func environment(from raw: String?) -> OFFConfiguration.Environment {
        switch raw?.trimmingCharacters(in: .whitespaces).lowercased() {
        case "production": .production
        case "staging": .staging
        default:
            #if DEBUG
            .staging
            #else
            .production
            #endif
        }
    }

    private static func contact(from raw: String?) -> String {
        guard let raw, !raw.isEmpty, !raw.hasPrefix("$("), raw.allSatisfy(\.isASCII) else { return "no-contact" }
        return raw
    }
}

extension LookupError {
    var userMessage: String {
        switch self {
        case .offline:
            return String(localized: "Sei offline. Riprova quando sei connesso.")
        case .timeout:
            return String(localized: "Il servizio online non ha risposto in tempo. Riprova tra poco.")
        case .rateLimited(let retryAfter):
            let seconds = max(1, Int(retryAfter.components.seconds))
            return String(localized: "Troppe ricerche in poco tempo. Riprova tra \(seconds) secondi.")
        case .server(let code):
            return String(localized: "Il servizio online non risponde (errore \(code)). Riprova più tardi.")
        case .decoding:
            return String(localized: "Risposta non valida dal servizio online. Riprova più tardi.")
        case .invalidBarcode:
            return String(localized: "Codice a barre non valido.")
        }
    }
}

private struct AppDependenciesKey: EnvironmentKey {
    static var defaultValue: AppDependencies {
        MainActor.assumeIsolated { AppDependencies.shared }
    }
}

extension EnvironmentValues {
    var appDependencies: AppDependencies {
        get { self[AppDependenciesKey.self] }
        set { self[AppDependenciesKey.self] = newValue }
    }
}
