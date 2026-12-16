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
    enum Status: Equatable { case loading, ready, unavailable }

    private(set) var status: Status = .loading
    private(set) var purchasing: Tip?
    /// Tips given from this iPhone, for the thank-you row.
    private(set) var given: Int
    /// A pending purchase (Ask to Buy) or an error, shown under the tips.
    var notice: String?

    private var products: [Tip: Product] = [:]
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

    func canBuy(_ tip: Tip) -> Bool {
        purchasing == nil && (uiTesting || products[tip] != nil)
    }

    /// Asks the App Store for the products. Cheap to call every time Ajustes opens: once loaded it does nothing.
    func load() async {
        guard status != .ready else { return }
        if uiTesting {
            status = .ready
            return
        }
        status = .loading
        do {
            let found = try await Product.products(for: Tip.allCases.map(\.productID))
            for product in found {
                if let tip = Tip(productID: product.id) { products[tip] = product }
            }
        } catch {
            products = [:]
        }
        status = products.isEmpty ? .unavailable : .ready
    }

    /// Buys a tip through SwiftUI's purchase action (it shows Apple's sheet on the right window).
    func buy(_ tip: Tip, with purchase: PurchaseAction) async {
        guard purchasing == nil else { return }
        notice = nil
        if uiTesting {
            thank()
            return
        }
        guard let product = products[tip] else { return }
        purchasing = tip
        defer { purchasing = nil }
        do {
            switch try await purchase(product) {
            case .success(let verification):
                switch verification {
                case .verified(let transaction):
                    await transaction.finish()
                    thank()
                case .unverified(let transaction, _):
                    await transaction.finish()
                    notice = "Apple no ha podido confirmar la invitación."
                }
            case .pending:
                notice = "La invitación está pendiente de aprobación. Cuando se apruebe, llegará sola."
            case .userCancelled:
                break
            @unknown default:
                break
            }
        } catch {
            notice = "No se ha podido completar. Inténtalo de nuevo en un rato."
        }
    }

    /// Finishes transactions that arrive outside a tap: an approved Ask to Buy, or one interrupted by closing the app.
    /// Started once at launch; StoreKit also replays any unfinished transaction here.
    func listen() {
        guard !uiTesting, updates == nil else { return }
        // Off the main thread: it waits for the whole life of the app.
        updates = Task.detached(priority: .utility) { [weak self] in
            for await result in Transaction.updates {
                guard case .verified(let transaction) = result else { continue }
                await transaction.finish()
                if Tip(productID: transaction.productID) != nil {
                    await self?.received()
                }
            }
        }
    }

    private func received() {
        notice = nil
        thank()
    }

    private func thank() {
        given += 1
        Haptics.success()
        // One small number after a purchase, never on a game tap: fine on the main thread.
        if !uiTesting { defaults.set(given, forKey: Self.givenKey) }
    }
}
