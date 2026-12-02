import Foundation

enum StationUpgrade: String, CaseIterable, Codable, Sendable, Identifiable {
    case price, speed, shelf
    var id: String { rawValue }

    var name: String {
        switch self {
        case .price: "Precio"
        case .speed: "Rapidez"
        case .shelf: "Estantería"
        }
    }

    var symbol: String {
        switch self {
        case .price: "tag.fill"
        case .speed: "bolt.fill"
        case .shelf: "square.stack.3d.up.fill"
        }
    }
}

/// Something bought by standing on it: a zone gate or a closed business.
enum Pad: Hashable, Codable, Sendable {
    case zone(Zone)
    case station(StationKind)

    var key: String {
        switch self {
        case .zone(let z): "zone.\(z.rawValue)"
        case .station(let s): "station.\(s.rawValue)"
        }
    }

    var cost: Int {
        switch self {
        case .zone(let z): z.cost
        case .station(let s): s.openCost
        }
    }

    var title: String {
        switch self {
        case .zone(let z): z.name
        case .station(let s): s.name
        }
    }

    var spot: MapPoint {
        switch self {
        case .zone(let z): z.padSpot
        case .station(let s): s.workSpot
        }
    }
}

/// What happened while the game was closed.
struct OfflineReport: Equatable, Sendable {
    let minutes: Int
    let coins: Int
    let sold: Int
}

/// The whole saved game. Plain values only: the 3D world reads it and tells it what happened.
struct GameState: Codable, Equatable, Sendable {
    var coins = 0
    var hero: HeroLook?
    var tutorialDone = false
    /// Bottom first: the order they are piled on the hunter's back.
    var backpack: [Good] = []
    var gear: [Gear: Int] = [:]
    var zones: Set<Zone> = [.meadow]
    var stations: [StationKind: Station] = Dictionary(uniqueKeysWithValues: StationKind.allCases.map { ($0, Station(kind: $0)) })
    var padPaid: [String: Int] = [:]
    var helpers: [Helper] = []
    var defeated: Set<AnimalKind> = []
    var counters = Counters()
    var today = Counters()
    var todayNumber = 0
    var claimedOrders: Set<Int> = []
    var questIndex = 0
    var achievements: Set<String> = []
    var health = 100
    var truck: TruckOrder?
    var truckTimer = 75.0
    var nextCustomerID = 1
    var lastSeen = Date()
    var lastRewardDay = -1
    var rewardStreak = 0
    var rngState: UInt64 = 0x5EED
    /// Fewer customers at a time (UI tests on a slow simulator). Nil: the normal five.
    var queueLimit: Int?

    // MARK: Hunter

    func level(_ g: Gear) -> Int { gear[g, default: 0] }
    var weapon: Weapon { Weapon(rawValue: level(.weapon)) ?? .bow }
    var capacity: Int { Stats.capacity(backpack: level(.backpack)) }
    var carried: Int { backpack.count }
    var isFull: Bool { carried >= capacity }
    var maxHealth: Int { Stats.maxHealth(vest: level(.vest)) }
    var speed: Double { Stats.speed(boots: level(.boots)) }

    func count(_ g: Good) -> Int { backpack.reduce(0) { $0 + ($1 == g ? 1 : 0) } }

    /// Highest open zone, 0…5: rewards grow with it.
    var tier: Int { zones.map(\.index).max() ?? 0 }
    var rewardScale: Int { [1, 2, 4, 8, 15, 30][min(tier, 5)] }

    /// Puts up to `n` pieces on the back. Returns how many fitted.
    @discardableResult
    mutating func pick(_ g: Good, _ n: Int = 1) -> Int {
        let fit = max(0, min(n, capacity - carried))
        backpack += Array(repeating: g, count: fit)
        return fit
    }

    /// Leaves on the table every piece this business uses. Returns how many.
    @discardableResult
    mutating func unload(at kind: StationKind) -> Int {
        guard var station = stations[kind], station.open else { return 0 }
        var moved = 0
        var kept: [Good] = []
        // From the top of the pile down.
        for g in backpack.reversed() {
            if g == kind.input && moved < station.tableRoom { moved += 1 } else { kept.append(g) }
        }
        guard moved > 0 else { return 0 }
        backpack = kept.reversed()
        station.input += moved
        stations[kind] = station
        counters.unloaded += moved
        return moved
    }

    /// A helper leaves their catch on the table.
    @discardableResult
    mutating func deliver(_ g: Good, _ n: Int, to kind: StationKind) -> Int {
        guard var station = stations[kind], station.open, kind.input == g else { return 0 }
        let moved = min(n, station.tableRoom)
        station.input += moved
        stations[kind] = station
        return moved
    }

