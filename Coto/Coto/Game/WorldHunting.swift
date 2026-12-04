import SceneKit
import simd
import SpriteKit
import UIKit

/// Animals, shooting, the dog, fishing and the pieces that fly onto the back.
@MainActor
extension World3D {
    // MARK: Population

    /// Keeps every open zone stocked: one animal per slot, plus its legend.
    func populate(_ zone: Zone, initial: Bool) {
        for (slot, kind) in zone.animals.enumerated() where !LaunchOptions.isUITesting || slot < 3 {
            guard !animals.contains(where: { $0.zone == zone && $0.slot == slot && !$0.kind.isBoss }) else { continue }
            spawn(kind, in: zone, slot: slot, appear: !initial)
        }
        if let boss = zone.boss, !animals.contains(where: { $0.kind == boss }), bossRespawn[boss] == nil {
            spawnBoss(boss, in: zone)
        }
    }

    func randomSpot(in zone: Zone) -> MapPoint {
        for _ in 0..<30 {
            let p = MapPoint(rng.r(-Map.halfWidth + 1.4, Map.halfWidth - 1.4), rng.r(zone.south + 1.6, zone.north - 1.4))
            if walkable(p) && p.distance(to: heroPos) > 4.5 { return p }
        }
        return MapPoint(rng.r(-6, 6), zone.center.y)
    }

    private func spawn(_ kind: AnimalKind, in zone: Zone, slot: Int, appear: Bool) {
        // Now and then one is golden (never in the UI tests, which need the same world every time).
        let golden = appear && !LaunchOptions.isUITesting && Luck.isGolden(rng.unit(), kind)
        let a = Animal(kind: kind, zone: zone, at: randomSpot(in: zone), slot: slot, golden: golden)
        if golden {
            let aura = SCNNode()
            aura.addParticleSystem(Particles.sparkles())
            aura.position = v3(0, 0.5, 0)
            a.rig.node.addChildNode(aura)
            model.toast("¡\(kind.name) dorado en \(zone.name)!", "sparkles", tint: Palette.gold)
        }
        a.rig.heading = Float(rng.r(-3, 3))
        a.rig.node.position = pos3(a.pos)
        root.addChildNode(a.rig.node)
        overlay.addChild(a.barBack)
        animals.append(a)
        if appear {
            a.rig.node.scale = v3(0.01, 0.01, 0.01)
            a.rig.node.runAction(.scale(to: 1, duration: 0.4))
        }
    }

    private func spawnBoss(_ kind: AnimalKind, in zone: Zone) {
        let lair = MapPoint(0, zone.north - 2.6)
        let a = Animal(kind: kind, zone: zone, at: lair, slot: 99)
        a.rig.node.position = pos3(lair)
        root.addChildNode(a.rig.node)
        animals.append(a)
        let aura = SCNNode()
        aura.addParticleSystem(Particles.sparkles())
        aura.position = v3(0, 0.6, 0)
        a.rig.node.addChildNode(aura)
    }

    // MARK: Behaviour

    func updateAnimals(_ dt: Double) {
        let playing = model.started
        var i = 0
        while i < animals.count {
            let a = animals[i]
            if !a.alive {
                a.deadFor += dt
                a.rig.update(dt: dt, speed: 0)
                if a.deadFor > 1.0 { a.rig.node.opacity = CGFloat(max(0, 1 - (a.deadFor - 1.0) / 0.6)) }
                if a.deadFor > 1.6 {
                    a.rig.recycle(as: a.kind)
                    a.barBack.removeFromParent()
                    animals.remove(at: i)
                    if a.kind.isBoss {
                        bossRespawn[a.kind] = time + 240
                    } else {
                        respawns.append((a.zone, a.slot, time + Double.random(in: 6...11)))
                    }
                    continue
                }
                i += 1
                continue
            }
            let near = a.pos.distance(to: heroPos)
            // Far away animals only stand there (the camera does not see them).
            guard near < 16 || a.kind.isBoss && near < 22 else { i += 1; continue }
            a.rig.far = near > 7.5
            a.rig.offscreen = !inView(a.pos, height: a.kind.isBoss ? 2.5 : 1.2)
            think(a, dt, playing: playing, distance: near)
            i += 1
        }
        // Respawns.
        if !respawns.isEmpty {
            let due = respawns.filter { $0.at <= time }
            respawns.removeAll { $0.at <= time }
            for r in due where state.zones.contains(r.zone) && (!LaunchOptions.isUITesting || r.slot < 3) {
                spawn(r.zone.animals[r.slot], in: r.zone, slot: r.slot, appear: true)
            }
        }
        for (boss, at) in bossRespawn where at <= time {
            bossRespawn[boss] = nil
            if state.zones.contains(boss.zone) { spawnBoss(boss, in: boss.zone) }
        }
    }

