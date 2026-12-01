import Foundation

/// Something the player can achieve, measured from the saved counters.
enum Goal: Codable, Equatable, Hashable, Sendable {
    case hunt(AnimalKind?, Int)
    case sell(Good?, Int)
    case unload(Int)
    case openStation(StationKind)
    case unlockZone(Zone)
    case gear(Gear, Int)
    case stationLevel(Int)
    case hunters(Int)
    case cashiers(Int)
    case defeat(AnimalKind)
    case fish(Int)
    case earn(Int)
    case trucks(Int)
    case vips(Int)
}

/// The guided missions, one after the other.
struct Quest: Equatable, Sendable, Identifiable {
    let id: Int
    let title: String
    let hint: String
    let goal: Goal
    let reward: Int

    static let all: [Quest] = {
        let list: [(String, String, Goal, Int)] = [
            ("Caza 3 zorros", "Acércate a un zorro: disparas solo.", .hunt(.fox, 3), 20),
            ("Lleva la carne a la carnicería", "Ponte detrás del mostrador para descargar.", .unload(5), 25),
            ("Vende 10 filetes", "Quédate en la caja para atender la cola.", .sell(.steak, 10), 40),
            ("Mejora la mochila", "Pisa la armería del pueblo (a la izquierda).", .gear(.backpack, 1), 40),
            ("Abre el asador", "Pisa el cartel del asador con dinero.", .openStation(.grill), 60),
            ("Abre el bosque", "Paga la verja del norte de la pradera.", .unlockZone(.forest), 80),
            ("Caza 2 lobos", "Atacan en cuanto te ven: no te quedes quieto.", .hunt(.wolf, 2), 90),
            ("Consigue la ballesta", "Más daño y más alcance.", .gear(.weapon, 1), 90),
            ("Compra un perro de caza", "Muerde a las presas y te las acerca.", .gear(.dog, 1), 120),
            ("Abre la peletería", "Las pieles se convierten en abrigos.", .openStation(.tannery), 150),
            ("Contrata a un cajero", "Despacha aunque no estés: oficina o panel Negocios.", .cashiers(1), 180),
            ("Contrata a un cazador", "Cazará solo para ti. Oficina, a la derecha.", .hunters(1), 200),
            ("Abre el río", "Patos, pesca y un puente.", .unlockZone(.river), 250),
            ("Pesca 10 peces", "Ponte en un embarcadero y espera.", .fish(10), 250),
            ("Abre el chiringuito", "Pescaíto frito para todo el pueblo.", .openStation(.beachBar), 300),
            ("Derrota al Lobo Gigante", "Vive en el fondo del bosque.", .defeat(.giantWolf), 500),
            ("Llena 3 camiones", "Llegan al pueblo de vez en cuando.", .trucks(3), 450),
            ("Abre la sabana", "Antílopes y búfalos.", .unlockZone(.savanna), 600),
            ("Consigue el rifle", "Alcance largo, disparo rápido.", .gear(.weapon, 3), 700),
            ("Derrota al Búfalo de Hierro", "Embiste fuerte: muévete.", .defeat(.ironBuffalo), 1_200),
            ("Abre la montaña", "Cabras montesas y alces.", .unlockZone(.mountain), 1_500),
            ("Sube un negocio a nivel 8", "Precio, rapidez o estantería.", .stationLevel(8), 2_000),
            ("Derrota al Alce Dorado", "La leyenda de la montaña.", .defeat(.goldenElk), 3_000),
            ("Abre la nieve", "Renos y osos en el hielo.", .unlockZone(.snow), 4_000),
            ("Gana 250.000 monedas", "Ya eres el rey del coto.", .earn(250_000), 10_000),
        ]
        return list.enumerated().map { Quest(id: $0.offset, title: $0.element.0, hint: $0.element.1, goal: $0.element.2, reward: $0.element.3) }
    }()
}

struct Achievement: Equatable, Sendable, Identifiable {
    let id: String
    let title: String
    let detail: String
    let symbol: String
    let goal: Goal

