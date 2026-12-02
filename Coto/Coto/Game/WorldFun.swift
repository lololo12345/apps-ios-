import SceneKit
import UIKit

/// The surprises of a session: streak timer, the town's rush hour and the treasure chests that appear in the zones.
@MainActor
extension World3D {
    func updateFun(_ dt: Double) {
        streak.tick(dt)
        // Rush hour (only once the town has more than one business: there must be someone to serve).
        if state.openStations.count >= 2 && !LaunchOptions.isUITesting {
            switch rush.tick(dt) {
            case .started:
                model.toast("¡Hora punta! Llegan más clientes y pagan +50 %", "person.3.fill", tint: Palette.gold)
                Sound.shared.play(.upgrade, volume: 0.6)
            case .ended:
                model.toast("Se acabó la hora punta", "clock", tint: Palette.accent)
            case .none:
                break
            }
        }
        updateChests(dt)
    }

    private func updateChests(_ dt: Double) {
        guard !LaunchOptions.isUITesting else { return }
        chestTimer -= dt
        if chestTimer <= 0 {
            chestTimer = Luck.chestDelay(rng.unit())
            let open = Zone.allCases.filter { state.zones.contains($0) }
            if chests.count < 2, let zone = open.randomElement() {
                spawnChest(in: zone)
            }
        }
        // Bob and turn, and open when the hunter walks over one.
        for (i, c) in chests.enumerated().reversed() {
            c.node.position.y = height(c.pos) + 0.05 + Float(sin(time * 3 + Double(i))) * 0.04
            c.node.eulerAngles.y += Float(dt) * 0.8
            if c.pos.distance(to: heroPos) < 0.75 {
                openChest(at: i)
            }
        }
    }

    private func spawnChest(in zone: Zone) {
        let spot = randomSpot(in: zone)
        let node = SCNNode()
        let chest = Props.kit("Chest_Wood")
        chest.scale = v3(1.9, 1.9, 1.9)
        node.addChildNode(chest)
        let glow = SCNNode()
        glow.addParticleSystem(Particles.sparkles())
        glow.position = v3(0, 0.35, 0)
        node.addChildNode(glow)
        let ring = SCNNode()
        ring.addParticleSystem(Particles.glowRing())
        ring.eulerAngles.x = .pi / 2
        ring.position = v3(0, 0.03, 0)
        node.addChildNode(ring)
        node.position = pos3(spot)
        node.scale = v3(0.01, 0.01, 0.01)
        node.runAction(.scale(to: 1, duration: 0.4))
        root.addChildNode(node)
        chests.append((node, spot, zone))
        model.toast("¡Un cofre del tesoro en \(zone.name)!", "shippingbox.fill", tint: Palette.gold)
    }

    private func openChest(at i: Int) {
        let c = chests.remove(at: i)
        let coins = Luck.chestCoins(zone: c.zone, roll: rng.unit())
        state.earn(coins)
        model.coinTick += 1
        model.hapticsTick += 1
        let at = pos3(c.pos, lift: 0.5)
        effect(Particles.reused("confetti", Particles.confetti), at: at)
        for k in 0..<8 {
            fly(Props.bills(), from: at, to: { [weak self] in self?.pos3(self?.heroPos ?? c.pos, lift: 0.6) ?? at },
                duration: 0.35, delay: Double(k) * 0.05, arc: 0.9) {
                Sound.shared.play(.coin, volume: 0.5)
            }
        }
        floating("¡Cofre! +\(Money.short(coins))", at: pos3(c.pos, lift: 1.2), color: UIColor(hex: 0xFFD24A), size: 22, life: 1.4)
        Sound.shared.play(.unlock, volume: 0.8)
        c.node.runAction(.sequence([.scale(to: 1.3, duration: 0.12), .scale(to: 0.01, duration: 0.2), .removeFromParentNode()]))
        markProgress()
        syncHUD()
    }
}
