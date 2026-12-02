import Foundation

/// Someone queueing at a counter.
struct Customer: Codable, Equatable, Identifiable, Sendable {
    let id: Int
    /// How many products they want.
    let want: Int
    var got = 0
    /// Pays triple, wants more and is less patient.
    let vip: Bool
    /// Seconds left before leaving angry (only runs while they are first and nothing is served).
    var patience: Double
    /// Picks the look of the 3D person.
    let seed: UInt64
}

/// What happened inside the businesses this frame, for the 3D world to show.
enum BusinessEvent: Equatable, Sendable {
    case arrived(StationKind, Int)
    case handed(StationKind, Int)
    case paid(StationKind, Int, coins: Int, vip: Bool)
    case leftAngry(StationKind, Int)
    case produced(StationKind)
    case truckArrived
    case truckLeft(delivered: Bool)
}

/// One business: its upgrades, staff, stock and queue.
struct Station: Codable, Equatable, Sendable {
    let kind: StationKind
    var open = false
    var speedLevel = 0
    var priceLevel = 0
    var shelfLevel = 0
    /// Serves customers while the hunter is away.
    var cashier = false
    /// Picks up the money pile by himself (straight to the wallet).
    var manager = false
    /// Raw goods waiting on the table.
    var input = 0
    /// Products ready on the counter.
    var output = 0
    /// Coins piled next to the till.
    var pile = 0
    var progress = 0.0
    var queue: [Customer] = []
    var spawnTimer = 2.0
    var serveTimer = 0.0

    init(kind: StationKind) {
        self.kind = kind
        open = kind.openCost == 0
    }

    var price: Int { Stats.price(kind, level: priceLevel) }
    var shelf: Int { Stats.shelf(kind, level: shelfLevel) }
    var processTime: Double { Stats.processTime(kind, speed: speedLevel) }
    static let maxQueue = 5
    /// Raw pieces the table holds.
    var tableCapacity: Int { 30 + shelfLevel * 10 }
    var tableRoom: Int { max(0, tableCapacity - input) }

    /// Advances the cook and the queue. `attended`: the hunter stands at the till, or a cashier works here.
    mutating func tick(_ dt: Double, attended: Bool, nextID: inout Int, rng: inout SplitMix, events: inout [BusinessEvent], queueLimit: Int = Station.maxQueue,
                       rush: Bool = false) {
        guard open else { return }
        // Cook.
        if input > 0 && output < shelf {
            progress += dt / processTime
            while progress >= 1 && input > 0 && output < shelf {
                progress -= 1
                input -= 1
                output += 1
                events.append(.produced(kind))
            }
        } else {
            progress = 0
        }
        // New customers.
        if queue.count < queueLimit {
            spawnTimer -= dt
            if spawnTimer <= 0 {
                spawnTimer = Stats.customerInterval(kind, level: priceLevel) * (0.75 + 0.5 * rng.unit()) * (rush ? RushHour.spawnFactor : 1)
                let vip = rng.unit() < 0.1
                let want = vip ? 3 + rng.int(3) : 1 + rng.int(3)
                let customer = Customer(id: nextID, want: want, vip: vip, patience: vip ? 22 : 34, seed: rng.next())
                nextID += 1
                queue.append(customer)
                events.append(.arrived(kind, customer.id))
            }
        }
        // Serve the first in line, one product at a time.
        guard var first = queue.first else { return }
        if attended && output > 0 {
            serveTimer += dt
            let pace = cashier ? 0.32 : 0.22
            while serveTimer >= pace && output > 0 && first.got < first.want {
                serveTimer -= pace
                output -= 1
                first.got += 1
                events.append(.handed(kind, first.id))
            }
            first.patience = min(first.patience + dt, first.vip ? 22 : 34)
        } else {
            serveTimer = 0
            first.patience -= dt
        }
        if first.got >= first.want {
            let base = first.got * price * (first.vip ? 3 : 1)
            let coins = rush ? Int((Double(base) * RushHour.payFactor).rounded()) : base
            pile += coins
            queue.removeFirst()
            events.append(.paid(kind, first.id, coins: coins, vip: first.vip))
        } else if first.patience <= 0 {
            // Pays for what they got and goes.
            pile += first.got * price
            queue.removeFirst()
            events.append(.leftAngry(kind, first.id))
        } else {
            queue[0] = first
        }
    }

    /// Products per minute this business can sell with nobody around (for offline earnings).
    var unattendedRate: Double {
        guard open, cashier else { return 0 }
        let cook = 60 / processTime
        let demand = 60 / Stats.customerInterval(kind, level: priceLevel) * 2
        return min(cook, demand)
    }
}