    private func clampToZone(_ p: MapPoint, _ zone: Zone) -> MapPoint {
        MapPoint(min(max(p.x, -Map.halfWidth + 0.8), Map.halfWidth - 0.8), min(max(p.y, zone.south + 0.7), zone.north - 0.6))
    }

    private func think(_ a: Animal, _ dt: Double, playing: Bool, distance near: Double) {
        let kind = a.kind
        var goal = a.pos
        var speed = 0.0
        a.timer -= dt
        a.attackTimer = max(0, a.attackTimer - dt)
        a.angryFor = max(0, a.angryFor - dt)
        let heroIn = playing && Map.zone(at: heroPos) == a.zone
        let sight = (kind.isBoss ? 6.5 : 4.4) + Double(night) * 1.8
        let hostile = heroIn && (kind.aggressive || a.angryFor > 0) && near < sight
        let reach = 0.45 + kind.size * 0.35

        switch a.mode {
        case .telegraph:
            // The legend paws the ground before charging.
            a.rig.heading = World3D.heading(from: a.pos, to: heroPos)
            if a.timer <= 0 {
                a.mode = .dash
                a.timer = 0.9
                let d = SIMD2(heroPos.x - a.pos.x, heroPos.y - a.pos.y)
                a.dashDir = d / max(0.01, simd_length(d))
                Sound.shared.play(.roar, volume: 0.7)
            }
        case .dash:
            goal = MapPoint(a.pos.x + a.dashDir.x, a.pos.y + a.dashDir.y)
            speed = kind.speed * 2.6
            if near < reach + 0.3 && a.attackTimer <= 0 {
                a.attackTimer = 1
                a.rig.strike()
                hurt(kind.damage * 2, from: a.pos)
            }
            if a.timer <= 0 { a.mode = .chase; a.timer = 4.5 }
        default:
            if hostile {
                a.mode = .chase
                goal = heroPos
                speed = kind.speed * (kind.isBoss ? 0.75 : 0.85)
                if near < reach {
                    speed = 0
                    a.rig.heading = World3D.heading(from: a.pos, to: heroPos)
                    if a.attackTimer <= 0 {
                        a.attackTimer = kind.isBoss ? 1.1 : 1.3
                        a.rig.strike()
                        after(0.15) { [weak self, weak a] in
                            guard let self, let a, a.alive, a.pos.distance(to: self.heroPos) < reach + 0.4 else { return }
                            self.hurt(kind.damage, from: a.pos)
                        }
                    }
                }
                if kind.isBoss && a.timer <= 0 && near > 2 && near < 6 {
                    a.mode = .telegraph
                    a.timer = 0.8
                    a.rig.strike()
                }
                if kind.isBoss && a.timer <= -6 { a.timer = 3 }
            } else if heroIn && !kind.aggressive && !kind.defends && near < 3.1 || a.mode == .flee && a.timer > 0 {
                if a.mode != .flee {
                    a.mode = .flee
                    a.timer = 2.2
                }
                let d = SIMD2(a.pos.x - heroPos.x, a.pos.y - heroPos.y)
                let n = d / max(0.01, simd_length(d))
                goal = MapPoint(a.pos.x + n.x * 2, a.pos.y + n.y * 2)
                speed = kind.speed * 0.8
            } else {
                if a.mode != .wander { a.mode = .wander; a.timer = 1 }
                if a.timer <= 0 {
                    a.timer = rng.r(3, 7)
                    let r = rng.r(0.5, 2.8), ang = rng.r(0, 2 * .pi)
                    a.target = clampToZone(MapPoint(a.home.x + cos(ang) * r, a.home.y + sin(ang) * r), a.zone)
                    a.rig.grazing = rng.chance(0.5)
                }
                if a.pos.distance(to: a.target) > 0.15 && a.timer < 5 {
                    goal = a.target
                    speed = kind.speed * 0.28
                }
            }
        }
        if a.heldByDog { speed = min(speed, 0.2) }
        // Move, sliding along obstacles and never leaving the zone.
        let d = SIMD2(goal.x - a.pos.x, goal.y - a.pos.y)
        let l = simd_length(d)
        if speed > 0 && l > 0.05 {
            let step = d / l * min(l, speed * dt)
            var next = clampToZone(MapPoint(a.pos.x + step.x, a.pos.y + step.y), a.zone)
            if !Map.walkable(next, open: state.zones) { next = a.pos; if a.mode == .wander { a.timer = 0 } }
            a.pos = next
            if a.mode != .telegraph { a.rig.heading = Float(atan2(step.x, -step.y)) }
        }
        a.speedNow += ((speed > 0 && l > 0.05 ? min(1, speed / kind.speed) : 0) - a.speedNow) * min(1, dt * 8)
        a.rig.update(dt: dt, speed: a.speedNow)
        a.rig.node.position = pos3(a.pos)
    }

