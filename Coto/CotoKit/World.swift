import Foundation

/// The hunting grounds, one after the other going north from the town.
enum Zone: String, CaseIterable, Codable, Sendable, Identifiable, Comparable {
    case meadow, forest, river, savanna, mountain, snow

    var id: String { rawValue }
    var index: Int { Zone.allCases.firstIndex(of: self)! }
    static func < (a: Zone, b: Zone) -> Bool { a.index < b.index }

    var name: String {
        switch self {
        case .meadow: "Pradera"
        case .forest: "Bosque"
        case .river: "Río"
        case .savanna: "Sabana"
        case .mountain: "Montaña"
        case .snow: "Nieve"
        }
    }

    var symbol: String {
        switch self {
        case .meadow: "leaf.fill"
        case .forest: "tree.fill"
        case .river: "water.waves"
        case .savanna: "sun.max.fill"
        case .mountain: "mountain.2.fill"
        case .snow: "snowflake"
        }
    }

    var cost: Int {
        switch self {
        case .meadow: 0
        case .forest: 300
        case .river: 1_000
        case .savanna: 2_800
        case .mountain: 6_500
        case .snow: 15_000
        }
    }

    /// Southern edge (the gate) and northern edge of the zone, in map units.
    var south: Double { Map.zoneStart + Double(index) * Map.zoneDepth }
    var north: Double { south + Map.zoneDepth }
    var center: MapPoint { MapPoint(0, (south + north) / 2) }
    var gate: MapPoint { MapPoint(0, south) }
    /// Where the hunter stands to pay for the zone (just south of its gate).
    var padSpot: MapPoint { MapPoint(0, south - 1.3) }

    var animals: [AnimalKind] {
        switch self {
        case .meadow: [.rabbit, .rabbit, .deer, .deer, .rabbit, .deer]
        case .forest: [.boar, .deer, .wolf, .boar, .rabbit, .wolf]
        case .river: [.duck, .duck, .deer, .boar, .duck]
        case .savanna: [.antelope, .buffalo, .antelope, .buffalo, .antelope]
        case .mountain: [.goat, .goat, .elk, .goat, .elk]
        case .snow: [.reindeer, .reindeer, .bear, .reindeer, .bear]
        }
    }

    var boss: AnimalKind? {
        switch self {
        case .forest: .giantBear
        case .savanna: .ironBuffalo
        case .mountain: .goldenElk
        default: nil
        }
    }

    var blurb: String {
        switch self {
        case .meadow: "Conejos y ciervos entre flores. Perfecta para empezar."
        case .forest: "Jabalíes y lobos bajo los robles. Cuidado: muerden."
        case .river: "Patos, buena pesca y una orilla para el chiringuito."
        case .savanna: "Antílopes veloces y búfalos que embisten."
        case .mountain: "Cabras montesas y alces entre rocas."
        case .snow: "Renos y osos en la tundra helada."
        }
    }
}

/// The map: the town at the south, the zones stacked to the north.
enum Map {
    static let halfWidth = 11.0
    static let zoneStart = 13.0
    static let zoneDepth = 14.0
    static var northEdge: Double { Zone.snow.north }
    /// Where the hunter appears (in the town square) and comes back to after a knock-out.
    static let spawn = MapPoint(0, 10)
    /// Gun shop: standing here opens the upgrades.
    static let armory = MapPoint(-9.3, 10.6)
    /// Hiring office: standing here opens the helpers.
    static let office = MapPoint(9.3, 10.6)
    /// Loading bay where the truck waits.
    static let truckBay = MapPoint(0, 1.6)
    /// Where customers come from and go back to (the road at the bottom).
    static let roadY = 0.6
    /// River crossing the river zone from west to east (its centre line).
    static func riverY(x: Double) -> Double { Zone.river.center.y + 1.6 + sin(x * 0.35) * 0.9 }
    static let riverHalfWidth = 1.05
    /// Fishing piers on the south bank.
    static let piers: [MapPoint] = [MapPoint(-6, Zone.river.center.y - 0.2), MapPoint(5.5, Zone.river.center.y - 0.2)]

    static func zone(at p: MapPoint) -> Zone? {
        guard p.y >= zoneStart else { return nil }
        let i = Int((p.y - zoneStart) / zoneDepth)
        return Zone.allCases.indices.contains(i) ? Zone.allCases[i] : .snow
    }

    /// Whether the hunter may stand here, given the open zones.
    static func walkable(_ p: MapPoint, open: Set<Zone>) -> Bool {
        guard abs(p.x) <= halfWidth - 0.4, p.y >= 0.3, p.y <= northEdge - 0.5 else { return false }
        if let z = zone(at: p), !open.contains(z) { return false }
        // The river is crossed by the bridge in the middle.
        if zone(at: p) == .river, abs(p.y - riverY(x: p.x)) < riverHalfWidth, abs(p.x) > 1.3 { return false }
        // Counters and buildings of the town.
        for s in StationKind.allCases where abs(p.x - s.spot.x) < 1.45 && abs(p.y - s.spot.y) < 0.7 { return false }
        return true
    }
}

/// Every animal of the game, from rabbits to the three legends.
enum AnimalKind: String, CaseIterable, Codable, Sendable, Identifiable {
    case rabbit, deer, boar, wolf, duck, antelope, buffalo, goat, elk, reindeer, bear
    case giantBear, ironBuffalo, goldenElk