    /// Takes the coins piled at the till.
    @discardableResult
    mutating func collect(_ kind: StationKind) -> Int {
        guard var station = stations[kind], station.pile > 0 else { return 0 }
        let coins = station.pile
        station.pile = 0
        stations[kind] = station
        earn(coins)
        return coins
    }

    mutating func earn(_ amount: Int) {
        coins += amount
        counters.earned += amount
        today.earned += amount
    }

    /// The hunter fell: half of what they carried is lost, health comes back.
    @discardableResult
    mutating func knockOut() -> Int {
        let lost = backpack.count / 2
        backpack.removeLast(lost)
        health = maxHealth
        return lost
    }

    // MARK: Hunting

    /// Counts a hunted animal and pays its bounty. Returns what it drops (the world flies it to the back).
    mutating func hunted(_ kind: AnimalKind) -> [Good: Int] {
        counters.hunted[kind, default: 0] += 1
        today.hunted[kind, default: 0] += 1
        if kind.isBoss { defeated.insert(kind) }
        if kind.bounty > 0 { earn(kind.bounty) }
        return kind.drops
    }

    @discardableResult
    mutating func fished() -> Bool {
        guard pick(.fish) == 1 else { return false }
        counters.fished += 1
        today.fished += 1
        return true
    }

    // MARK: Businesses

    var openStations: [StationKind] { StationKind.allCases.filter { stations[$0]?.open == true } }

    mutating func tick(_ dt: Double, attended: Set<StationKind>, rush: Bool = false) -> [BusinessEvent] {
        var events: [BusinessEvent] = []
        var rng = SplitMix(seed: rngState)
        for kind in StationKind.allCases {
            guard var station = stations[kind], station.open else { continue }
            var local: [BusinessEvent] = []
            station.tick(dt, attended: attended.contains(kind) || station.cashier, nextID: &nextCustomerID, rng: &rng, events: &local,
                         queueLimit: queueLimit ?? Station.maxQueue, rush: rush)
            for e in local {
                switch e {
                case .handed:
                    counters.sold[kind.output, default: 0] += 1
                    today.sold[kind.output, default: 0] += 1
                case .paid(_, _, _, let vip) where vip:
                    counters.vips += 1
                    today.vips += 1
                default: break
                }
            }
            if station.manager && station.pile > 0 {
                let coins = station.pile
                station.pile = 0
                earn(coins)
            }
            stations[kind] = station
            events += local
        }
        tickTruck(dt, rng: &rng, events: &events)
        rngState = rng.next()
        return events
    }

    mutating func upgrade(_ kind: StationKind, _ what: StationUpgrade) -> Bool {
        guard var station = stations[kind], station.open else { return false }
        let level = upgradeLevel(kind, what)
        guard level < Stats.stationMaxLevel else { return false }
        let cost = Stats.upgradeCost(kind, level: level)
        guard coins >= cost else { return false }
        coins -= cost
        switch what {
        case .price: station.priceLevel += 1
        case .speed: station.speedLevel += 1
        case .shelf: station.shelfLevel += 1
        }
        stations[kind] = station
        return true
    }

    func upgradeLevel(_ kind: StationKind, _ what: StationUpgrade) -> Int {
        guard let s = stations[kind] else { return 0 }
        switch what {
        case .price: return s.priceLevel
        case .speed: return s.speedLevel
        case .shelf: return s.shelfLevel
        }
    }

    mutating func hireCashier(_ kind: StationKind) -> Bool {
        guard var station = stations[kind], station.open, !station.cashier, coins >= Stats.cashierCost(kind) else { return false }
        coins -= Stats.cashierCost(kind)
        station.cashier = true
        stations[kind] = station
        return true
    }

    mutating func hireManager(_ kind: StationKind) -> Bool {
        guard var station = stations[kind], station.cashier, !station.manager, coins >= Stats.managerCost(kind) else { return false }
        coins -= Stats.managerCost(kind)
        station.manager = true
        stations[kind] = station
        return true
    }

    // MARK: Buying

    mutating func buy(_ g: Gear) -> Bool {
        guard let cost = g.cost(from: level(g)), coins >= cost else { return false }
        coins -= cost
        gear[g] = level(g) + 1
        if g == .vest { health = maxHealth }
        return true
    }

    func isOwned(_ pad: Pad) -> Bool {
        switch pad {
        case .zone(let z): zones.contains(z)
        case .station(let s): stations[s]?.open == true
        }
    }

