import Foundation
import Observation
import SwiftUI

/// Panels that pause the world while open.
enum Panel: String, Identifiable, Equatable, CaseIterable {
    case gear, business, team, orders, map, medals, settings, shop
    var id: String { rawValue }

    var title: String {
        switch self {
        case .gear: "Armería"
        case .business: "Negocios"
        case .team: "Cazadores"
        case .orders: "Encargos"
        case .map: "Mapa"
        case .medals: "Logros"
        case .settings: "Ajustes"
        case .shop: "Tienda"
        }
    }

    var symbol: String {
        switch self {
        case .gear: "scope"
        case .business: "storefront.fill"
        case .team: "person.3.fill"
        case .orders: "checklist"
        case .map: "map.fill"
        case .medals: "trophy.fill"
        case .settings: "gearshape.fill"
        case .shop: "cart.fill"
        }
    }
}

/// What the hunter is doing right now, for the hint at the bottom of the screen.
enum Activity: Equatable {
    case serving(StationKind), unloading(StationKind), fishing, buying(String), truck, full
}

struct HUDInfo: Equatable {
    var coins = 0
    var carried = 0
    var capacity = 10
    var health = 100
    var maxHealth = 100
    var questTitle = ""
    var questHint = ""
    var questProgress = 0.0
    var questDone = false
    var ordersReady = 0
    var truck: String?
    var weapon = Weapon.bow
    var gift = false
}

struct Toast: Identifiable, Equatable {
    let id = UUID()
    let text: String
    let symbol: String
    var tint: Color = Palette.accent
}

struct Celebration: Identifiable, Equatable {
    let id = UUID()
    let title: String
    let detail: String
    let symbol: String
    var tint: Color = Palette.accent
}

/// Things the HUD asks the world to do (the world reads and clears them every frame).
enum WorldCommand: Equatable {
    case heroChanged, helpersChanged, stationsChanged, teleport(Zone), gearChanged
}

/// Graphics quality chosen in Ajustes.
enum Quality: String, CaseIterable, Identifiable {
    case high, balanced, battery
    var id: String { rawValue }
    var title: String {
        switch self {
        case .high: "Alta"
        case .balanced: "Equilibrada"
        case .battery: "Ahorro"
        }
    }
}

/// The game for the UI: saved state + what the HUD shows. The 3D world writes here only when something
/// happens (not every frame), so SwiftUI redraws stay rare and the world keeps 120 Hz.
@Observable
@MainActor
final class GameModel {
    var state: GameState
    var panel: Panel?
    var started = false
    var activity: Activity?
    var zone: Zone?
    var health: Int
    var isNight = false
    var boss: (name: String, health: Int, max: Int)?
    var toasts: [Toast] = []
    var celebration: Celebration?
    var offline: OfflineReport?
    var hapticsTick = 0
    var hurtTick = 0
    var coinTick = 0
    var day: Int
    var generation = 0
    var loading = true
    var showCreator = false
    /// The app is not in front (Control Center, a call, the app switcher): the world stops drawing.
    var suspended = false
    var debugPosition = ""
    @ObservationIgnored var commands: [WorldCommand] = []
    @ObservationIgnored var stick = CGVector.zero
    @ObservationIgnored var zoom = 1.0
    @ObservationIgnored let spawn: MapPoint?
    var soundOn: Bool { didSet { defaults.set(soundOn, forKey: "coto.sound"); Sound.shared.enabled = soundOn } }
    /// Shows SceneKit's frame-rate counter over the game (to check how smooth it runs on this iPhone).
    var showStats: Bool = UserDefaults.standard.bool(forKey: "coto.stats") { didSet { defaults.set(showStats, forKey: "coto.stats") } }
    /// What the HUD shows, refreshed by the world a few times a second (the HUD never reads `state` while playing,
    /// so the per-frame simulation does not redraw SwiftUI).
    var hud = HUDInfo()
    var quality: Quality { didSet { defaults.set(quality.rawValue, forKey: "coto.quality") } }

    private let defaults: UserDefaults
    private static let key = "coto.save.v1"