    // MARK: Shooting

    func updateHunting(_ dt: Double) {
        shootTimer = max(0, shootTimer - dt)
        aimHold = max(0, aimHold - dt)
        let weapon = state.weapon
        guard Map.zone(at: heroPos) != nil else {
            hero.aiming = false
            return
        }
        var best: Animal?
        var bestD = weapon.range
        for a in animals where a.alive {
            let d = a.pos.distance(to: heroPos)
            if d < bestD { best = a; bestD = d }
        }
        hero.aiming = best != nil || aimHold > 0
        guard let target = best else { return }
        hero.heading = World3D.heading(from: heroPos, to: target.pos)
        aimHold = 0.5
        guard shootTimer <= 0 else { return }
        shootTimer = weapon.interval
        hero.fire()
        let forward = SIMD2(target.pos.x - heroPos.x, target.pos.y - heroPos.y) / max(0.01, bestD)
        let muzzle = pos3(MapPoint(heroPos.x + forward.x * 0.45, heroPos.y + forward.y * 0.45), lift: 0.62)
        if weapon.usesArrows {
            Sound.shared.play(.bow, volume: 0.8)
        } else {
            Sound.shared.play(weapon == .shotgun ? .shotgun : .rifle, volume: 0.55)
            let flash = Particles.muzzle()
            flash.emittingDirection = SCNVector3(Float(forward.x), 0, Float(-forward.y))
            effect(flash, at: muzzle)
        }
        // Now and then a critical shot: more than double damage and a big yellow number.
        let crit = Luck.isCritical(rng.unit())
        let power = weapon.damage * (crit ? Luck.criticalMultiplier : 1)
        if weapon.spread {
            // Pellets: every animal in a cone in front.
            for a in animals where a.alive {
                let d = a.pos.distance(to: heroPos)
                guard d < weapon.range else { continue }
                let dir = SIMD2(a.pos.x - heroPos.x, a.pos.y - heroPos.y) / max(0.01, d)
                guard simd_dot(dir, forward) > 0.9 else { continue }
                shoot(at: a, from: muzzle, damage: power * (a === target ? 1 : 0.6), weapon: weapon, crit: crit && a === target)
            }
        } else {
            shoot(at: target, from: muzzle, damage: power, weapon: weapon, crit: crit)
        }
    }

