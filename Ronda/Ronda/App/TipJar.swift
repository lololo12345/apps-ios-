import Observation
import StoreKit
import SwiftUI

/// The four «Invítame a un café» tips. Each one is a consumable in-app purchase in App Store Connect with exactly
/// this product id: Apple charges it like any purchase, it can be given again and again, and it unlocks nothing.
enum Tip: String, CaseIterable, Identifiable, Sendable {
    case coffee = "cafe"
    case churros
    case round = "ronda"
    case legend = "crack"

    var id: String { rawValue }
    var productID: String { "app.ronda.party.tip.\(rawValue)" }

    init?(productID: String) {
        guard let tip = Tip.allCases.first(where: { $0.productID == productID }) else { return nil }
        self = tip
    }

    var title: String {
        switch self {
        case .coffee: "Un café"
        case .churros: "Café con churros"
        case .round: "Invita a la ronda"
        case .legend: "Eres un crack"
        }
    }

    var detail: String {
        switch self {
        case .coffee: "Para seguir escribiendo cartas"
        case .churros: "Para una noche de juegos nuevos"
        case .round: "Para celebrarlo a lo grande"
        case .legend: "Y lo sabes"
        }
    }

    var symbol: String {
        switch self {
        case .coffee: "cup.and.saucer.fill"
        case .churros: "takeoutbag.and.cup.and.straw.fill"
        case .round: "party.popper.fill"
        case .legend: "crown.fill"
        }
    }

    var colors: [Color] {
        switch self {
        case .coffee: [Neon.amber, Neon.orange]
        case .churros: [Neon.orange, Neon.crimson]
        case .round: [Neon.magenta, Neon.violet]
        case .legend: [Neon.violet, Neon.cyan]
        }
    }

    /// Shown until the App Store answers, and in builds that are not from the App Store. Real purchases always show
    /// Apple's price for the buyer's country.
    var referencePrice: String {
        switch self {
        case .coffee: "0,99 €"
        case .churros: "2,99 €"
        case .round: "4,99 €"
        case .legend: "9,99 €"
        }
    }
}

/// The tip jar: loads the four products from the App Store, buys them and finishes every transaction.
/// Builds installed outside the App Store (or before the products exist in App Store Connect) get no products: the
/// section then says that invitations arrive with the App Store version instead of failing on tap.
@MainActor @Observable
final class TipJar {
    enum Status: Equatable {
        /// First request still on its way.
        case loading
        /// Products loaded: the buttons show Apple's price for the buyer's country.
        case ready
        /// The App Store answered without products: a build from outside the App Store, or products not created yet.
        case unavailable
        /// The request failed (no connection): Ajustes offers to try again.
        case offline
    }

    /// Buys a product. Ajustes passes SwiftUI's purchase action (Apple's sheet on the right window); tests, `purchase()`.
    typealias Purchaser = @MainActor (Product) async throws -> Product.PurchaseResult

    private(set) var status: Status = .loading
    /// A request is on its way (the first one, or «Volver a intentarlo»).
    private(set) var fetching = false
    /// Off with Tiempo de uso → Compras dentro de apps: the buttons stay off and the footer says why.
    private(set) var paymentsAllowed = true
    private(set) var purchasing: Tip?
    /// Tips given from this iPhone, for the thank-you row.
    private(set) var given: Int
    /// A pending purchase (Ask to Buy) or an error, shown under the tips.
    private(set) var notice: String?

    private var products: [Tip: Product] = [:]
    /// Transactions already thanked: one purchase is never counted twice (direct answer plus a replay).
    @ObservationIgnored private var thanked: Set<UInt64> = []
    @ObservationIgnored private var updates: Task<Void, Never>?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let uiTesting: Bool
    private static let givenKey = "tips.given"

    init(defaults: UserDefaults = .standard, uiTesting: Bool = LaunchOptions.isUITesting) {
        self.defaults = defaults
        self.uiTesting = uiTesting
        given = uiTesting ? 0 : defaults.integer(forKey: Self.givenKey)
    }

    func price(for tip: Tip) -> String {
        products[tip]?.displayPrice ?? tip.referencePrice
    }

    /// The store is open: products loaded and purchases allowed (the buttons wear their colour).
    var isOpen: Bool { status == .ready && paymentsAllowed }