    /// Zone gates can only be bought in order.
    func isAvailable(_ pad: Pad) -> Bool {
        guard !isOwned(pad) else { return false }
        switch pad {
        case .zone(let z): return z.index == 0 || zones.contains(Zone.allCases[z.index - 1])
        case .station(let s):
            // The chiringuito needs fish: it opens once the river is reachable.
            return s != .beachBar || zones.contains(.river)
        }
    }

    func paid(_ pad: Pad) -> Int { padPaid[pad.key, default: 0] }

    /// Standing on a pad pours money into it. Returns how much went in and whether it is now bought.
    mutating func pay(_ pad: Pad, upTo amount: Int) -> (paid: Int, done: Bool) {
        guard isAvailable(pad) else { return (0, false) }
        let missing = pad.cost - paid(pad)
        let n = max(0, min(amount, coins, missing))
        coins -= n
        padPaid[pad.key] = paid(pad) + n
        guard paid(pad) >= pad.cost else { return (n, false) }
        padPaid[pad.key] = nil
        switch pad {
        case .zone(let z): zones.insert(z)
        case .station(let s): stations[s]?.open = true
        }
        return (n, true)
    }

    // MARK: Helpers

    var hunterCost: Int? { helpers.count < Stats.maxHunters ? Stats.hunterCost(count: helpers.count) : nil }

    mutating func hireHunter(zone: Zone? = nil) -> Helper? {
        guard let cost = hunterCost, coins >= cost else { return nil }
        coins -= cost
        let i = helpers.count
        var rng = SplitMix(seed: UInt64(i * 7919 + 13))
        var look = HeroLook.random(&rng, hat: true)
        look.body = Helper.bodies[i % Helper.bodies.count]
        if look.body == 1 { look.beard = 0 }
        let best = Zone.allCases.filter { zones.contains($0) }.last ?? .meadow
        let helper = Helper(id: i, name: Helper.names[i % Helper.names.count], zone: zone.flatMap { zones.contains($0) ? $0 : nil } ?? best, look: look)
        helpers.append(helper)
        return helper
    }

    mutating func assign(_ id: Int, to zone: Zone) {
        guard zones.contains(zone), let i = helpers.firstIndex(where: { $0.id == id }) else { return }
        helpers[i].zone = zone
    }

    /// Where a helper takes a piece: the open business with the most room for it.
    func destination(for g: Good) -> StationKind? {
        openStations.filter { $0.input == g && (stations[$0]?.tableRoom ?? 0) > 0 }
            .max { (stations[$0]?.tableRoom ?? 0) < (stations[$1]?.tableRoom ?? 0) }
    }

    // MARK: Truck

    private mutating func tickTruck(_ dt: Double, rng: inout SplitMix, events: inout [BusinessEvent]) {
        if var order = truck {
            order.timeLeft -= dt
            if order.timeLeft <= 0 {
                truck = nil
                truckTimer = 140
                events.append(.truckLeft(delivered: false))
            } else {
                truck = order
            }
            return
        }
        guard zones.contains(.forest) else { return }
        truckTimer -= dt
        guard truckTimer <= 0 else { return }
        var options: [Good] = [.meat, .hide]
        if zones.contains(.river) { options.append(.fish) }
        let good = options[rng.int(options.count)]
        let count = (good == .meat ? 14 : 8) + 2 * tier + rng.int(5)
        truck = TruckOrder(good: good, count: count, timeLeft: 100)
        events.append(.truckArrived)
    }

    /// Loads what the truck wants from the back. Returns the pieces loaded and the coins if it is full.
    mutating func loadTruck() -> (loaded: Int, reward: Int) {
        guard var order = truck else { return (0, 0) }
        var moved = 0
        var kept: [Good] = []
        for g in backpack.reversed() {
            if g == order.good && order.loaded + moved < order.count { moved += 1 } else { kept.append(g) }
        }
        backpack = kept.reversed()
        order.loaded += moved
        guard order.done else {
            truck = order
            return (moved, 0)
        }
        let reward = order.reward
        earn(reward)
        counters.trucks += 1
        today.trucks += 1
        truck = nil
        truckTimer = 160
        return (moved, reward)
    }

    // MARK: Missions, achievements, daily orders