    static let tracer: SCNGeometry = {
        let g = capsule(0.012, 0.22, 6)
        g.materials = [Look.material(0xFFE6A0, roughness: 0.2, emission: 0xFFC860)]
        return g
    }()

    private func shoot(at a: Animal, from muzzle: SCNVector3, damage: Double, weapon: Weapon, crit: Bool = false) {
        let node: SCNNode
        if weapon.usesArrows {
            node = Props.arrow()
        } else {
            // One shared tracer geometry for every bullet (no new mesh to upload on each shot).
            node = SCNNode(geometry: Self.tracer)
        }
        let dist = Double(simd_length(SIMD3(a.rig.node.position.x - muzzle.x, 0, a.rig.node.position.z - muzzle.z)))
        let speed = weapon.usesArrows ? 15.0 : 42.0
        let start = muzzle
        let dir = SIMD3<Float>(a.rig.node.position.x - muzzle.x, 0, a.rig.node.position.z - muzzle.z)
        node.eulerAngles.y = atan2(dir.x, dir.z)
        if !weapon.usesArrows { node.eulerAngles.x = .pi / 2 }
        fly(node, from: start, to: { [weak a, weak self] in
            guard let a, let self else { return start }
            return self.pos3(a.pos, lift: Float(a.kind.size) * 0.3 + 0.12)
        }, duration: max(0.05, dist / speed), arc: weapon.usesArrows ? 0.15 : 0, spin: false) { [weak self, weak a] in
            guard let self, let a, a.alive else { return }
            self.damage(a, damage, crit: crit)
        }
    }

    func damage(_ a: Animal, _ amount: Double, byDog: Bool = false, crit: Bool = false) {
        guard a.alive else { return }
        a.health -= amount
        a.rig.hit()
        if a.kind.defends { a.angryFor = 8 }
        if !a.kind.aggressive && !a.kind.defends && !byDog { a.mode = .flee; a.timer = 2.5 }
        let at = pos3(a.pos, lift: Float(a.kind.size) * 0.45 + 0.1)
        burst(at: at, color: UIColor(hex: a.rig.fur), count: 8, speed: 1.2, size: 0.04)
        if crit {
            floating("¡CRÍTICO! -\(Int(amount))", at: at, color: UIColor(hex: 0xFFD24A), size: 21, life: 0.9)
            shake = max(shake, 0.12)
        } else if !byDog {
            floating("-\(Int(amount))", at: at, color: .white, size: a.kind.isBoss ? 18 : 14, life: 0.6)
        }
        if !a.kind.isBoss {
            a.barBack.alpha = 1
            a.barFill.xScale = CGFloat(max(0, a.health / a.kind.health))
        }
        if a.health <= 0 { kill(a) }
    }

