import Foundation
import Testing
@testable import Coto

@Suite("Economía y negocios")
struct EconomyTests {
    @Test func backpackRespectsCapacityAndOrder() {
        var g = GameState()
        #expect(g.capacity == 10)
        let fitted = g.pick(.meat, 7)
        #expect(fitted == 7)
        let more = g.pick(.hide, 7)
        #expect(more == 3)
        #expect(g.isFull)
        #expect(g.backpack.last == .hide)
    }

    @Test func unloadOnlyMovesWhatTheBusinessUses() {
        var g = GameState()
        g.pick(.meat, 4)
        g.pick(.hide, 2)
        let moved = g.unload(at: .butcher)
        #expect(moved == 4)
        #expect(g.backpack == [.hide, .hide])
        #expect(g.stations[.butcher]?.input == 4)
        // Closed businesses take nothing.
        let none = g.unload(at: .tannery)
        #expect(none == 0)
    }

    @Test func attendedCounterSellsAndPilesMoney() {
        var g = GameState()
        g.stations[.butcher]?.input = 20
        var paid = 0
        for _ in 0..<900 {
            for e in g.tick(0.1, attended: [.butcher]) {
                if case .paid(_, _, let coins, _) = e { paid += coins }
            }
        }
        #expect(paid > 0)
        #expect(g.counters.sold[.steak, default: 0] > 0)
        let pile = g.stations[.butcher]?.pile ?? 0
        // Customers who leave angry still pay for what they got.
        #expect(pile >= paid)
        let collected = g.collect(.butcher)
        #expect(collected == pile)
        #expect(g.coins == pile)
        #expect(g.counters.earned == pile)
    }

    @Test func unattendedCounterMakesCustomersLeave() {
        var g = GameState()
        g.stations[.butcher]?.input = 20
        var angry = 0
        for _ in 0..<1_200 {
            for e in g.tick(0.1, attended: []) { if case .leftAngry = e { angry += 1 } }
        }
        #expect(angry > 0)
        #expect(g.counters.sold[.steak, default: 0] == 0)
    }

    @Test func cashierServesWithoutTheHunter() {
        var g = GameState()
        g.coins = 10_000
        let hired = g.hireCashier(.butcher)
        #expect(hired)
        g.stations[.butcher]?.input = 20
        for _ in 0..<900 { _ = g.tick(0.1, attended: []) }
        #expect(g.counters.sold[.steak, default: 0] > 0)
    }

    @Test func padsFillLittleByLittle() {
        var g = GameState()
        g.coins = 100
        let first = g.pay(.station(.grill), upTo: 80)
        #expect(first.paid == 80 && !first.done)
        #expect(g.paid(.station(.grill)) == 80)
        g.coins = 500
        let second = g.pay(.station(.grill), upTo: 500)
        #expect(second.paid == 70 && second.done)
        #expect(g.stations[.grill]?.open == true)
        #expect(g.coins == 430)
    }

    @Test func zonesOpenInOrder() {
        var g = GameState()
        g.coins = 1_000_000
        #expect(!g.isAvailable(.zone(.river)))
        let opened = g.pay(.zone(.forest), upTo: 1_000_000).done
        #expect(opened)
        #expect(g.isAvailable(.zone(.river)))
        #expect(!g.isAvailable(.station(.beachBar)))
        _ = g.pay(.zone(.river), upTo: 1_000_000)
        #expect(g.isAvailable(.station(.beachBar)))
    }

    @Test func upgradesCostAndRaisePrices() {
        var g = GameState()
        let before = g.stations[.butcher]!.price
        let broke = g.upgrade(.butcher, .price)
        #expect(!broke)
        g.coins = 10_000
        let upgraded = g.upgrade(.butcher, .price)
        #expect(upgraded)
        #expect(g.stations[.butcher]!.price > before)
        let bought = g.buy(.backpack)
        #expect(bought)
        #expect(g.capacity == Stats.capacity(backpack: 1))
    }