    static let all: [Achievement] = [
        Achievement(id: "firstHunt", title: "Primera presa", detail: "Caza tu primer animal.", symbol: "scope", goal: .hunt(nil, 1)),
        Achievement(id: "hunter100", title: "Cazador curtido", detail: "Caza 100 animales.", symbol: "target", goal: .hunt(nil, 100)),
        Achievement(id: "hunter1000", title: "Leyenda del coto", detail: "Caza 1.000 animales.", symbol: "medal.fill", goal: .hunt(nil, 1_000)),
        Achievement(id: "sell100", title: "Buen comerciante", detail: "Vende 100 productos.", symbol: "cart.fill", goal: .sell(nil, 100)),
        Achievement(id: "sell2000", title: "Cadena de tiendas", detail: "Vende 2.000 productos.", symbol: "building.2.fill", goal: .sell(nil, 2_000)),
        Achievement(id: "earn10k", title: "Primeros ahorros", detail: "Gana 10.000 monedas.", symbol: "banknote.fill", goal: .earn(10_000)),
        Achievement(id: "earn1m", title: "Millonario", detail: "Gana 1.000.000 de monedas.", symbol: "crown.fill", goal: .earn(1_000_000)),
        Achievement(id: "allStations", title: "Todo abierto", detail: "Abre los cuatro negocios.", symbol: "storefront.fill", goal: .openStation(.beachBar)),
        Achievement(id: "snow", title: "Explorador", detail: "Abre todas las zonas.", symbol: "map.fill", goal: .unlockZone(.snow)),
        Achievement(id: "giantWolf", title: "Rey de la manada", detail: "Derrota al Lobo Gigante.", symbol: "pawprint.circle.fill", goal: .defeat(.giantWolf)),
        Achievement(id: "ironBuffalo", title: "Corazón de hierro", detail: "Derrota al Búfalo de Hierro.", symbol: "bolt.shield.fill", goal: .defeat(.ironBuffalo)),
        Achievement(id: "goldenElk", title: "Trofeo dorado", detail: "Derrota al Alce Dorado.", symbol: "trophy.fill", goal: .defeat(.goldenElk)),
        Achievement(id: "team", title: "Cuadrilla", detail: "Contrata a 3 cazadores.", symbol: "person.3.fill", goal: .hunters(3)),
        Achievement(id: "cashiers", title: "Sin colas", detail: "Pon cajero en los cuatro negocios.", symbol: "person.crop.rectangle.stack.fill", goal: .cashiers(4)),
        Achievement(id: "golden", title: "Puntería de oro", detail: "Consigue el Rifle Dorado.", symbol: "sparkles", goal: .gear(.weapon, Weapon.golden.rawValue)),
        Achievement(id: "bigBag", title: "Espalda de acero", detail: "Mochila al máximo.", symbol: "backpack.fill", goal: .gear(.backpack, Gear.backpack.maxLevel)),
        Achievement(id: "dog", title: "Mejor amigo", detail: "Perro de caza al máximo.", symbol: "dog.fill", goal: .gear(.dog, Gear.dog.maxLevel)),
        Achievement(id: "vip", title: "Clientes de lujo", detail: "Atiende a 25 clientes VIP.", symbol: "star.fill", goal: .vips(25)),
        Achievement(id: "trucks", title: "Transportista", detail: "Llena 10 camiones.", symbol: "truck.box.fill", goal: .trucks(10)),
        Achievement(id: "fisher", title: "Buen pescador", detail: "Pesca 100 peces.", symbol: "fish.fill", goal: .fish(100)),
    ]
}

/// One of the three orders of the day: the same for everyone on the same day.
struct DailyOrder: Equatable, Sendable, Identifiable {
    let id: Int
    let title: String
    let symbol: String
    let goal: Goal
    let reward: Int

    /// Three orders for that day, fitting what the player has open.
    static func orders(day: Int, zones: Set<Zone>, stations: Set<StationKind>, scale: Int) -> [DailyOrder] {
        var rng = SplitMix(seed: UInt64(bitPattern: Int64(day)) &* 0x9E37 &+ 101)
        let open = Zone.allCases.filter { zones.contains($0) }
        let animals = Array(Set(open.flatMap(\.animals))).sorted { $0.rawValue < $1.rawValue }
        let goods = StationKind.allCases.filter { stations.contains($0) }.map(\.output)
        let s = max(1, scale)
        var result: [DailyOrder] = []
        // 1: hunt a kind of animal.
        let animal = animals[rng.int(animals.count)]
        let n = (animal.health < 40 ? 12 : animal.health < 100 ? 8 : 4) + rng.int(4)
        result.append(DailyOrder(id: 0, title: "Caza \(n) \(animal.plural)", symbol: "scope", goal: .hunt(animal, n),
                                 reward: Int(Double(n) * animal.health * 0.9) * s / 2 + 80))
        // 2: sell a product.
        let good = goods[rng.int(goods.count)]
        let m = 25 + rng.int(4) * 10
        result.append(DailyOrder(id: 1, title: "Vende \(m) \(good.plural)", symbol: "cart.fill", goal: .sell(good, m),
                                 reward: m * 12 * s / 2 + 100))
        // 3: earn coins, or fill trucks once the river is open.
        if zones.contains(.river) && rng.unit() < 0.4 {
            result.append(DailyOrder(id: 2, title: "Llena 2 camiones", symbol: "truck.box.fill", goal: .trucks(2), reward: 500 * s))
        } else {
            let coins = 1_000 * s * (2 + rng.int(3))
            result.append(DailyOrder(id: 2, title: "Gana \(Money.short(coins)) monedas", symbol: "banknote.fill", goal: .earn(coins), reward: coins / 4))
        }
        return result
    }
}

/// A truck at the loading bay that buys raw goods at a good price.
struct TruckOrder: Codable, Equatable, Sendable {
    let good: Good
    let count: Int
    var loaded = 0
    /// Seconds before it leaves.
    var timeLeft: Double
    var reward: Int { count * good.truckPrice * 2 }
    var done: Bool { loaded >= count }
}

/// Everything counted for missions, achievements and daily orders.
struct Counters: Codable, Equatable, Sendable {
    var hunted: [AnimalKind: Int] = [:]
    var sold: [Good: Int] = [:]
    var unloaded = 0
    var fished = 0
    var earned = 0
    var trucks = 0
    var vips = 0

    var huntedTotal: Int { hunted.values.reduce(0, +) }
    var soldTotal: Int { sold.values.reduce(0, +) }
}

enum DailyReward {
    static func coins(streak: Int, scale: Int) -> Int { (80 + 40 * min(streak, 7)) * max(1, scale) }
}