    init(defaults: UserDefaults = LaunchOptions.defaults, now: Date = .now) {
        self.defaults = defaults
        let today = Calendar2.dayNumber(now)
        day = today
        var loaded = defaults.data(forKey: Self.key).flatMap(GameState.decoded) ?? GameState()
        let seeded = Self.seed(LaunchOptions.value(after: "-seed"), into: &loaded)
        spawn = seeded
        if !LaunchOptions.isUITesting, defaults.data(forKey: Self.key) != nil {
            offline = loaded.catchUp(now: now)
        } else {
            loaded.lastSeen = now
        }
        loaded.roll(day: today)
        if LaunchOptions.isUITesting { loaded.queueLimit = 1 }
        state = loaded
        health = loaded.maxHealth
        soundOn = LaunchOptions.isUITesting ? false : (defaults.object(forKey: "coto.sound") as? Bool ?? true)
        quality = LaunchOptions.isUITesting ? .battery : (defaults.string(forKey: "coto.quality").flatMap(Quality.init(rawValue:)) ?? .balanced)
        started = LaunchOptions.arguments.contains("-skipTitle")
        Sound.shared.enabled = soundOn
        refreshHUD()
    }

    /// Copies what the HUD shows out of the saved state (cheap; only assigns when something changed).
    func refreshHUD() {
        var h = HUDInfo()
        h.coins = state.coins
        h.carried = state.carried
        h.capacity = state.capacity
        h.health = health
        h.maxHealth = state.maxHealth
        if let q = state.currentQuest {
            h.questTitle = q.title
            h.questHint = q.hint
            h.questProgress = state.progress(q.goal)
        } else {
            h.questTitle = "Todas las misiones cumplidas"
            h.questDone = true
            h.questProgress = 1
        }
        h.ordersReady = ordersReady + (dailyRewardAvailable ? 1 : 0)
        if let t = state.truck { h.truck = "\(t.good.emoji) \(t.loaded)/\(t.count) · \(Int(t.timeLeft)) s" }
        h.weapon = state.weapon
        h.gift = dailyRewardAvailable
        if h != hud { hud = h }
    }

    // MARK: Test worlds (-seed name). Never used in a normal launch.

    private static func seed(_ name: String?, into g: inout GameState) -> MapPoint? {
        guard let name else { return nil }
        g.tutorialDone = true
        if g.hero == nil { g.hero = HeroLook(body: 0, skin: 1, hair: 1, hairColor: 1, outfit: 1, hat: 1, beard: 1) }
        func rich(_ g: inout GameState) {
            g.coins = 3_800
            g.zones = [.meadow, .forest, .river]
            for s in [StationKind.grill, .tannery, .beachBar] { g.stations[s]?.open = true }
            g.stations[.butcher]?.input = 12
            g.stations[.butcher]?.output = 8
            g.stations[.grill]?.input = 6
            g.stations[.grill]?.output = 5
            g.stations[.tannery]?.output = 4
            g.stations[.butcher]?.pile = 120
            g.stations[.butcher]?.cashier = true
            g.gear = [.backpack: 4, .boots: 2, .weapon: 2, .dog: 1, .vest: 1]
            g.counters.hunted = [.fox: 20, .deer: 12, .wolf: 4]
            g.counters.sold = [.steak: 60, .burger: 12]
            g.counters.earned = 2_400
            g.questIndex = 11
        }
        switch name {
        case "hunt":
            g.backpack = Array(repeating: .meat, count: 5) + [.hide]
            return MapPoint(0, Zone.meadow.center.y - 2)
        case "town":
            rich(&g)
            g.backpack = Array(repeating: .meat, count: 14) + Array(repeating: .hide, count: 4)
            g.coins = 3_800
            _ = g.hireHunter(zone: .forest)
            g.coins = 3_800
            return MapPoint(-2.4, 7.6)
        case "forest":
            rich(&g)
            g.gear[.weapon] = 3
            g.gear[.dog] = 3
            return MapPoint(0, Zone.forest.center.y - 2)
        case "river":
            rich(&g)
            return MapPoint(Map.piers[0].x, Map.piers[0].y - 0.3)
        case "snow":
            rich(&g)
            g.zones = Set(Zone.allCases)
            g.gear = [.backpack: 8, .boots: 5, .weapon: 5, .dog: 4, .vest: 4]
            g.questIndex = 23
            return MapPoint(0, Zone.snow.center.y - 3)
        case "boss":
            rich(&g)
            g.gear[.weapon] = 4
            g.gear[.vest] = 4
            return MapPoint(0, Zone.forest.north - 4.5)
        default:
            return nil
        }
    }

    // MARK: Store

    /// Gives a bought coin pack and saves at once (a purchase must never be lost).
    @discardableResult
    func grant(_ pack: CoinPack) -> Int {
        let coins = state.grant(pack)
        refreshHUD()
        save()
        return coins
    }

    // MARK: Saving

    func save() {
        guard !LaunchOptions.isUITesting else { return }
        state.lastSeen = .now
        defaults.set(state.encoded(), forKey: Self.key)
    }

    // MARK: Feedback

