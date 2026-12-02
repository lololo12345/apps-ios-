import Foundation

/// The little surprises that keep a session lively: kill streaks, golden animals, critical shots, treasure chests and
/// the town's rush hour. Plain rules here; the 3D world shows them.

/// Kills chained within a few seconds of each other.
struct Streak: Sendable {
    static let window = 4.5
    private(set) var count = 0
    private(set) var timeLeft = 0.0

    /// A kill: returns the streak length after it.
    mutating func kill() -> Int {
        count = timeLeft > 0 ? count + 1 : 1
        timeLeft = Self.window
        return count
    }

    mutating func tick(_ dt: Double) {
        guard timeLeft > 0 else { return }
        timeLeft = max(0, timeLeft - dt)
        if timeLeft == 0 { count = 0 }
    }

    /// Extra coins for reaching `count` in a row in a zone (nothing for a single kill). Grows with the streak and the zone.
    static func bonus(_ count: Int, zone: Zone) -> Int {
        guard count >= 2 else { return 0 }
        let base = 6 + 10 * zone.index
        return base * min(count - 1, 12)
    }

    /// The shout over the hunter's head.
    static func title(_ count: Int) -> String {
        switch count {
        case ..<2: ""
        case 2: "¡Doble!"
        case 3: "¡Triple!"
        case 4...5: "¡Racha x\(count)!"
        case 6...8: "¡Imparable x\(count)!"
        default: "¡Leyenda x\(count)!"
        }
    }
}

enum Luck {
    /// Chance that a normal animal spawns golden.
    static let goldenChance = 0.07
    /// Chance of a critical shot.
    static let criticalChance = 0.12
    static let criticalMultiplier = 2.2
    /// A golden animal leaves this many times its usual pieces.
    static let goldenDrops = 3

    static func isGolden(_ roll: Double, _ kind: AnimalKind) -> Bool { !kind.isBoss && roll < goldenChance }
    static func isCritical(_ roll: Double) -> Bool { roll < criticalChance }

    /// Coins a golden animal pays on top of its pieces.
    static func goldenBounty(zone: Zone) -> Int { 60 + 90 * zone.index }

    /// Coins in a treasure chest (`roll` 0…1 makes some richer than others).
    static func chestCoins(zone: Zone, roll: Double) -> Int {
        let base = 50 + 110 * zone.index
        return base + Int(Double(base) * 1.5 * max(0, min(1, roll)))
    }

    /// Seconds until the next chest appears.
    static func chestDelay(_ roll: Double) -> Double { 55 + 50 * max(0, min(1, roll)) }
}

/// Every few minutes the town gets busy: customers come twice as often and pay half as much again.
struct RushHour: Sendable {
    static let interval = 170.0
    static let duration = 45.0
    static let spawnFactor = 0.5
    static let payFactor = 1.5
    enum Change: Equatable, Sendable { case none, started, ended }

    private(set) var untilNext = 120.0
    private(set) var left = 0.0
    var isActive: Bool { left > 0 }

    mutating func tick(_ dt: Double) -> Change {
        if left > 0 {
            left = max(0, left - dt)
            return left == 0 ? .ended : .none
        }
        untilNext -= dt
        guard untilNext <= 0 else { return .none }
        untilNext = Self.interval
        left = Self.duration
        return .started
    }
}