    func value(_ goal: Goal, in c: Counters) -> (have: Int, need: Int) {
        switch goal {
        case .hunt(let kind, let n): (kind.map { c.hunted[$0, default: 0] } ?? c.huntedTotal, n)
        case .sell(let good, let n): (good.map { c.sold[$0, default: 0] } ?? c.soldTotal, n)
        case .unload(let n): (c.unloaded, n)
        case .openStation(let s): (stations[s]?.open == true ? 1 : 0, 1)
        case .unlockZone(let z): (zones.contains(z) ? 1 : 0, 1)
        case .gear(let g, let n): (level(g), n)
        case .stationLevel(let n): (stations.values.map { max($0.priceLevel, $0.speedLevel, $0.shelfLevel) }.max() ?? 0, n)
        case .hunters(let n): (helpers.count, n)
        case .cashiers(let n): (stations.values.filter(\.cashier).count, n)
        case .defeat(let a): (defeated.contains(a) ? 1 : 0, 1)
        case .fish(let n): (c.fished, n)
        case .earn(let n): (c.earned, n)
        case .trucks(let n): (c.trucks, n)
        case .vips(let n): (c.vips, n)
        }
    }

    func progress(_ goal: Goal, daily: Bool = false) -> Double {
        let v = value(goal, in: daily ? today : counters)
        return min(1, Double(v.have) / Double(max(1, v.need)))
    }

    func isMet(_ goal: Goal, daily: Bool = false) -> Bool { progress(goal, daily: daily) >= 1 }

    var currentQuest: Quest? { Quest.all.indices.contains(questIndex) ? Quest.all[questIndex] : nil }

    /// Pays every mission already met, in order.
    mutating func advanceQuests() -> [Quest] {
        var done: [Quest] = []
        while let q = currentQuest, isMet(q.goal) {
            coins += q.reward
            questIndex += 1
            done.append(q)
        }
        return done
    }

    mutating func checkAchievements() -> [Achievement] {
        let new = Achievement.all.filter { !achievements.contains($0.id) && isMet($0.goal) }
        achievements.formUnion(new.map(\.id))
        return new
    }

    /// New day: today's counters start again.
    mutating func roll(day: Int) {
        guard todayNumber != day else { return }
        todayNumber = day
        today = Counters()
        claimedOrders = []
    }

    func orders(day: Int) -> [DailyOrder] {
        DailyOrder.orders(day: day, zones: zones, stations: Set(openStations), scale: rewardScale)
    }

    mutating func claim(_ order: DailyOrder) -> Bool {
        guard !claimedOrders.contains(order.id), isMet(order.goal, daily: true) else { return false }
        claimedOrders.insert(order.id)
        coins += order.reward
        return true
    }

    mutating func claimDailyReward(day: Int) -> Int? {
        guard lastRewardDay != day else { return nil }
        rewardStreak = lastRewardDay == day - 1 ? rewardStreak + 1 : 1
        lastRewardDay = day
        let gift = DailyReward.coins(streak: rewardStreak, scale: rewardScale)
        coins += gift
        return gift
    }

    // MARK: Offline

    /// Cashiers keep selling and hunters keep hunting while the game is closed (up to four hours).
    mutating func catchUp(now: Date = .now) -> OfflineReport? {
        let seconds = min(Stats.offlineCap, now.timeIntervalSince(lastSeen))
        lastSeen = now
        // Customers do not wait for days: queues start again.
        for kind in StationKind.allCases { stations[kind]?.queue = [] }
        guard seconds >= 60 else { return nil }
        let minutes = seconds / 60
        var supply: [Good: Double] = [:]
        for h in helpers {
            let y = Stats.hunterYield(h.zone)
            supply[.meat, default: 0] += y * 0.75 * minutes
            supply[.hide, default: 0] += y * 0.25 * minutes
        }
        var coinsMade = 0
        var soldTotal = 0
        for good in [Good.meat, .hide, .fish] {
            let sellers = openStations.filter { $0.input == good && stations[$0]?.cashier == true }
            guard !sellers.isEmpty else { continue }
            let share = (supply[good] ?? 0) / Double(sellers.count)
            for kind in sellers {
                guard var s = stations[kind] else { continue }
                let stock = Double(s.input + s.output)
                let sold = Int(min(s.unattendedRate * minutes, share + stock))
                guard sold > 0 else { continue }
                // Spend the stock that was waiting first.
                var left = sold
                let fromOutput = min(left, s.output); s.output -= fromOutput; left -= fromOutput
                let fromInput = min(left, s.input); s.input -= fromInput
                s.progress = 0
                stations[kind] = s
                coinsMade += sold * s.price
                soldTotal += sold
                counters.sold[kind.output, default: 0] += sold
            }
        }
        guard coinsMade > 0 else { return nil }
        earn(coinsMade)
        return OfflineReport(minutes: Int(minutes), coins: coinsMade, sold: soldTotal)
    }

    // MARK: Save

    func encoded() -> Data { (try? JSONEncoder().encode(self)) ?? Data() }
    static func decoded(_ data: Data) -> GameState? { try? JSONDecoder().decode(GameState.self, from: data) }
}