    func canBuy(_ tip: Tip) -> Bool {
        isOpen && purchasing == nil && (uiTesting || products[tip] != nil)
    }

    /// At launch: listens for transactions and loads the products in the background, so Ajustes opens with them.
    func start() async {
        guard !uiTesting else { return }
        listen()
        await load()
    }

    /// Asks the App Store for the products. Cheap to call every time Ajustes opens: once loaded, or while a request
    /// is on its way, it does nothing. A retry keeps the current status until the answer (no flicker).
    func load() async {
        guard status != .ready, !fetching else { return }
        if uiTesting {
            loadForUITests()
            return
        }
        fetching = true
        defer { fetching = false }
        paymentsAllowed = AppStore.canMakePayments
        do {
            let found = try await Product.products(for: Tip.allCases.map(\.productID))
            var loaded: [Tip: Product] = [:]
            for product in found {
                if let tip = Tip(productID: product.id) { loaded[tip] = product }
            }
            products = loaded
            status = loaded.isEmpty ? .unavailable : .ready
        } catch {
            status = products.isEmpty ? .offline : .ready
        }
    }

    /// `-tips unavailable` keeps the App Store away; `-tips offline` fails the first request and lets the retry work.
    private func loadForUITests() {
        switch (LaunchOptions.value(after: "-tips"), status) {
        case ("unavailable", _): status = .unavailable
        case ("offline", .loading): status = .offline
        default: status = .ready
        }
    }

    /// Buys a tip. Double taps are ignored: only one purchase at a time.
    func buy(_ tip: Tip, using purchase: Purchaser) async {
        guard canBuy(tip) else { return }
        notice = nil
        if uiTesting {
            thank(haptic: true)
            return
        }
        guard let product = products[tip] else { return }
        purchasing = tip
        defer { purchasing = nil }
        do {
            switch try await purchase(product) {
            case .success(let result):
                await settle(result, tapped: true)
            case .pending:
                notice = "La invitación está pendiente de aprobación. Cuando se apruebe, llegará sola."
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            notice = Self.message(for: error)
        }
    }

    /// Finishes every tip transaction and thanks each one once. Refunds and unverified ones are finished too (a tip
    /// unlocks nothing), so StoreKit never replays them, but they are never counted.
    func settle(_ result: VerificationResult<StoreKit.Transaction>, tapped: Bool) async {
        switch result {
        case .verified(let transaction):
            await transaction.finish()
            guard Tip(productID: transaction.productID) != nil, transaction.revocationDate == nil,
                  thanked.insert(transaction.id).inserted else { return }
            if notice != nil { notice = nil }
            thank(haptic: tapped)
        case .unverified(let transaction, _):
            await transaction.finish()
            if tapped { notice = "Apple no ha podido confirmar la invitación. Si se ha cobrado, te llegará el recibo." }
        }
    }

    /// Transactions that arrive outside a tap: an approved Ask to Buy, or a purchase interrupted by closing the app
    /// (StoreKit replays unfinished ones here right after launch).
    private func listen() {
        guard updates == nil else { return }
        // Off the main thread: it waits for the whole life of the app, and only hops over to settle a transaction.
        updates = Task.detached(priority: .utility) { [weak self] in
            for await result in StoreKit.Transaction.updates {
                await self?.settle(result, tapped: false)
            }
        }
    }

    private func thank(haptic: Bool) {
        given += 1
        // No buzz in the middle of a game for an Ask to Buy approved later.
        if haptic { Haptics.success() }
        // One small number after a purchase, never on a game tap: fine on the main thread.
        if !uiTesting { defaults.set(given, forKey: Self.givenKey) }
    }

    func retry() async {
        notice = nil
        await load()
    }

    private static func message(for error: any Error) -> String? {
        if let error = error as? StoreKitError {
            switch error {
            case .userCancelled: return nil
            case .networkError: return "Sin conexión con la App Store. Prueba otra vez cuando tengas internet."
            case .notAvailableInStorefront: return "Las invitaciones no están disponibles en la App Store de tu país."
            default: break
            }
        }
        if let error = error as? Product.PurchaseError, case .purchaseNotAllowed = error {
            return "Las compras están desactivadas en este iPhone (Ajustes → Tiempo de uso)."
        }
        return "No se ha podido completar. Inténtalo de nuevo en un rato."
    }
}
