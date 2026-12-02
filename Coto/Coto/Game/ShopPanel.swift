import StoreKit
import SwiftUI

/// The App Store side of the coin store (StoreKit 2). While `Shop.purchasesEnabled` is off it never talks to the
/// App Store: the packs show their planned prices and buying only explains that it is not available yet.
@Observable
@MainActor
final class CoinStore {
    static let shared = CoinStore()

    /// Products the App Store returned, by identifier (empty while purchases are off or the products do not exist).
    private(set) var products: [String: Product] = [:]
    private(set) var buying: String?
    private var updates: Task<Void, Never>?

    func load() async {
        guard Shop.purchasesEnabled, products.isEmpty else { return }
        if let list = try? await Product.products(for: CoinPack.all.map(\.id)) {
            products = Dictionary(uniqueKeysWithValues: list.map { ($0.id, $0) })
        }
        listenForTransactions()
    }

    func price(of pack: CoinPack) -> String { products[pack.id]?.displayPrice ?? pack.price }

    /// Buys a pack and gives its coins. Returns the coins given, or nil when nothing was bought.
    func buy(_ pack: CoinPack, into game: GameModel) async -> Int? {
        guard Shop.purchasesEnabled, let product = products[pack.id], buying == nil else { return nil }
        buying = pack.id
        defer { buying = nil }
        guard case .success(let result) = try? await product.purchase(), case .verified(let transaction) = result else { return nil }
        let coins = game.grant(pack)
        await transaction.finish()
        return coins
    }

    /// Purchases that finish outside the app (Ask to Buy, a payment that needed a bank check) arrive here.
    private func listenForTransactions() {
        guard updates == nil else { return }
        updates = Task { [weak self] in
            for await update in Transaction.updates {
                guard case .verified(let transaction) = update else { continue }
                if let pack = CoinPack.pack(id: transaction.productID), let game = self?.game { game.grant(pack) }
                await transaction.finish()
            }
        }
    }

    weak var game: GameModel?
}

struct ShopPanel: View {
    let game: GameModel
    @State private var store = CoinStore.shared
    @State private var notice: CoinPack?

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        VStack(spacing: 14) {
            hero
            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(Array(CoinPack.all.enumerated()), id: \.element.id) { index, pack in
                    PackCard(pack: pack, index: index, coins: pack.coins(tier: game.state.tier), price: store.price(of: pack),
                             available: Shop.purchasesEnabled) {
                        tapped(pack)
                    }
                    .appearAnimation(order: index)
                }
            }
            Label("Los packs dan más monedas cuantas más zonas tengas abiertas.", systemImage: "info.circle.fill")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            Button {
                notice = CoinPack.all[0]
            } label: {
                Label("Restaurar compras", systemImage: "arrow.clockwise")
                    .font(.subheadline.weight(.bold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
            .disabled(!Shop.purchasesEnabled)
            .accessibilityIdentifier("shop.restore")
        }
        .task {
            store.game = game
            await store.load()
        }
        .alert("Compras aún no disponibles", isPresented: Binding(get: { notice != nil }, set: { if !$0 { notice = nil } })) {
            Button("Vale", role: .cancel) {}
        } message: {
            Text("La tienda ya está lista, pero los pagos se activarán cuando Coto Dorado esté en la App Store. Por ahora, ¡a cazar y vender!")
        }
        .sensoryFeedback(.selection, trigger: notice)
    }

    private var hero: some View {
        HStack(spacing: 14) {
            CoinPile(count: 5, size: 64)
            VStack(alignment: .leading, spacing: 4) {
                Text("Monedas al instante").font(.system(.title3, design: .rounded, weight: .black))
                Text("Abre zonas, mejora tus negocios y contrata cazadores antes.")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                if !Shop.purchasesEnabled {
                    Label("Próximamente", systemImage: "lock.fill")
                        .font(.caption.weight(.heavy))
                        .foregroundStyle(Palette.gold.ink)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 4)
                        .glassEffect(.regular.tint(Palette.gold.opacity(0.3)), in: .capsule)
                        .accessibilityIdentifier("shop.soon")
                }
            }
            Spacer(minLength: 0)
        }
        .heroCard(tint: Palette.gold)
    }

