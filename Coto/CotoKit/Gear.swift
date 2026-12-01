import Foundation

/// The hunter's own upgrades.
enum Gear: String, CaseIterable, Codable, Sendable, Identifiable {
    case backpack, boots, weapon, vest, dog

    var id: String { rawValue }

    var name: String {
        switch self {
        case .backpack: "Mochila"
        case .boots: "Botas"
        case .weapon: "Arma"
        case .vest: "Chaleco"
        case .dog: "Perro de caza"
        }
    }

    var symbol: String {
        switch self {
        case .backpack: "backpack.fill"
        case .boots: "shoeprints.fill"
        case .weapon: "scope"
        case .vest: "shield.lefthalf.filled"
        case .dog: "pawprint.fill"
        }
    }

    var maxLevel: Int {
        switch self {
        case .backpack: 12
        case .boots: 8
        case .weapon: Weapon.allCases.count - 1
        case .vest: 6
        case .dog: 6
        }
    }

    /// Price of the next level (level is the current one).
    func cost(from level: Int) -> Int? {
        guard level < maxLevel else { return nil }
        switch self {
        case .backpack: return Int(40 * pow(1.62, Double(level)))
        case .boots: return Int(60 * pow(1.75, Double(level)))
        case .weapon: return Weapon.allCases[level + 1].cost
        case .vest: return Int(120 * pow(1.9, Double(level)))
        case .dog: return Int(350 * pow(2.0, Double(level)))
        }
    }

    func detail(level: Int) -> String {
        switch self {
        case .backpack: "Lleva \(Stats.capacity(backpack: level)) piezas"
        case .boots: "Velocidad \(Int((Stats.speed(boots: level) / Stats.speed(boots: 0) * 100).rounded())) %"
        case .weapon: Weapon.allCases[level].name
        case .vest: "\(Stats.maxHealth(vest: level)) de vida"
        case .dog: level == 0 ? "Sin perro" : "Muerde \(Int(Stats.dogDamage(level: level))) por segundo"
        }
    }
}

enum Weapon: Int, CaseIterable, Sendable {
    case bow, crossbow, shotgun, rifle, sniper, golden

    var name: String {
        switch self {
        case .bow: "Arco"
        case .crossbow: "Ballesta"
        case .shotgun: "Escopeta"
        case .rifle: "Rifle"
        case .sniper: "Rifle de precisión"
        case .golden: "Rifle Dorado"
        }
    }

    var cost: Int {
        switch self {
        case .bow: 0
        case .crossbow: 150
        case .shotgun: 700
        case .rifle: 2_200
        case .sniper: 6_000
        case .golden: 16_000
        }
    }

    var damage: Double {
        switch self {
        case .bow: 10
        case .crossbow: 18
        case .shotgun: 32
        case .rifle: 48
        case .sniper: 85
        case .golden: 150
        }
    }

    /// Seconds between shots.
    var interval: Double {
        switch self {
        case .bow: 0.8
        case .crossbow: 0.72
        case .shotgun: 0.85
        case .rifle: 0.6
        case .sniper: 0.75
        case .golden: 0.45
        }
    }

    var range: Double {
        switch self {
        case .bow: 4.6
        case .crossbow: 5.2
        case .shotgun: 4.4
        case .rifle: 6.2
        case .sniper: 7.6
        case .golden: 8
        }
    }

    /// Shotgun pellets hit everything in a cone; the rest hit one animal.
    var spread: Bool { self == .shotgun }
    var usesArrows: Bool { self == .bow || self == .crossbow }
}

enum Stats {
    static func capacity(backpack: Int) -> Int { 10 + backpack * 5 }
    static func speed(boots: Int) -> Double { 2.9 * (1 + 0.09 * Double(boots)) }
    static func maxHealth(vest: Int) -> Int { 100 + vest * 40 }
    static func dogDamage(level: Int) -> Double { level == 0 ? 0 : 6 * pow(1.7, Double(level - 1)) }

    /// Business upgrades.
    static let stationMaxLevel = 10
    static func processTime(_ s: StationKind, speed: Int) -> Double { s.baseProcessTime / (1 + 0.28 * Double(speed)) }
    static func price(_ s: StationKind, level: Int) -> Int { Int((Double(s.basePrice) * pow(1.22, Double(level))).rounded()) }
    static func shelf(_ s: StationKind, level: Int) -> Int { 8 + level * 4 }
    static func customerInterval(_ s: StationKind, level: Int) -> Double { max(2.2, 6.5 - 0.42 * Double(level)) }
    static func upgradeCost(_ s: StationKind, level: Int) -> Int {
        Int(Double(max(60, s.openCost / 2 + 60)) * pow(1.7, Double(level)))
    }
    static func cashierCost(_ s: StationKind) -> Int { max(250, s.openCost * 2) }
    static func managerCost(_ s: StationKind) -> Int { max(600, s.openCost * 4) }

    /// Hunters for hire: each one costs more.
    static func hunterCost(count: Int) -> Int { Int(500 * pow(2.1, Double(count))) }
    static let maxHunters = 6
    /// Raw pieces one hunter brings per minute in a zone (used for offline earnings).
    static func hunterYield(_ zone: Zone) -> Double { 6 + Double(zone.index) * 3 }
    /// Most hours that count while the game is closed.
    static let offlineCap: TimeInterval = 4 * 3600
}
