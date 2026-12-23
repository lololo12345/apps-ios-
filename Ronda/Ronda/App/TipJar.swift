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
/// A tap always answers: if the store hasn't answered yet (or there was no connection) it asks again and buys; when
/// Apple can't charge here — a copy installed outside the App Store, products not in App Store Connect yet, purchases
/// off on the iPhone — it says why (`Explanation`) instead of doing nothing.
@MainActor @Observable
final class TipJar: SaidTwice {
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

    /// Why a tapped tip can't be bought here, shown in an alert.
    enum Explanation: String, Identifiable, Sendable {
        /// The App Store gives this copy no products: installed outside the App Store (Sideloadly, AltStore, Xcode),
        /// or the products are not in App Store Connect yet.
        case notInStore
        case offline
        /// Tiempo de uso → Restricciones: no purchases in apps on this iPhone.
        case paymentsOff

        var id: String { rawValue }

        var title: String {
            switch self {
            case .notInStore: "Ahora no se puede invitar"
            case .offline: "Sin conexión con la App Store"
            case .paymentsOff: "Las compras están desactivadas"
            }
        }

        var message: String {
            switch self {
            case .notInStore:
                "La App Store no ofrece ahora mismo las invitaciones en este iPhone. Prueba otra vez más tarde. Ronda es gratis igualmente: ¡gracias por querer invitar!"
            case .offline:
                "Comprueba la conexión a internet y vuelve a tocar la invitación."
            case .paymentsOff:
                "Este iPhone no permite compras dentro de las apps. Se cambia en Ajustes → Tiempo de uso → Restricciones de contenido y privacidad."
            }
        }
    }

    /// An invitation that has come in since the app opened.
    struct Arrival: Identifiable, Equatable, Sendable {
        /// Which one it is, counting all of them from the first.
        let id: Int
        /// The tile that was tapped for it. One that comes by itself (an Ask to Buy approved later) has none.
        let tip: Tip?
    }

    /// Buys a product. Ajustes passes SwiftUI's purchase action (Apple's sheet on the right window); tests, `purchase()`.
    typealias Purchaser = @MainActor (Product) async throws -> Product.PurchaseResult

    private(set) var status: Status = .loading { didSet { said(\.status) } }
    /// A request is on its way (the first one, or «Volver a intentarlo»).
    private(set) var fetching = false { didSet { said(\.fetching) } }
    /// Off with Tiempo de uso → Compras dentro de apps: the buttons stay off and the footer says why.
    private(set) var paymentsAllowed = true { didSet { said(\.paymentsAllowed) } }
    private(set) var purchasing: Tip? { didSet { said(\.purchasing) } }
    /// Tips given from this iPhone, for the thank-you row.
    private(set) var given: Int { didSet { said(\.given) } }
    /// Those of them that have come in since the app opened, one after another: each has its confetti.
    private(set) var arrivals: [Arrival] = [] { didSet { said(\.arrivals) } }
    /// A pending purchase (Ask to Buy) or an error, shown under the tips.
    private(set) var notice: String? { didSet { said(\.notice) } }
    /// A tip was tapped and can't be bought here: the alert that says why.
    var explanation: Explanation? { didSet { said(\.explanation) } }

    private var products: [Tip: Product] = [:] { didSet { said(\.products) } }
    /// Transactions already thanked: one purchase is never counted twice (direct answer plus a replay).
    @ObservationIgnored private var thanked: Set<UInt64> = []
    @ObservationIgnored private var updates: Task<Void, Never>?
    /// The request on its way: a tap while the products load waits for it instead of asking twice.
    @ObservationIgnored private var request: Task<Void, Never>?
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private let uiTesting: Bool
    /// UI tests: `-tips unavailable` keeps the App Store away; `-tips offline` fails the first request; `-tips slow` takes as long to answer as
    /// somebody who looks at Apple's sheet before saying yes.
    @ObservationIgnored private let testStore: String?
    private static let givenKey = "tips.given"

