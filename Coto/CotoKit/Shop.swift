import Foundation

/// The coin store. Every pack is an App Store product (StoreKit 2, consumable). Purchases are off for now: the store
/// is shown, but nothing can be bought until `Shop.purchasesEnabled` is turned on and the products exist in
/// App Store Connect.
enum Shop {
    static let purchasesEnabled = false
}

struct CoinPack: Identifiable, Hashable, Sendable {
    /// The App Store product identifier.
    let id: String
    let name: String
    /// Coins at the start of the game; it grows with the zones opened so a pack stays worth buying later.
    let baseCoins: Int
    /// Extra coins compared with the smallest pack, in percent (shown as «+20 %»).
    let bonus: Int
    /// Price shown while the App Store has not told the real, local one.
    let price: String
    let symbol: String
    let badge: String?

    static let all: [CoinPack] = [
        CoinPack(id: "coto.coins.pocket", name: "Bolsillo", baseCoins: 500, bonus: 0, price: "0,99 €", symbol: "dollarsign.circle.fill", badge: nil),
        CoinPack(id: "coto.coins.pouch", name: "Bolsa", baseCoins: 1_650, bonus: 10, price: "2,99 €", symbol: "bag.fill", badge: nil),
        CoinPack(id: "coto.coins.chest", name: "Cofre", baseCoins: 3_000, bonus: 20, price: "4,99 €", symbol: "shippingbox.fill", badge: nil),
        CoinPack(id: "coto.coins.cart", name: "Carreta", baseCoins: 6_500, bonus: 30, price: "9,99 €", symbol: "cart.fill", badge: "Más popular"),
        CoinPack(id: "coto.coins.vault", name: "Cámara acorazada", baseCoins: 15_000, bonus: 50, price: "19,99 €", symbol: "building.columns.fill", badge: nil),
        CoinPack(id: "coto.coins.mine", name: "Mina de oro", baseCoins: 50_000, bonus: 100, price: "49,99 €", symbol: "crown.fill", badge: "Mejor valor"),
    ]

    static func pack(id: String) -> CoinPack? { all.first { $0.id == id } }

    /// Coins this pack gives at the given progress (`tier`: index of the furthest zone opened, 0…5).
    func coins(tier: Int) -> Int {
        let t = max(0, min(tier, Zone.allCases.count - 1))
        let raw = Double(baseCoins) * (1 + Double(t) * 0.75)
        return Int((raw / 50).rounded()) * 50
    }
}

extension GameState {
    /// Adds a bought pack's coins. They do not count as «earned» (records and medals stay for what was played).
    @discardableResult
    mutating func grant(_ pack: CoinPack) -> Int {
        let amount = pack.coins(tier: tier)
        coins += amount
        return amount
    }
}