    @Test func huntingCountsAndPaysBounties() {
        var g = GameState()
        let drops = g.hunted(.deer)
        #expect(drops[.meat] == 3)
        _ = g.hunted(.giantWolf)
        #expect(g.defeated.contains(.giantWolf))
        #expect(g.coins == AnimalKind.giantWolf.bounty)
        #expect(g.counters.huntedTotal == 2)
    }

    @Test func knockOutLosesHalf() {
        var g = GameState()
        g.pick(.meat, 9)
        let lost = g.knockOut()
        #expect(lost == 4)
        #expect(g.carried == 5)
    }

    @Test func truckArrivesAndPays() {
        var g = GameState()
        g.zones.insert(.forest)
        g.truckTimer = 0.05
        var arrived = false
        for e in g.tick(0.1, attended: []) where e == .truckArrived { arrived = true }
        #expect(arrived)
        let order = g.truck!
        g.gear[.backpack] = 12
        g.pick(order.good, order.count + 2)
        let result = g.loadTruck()
        #expect(result.loaded == order.count)
        #expect(result.reward == order.reward)
        #expect(g.truck == nil)
        #expect(g.counters.trucks == 1)
        #expect(g.carried == 2)
    }

    @Test func offlineEarningsNeedCashiersAndAreCapped() {
        var g = GameState()
        g.coins = 1_000_000
        _ = g.hireHunter()
        let now = Date()
        g.lastSeen = now.addingTimeInterval(-3_600)
        #expect(g.catchUp(now: now) == nil)
        _ = g.hireCashier(.butcher)
        g.lastSeen = now.addingTimeInterval(-3_600)
        let hour = g.catchUp(now: now)
        #expect((hour?.coins ?? 0) > 0)
        g.lastSeen = now.addingTimeInterval(-100 * 3_600)
        let capped = g.catchUp(now: now)
        #expect(capped?.minutes == 240)
    }

    @Test func savesRoundTrip() {
        var g = GameState()
        g.coins = 77
        g.pick(.fish, 2)
        g.hero = HeroLook(body: 1, skin: 2, hair: 1, hairColor: 3, outfit: 4, hat: 2, beard: 0)
        let copy = GameState.decoded(g.encoded())
        #expect(copy == g)
    }
}

@Suite("Progreso y contenido")
struct ProgressTests {
    @Test func questsAdvanceAndPay() {
        var g = GameState()
        for _ in 0..<3 { _ = g.hunted(.fox) }
        let done = g.advanceQuests()
        #expect(done.map(\.id) == [0])
        #expect(g.coins == Quest.all[0].reward)
        #expect(g.currentQuest?.id == 1)
    }