    init(defaults: UserDefaults = .standard, uiTesting: Bool = LaunchOptions.isUITesting,
         testStore: String? = LaunchOptions.value(after: "-tips")) {
        self.defaults = defaults
        self.uiTesting = uiTesting
        self.testStore = testStore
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

    /// Asks the App Store for the products. Cheap to call every time Ajustes opens: once loaded it does nothing, and
    /// while a request is on its way it waits for that one. A retry keeps the current status until the answer.
    func load() async {
        guard status != .ready else { return }
        if uiTesting {
            loadForUITests()
            return
        }
        if let request {
            await request.value
            return
        }
        let request = Task { await fetch() }
        self.request = request
        fetching = true
        await request.value
        fetching = false
        self.request = nil
    }

    private func fetch() async {
        paymentsAllowed = AppStore.canMakePayments
        do {
            let found = try await Product.products(for: Tip.allCases.map(\.productID))
            var loaded: [Tip: Product] = [:]
            for product in found {
                if let tip = Tip(productID: product.id) { loaded[tip] = product }
            }
            products = loaded
            withAnimation(.smooth) { status = loaded.isEmpty ? .unavailable : .ready }
        } catch {
            // Only a network failure is «sin conexión»: any other answer means Apple has nothing to sell here.
            withAnimation(.smooth) { status = !products.isEmpty ? .ready : Self.isConnectionError(error) ? .offline : .unavailable }
        }
    }

    private static func isConnectionError(_ error: any Error) -> Bool {
        if let error = error as? StoreKitError, case .networkError = error { return true }
        return error is URLError || (error as NSError).domain == NSURLErrorDomain
    }

    /// `-tips unavailable` keeps the App Store away; `-tips offline` fails the first request and lets the retry work.
    private func loadForUITests() {
        switch (testStore, status) {
        case ("unavailable", _): status = .unavailable
        case ("offline", .loading): status = .offline
        default: status = .ready
        }
    }

    /// Buys a tip. Double taps are ignored: only one purchase at a time. Before the store has answered (or after a
    /// failed request), it asks again first, with the spinner on the tapped tip; if Apple can't charge here, the
    /// alert says why.
    func buy(_ tip: Tip, using purchase: Purchaser) async {
        guard purchasing == nil else { return }
        say(nil)
        purchasing = tip
        // Unless it ended with an invitation, which has already seen to it (`thank`).
        defer { if purchasing != nil { purchasing = nil } }
        if status != .ready { await load() }
        guard status == .ready, uiTesting || products[tip] != nil else {
            explain(status == .offline ? .offline : .notInStore)
            return
        }
        guard paymentsAllowed else {
            explain(.paymentsOff)
            return
        }
        if uiTesting {
            if testStore == "slow" { try? await Task.sleep(for: .seconds(6)) }
            thank(for: tip)
            return
        }
        guard let product = products[tip] else { return }
        do {
            switch try await purchase(product) {
            case .success(let result):
                await settle(result, for: tip)
            case .pending:
                say("La invitación está pendiente de aprobación. Cuando se apruebe, llegará sola.")
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            say(Self.message(for: error))
        }
    }

    /// Finishes every tip transaction and thanks each one once. Refunds and unverified ones are finished too (a tip
    /// unlocks nothing), so StoreKit never replays them, but they are never counted.
    /// - Parameter tapped: the tile somebody has just tapped for it, if this is the answer to a tap.
    func settle(_ result: VerificationResult<StoreKit.Transaction>, for tapped: Tip?) async {
        switch result {
        case .verified(let transaction):
            await transaction.finish()
            guard Tip(productID: transaction.productID) != nil, transaction.revocationDate == nil,
                  thanked.insert(transaction.id).inserted else { return }
            say(nil)
            thank(for: tapped)
        case .unverified(let transaction, _):
            await transaction.finish()
            if tapped != nil { say("Apple no ha podido confirmar la invitación. Si se ha cobrado, te llegará el recibo.") }
        }
    }

    /// Transactions that arrive outside a tap: an approved Ask to Buy, or a purchase interrupted by closing the app
    /// (StoreKit replays unfinished ones here right after launch).
    private func listen() {
        guard updates == nil else { return }
        // Off the main thread: it waits for the whole life of the app, and only hops over to settle a transaction.
        updates = Task.detached(priority: .utility) { [weak self] in
            for await result in StoreKit.Transaction.updates {
                await self?.settle(result, for: nil)
            }
        }
    }

    private func explain(_ why: Explanation) {
        Haptics.warning()
        explanation = why
    }

    /// The note under the menu. Animated here, where it changes, so what lies below it in Ajustes moves along with it.
    private func say(_ note: String?) {
        guard notice != note else { return }
        withAnimation(.smooth) { notice = note }
    }

    /// Everything that an invitation changes, at once: the thanks, the confetti and the end of the wait of the other tiles.
    private func thank(for tapped: Tip?) {
        withAnimation(.snappy) {
            given += 1
            arrivals.append(Arrival(id: given, tip: tapped))
            if tapped != nil { purchasing = nil }
        }
        // One small number after a purchase, never on a game tap: fine on the main thread.
        if !uiTesting { defaults.set(given, forKey: Self.givenKey) }
        // No buzz in the middle of a game for an Ask to Buy approved later.
        if tapped != nil { Haptics.success() }
    }

    func retry() async {
        say(nil)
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