    var id: String { rawValue }

    var name: String {
        switch self {
        case .rabbit: "Conejo"
        case .deer: "Ciervo"
        case .boar: "Jabalí"
        case .wolf: "Lobo"
        case .duck: "Pato"
        case .antelope: "Antílope"
        case .buffalo: "Búfalo"
        case .goat: "Cabra montés"
        case .elk: "Alce"
        case .reindeer: "Reno"
        case .bear: "Oso"
        case .giantBear: "Oso Gigante"
        case .ironBuffalo: "Búfalo de Hierro"
        case .goldenElk: "Alce Dorado"
        }
    }

    var plural: String {
        switch self {
        case .rabbit: "conejos"
        case .deer: "ciervos"
        case .boar: "jabalíes"
        case .wolf: "lobos"
        case .duck: "patos"
        case .antelope: "antílopes"
        case .buffalo: "búfalos"
        case .goat: "cabras"
        case .elk: "alces"
        case .reindeer: "renos"
        case .bear: "osos"
        case .giantBear, .ironBuffalo, .goldenElk: name
        }
    }

    var emoji: String {
        switch self {
        case .rabbit: "🐇"
        case .deer: "🦌"
        case .boar: "🐗"
        case .wolf: "🐺"
        case .duck: "🦆"
        case .antelope: "🦌"
        case .buffalo: "🐃"
        case .goat: "🐐"
        case .elk: "🫎"
        case .reindeer: "🦌"
        case .bear: "🐻"
        case .giantBear: "🐻"
        case .ironBuffalo: "🐃"
        case .goldenElk: "🫎"
        }
    }

    var isBoss: Bool { self == .giantBear || self == .ironBuffalo || self == .goldenElk }

    var health: Double {
        switch self {
        case .rabbit: 10
        case .duck: 10
        case .deer: 30
        case .antelope: 45
        case .boar: 60
        case .wolf: 50
        case .goat: 90
        case .buffalo: 200
        case .elk: 170
        case .reindeer: 150
        case .bear: 320
        case .giantBear: 1_400
        case .ironBuffalo: 2_600
        case .goldenElk: 4_000
        }
    }

    /// What it leaves when hunted.
    var drops: [Good: Int] {
        switch self {
        case .rabbit: [.meat: 1]
        case .duck: [.meat: 1]
        case .deer: [.meat: 3, .hide: 1]
        case .antelope: [.meat: 3, .hide: 1]
        case .boar: [.meat: 4, .hide: 1]
        case .wolf: [.meat: 2, .hide: 2]
        case .goat: [.meat: 4, .hide: 1]
        case .buffalo: [.meat: 7, .hide: 2]
        case .elk: [.meat: 6, .hide: 2]
        case .reindeer: [.meat: 5, .hide: 2]
        case .bear: [.meat: 8, .hide: 3]
        case .giantBear: [.meat: 20, .hide: 8]
        case .ironBuffalo: [.meat: 26, .hide: 10]
        case .goldenElk: [.meat: 30, .hide: 12]
        }
    }

    /// Coins on top of the meat (only the legends).
    var bounty: Int {
        switch self {
        case .giantBear: 600
        case .ironBuffalo: 1_500
        case .goldenElk: 4_000
        default: 0
        }
    }

    /// Attacks the hunter when close (the rest run away).
    var aggressive: Bool {
        switch self {
        case .wolf, .boar, .bear, .giantBear, .ironBuffalo, .goldenElk: true
        case .buffalo, .elk: false
        default: false
        }
    }

    /// Charges back only after being shot.
    var defends: Bool { self == .buffalo || self == .elk || self == .goat }

    var damage: Int {
        switch self {
        case .wolf: 8
        case .boar: 10
        case .goat: 8
        case .buffalo: 16
        case .elk: 14
        case .bear: 20
        case .giantBear: 24
        case .ironBuffalo: 30
        case .goldenElk: 36
        default: 0
        }
    }

    /// Running speed in units per second.
    var speed: Double {
        switch self {
        case .rabbit: 3.4
        case .duck: 1.6
        case .deer: 3.2
        case .antelope: 3.8
        case .boar: 2.6
        case .wolf: 3.0
        case .goat: 2.6
        case .buffalo: 2.6
        case .elk: 2.8
        case .reindeer: 3.0
        case .bear: 2.4
        case .giantBear: 2.3
        case .ironBuffalo: 2.6
        case .goldenElk: 2.9
        }
    }

    /// Size used for hit tests and how big the model is (1 = a deer).
    var size: Double {
        switch self {
        case .rabbit: 0.35
        case .duck: 0.35
        case .deer: 1
        case .antelope: 0.9
        case .boar: 0.75
        case .wolf: 0.8
        case .goat: 0.8
        case .buffalo: 1.45
        case .elk: 1.35
        case .reindeer: 1.05
        case .bear: 1.35
        case .giantBear: 2.2
        case .ironBuffalo: 2.1
        case .goldenElk: 2.0
        }
    }

    var zone: Zone {
        switch self {
        case .rabbit: .meadow
        case .deer: .meadow
        case .boar, .wolf, .giantBear: .forest
        case .duck: .river
        case .antelope, .buffalo, .ironBuffalo: .savanna
        case .goat, .elk, .goldenElk: .mountain
        case .reindeer, .bear: .snow
        }
    }
}