    @Test func contentHasNoDuplicates() {
        #expect(Set(Quest.all.map(\.title)).count == Quest.all.count)
        #expect(Set(Achievement.all.map(\.id)).count == Achievement.all.count)
        #expect(Set(Achievement.all.map(\.title)).count == Achievement.all.count)
        #expect(Set(Zone.allCases.map(\.name)).count == Zone.allCases.count)
        #expect(Set(AnimalKind.allCases.map(\.name)).count == AnimalKind.allCases.count)
        for quest in Quest.all { #expect(quest.reward > 0) }
    }

    @Test func zonesAndAnimalsAgree() {
        for zone in Zone.allCases {
            #expect(!zone.animals.isEmpty)
            // Animals of earlier zones may wander in; never from later ones.
            for animal in zone.animals { #expect(animal.zone <= zone) }
            if let boss = zone.boss { #expect(boss.isBoss && boss.zone == zone) }
        }
        // Each zone costs more than the one before.
        let costs = Zone.allCases.map(\.cost)
        #expect(costs == costs.sorted())
        #expect(Map.zone(at: MapPoint(0, 5)) == nil)
        #expect(Map.zone(at: Zone.forest.center) == .forest)
    }

    @Test func dailyOrdersAreStableAndFitTheGame() {
        let a = DailyOrder.orders(day: 20_500, zones: [.meadow], stations: [.butcher], scale: 1)
        let b = DailyOrder.orders(day: 20_500, zones: [.meadow], stations: [.butcher], scale: 1)
        #expect(a == b)
        #expect(a.count == 3)
        for order in a {
            if case .hunt(let kind?, _) = order.goal { #expect(kind.zone == .meadow) }
            if case .sell(let good?, _) = order.goal { #expect(good == .steak) }
        }
    }

    @Test func dailyOrdersClaimOnce() {
        var g = GameState()
        g.roll(day: 10)
        let orders = g.orders(day: 10)
        let order = orders[0]
        guard case .hunt(let kind?, let n) = order.goal else { Issue.record("first order hunts"); return }
        for _ in 0..<n { _ = g.hunted(kind) }
        let first = g.claim(order)
        let again = g.claim(order)
        #expect(first && !again)
        g.roll(day: 11)
        #expect(g.today.huntedTotal == 0)
    }

    @Test func dailyGiftStreak() {
        var g = GameState()
        let first = g.claimDailyReward(day: 100)
        let same = g.claimDailyReward(day: 100)
        _ = g.claimDailyReward(day: 101)
        #expect(first != nil && same == nil)
        #expect(g.rewardStreak == 2)
    }

    @Test func gearPricesGrow() {
        for gear in Gear.allCases {
            let costs = (0..<gear.maxLevel).compactMap { gear.cost(from: $0) }
            #expect(costs.count == gear.maxLevel)
            #expect(costs == costs.sorted())
            #expect(gear.cost(from: gear.maxLevel) == nil)
        }
        let damage = Weapon.allCases.map(\.damage)
        #expect(damage == damage.sorted())
    }

    @Test func mapBlocksClosedZonesAndTheRiver() {
        #expect(Map.walkable(Map.spawn, open: [.meadow]))
        #expect(!Map.walkable(Zone.forest.center, open: [.meadow]))
        #expect(Map.walkable(Zone.forest.center, open: [.meadow, .forest]))
        let water = MapPoint(6, Map.riverY(x: 6))
        #expect(!Map.walkable(water, open: Set(Zone.allCases)))
        let bridge = MapPoint(0, Map.riverY(x: 0))
        #expect(Map.walkable(bridge, open: Set(Zone.allCases)))
    }

    @Test func moneyText() {
        #expect(Money.short(950) == "950")
        #expect(Money.short(1_234) == "1.234")
        #expect(Money.short(12_400) == "12,4 mil")
        #expect(Money.short(3_100_000) == "3,1 M")
    }
}

@Suite("Modelos 3D")
struct RigTests {
    private func file(_ name: String, _ ext: String) throws -> RigFile {
        let url = try #require(Bundle.main.url(forResource: name, withExtension: ext))
        return try RigFile(data: Data(contentsOf: url))
    }

    @Test func everyModelLoadsAndAnimates() throws {
        let male = try file("HumanMale", "anim")
        let female = try file("HumanFemale", "anim")
        for clip in ["Idle", "Walk", "Run", "Run_Shoot", "Idle_Gun_Pointing", "Idle_Gun_Shoot", "Interact", "Wave", "HitRecieve", "Death"] {
            #expect(male.clip(named: clip) != nil, "\(clip)")
            #expect(female.clip(named: clip) != nil, "\(clip)")
        }
        let people = ["Man_Adventurer", "Man_Farmer", "Man_Casual_2", "Man_Casual_Hoodie", "Man_Suit", "Man_Beach", "Man_Punk", "Man_Worker",
                      "Woman_Adventurer", "Woman_Casual", "Woman_Formal", "Woman_Suit", "Woman_Punk", "Woman_Worker"]
        for name in people {
            let rig = try file(name, "rig")
            #expect(rig.height > 1.7 && rig.height < 2.1, "\(name)")
            #expect(rig.header.attachments?.count == 3)
            let animator = RigAnimator(model: rig, animations: name.hasPrefix("Man") ? male : female)
            #expect(animator.play("Walk"))
            animator.update(0.3)
            #expect(animator.pose.r.count == rig.header.joints.count * 4)
        }
        for name in ["Fox", "Deer", "Stag", "Wolf", "Bull", "Alpaca", "ShibaInu"] {
            let rig = try file("Animal_\(name)", "rig")
            let animator = RigAnimator(model: rig)
            for clip in ["Idle", "Walk", "Gallop", "Eating", "Death", "Idle_HitReact1"] {
                #expect(animator.play(clip), "\(name) \(clip)")
            }
            #expect(animator.play("Attack", "Attack_Headbutt"))
        }
    }

    /// The textured people (Universal Base Characters + outfits) and the animation library they share.
    @Test func texturedPeopleLoadAndAnimate() throws {
        let anims = try file("People", "anim")
        for clip in ["Idle", "Walk", "Run", "Run_Shoot", "Idle_Gun_Pointing", "Idle_Gun_Shoot", "Interact", "Wave", "HitRecieve", "Death"] {
            #expect(anims.clip(named: clip) != nil, "\(clip)")
        }
        for name in ["Person_Hunter_M", "Person_Hunter_M_Beard", "Person_Hunter_F", "Person_Helper_M", "Person_Helper_F",
                     "Person_Peasant_M1", "Person_Peasant_M2", "Person_Peasant_F1", "Person_Peasant_F2"] {
            let rig = try file(name, "rig")
            #expect(rig.height > 1.7 && rig.height < 2.0, "\(name)")
            #expect(rig.header.attachments?.map(\.name) == ["gun", "back", "head"], "\(name)")
            #expect(rig.header.uvs != nil, "\(name)")
            for material in rig.header.materials ?? [] {
                if let texture = material.texture {
                    #expect(Bundle.main.url(forResource: (texture as NSString).deletingPathExtension, withExtension: "jpg") != nil, "\(texture)")
                }
            }
            let animator = RigAnimator(model: rig, animations: anims)
            #expect(animator.play("Walk"))
            animator.update(0.4)
            #expect(animator.pose.r.count == rig.header.joints.count * 4)
        }
    }

    /// Houses, trees and ground cover from the village and nature kits: they load and every texture they use is bundled.
    @Test func worldModelsHaveTheirTextures() throws {
        let names = ["House_Cottage", "House_Brick", "House_Tall", "House_Long", "House_Shop", "House_Office", "Prop_Wagon", "Prop_Crate",
                     "Plant_CommonTree_1", "Plant_CommonTree_5", "Plant_Pine_1", "Plant_DeadTree_1", "Plant_TwistedTree_1",
                     "Flora_GrassShort", "Flora_Flowers3", "Flora_Fern", "Flora_BushFlowers", "Flora_Rock1", "Flora_Mushroom"]
        for name in names {
            let rig = try file(name, "rig")
            #expect(rig.header.kind == "static", "\(name)")
            #expect(rig.height > 0, "\(name)")
            for material in rig.header.materials ?? [] {
                for texture in [material.texture, material.normal].compactMap({ $0 }) {
                    let base = (texture as NSString).deletingPathExtension, ext = (texture as NSString).pathExtension
                    #expect(Bundle.main.url(forResource: base, withExtension: ext) != nil, "\(name): \(texture)")
                }
            }
        }
    }

    @Test func oneShotsFinishAndPosesStayNormalised() throws {
        let rig = try file("Animal_Deer", "rig")
        let animator = RigAnimator(model: rig)
        animator.play("Death", loop: false)
        for _ in 0..<200 { animator.update(1 / 30) }
        #expect(animator.finished)
        animator.play("Walk", fade: 0.3)
        animator.update(0.1)
        for j in 0..<rig.header.joints.count {
            let q = animator.pose.r[(j * 4)..<(j * 4 + 4)]
            let length = q.reduce(Float(0)) { $0 + $1 * $1 }
            #expect(abs(length - 1) < 0.001)
        }
    }
}

@Suite("Sorpresas")
struct FunTests {
    @Test func streaksChainWithinTheWindowAndReset() {
        var s = Streak()
        #expect(s.kill() == 1)
        s.tick(2)
        #expect(s.kill() == 2)
        s.tick(Streak.window + 0.1)
        #expect(s.count == 0)
        #expect(s.kill() == 1)
        #expect(Streak.bonus(1, zone: .meadow) == 0)
        #expect(Streak.bonus(3, zone: .forest) > Streak.bonus(2, zone: .forest))
        #expect(Streak.bonus(3, zone: .snow) > Streak.bonus(3, zone: .meadow))
        #expect(Streak.title(2) == "¡Doble!")
        #expect(!Streak.title(10).isEmpty)
    }

    @Test func luckIsRareAndBossesAreNeverGolden() {
        #expect(Luck.isGolden(0.01, .deer))
        #expect(!Luck.isGolden(0.5, .deer))
        #expect(!Luck.isGolden(0.0, .giantWolf))
        #expect(Luck.isCritical(0.05))
        #expect(!Luck.isCritical(0.9))
        #expect(Luck.chestCoins(zone: .snow, roll: 0) > Luck.chestCoins(zone: .meadow, roll: 1) / 3)
        #expect(Luck.chestCoins(zone: .forest, roll: 1) > Luck.chestCoins(zone: .forest, roll: 0))
        #expect(Luck.chestDelay(0) >= 50 && Luck.chestDelay(1) <= 110)
    }

    @Test func rushHourStartsEndsAndMakesCustomersPayMore() {
        var rush = RushHour()
        var changes: [RushHour.Change] = []
        for _ in 0..<2_000 {
            let c = rush.tick(0.1)
            if c != .none { changes.append(c) }
        }
        #expect(changes.first == .started)
        #expect(changes.contains(.ended))
        // Same customer, same price: with the rush they pay half as much again.
        var calm = Station(kind: .butcher)
        calm.open = true
        calm.output = 10
        var busy = calm
        var rng1 = SplitMix(seed: 4), rng2 = SplitMix(seed: 4)
        var id1 = 0, id2 = 0
        var e1: [BusinessEvent] = [], e2: [BusinessEvent] = []
        for _ in 0..<600 {
            calm.tick(0.1, attended: true, nextID: &id1, rng: &rng1, events: &e1)
            busy.tick(0.1, attended: true, nextID: &id2, rng: &rng2, events: &e2, rush: true)
        }
        let paid1 = e1.compactMap { if case .paid(_, _, let c, _) = $0 { c } else { nil } }.reduce(0, +)
        let paid2 = e2.compactMap { if case .paid(_, _, let c, _) = $0 { c } else { nil } }.reduce(0, +)
        #expect(paid2 > paid1)
    }
}


@Suite("Tienda")
struct ShopTests {
    @Test func packsAreDistinctAndGetBetter() {
        let packs = CoinPack.all
        #expect(Set(packs.map(\.id)).count == packs.count)
        #expect(Set(packs.map(\.name)).count == packs.count)
        #expect(packs.allSatisfy { $0.id.hasPrefix("coto.coins.") })
        for (a, b) in zip(packs, packs.dropFirst()) {
            #expect(b.baseCoins > a.baseCoins)
            #expect(b.bonus >= a.bonus)
        }
        #expect(CoinPack.pack(id: "coto.coins.cart")?.badge == "Más popular")
    }

    @Test func packsGrowWithProgressAndStayRound() {
        let pack = CoinPack.all[0]
        #expect(pack.coins(tier: 0) == 500)
        #expect(pack.coins(tier: 5) > pack.coins(tier: 2))
        #expect(pack.coins(tier: 99) == pack.coins(tier: 5))
        for p in CoinPack.all { #expect(p.coins(tier: 3) % 50 == 0) }
    }

    @Test func grantingAddsCoinsButNotEarnings() {
        var g = GameState()
        let before = g.counters.earned
        let got = g.grant(CoinPack.all[2])
        #expect(got == 3_000)
        #expect(g.coins == 3_000)
        #expect(g.counters.earned == before)
    }

    @Test func purchasesAreOffForNow() {
        #expect(Shop.purchasesEnabled == false)
    }
}
