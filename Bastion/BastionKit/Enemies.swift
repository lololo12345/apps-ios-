import Foundation

/// Wild animals by day, bandits by night, and the bear that guards the second river.
enum EnemyKind: String, CaseIterable, Codable, Sendable {
    case wolf, boar, bandit, bear

    var name: String {
        switch self {
        case .wolf: "Lobo gris"
        case .boar: "Jabalí"
        case .bandit: "Bandido"
        case .bear: "Oso pardo"
        }
    }

    var isBoss: Bool { self == .bear }

    var health: Int {
        switch self {
        case .wolf: 40
        case .boar: 55
        case .bandit: 48
        case .bear: 600
        }
    }

    var damage: Int {
        switch self {
        case .wolf: 8
        case .boar: 11
        case .bandit: 9
        case .bear: 20
        }
    }

    /// Tiles per second.
    var speed: Double {
        switch self {
        case .wolf: 2.2
        case .boar: 1.8
        case .bandit: 1.7
        case .bear: 1.6
        }
    }

    /// Distance (tiles) from which it hits.
    var reach: Double { self == .bear ? 1.3 : 0.75 }
    var attackInterval: Double { self == .bear ? 1.3 : 1.0 }
    /// How far away (tiles) it notices the hero.
    var sight: Double { self == .bear ? 6 : 4.3 }

    var coins: Int {
        switch self {
        case .wolf: 8
        case .boar: 9
        case .bandit: 12
        case .bear: 300
        }
    }

    /// What it leaves behind (goes into the backpack if there is room).
    var drop: [Item: Int] {
        switch self {
        case .wolf: [.hide: 1]
        case .boar: [.meat: 2]
        case .bandit: [:]
        case .bear: [.hide: 4, .meat: 4]
        }
    }
}

/// Player combat numbers.
enum Combat {
    static let attackRange = 1.4
    static let attackInterval = 0.55
    static let critChance = 0.15
    static let heavyCooldown = 4.0
    static let heavyRadius = 1.8
    static let heavyMultiplier = 3

    /// Damage of one auto-attack; `roll` in 0…1 decides the critical hit.
    static func hit(sword: Int, roll: Double) -> (damage: Int, critical: Bool) {
        let base = Stats.damage(sword: sword)
        return roll < critChance ? (base * 2, true) : (base, false)
    }

    /// Losing a fight: back to the campfire with half the backpack.
    static func penalty(_ backpack: [Item: Int]) -> [Item: Int] {
        backpack.mapValues { $0 / 2 }
    }
}

/// Day and night. Each night bandits raid the village.
enum DayCycle {
    static let dayLength = 150.0
    static let nightLength = 70.0
    static var length: Double { dayLength + nightLength }

    /// 0…1 through the full cycle, night when ≥ day fraction.
    static func isNight(clock: Double) -> Bool { clock.truncatingRemainder(dividingBy: length) >= dayLength }

    /// Seconds until the next change (sunset or dawn).
    static func secondsToChange(clock: Double) -> Double {
        let t = clock.truncatingRemainder(dividingBy: length)
        return t < dayLength ? dayLength - t : length - t
    }

    /// How dark the world is (0 midday … 0.62 deep night), smoothed at dusk and dawn.
    static func darkness(clock: Double) -> Double {
        let t = clock.truncatingRemainder(dividingBy: length)
        let fade = 12.0
        if t < dayLength - fade { return 0 }
        if t < dayLength { return (t - (dayLength - fade)) / fade * 0.62 }
        if t > length - fade { return (length - t) / fade * 0.62 }
        return 0.62
    }
}

/// Who attacks the village on night `n` (1-based).
struct RaidPlan: Equatable, Sendable {
    let night: Int
    let bandits: Int
    let wolves: Int

    init(night: Int) {
        self.night = night
        bandits = min(2 + night, 12)
        wolves = min(max(night - 2, 0), 6)
    }

    var total: Int { bandits + wolves }
    var reward: Int { 25 + night * 15 }
    /// Share of the stored goods the bandits steal if the campfire goes out.
    static let stolenShare = 0.2
}

/// Fishing: a fish swims along a bar; tap while it is inside the catch zone.
enum Fishing {
    /// How many fish a good catch brings.
    static func haul(roll: Double) -> Int { roll < 0.15 ? 3 : roll < 0.5 ? 2 : 1 }
    /// Whether the fish at `position` (0…1) is inside a zone centred at `zone` of the rod's width.
    static func caught(position: Double, zone: Double, rod: Int) -> Bool {
        abs(position - zone) <= Stats.fishingWindow(rod: rod) / 2
    }
}