    private func tapped(_ pack: CoinPack) {
        guard Shop.purchasesEnabled else {
            notice = pack
            return
        }
        Task {
            if let coins = await store.buy(pack, into: game) {
                game.toast("+\(Money.short(coins)) monedas", "dollarsign.circle.fill", tint: Palette.gold)
            }
        }
    }
}

/// One pack: a pile of coins that grows with the pack, the amount, its bonus and the price.
private struct PackCard: View {
    let pack: CoinPack
    let index: Int
    let coins: Int
    let price: String
    let available: Bool
    let action: () -> Void

    var body: some View {
        VStack(spacing: 8) {
            CoinPile(count: index + 1, size: 54)
                .frame(height: 62)
            Text(pack.name)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(Money.short(coins))
                .font(.system(.title2, design: .rounded, weight: .black))
                .monospacedDigit()
                .foregroundStyle(Palette.gold.ink)
                .contentTransition(.numericText(value: Double(coins)))
            Text(pack.bonus > 0 ? "+\(pack.bonus) % extra" : "Para empezar")
                .font(.caption2.weight(.heavy))
                .foregroundStyle(pack.bonus > 0 ? AnyShapeStyle(Palette.good.ink) : AnyShapeStyle(.secondary))
            Button(action: action) {
                HStack(spacing: 4) {
                    if !available { Image(systemName: "lock.fill").font(.caption2) }
                    Text(price).monospacedDigit()
                }
                .font(.subheadline.weight(.heavy))
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.glassProminent)
            .tint(available ? Palette.accent : Color.gray)
            .accessibilityIdentifier("shop.buy.\(pack.id)")
        }
        .card(tint: pack.badge == nil ? Palette.gold.opacity(0.6) : Palette.gold, padding: 12)
        .overlay(alignment: .top) {
            if let badge = pack.badge {
                Text(badge)
                    .font(.caption2.weight(.black))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 3)
                    .background(Capsule().fill(LinearGradient(colors: [Color(hex: 0xF0544A), Color(hex: 0xC8302A)],
                                                              startPoint: .top, endPoint: .bottom)))
                    .offset(y: -9)
            }
        }
        .accessibilityElement(children: .contain)
    }
}

/// A little pile of gold coins: `count` coins (1…6), stacked and fanned.
struct CoinPile: View {
    let count: Int
    let size: CGFloat

    var body: some View {
        let coin = size * 0.5
        ZStack {
            ForEach(0..<max(1, min(count, 6)), id: \.self) { k in
                let row = k < 3 ? 0 : 1
                let col = CGFloat(k % 3) - CGFloat(min(count, 3) - 1) / 2
                Coin(size: coin)
                    .offset(x: col * coin * 0.62, y: CGFloat(-row) * coin * 0.42 + (row == 0 ? coin * 0.2 : 0))
                    .zIndex(Double(row * 10 - abs(Int(col * 2))))
            }
        }
        .frame(width: size * 1.2, height: size)
        .accessibilityHidden(true)
    }
}

private struct Coin: View {
    let size: CGFloat

    var body: some View {
        ZStack {
            Circle().fill(LinearGradient(colors: [Color(hex: 0xFFE27A), Color(hex: 0xE8A020)], startPoint: .top, endPoint: .bottom))
            Circle().strokeBorder(Color(hex: 0xB87A10), lineWidth: size * 0.07)
            Circle().fill(LinearGradient(colors: [.white.opacity(0.55), .clear], startPoint: .top, endPoint: .center)).padding(size * 0.12)
            Text("$").font(.system(size: size * 0.5, weight: .black, design: .rounded)).foregroundStyle(Color(hex: 0x8A5A00))
        }
        .frame(width: size, height: size)
        .shadow(color: Color(hex: 0x8A5A00).opacity(0.35), radius: size * 0.08, y: size * 0.06)
    }
}