    private func kill(_ a: Animal) {
        a.mode = .dead
        a.rig.dead = true
        a.barBack.alpha = 0
        var drops = state.hunted(a.kind)
        Sound.shared.play(.pop)
        model.hapticsTick += 1
        if a.golden {
            for (g, n) in drops { drops[g] = n * Luck.goldenDrops }
            let coins = Luck.goldenBounty(zone: a.zone)
            state.earn(coins)
            model.coinTick += 1
            floating("¡Dorado! +\(Money.short(coins))", at: pos3(a.pos, lift: 1.2), color: UIColor(hex: 0xFFD24A), size: 22, life: 1.4)
            effect(Particles.reused("confetti", Particles.confetti), at: pos3(a.pos, lift: 0.8))
            Sound.shared.play(.unlock, volume: 0.8)
        }
        // Kill streak: kills chained within a few seconds pay extra, more and more.
        let chain = streak.kill()
        let bonus = Streak.bonus(chain, zone: a.zone)
        if bonus > 0 {
            state.earn(bonus)
            model.coinTick += 1
            floating("\(Streak.title(chain)) +\(Money.short(bonus))", at: pos3(heroPos, lift: 1.5), color: UIColor(hex: 0xFF9A3A),
                     size: CGFloat(min(26, 16 + chain * 2)), life: 1.2)
            Sound.shared.play(.coin, volume: 0.6)
        }
        if a.kind.isBoss {
            model.celebrate("¡\(a.kind.name) derrotado!", "+\(Money.short(a.kind.bounty)) monedas y un montón de carne y pieles.", "crown.fill", tint: Palette.gold)
            effect(Particles.reused("confetti", Particles.confetti), at: pos3(a.pos, lift: 1))
            Sound.shared.play(.unlock)
        }
        // Pieces fly onto the back one after the other; what does not fit stays on the ground.
        let pieces = drops.sorted { $0.key.rawValue > $1.key.rawValue }.flatMap { Array(repeating: $0.key, count: $0.value) }
        let room = max(0, state.capacity - state.carried - inFlightToBack)
        let from = pos3(a.pos, lift: 0.3)
        for (k, g) in pieces.enumerated() {
            if k < room {
                sendToBack(g, from: from, delay: 0.25 + Double(k) * 0.07)
            } else {
                drop(g, near: a.pos)
            }
        }
        if pieces.count > room { warnFull() }
        markProgress()
    }

    /// One piece flies from a point of the world to the top of the pile.
    func sendToBack(_ g: Good, from: SCNVector3, delay: Double) {
        inFlightToBack += 1
        let slot = inFlightToBack
        fly(Props.good(g), from: from, to: { [weak self] in self?.stackTop(slot - 1) ?? from }, duration: 0.42, delay: delay, arc: 1.0) { [weak self] in
            guard let self else { return }
            self.inFlightToBack -= 1
            if self.state.pick(g) == 1 {
                self.refreshStack()
                Sound.shared.play(.pop, volume: 0.35)
            } else {
                self.drop(g, near: self.heroPos)
            }
            self.syncHUD()
        }
    }

    func drop(_ g: Good, near p: MapPoint) {
        let spot = MapPoint(p.x + rng.r(-0.5, 0.5), p.y + rng.r(-0.5, 0.5))
        let node = Props.good(g)
        node.position = pos3(spot, lift: 0.02)
        node.eulerAngles.y = Float(rng.r(0, 6))
        let glow = SCNNode()
        glow.addParticleSystem(Particles.sparkles())
        glow.scale = v3(0.4, 0.4, 0.4)
        node.addChildNode(glow)
        root.addChildNode(node)
        loose.append(Loose(good: g, node: node, pos: spot))
    }

    private func warnFull() {
        if model.activity != .full {
            model.toast("¡Mochila llena! Lleva la carga al pueblo", "backpack.fill", tint: Palette.gold)
        }
    }

    func updateLoose(_ dt: Double) {
        guard !loose.isEmpty else { return }
        for i in loose.indices.reversed() {
            loose[i].age += dt
            let l = loose[i]
            l.node.position.y = pos3(l.pos).y + 0.03 + Float(sin(time * 3 + Double(i))) * 0.02
            if l.age > 90 {
                l.node.removeFromParentNode()
                loose.remove(at: i)
            } else if l.pos.distance(to: heroPos) < 0.9 && state.carried + inFlightToBack < state.capacity {
                loose.remove(at: i)
                let from = l.node.position
                l.node.removeFromParentNode()
                sendToBack(l.good, from: from, delay: 0)
            }
        }
    }

    // MARK: Dog

    func refreshDog() {
        let level = state.level(.dog)
        if level == 0 {
            dog?.node.removeFromParentNode()
            dog = nil
            return
        }
        guard dog == nil else { return }
        let d = BeastRig.dog()
        dogPos = MapPoint(heroPos.x + 0.8, heroPos.y - 0.6)
        d.node.position = pos3(dogPos)
        root.addChildNode(d.node)
        // Collar.
        dog = d
    }

