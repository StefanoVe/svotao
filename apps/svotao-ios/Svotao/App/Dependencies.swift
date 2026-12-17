import FoodLookup
import Foundation
import Network
import Observation
import SwiftData
import SwiftUI

/// Result of a barcode lookup, as the UI needs it (T045).
enum LookupOutcome: Equatable, Sendable {
    case found(RemoteProduct)
    case notFound
    case offline
    case failed(LookupError)
}

/// Result of an online text search, as the UI needs it (T045).
enum SearchOutcome: Equatable, Sendable {
    case page(RemoteSearchPage)
    case offline
    case failed(LookupError)
}

/// Path monitor that exposes whether the device has a usable network route.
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

/// Dependency container: the Open Food Facts client, the connectivity monitor and the app version.
/// Views reach it through `\.appDependencies`, whose default is `shared`.
@MainActor
final class AppDependencies {
    static let shared = AppDependencies()

    let connectivity: ConnectivityMonitor
    let appVersion: String
    let environment: OFFConfiguration.Environment
    let contact: String
    let foodLookup: any FoodLookupClient
    let yazio: any YazioLookup
    private let defaults: UserDefaults

    static let yazioSearchEnabledKey = "search.yazioEnabled"
    /// Device setting for the water tracker (App Group defaults). When off, water is hidden in the UI and
    /// water reminders are not scheduled. Stored water data is untouched. The widget uses the same literal key.
    static let waterTrackerEnabledKey = "tracker.waterEnabled"

    var isOnline: Bool { connectivity.isOnline }

    /// Device setting for the YAZIO search source (spec 002 FR-012a). Not part of the backup. Defaults to on.
    var yazioSearchEnabled: Bool {
        get { defaults.object(forKey: Self.yazioSearchEnabledKey) as? Bool ?? true }
        set { defaults.set(newValue, forKey: Self.yazioSearchEnabledKey) }
    }

    init(bundle: Bundle = .main) {
        connectivity = ConnectivityMonitor()
        appVersion = bundle.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "0"
        environment = Self.environment(from: bundle.object(forInfoDictionaryKey: "OFFEnvironment") as? String)
        contact = Self.contact(from: bundle.object(forInfoDictionaryKey: "OFFContact") as? String)
        foodLookup = OFFClient(configuration: OFFConfiguration(
            environment: environment, appVersion: appVersion, contact: contact))
        yazio = YazioClient(appVersion: appVersion)
        defaults = UserDefaults(suiteName: PersistenceController.appGroupIdentifier) ?? .standard
    }

    /// Builds the merged Add-sheet search: library (local), Open Food Facts and YAZIO, with the YAZIO
    /// source set from the device setting. The library closure runs on the main actor, where the context lives.
    func makeMergedSearch(context: ModelContext) -> MergedSearch {
        let library = LibrarySearchProvider(fetch: { text in
            LibrarySearchProvider.candidates(
                from: (try? FoodRepository(context: context).search(text, limit: 30)) ?? [])
        })
        let search = MergedSearch(
            providers: [library, OFFSearchProvider(client: foodLookup), YazioSearchProvider(lookup: yazio)],
            clock: ContinuousClock())
        search.setEnabled(.yazio, yazioSearchEnabled)
        return search
    }

    /// Barcode lookup over Open Food Facts and, when the device setting allows it, YAZIO.
    func makeBarcodeLookup() -> BarcodeLookup {
        BarcodeLookup(off: foodLookup, yazio: yazioSearchEnabled ? yazio : nil)
    }

    /// Looks up one barcode on Open Food Facts. Offline devices get `.offline` without a request.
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

    /// Runs one page of an online text search.
    func search(text: String, page: Int) async -> SearchOutcome {
        guard isOnline else { return .offline }
        do {
            return .page(try await foodLookup.search(text: text, page: page))
        } catch {
            if error == .offline { return .offline }
            return .failed(error)
        }
    }

    /// `OFFEnvironment` from Info.plist. Anything unexpected falls back to production in release builds.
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

    /// `OFFContact` from Info.plist, used in the User-Agent. Kept ASCII because it is an HTTP header.
    private static func contact(from raw: String?) -> String {
        guard let raw, !raw.isEmpty, !raw.hasPrefix("$("), raw.allSatisfy(\.isASCII) else { return "no-contact" }
        return raw
    }
}

extension LookupError {
    /// Italian message shown to the user for a failed lookup or search.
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
    /// SwiftUI reads environment defaults while evaluating views, which always happens on the main actor.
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