    func toast(_ text: String, _ symbol: String, tint: Color = Palette.accent) {
        let item = Toast(text: text, symbol: symbol, tint: tint)
        withAnimation(.snappy) {
            toasts.removeAll { $0.text == text }
            toasts.append(item)
            if toasts.count > 3 { toasts.removeFirst() }
        }
        Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(2.6))
            withAnimation(.smooth) { self?.toasts.removeAll { $0.id == item.id } }
        }
    }

    func celebrate(_ title: String, _ detail: String, _ symbol: String, tint: Color = Palette.accent) {
        withAnimation(.spring(duration: 0.5, bounce: 0.35)) { celebration = Celebration(title: title, detail: detail, symbol: symbol, tint: tint) }
    }

    /// After anything that changes progress: pay missions, unlock achievements, save.
    func progressChanged(save shouldSave: Bool = true) {
        for quest in state.advanceQuests() {
            toast("Misión cumplida: \(quest.title) · +\(Money.short(quest.reward))", "flag.checkered", tint: Palette.gold)
            hapticsTick += 1
        }
        for medal in state.checkAchievements() {
            // Achievements never stop the game: a gold banner is enough.
            toast("Logro: \(medal.title)", medal.symbol, tint: Palette.gold)
            hapticsTick += 1
        }
        if shouldSave { save() }
    }

    func resetGame() {
        let hero = state.hero
        state = GameState()
        state.hero = hero
        state.tutorialDone = true
        state.roll(day: day)
        health = state.maxHealth
        boss = nil
        panel = nil
        generation += 1
        save()
    }

    // MARK: Actions from the HUD

    func buy(_ gear: Gear) {
        guard state.buy(gear) else { return }
        Sound.shared.play(.upgrade)
        if gear == .vest { health = state.maxHealth }
        toast("\(gear.name): \(gear.detail(level: state.level(gear)))", gear.symbol)
        commands.append(.gearChanged)
        hapticsTick += 1
        progressChanged()
    }

    func upgrade(_ kind: StationKind, _ what: StationUpgrade) {
        guard state.upgrade(kind, what) else { return }
        toast("\(kind.name): \(what.name.lowercased()) nivel \(state.upgradeLevel(kind, what))", what.symbol)
        commands.append(.stationsChanged)
        hapticsTick += 1
        progressChanged()
    }

    func hireCashier(_ kind: StationKind) {
        guard state.hireCashier(kind) else { return }
        commands.append(.stationsChanged)
        toast("Cajero contratado en \(kind.name.lowercased())", "person.crop.rectangle.fill")
        hapticsTick += 1
        progressChanged()
    }

    func hireManager(_ kind: StationKind) {
        guard state.hireManager(kind) else { return }
        toast("El encargado cobra solo en \(kind.name.lowercased())", "briefcase.fill")
        hapticsTick += 1
        progressChanged()
    }

    func hireHunter() {
        guard let h = state.hireHunter() else { return }
        commands.append(.helpersChanged)
        celebrate("¡\(h.name) se une!", "Cazará en \(h.zone.name.lowercased()) y llevará la carne a tus negocios, también con el juego cerrado.",
                  "person.crop.circle.badge.plus")
        hapticsTick += 1
        progressChanged()
    }

    func assign(_ helper: Helper, to zone: Zone) {
        state.assign(helper.id, to: zone)
        commands.append(.helpersChanged)
        hapticsTick += 1
        save()
    }

    func setHero(_ look: HeroLook) {
        state.hero = look
        commands.append(.heroChanged)
        save()
    }

    func claim(_ order: DailyOrder) {
        guard state.claim(order) else { return }
        celebrate("¡Encargo completado!", "\(order.title) · +\(Money.short(order.reward)) monedas", order.symbol, tint: Palette.gold)
        hapticsTick += 1
        progressChanged()
    }

    func claimDailyReward() {
        guard let coins = state.claimDailyReward(day: day) else { return }
        celebrate("Regalo del día", "Racha de \(state.rewardStreak) día\(state.rewardStreak == 1 ? "" : "s") · +\(Money.short(coins)) monedas", "gift.fill", tint: Palette.gold)
        save()
    }

    func travel(to zone: Zone) {
        guard state.zones.contains(zone) else { return }
        panel = nil
        commands.append(.teleport(zone))
    }

    var dailyRewardAvailable: Bool { state.lastRewardDay != day }
    var orders: [DailyOrder] { state.orders(day: day) }
    var ordersReady: Int { orders.filter { state.isMet($0.goal, daily: true) && !state.claimedOrders.contains($0.id) }.count }
}