    func updateDog(_ dt: Double) {
        guard let dog else { return }
        dogBite = max(0, dogBite - dt)
        if let t = dogTarget, !t.alive || t.pos.distance(to: heroPos) > 8 {
            t.heldByDog = false
            dogTarget = nil
        }
        dogLook -= dt
        if dogTarget == nil, dogLook <= 0, Map.zone(at: heroPos) != nil {
            dogLook = 0.25  // looks around four times a second, not every frame
            dogTarget = animals.filter { $0.alive && !$0.kind.isBoss && $0.pos.distance(to: heroPos) < 6.5 }
                .min { $0.pos.distance(to: dogPos) < $1.pos.distance(to: dogPos) }
        }
        var goal: MapPoint
        var speed: Double
        if let t = dogTarget {
            goal = t.pos
            speed = state.speed * 1.45
            let d = t.pos.distance(to: dogPos)
            t.heldByDog = d < 0.7 + t.kind.size * 0.3
            if t.heldByDog {
                speed = 0
                dog.heading = World3D.heading(from: dogPos, to: t.pos)
                if dogBite <= 0 {
                    dogBite = 0.5
                    dog.strike()
                    damage(t, Stats.dogDamage(level: state.level(.dog)) * 0.5, byDog: true)
                }
            }
        } else {
            // Trot beside the hunter.
            let side = MapPoint(heroPos.x + 0.75, heroPos.y - 0.45)
            goal = side
            speed = dogPos.distance(to: side) > 0.35 ? state.speed * (dogPos.distance(to: side) > 2 ? 1.4 : 1.0) : 0
        }
        let d = SIMD2(goal.x - dogPos.x, goal.y - dogPos.y)
        let l = simd_length(d)
        var moving = 0.0
        if speed > 0 && l > 0.1 {
            let step = d / l * min(l, speed * dt)
            let next = MapPoint(dogPos.x + step.x, dogPos.y + step.y)
            if Map.walkable(next, open: state.zones) || dogPos.distance(to: heroPos) > 3 { dogPos = next }
            dog.heading = Float(atan2(step.x, -step.y))
            moving = min(1, speed / (state.speed * 1.45))
        }
        if dogPos.distance(to: heroPos) > 12 { dogPos = MapPoint(heroPos.x + 0.8, heroPos.y - 0.6) }
        dog.update(dt: dt, speed: moving)
        dog.node.position = pos3(dogPos)
    }

    // MARK: Fishing

    func updateFishing(_ dt: Double) {
        let pier = Map.piers.first { $0.distance(to: heroPos) < 1.0 }
        let fishing = pier != nil && heroSpeed < 0.15
        if fishing {
            if hero.item != .rod { hero.hold(.rod) }
            hero.fishing = true
            hero.heading = .pi
            let spot = MapPoint(pier!.x + 0.2, pier!.y + 2.0)
            bobber.isHidden = false
            bobber.position = SCNVector3(Float(spot.x), Ground.waterLevel + 0.02 + Float(sin(time * 3)) * 0.015, Float(-spot.y))
            setActivity(.fishing)
            fishTimer -= dt
            if fishTimer <= 0 {
                fishTimer = rng.r(1.8, 3.2)
                if state.carried + inFlightToBack < state.capacity {
                    effect(Particles.reused("splash", Particles.splash), at: bobber.position)
                    Sound.shared.play(.splash, volume: 0.6)
                    state.counters.fished += 1
                    state.today.fished += 1
                    sendToBack(.fish, from: bobber.position, delay: 0)
                    hero.strike()
                    markProgress()
                } else {
                    warnFull()
                }
            }
        } else {
            if hero.item == .rod { hero.hold(.weapon(state.weapon)) }
            hero.fishing = false
            bobber.isHidden = true
        }
    }

    /// The first thing reported this frame wins (fishing, then the counter, pads and truck).
    func setActivity(_ a: Activity?) {
        if pendingActivity == nil, let a { pendingActivity = a }
    }

    func markProgress() { progressDirty = true }
}
