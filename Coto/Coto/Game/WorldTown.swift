import SceneKit
import simd
import SpriteKit
import UIKit

/// The town and the zones: businesses, customers, pads, the truck and the hired hunters.
@MainActor
extension World3D {
    // MARK: Building the town

    func addProp(_ node: SCNNode, at p: MapPoint, turn: Float = 0, to parent: SCNNode? = nil) {
        node.position = pos3(p)
        node.eulerAngles.y = turn
        (parent ?? root).addChildNode(node)
    }

    func buildTown() {
        let decor = SCNNode()
        addProp(Props.fountain(), at: MapPoint(0, 8.4))
        obstacles.append((MapPoint(0, 8.4), 0.95))
        let water = SCNNode()
        water.addParticleSystem(Particles.splash().then { $0.loops = true; $0.emissionDuration = 1; $0.birthRate = 30; $0.particleVelocity = 1.1 })
        water.position = pos3(MapPoint(0, 8.4), lift: 1.05)
        root.addChildNode(water)
        addProp(Props.villageShop(gunShop: true), at: MapPoint(-10.7, 10.6))
        addProp(Props.villageShop(gunShop: false), at: MapPoint(10.7, 10.6), turn: .pi)
        obstacles.append((MapPoint(-10.6, 10.6), 1.25))
        obstacles.append((MapPoint(10.6, 10.6), 1.25))
        // Lamps that light up at night.
        for p in [MapPoint(-4.8, 2.0), MapPoint(4.8, 2.0), MapPoint(-9.6, 3.6), MapPoint(9.6, 3.6), MapPoint(-2.2, 11.4), MapPoint(2.2, 11.4)] {
            let lamp = Props.lampPost()
            addProp(lamp, at: p)
            obstacles.append((p, 0.2))
            if let light = omni(color: UIColor(hex: 0xFFC878), intensity: 0, range: 4.5) {
                let l = SCNNode()
                l.light = light
                l.position = v3(0, 1.7, 0)
                lamp.addChildNode(l)
                lamps.append(l)
            }
        }
        for (p, turn) in [(MapPoint(-1.6, 9.9), Float(0.4)), (MapPoint(1.6, 9.9), -0.4), (MapPoint(-1.4, 7.0), 2.6), (MapPoint(1.4, 7.0), -2.6)] {
            addProp(RigModel.named("Fantasy_Bench") != nil ? Props.kit("Bench") : Props.bench(), at: p, turn: turn + .pi)
        }
        if RigModel.named("Fantasy_Stall_Cart_Empty") != nil {
            // A small market by the road, the armoury's rack and the office's table.
            let stripes: [UInt32] = [0xC0392B, 0x2E86C1, 0xE6A23C, 0x27AE60]
            // Between the businesses' columns, so the customers' way from the road to the queues stays clear.
            for (k, p) in [MapPoint(-4.8, 3.4), MapPoint(4.8, 3.4)].enumerated() {
                addProp(Props.kit("Stall_Cart_Empty", tints: ["MI_Banner": stripes[k]]), at: p, turn: k == 0 ? 0.15 : -0.15 + .pi)
                obstacles.append((p, 0.6))
            }
            for (k, p) in [MapPoint(-5.75, 3.2), MapPoint(5.75, 3.2)].enumerated() {
                addProp(Props.kit(k == 0 ? "FarmCrate_Carrot" : "FarmCrate_Apple", tints: Props.apples), at: p, turn: Float(k), to: decor)
            }
            addProp(Props.kit("WeaponStand"), at: MapPoint(-9.4, 12.3), turn: .pi / 2, to: decor)
            obstacles.append((MapPoint(-9.4, 12.3), 0.4))
            addProp(Props.kit("Table_Large"), at: MapPoint(9.3, 12.2), turn: .pi / 2, to: decor)
            let coins = Props.kit("Coin_Pile", tints: ["MI_Trim_Metal_Vertex": 0xF2C14E])
            coins.scale = v3(2, 2, 2)
            addProp(coins, at: MapPoint(9.3, 12.2))
            coins.position.y += 0.37
            obstacles.append((MapPoint(9.3, 12.2), 0.5))
            for (p, t) in [(MapPoint(8.85, 12.25), Float(0.2)), (MapPoint(9.75, 12.15), Float(2.9))] {
                addProp(Props.kit("Stool"), at: p, turn: t, to: decor)
            }
        }
        for (i, p) in [MapPoint(-4.8, 9.4), MapPoint(4.8, 9.4), MapPoint(-9.8, 1.9), MapPoint(9.8, 1.9)].enumerated() {
            addProp(Props.planter(i), at: p, to: decor)
            obstacles.append((p, 0.35))
        }
        // Crates and barrels by the businesses.
        let kitProps = RigModel.named("Fantasy_Barrel") != nil
        for (i, s) in StationKind.allCases.enumerated() {
            if kitProps {
                addProp(Props.kit(i % 2 == 0 ? "Barrel" : "Barrel_Apples", tints: Props.apples), at: MapPoint(s.spot.x - 1.85, s.spot.y + 1.6), turn: Float(i), to: decor)
                addProp(Props.kit(i % 2 == 0 ? "FarmCrate_Apple" : "Crate_Wooden", tints: Props.apples), at: MapPoint(s.spot.x + 1.85, s.spot.y + 1.9), turn: 0.3, to: decor)
                addProp(Props.kit("Bucket_Wooden_1"), at: MapPoint(s.spot.x - 1.95, s.spot.y + 2.25), turn: Float(i) * 0.7, to: decor)
            } else {
                addProp(Props.barrel(), at: MapPoint(s.spot.x - 1.85, s.spot.y + 1.6), to: decor)
                addProp(Props.crate(), at: MapPoint(s.spot.x + 1.85, s.spot.y + 1.9), turn: 0.3, to: decor)
            }
            obstacles.append((MapPoint(s.spot.x - 1.85, s.spot.y + 1.6), 0.25))
            obstacles.append((MapPoint(s.spot.x + 1.85, s.spot.y + 1.9), 0.3))
        }
        // Houses beyond the edges, trees between them.
        let west = ["Tall", "Cottage", "Brick"], east = ["Cottage", "Long", "Tall"]
        for (i, y) in [2.4, 7.4, 12.2].enumerated() {
            // Each house stays its own node (shared geometry), so SceneKit skips the ones off screen.
            addProp(Props.house(west[i]), at: MapPoint(-14.2, y), turn: .pi / 2)
            addProp(Props.house(east[i]), at: MapPoint(14.2 + (east[i] == "Long" ? 0.9 : 0), y), turn: -.pi / 2)
        }
        addProp(Props.model("Prop_Wagon", size: 1.9) ?? SCNNode(), at: MapPoint(-12.6, 5.0), turn: 0.3, to: decor)
        for (p, t) in [(MapPoint(12.5, 9.6), Float(0.4)), (MapPoint(12.9, 9.1), Float(-0.3)), (MapPoint(-12.7, 9.8), Float(0.1))] {
            addProp(Props.model("Prop_Crate", size: 0.5) ?? SCNNode(), at: p, turn: t, to: decor)
        }
        for k in 0..<10 {
            let y = Double(k) * 1.4 - 0.5
            addProp(Props.plant(Props.leafyTrees[k % 5], height: 2.6), at: MapPoint(-12.0 + rng.r(-0.3, 0.3), y), turn: Float(rng.r(0, 6)))
            addProp(Props.plant(Props.leafyTrees[(k + 2) % 5], height: 2.6), at: MapPoint(12.0 + rng.r(-0.3, 0.3), y + 0.7), turn: Float(rng.r(0, 6)))
        }
        // Beyond the road: a hedge and fields.
        for k in 0..<16 {
            let bush = Props.flora(k % 3 == 0 ? "BushFlowers" : "Bush", size: 1.0)
            bush.scale = v3(Float(rng.r(0.85, 1.15)), Float(rng.r(0.8, 1.1)), Float(rng.r(0.85, 1.15)))
            addProp(bush, at: MapPoint(-11 + Double(k) * 1.45, -0.9), turn: Float(rng.r(0, 6)), to: decor)
        }
        // Grass and flowers along the edges of the square (one patch per side).
        let eastEdge = SCNNode(), westEdge = SCNNode()
        for k in 0..<(LaunchOptions.isUITesting ? 20 : 90) {
            let side = k % 2 == 0 ? 1.0 : -1.0
            let p = MapPoint(side * rng.r(10.9, 13.0), rng.r(-0.2, 12.8))
            let pick = ["GrassShort", "WispyShort", "Flowers3", "Clover1", "GrassTall", "Flowers4"][k % 6]
            let n = Props.flora(pick, size: pick.hasPrefix("Flowers") ? 0.5 : 0.4)
            let s = Float(rng.r(0.8, 1.25))
            n.scale = v3(s, s, s)
            addProp(n, at: p, turn: Float(rng.r(0, 6)), to: side > 0 ? eastEdge : westEdge)
        }
        for edge in [eastEdge, westEdge] {
            let f = edge.flattenedClone()
            f.castsShadow = false
            root.addChildNode(f)
        }
        // Pads for the gun shop, the office and the truck.
        for (p, symbol, tint) in [(Map.armory, "scope", UInt32(0x3A6A9A)), (Map.office, "person.badge.plus", 0x3E8A4E), (Map.truckBay, "truck.box.fill", 0xC8862E)] {
            let plane = SCNPlane(width: 1.1, height: 1.1)
            plane.materials = [Look.painted(Look.padImage(symbol: symbol, tint: tint), emission: 0.6)]
            let n = SCNNode(geometry: plane)
            n.eulerAngles.x = -.pi / 2
            n.position = pos3(p, lift: 0.03)
            n.castsShadow = false
            root.addChildNode(n)
        }
        root.addChildNode(decor.flattenedClone())
    }

    // MARK: Zones

    func buildZones() {
        for zone in Zone.allCases {
            buildGate(zone)
            buildDecor(zone)
        }
        // The bridge and the piers on the river.
        let bridge = Props.bridge(length: 3.2, width: 1.5)
        bridge.eulerAngles.y = .pi / 2
        bridge.position = pos3(MapPoint(0, Map.riverY(x: 0)))
        bridge.position.y = 0.05
        root.addChildNode(bridge)
        for p in Map.piers {
            let pier = Props.pier()
            pier.position = SCNVector3(Float(p.x), 0.02, Float(-p.y - 0.3))
            root.addChildNode(pier)
        }
    }

    private func buildGate(_ zone: Zone) {
        let y = zone.south
        for x in [-6.1, 6.1] {
            addProp(Props.fence(length: 9.8), at: MapPoint(x, y))
        }
        for x in [-1.3, 1.3] { addProp(Props.gatePost(), at: MapPoint(x, y)) }
        let left = Props.gateDoor(), right = Props.gateDoor()
        left.position = pos3(MapPoint(-1.2, y))
        right.position = pos3(MapPoint(1.2, y))
        right.eulerAngles.y = .pi
        root.addChildNode(left)
        root.addChildNode(right)
        // Arch with the zone's name.
        let sign = SCNPlane(width: 1.9, height: 0.5)
        sign.materials = [Look.painted(Look.signImage(zone.name, symbol: zone.symbol, background: 0x5A3A22, border: 0xE8C87A), emission: 0.4)]
        let s = SCNNode(geometry: sign)
        s.position = pos3(MapPoint(0, y), lift: 1.75)
        root.addChildNode(s)
        let beam = SCNNode(geometry: block(2.8, 0.1, 0.12, 0.02))
        beam.geometry?.materials = [Look.material(Look.Hex.woodDark)]
        beam.position = pos3(MapPoint(0, y), lift: 1.42)
        root.addChildNode(beam)
        gates[zone] = (left, right, s)
        setGate(zone, open: state.zones.contains(zone), animated: false)
    }

    func setGate(_ zone: Zone, open: Bool, animated: Bool) {
        guard let g = gates[zone] else { return }
        let l: Float = open ? .pi / 2 + 0.25 : 0
        let r: Float = open ? .pi / 2 - 0.25 : .pi
        if animated {
            g.left.runAction(.rotateTo(x: 0, y: CGFloat(l), z: 0, duration: 0.8, usesShortestUnitArc: true))
            g.right.runAction(.rotateTo(x: 0, y: CGFloat(r), z: 0, duration: 0.8, usesShortestUnitArc: true))
        } else {
            g.left.eulerAngles.y = l
            g.right.eulerAngles.y = r
        }
    }

    private func buildDecor(_ zone: Zone) {
        // Everything of the zone hangs from one node, switched off while the camera is far (SceneKit then skips its
        // hundreds of trees, plants and rocks entirely instead of testing each one every frame).
        let holder = SCNNode()
        holder.name = "zone-\(zone.rawValue)"
        root.addChildNode(holder)
        zoneRoots[zone] = holder
        let flat = SCNNode()
        var r = SplitMix(seed: UInt64(zone.index * 1_009 + 17))
        func spot(_ minX: Double, _ maxX: Double) -> MapPoint {
            let side = r.chance(0.5) ? 1.0 : -1.0
            return MapPoint(side * r.r(minX, maxX), r.r(zone.south + 0.8, zone.north - 0.4))
        }
        func tree(_ k: Int) -> SCNNode {
            let h = Float(r.r(0.85, 1.2))
            switch zone {
            case .meadow: return r.chance(0.85) ? Props.plant(Props.leafyTrees[k % 5], height: 2.5 * h) : Props.plant(Props.pines[k % 5], height: 3.2 * h)
            case .forest: return r.chance(0.5) ? Props.plant(Props.leafyTrees[k % 5], height: 2.9 * h) : Props.plant(Props.pines[k % 5], height: 3.6 * h)
            case .river: return r.chance(0.7) ? Props.plant(Props.leafyTrees[k % 5], height: 2.6 * h) : Props.plant("Birch_1", height: 3.2 * h)
            case .savanna: return r.chance(0.75) ? Props.acacia(k) : Props.plant(k % 2 == 0 ? "DeadTree_1" : "DeadTree_2", height: 2.2 * h)
            case .mountain: return Props.plant(Props.pines[k % 5], height: 3.4 * h)
            case .snow: return r.chance(0.6) ? Props.snowPine(k) : Props.plant(k % 2 == 0 ? "DeadTree_1" : "DeadTree_2", height: 2.2 * h)
            }
        }
        // Trees along both sides, beyond where animals walk.
        let sideTrees = Int(Double(zone == .forest ? 34 : zone == .savanna ? 12 : 24) * (LaunchOptions.isUITesting ? 0.4 : 1))
        for k in 0..<sideTrees {
            let p = spot(10.6, 15)
            let t = tree(k)
            // Trees share their geometry and stay separate nodes: only the ones on screen are drawn.
            addProp(t, at: p, turn: Float(r.r(0, 6)), to: holder)
        }
        // A few trees inside (they block the way and fade when the hunter walks behind them).
        let inner = zone == .forest ? 12 : zone == .savanna ? 5 : zone == .snow || zone == .mountain ? 6 : 4
        for k in 0..<inner {
            var p = spot(2.2, 9.5)
            if zone == .river { while abs(p.y - Map.riverY(x: p.x)) < 2.4 { p = spot(2.2, 9.5) } }
            if p.y > zone.north - 3.6 && abs(p.x) < 3 { continue }
            let t = tree(k + 7)
            addProp(t, at: p, turn: Float(r.r(0, 6)), to: holder)
            obstacles.append((p, zone == .savanna ? 0.25 : 0.32))
            fadeTrees.append((t, p))
        }
        // Ground cover: dense grass, flowers, ferns, bushes, mushrooms and rocks from the nature kit, in patches
        // of a few metres so SceneKit can skip the ones off screen. No shadows: they would double the cost.
        // «Ahorro»: a little over half the ground cover (the next launch after changing it).
        let cover = LaunchOptions.isUITesting ? 0.15 : model.quality == .battery ? 0.55 : 1.0
        var patches: [Int: SCNNode] = [:]
        func patch(_ p: MapPoint) -> SCNNode {
            let key = Int(((p.x + 16) / 8).rounded(.down)) * 10 + Int(((p.y - zone.south) / 7).rounded(.down))
            if let n = patches[key] { return n }
            let n = SCNNode()
            patches[key] = n
            return n
        }
        let palette: [(name: String, size: Float, weight: Double)]
        switch zone {
        case .meadow: palette = [("GrassShort", 0.38, 5), ("WispyShort", 0.42, 3), ("Flowers3", 0.5, 2), ("Flowers4", 0.55, 2), ("Clover1", 0.26, 2),
                                 ("Flower3", 0.32, 1), ("Flower4", 0.32, 1), ("Bush", 0.9, 0.5), ("BushFlowers", 0.9, 0.6), ("Pebble1", 0.16, 0.6)]
        case .forest: palette = [("GrassTall", 0.48, 3), ("Fern", 0.95, 2.5), ("WispyTall", 0.55, 1.5), ("Mushroom", 0.22, 1.5), ("Laetiporus", 0.32, 0.6),
                                 ("Clover2", 0.26, 2), ("Plant1", 0.42, 1.5), ("Bush", 0.95, 1), ("Rock1", 0.9, 0.5), ("Pebble3", 0.16, 0.8)]
        case .river: palette = [("GrassTall", 0.5, 4), ("WispyTall", 0.58, 3), ("Flowers4", 0.55, 2), ("Clover1", 0.26, 1.5), ("Plant7", 0.42, 1.5),
                                ("Pebble1", 0.16, 1.5), ("Pebble2", 0.16, 1.2), ("BushFlowers", 0.9, 0.6)]
        case .savanna: palette = [("WispyTall", 0.6, 4), ("WispyShort", 0.45, 3), ("Pebble2", 0.18, 1.5), ("Rock2", 1.0, 0.4), ("Plant7", 0.42, 0.6)]
        case .mountain: palette = [("WispyShort", 0.42, 3), ("GrassShort", 0.38, 2), ("Rock1", 1.2, 0.9), ("Rock2", 1.0, 0.9), ("Rock3", 1.3, 0.7),
                                   ("Pebble3", 0.18, 1.5), ("Pebble2", 0.18, 1.5), ("Fern", 0.8, 0.6), ("Flower4", 0.3, 0.6)]
        case .snow: palette = [("Rock3", 1.1, 1), ("Rock1", 0.9, 0.8), ("Pebble3", 0.18, 1)]
        }
        let totalWeight = palette.reduce(0) { $0 + $1.weight }
        let count = Int(Double(zone == .snow ? 60 : zone == .savanna ? 260 : 420) * cover)
        for k in 0..<count {
            let p = MapPoint(r.r(-12.5, 12.5), r.r(zone.south + 0.25, zone.north - 0.2))
            if zone == .river && abs(p.y - Map.riverY(x: p.x)) < 1.25 { continue }
            if abs(p.x + 0.25 * sin(p.y * 0.4)) < 0.7 { continue } // keep the path clear
            var pick = r.unit() * totalWeight
            var item = palette[0]
            for entry in palette { pick -= entry.weight; if pick <= 0 { item = entry; break } }
            let n = Props.flora(item.name, size: item.size)
            let s = Float(r.r(0.75, 1.3))
            n.scale = v3(s, s * Float(r.r(0.85, 1.15)), s)
            n.position = pos3(p, lift: item.name.hasPrefix("Rock") ? -0.12 * s : 0)
            n.eulerAngles.y = Float(r.r(0, 6.3))
            patch(p).addChildNode(n)
            _ = k
        }
        // The old hand-made extras that the kit does not have.
        for k in 0..<Int(Double(zone == .snow ? 24 : 10) * max(cover, 0.4)) {
            let p = MapPoint(r.r(-12, 12), r.r(zone.south + 0.3, zone.north - 0.2))
            if zone == .river && abs(p.y - Map.riverY(x: p.x)) < 1.3 { continue }
            let n: SCNNode
            switch zone {
            case .forest: n = Props.fallenLog()
            case .savanna: n = r.chance(0.6) ? Props.dryBush(k) : Props.termiteMound()
            case .snow: n = r.chance(0.5) ? Props.snowRock(k) : Props.snowPine(k)
            default: continue
            }
            if zone == .snow, abs(p.x) < 10.5, n.name?.hasPrefix("snowPine") == true { continue }
            addProp(n, at: p, turn: Float(r.r(0, 6)), to: flat)
        }
        for (_, n) in patches {
            let f = n.flattenedClone()
            f.castsShadow = false
            holder.addChildNode(f)
        }
        if zone == .meadow {
            for k in 0..<4 { addProp(Props.haystack(), at: spot(5, 9.5), turn: Float(k), to: flat) }
        }
        if zone == .river {
            for k in 0..<26 {
                let x = r.r(-12, 12)
                let side = r.chance(0.5) ? 1.0 : -1.0
                addProp(Props.reeds(k), at: MapPoint(x, Map.riverY(x: x) + side * r.r(1.05, 1.4)), to: flat)
                if k % 2 == 0 {
                    let lily = Props.lilyPad(k)
                    lily.position = SCNVector3(Float(x), Ground.waterLevel + 0.01, Float(-(Map.riverY(x: x) + r.r(-0.6, 0.6))))
                    if abs(x) > 1.8 { flat.addChildNode(lily) }
                }
            }
        }
        holder.addChildNode(flat.flattenedClone())
    }

    // MARK: Businesses

    func buildStations() {
        for kind in StationKind.allCases {
            let root = SCNNode()
            root.position = pos3(kind.spot)
            self.root.addChildNode(root)
            stations[kind] = StationView(kind: kind, root: root)
        }
    }

    private func local(_ kind: StationKind, _ x: Float, _ z: Float) -> MapPoint {
        MapPoint(kind.spot.x + Double(x), kind.spot.y - Double(z))
    }

    /// Makes the business look like its saved state: kiosk or building site, goods, money, staff.
    func refreshStation(_ kind: StationKind) {
        guard let view = stations[kind], let s = state.stations[kind] else { return }
        if s.open {
            if view.kiosk == nil {
                view.construction?.removeFromParentNode()
                view.construction = nil
                let k = Props.kiosk(kind)
                view.root.addChildNode(k)
                view.kiosk = k
                if let roof = k.childNode(withName: "roof", recursively: false) { fadeRoofs.append((roof, kind.spot)) }
                if kind == .grill || kind == .beachBar {
                    let fire = SCNNode()
                    if kind == .grill { fire.addParticleSystem(Particles.fire(scale: 0.6)) }
                    fire.addParticleSystem(Particles.smoke(strength: 0.8))
                    fire.position = v3(kind == .grill ? 0.75 : 0.85, 0.6, -1.05)
                    view.root.addChildNode(fire)
                    view.smoke = fire
                }
                var cr = SplitMix(seed: UInt64(kind.spot.x * 10 + 200))
                if !LaunchOptions.isUITesting || kind == .butcher {
                    let cook = HumanRig(look: HeroLook.random(&cr), role: .cook, seed: cr.next())
                    cook.hold(kind == .butcher ? .cleaver : .spatula)
                    cook.node.position = v3(0.8, 0, -0.45)
                    cook.heading = .pi
                    cook.node.eulerAngles.y = .pi
                    view.root.addChildNode(cook.node)
                    view.cook = cook
                }
            }
            if s.cashier && view.cashier == nil && !LaunchOptions.isUITesting {
                var r = SplitMix(seed: UInt64(kind.spot.x * 7 + 300))
                let c = HumanRig(look: HeroLook.random(&r), role: .cashier, seed: r.next())
                c.node.position = v3(1.12, 0, -0.5)
                view.root.addChildNode(c.node)
                view.cashier = c
            }
        } else if view.construction == nil {
            let c = Props.construction()
            view.root.addChildNode(c)
            view.construction = c
        }
        // Raw goods on the back table.
        sync(&view.inputs, count: min(s.input, 24), in: view.root, good: kind.input) { i in
            let layer = i / 8, k = i % 8
            return v3(-1.22 + Float(k % 4) * 0.25, 0.5 + Float(layer) * 0.06, -1.2 + Float(k / 4) * 0.28)
        }
        sync(&view.outputs, count: min(s.output, 28), in: view.root, good: kind.output) { i in
            let layer = i / 14, k = i % 14
            return v3(-1.18 + Float(k % 7) * 0.235, 0.6 + Float(layer) * 0.05, -0.1 + Float(k / 7) * 0.2)
        }
        let bundles = s.pile == 0 ? 0 : min(24, 1 + s.pile / max(4, s.price * 2))
        if view.bills.count != bundles {
            while view.bills.count < bundles {
                let i = view.bills.count
                let b = Props.bills()
                b.position = v3(0.68 + Float(i % 2) * 0.17, 0.6 + Float(i / 4) * 0.037, -0.12 + Float((i / 2) % 2) * 0.1)
                b.eulerAngles.y = Float(rng.r(-0.15, 0.15))
                view.root.addChildNode(b)
                view.bills.append(b)
            }
            while view.bills.count > bundles { view.bills.removeLast().removeFromParentNode() }
        }
    }

    private func sync(_ nodes: inout [SCNNode], count: Int, in parent: SCNNode, good: Good, place: (Int) -> SCNVector3) {
        // The goods are made big to read on the hunter's back; on the counters they sit in a grid, a bit smaller.
        let k: Float = good.isRaw ? 0.55 : 0.72
        while nodes.count < count {
            let n = Props.good(good)
            n.scale = v3(k, k, k)
            n.position = place(nodes.count)
            n.eulerAngles.y = Float(rng.r(-0.2, 0.2))
            parent.addChildNode(n)
            nodes.append(n)
        }
        while nodes.count > count { nodes.removeLast().removeFromParentNode() }
    }

    /// The hunter behind the counter: unload, serve and pick up the money.
    func updateTown(_ dt: Double) {
        var doing: Activity?
        for kind in state.openStations {
            guard kind.workSpot.distance(to: heroPos) < 1.3, let view = stations[kind] else { continue }
            doing = .serving(kind)
            let moved = state.unload(at: kind)
            if moved > 0 {
                doing = .unloading(kind)
                for k in 0..<moved {
                    let from = stackTop(-k - 1)
                    let dest = view.root.convertPosition(v3(-0.85, 0.6, -1.05), to: root)
                    fly(Props.good(kind.input), from: from, to: { dest }, duration: 0.32, delay: Double(k) * 0.035, arc: 0.5) { [weak self] in
                        self?.refreshStation(kind)
                        Sound.shared.play(.pop, volume: 0.3)
                    }
                }
                refreshStack()
                model.hapticsTick += 1
                markProgress()
                syncHUD()
            }
            let pile = state.stations[kind]?.pile ?? 0
            if pile > 0 {
                let coins = state.collect(kind)
                let from = view.root.convertPosition(v3(0.76, 0.65, -0.07), to: root)
                for k in 0..<min(8, view.bills.count + 1) {
                    fly(Props.bills(), from: from, to: { [weak self] in self?.pos3(self?.heroPos ?? MapPoint(0, 0), lift: 0.6) ?? from },
                        duration: 0.3, delay: Double(k) * 0.04, arc: 0.6) {
                        Sound.shared.play(.coin, volume: 0.5)
                    }
                }
                floating("+\(Money.short(coins))", at: from + v3(0, 0.4, 0), color: UIColor(hex: 0xFFD24A), size: 20, life: 1.1)
                Sound.shared.play(.cash, volume: 0.6)
                model.coinTick += 1
                refreshStation(kind)
                markProgress()
                syncHUD()
            }
        }
        setActivity(doing)
        // Gun shop and office open their panels when stepped on.
        var spot: String?
        if heroPos.distance(to: Map.armory) < 0.8 { spot = "armory" }
        if heroPos.distance(to: Map.office) < 0.8 { spot = "office" }
        if let spot, spot != lastPanelSpot {
            lastPanelSpot = spot
            model.stick = .zero
            model.panel = spot == "armory" ? .gear : .team
        } else if spot == nil, let last = lastPanelSpot {
            let p = last == "armory" ? Map.armory : Map.office
            if heroPos.distance(to: p) > 1.3 { lastPanelSpot = nil }
        }
    }

    var attended: Set<StationKind> {
        Set(state.openStations.filter { $0.workSpot.distance(to: heroPos) < 1.3 })
    }

    // MARK: Customers

    func queueSpot(_ kind: StationKind, _ index: Int) -> MapPoint {
        MapPoint(kind.spot.x + (index == 0 ? 0 : (index % 2 == 0 ? 0.12 : -0.12)), kind.queueSpot.y - Double(index) * 0.72)
    }

    func updateBusinesses(_ dt: Double, playing: Bool) {
        guard playing else { return }
        let events = state.tick(dt, attended: attended, rush: rush.isActive)
        guard !events.isEmpty else { return }
        for e in events {
            switch e {
            case .arrived(let kind, let id):
                guard let c = state.stations[kind]?.queue.first(where: { $0.id == id }) else { continue }
                let side = rng.chance(0.5) ? -1.0 : 1.0
                let start = MapPoint(side * 12.5, Map.roadY + rng.r(-0.25, 0.25))
                let s = Shopper(id: id, station: kind, customer: c, at: start)
                s.path = [MapPoint(kind.spot.x + rng.r(-0.3, 0.3), Map.roadY + 0.3)]
                s.rig.node.position = pos3(start)
                root.addChildNode(s.rig.node)
                overlay.addChild(s.bubble)
                shoppers[id] = s
            case .handed(let kind, let id):
                guard let s = shoppers[id], let view = stations[kind] else { continue }
                let from = view.root.convertPosition(v3(Float(rng.r(-1, 0.3)), 0.65, 0.05), to: root)
                fly(Props.good(kind.output), from: from, to: { [weak self, weak s] in
                    guard let self, let s else { return from }
                    return self.pos3(s.pos, lift: 0.5)
                }, duration: 0.25, arc: 0.3) { [weak s] in
                    guard let s, s.bag == nil else { return }
                    let bag = Props.good(kind.output)
                    bag.scale = v3(0.75, 0.75, 0.75)
                    bag.position = v3(0, 0.42, 0.16)
                    s.rig.node.addChildNode(bag)
                    s.bag = bag
                }
                refreshStation(kind)
            case .paid(let kind, let id, let coins, let vip):
                if let s = shoppers[id] {
                    s.rig.celebrate()
                    s.bubble.text = vip ? "⭐ 😍" : "😊"
                    leave(s, delay: 0.6)
                }
                if let view = stations[kind] {
                    floating("+\(coins)", at: view.root.convertPosition(v3(0.8, 0.9, 0), to: root), color: UIColor(hex: vip ? 0xFFB020 : 0xFFE27A), size: vip ? 18 : 14)
                }
                Sound.shared.play(.coin, volume: 0.35)
                refreshStation(kind)
            case .leftAngry(let kind, let id):
                if let s = shoppers[id] {
                    s.rig.mood = .angry
                    s.bubble.text = "😠"
                    leave(s, delay: 0.9)
                }
                refreshStation(kind)
            case .produced(let kind):
                stations[kind]?.cook?.strike()
                refreshStation(kind)
            case .truckArrived:
                if let t = state.truck {
                    model.toast("¡Llega un camión! Quiere \(t.count) \(t.good.emoji)", "truck.box.fill", tint: Palette.gold)
                }
            case .truckLeft:
                model.toast("El camión se ha ido", "truck.box", tint: Palette.secondary)
            }
        }
        markProgress()
    }

    private func leave(_ s: Shopper, delay: Double) {
        shoppers[s.id] = nil
        leavingShoppers.append(s)
        after(delay) { [weak self, weak s] in
            guard let self, let s else { return }
            s.mode = .leaving
            let exit = s.pos.x < 0 ? -13.0 : 13.0
            s.path = [MapPoint(s.pos.x, Map.roadY + 0.2), MapPoint(exit, Map.roadY + 0.2)]
            s.bubble.run(.sequence([.wait(forDuration: 0.8), .fadeOut(withDuration: 0.3)]))
        }
    }

    func updateShoppers(_ dt: Double) {
        // Queue order comes from the saved state.
        for kind in StationKind.allCases {
            guard let queue = state.stations[kind]?.queue else { continue }
            for (i, c) in queue.enumerated() {
                guard let s = shoppers[c.id] else { continue }
                let spot = queueSpot(kind, i)
                if s.mode == .arriving && s.path.isEmpty { s.mode = .queued }
                if s.mode == .queued { s.path = [spot] }
                let left = c.want - c.got
                // The bubble: the 3D icon of what they want and how many (a smile once served).
                let text = left > 0 ? "\(c.vip ? "⭐" : "")  \(left)" : "😊"
                if s.bubble.text != text {
                    s.bubble.text = text
                    s.setIcon(left > 0 ? kind.output : nil)
                }
                s.bubble.alpha = s.mode == .queued && i <= 2 ? 1 : 0
            }
        }
        for s in Array(shoppers.values) + leavingShoppers {
            var speed = 0.0
            if let next = s.path.first {
                let d = SIMD2(next.x - s.pos.x, next.y - s.pos.y)
                let l = simd_length(d)
                if l < 0.06 {
                    s.path.removeFirst()
                } else {
                    let v = s.mode == .leaving ? 1.9 : 1.6
                    let step = d / l * min(l, v * dt)
                    s.pos = MapPoint(s.pos.x + step.x, s.pos.y + step.y)
                    s.rig.heading = Float(atan2(step.x, -step.y))
                    speed = min(1, l / 0.3) * 0.55
                }
            } else if s.mode == .queued {
                s.rig.heading = approachAngle(s.rig.heading, 0, 0.2)
            }
            s.rig.far = s.pos.distance(to: heroPos) > 7.5
            s.rig.offscreen = !inView(s.pos)
            s.rig.update(dt: dt, speed: speed)
            s.rig.node.position = pos3(s.pos)
        }
        leavingShoppers.removeAll { s in
            guard s.mode == .leaving && s.path.isEmpty else { return false }
            s.bag?.removeFromParentNode()
            s.bag = nil
            s.rig.recycle()
            s.bubble.removeFromParent()
            return true
        }
    }

    // MARK: Pads

    func buildPads() {
        var list: [Pad] = Zone.allCases.filter { $0 != .meadow }.map { .zone($0) }
        list += StationKind.allCases.filter { $0.openCost > 0 }.map { .station($0) }
        for pad in list {
            let symbol: String
            switch pad {
            case .zone(let z): symbol = z.symbol
            case .station(let s): symbol = s.symbol
            }
            let plane = SCNPlane(width: 1.25, height: 1.25)
            plane.materials = [Look.painted(Look.padImage(symbol: symbol, tint: 0xE8A030), emission: 0.7)]
            let n = SCNNode(geometry: plane)
            n.eulerAngles.x = -.pi / 2
            n.position = pos3(pad.spot, lift: 0.035)
            n.castsShadow = false
            let ring = SCNNode()
            ring.addParticleSystem(Particles.glowRing())
            ring.eulerAngles.x = .pi / 2
            n.addChildNode(ring)
            let label = SKLabelNode(text: "")
            label.fontName = "AvenirNext-Heavy"
            label.fontSize = 15
            label.numberOfLines = 2
            label.horizontalAlignmentMode = .center
            label.verticalAlignmentMode = .center
            label.fontColor = .white
            let back = SKShapeNode(rectOf: CGSize(width: 120, height: 44), cornerRadius: 14)
            back.fillColor = UIColor(hex: 0x2A1E12, alpha: 0.82)
            back.strokeColor = UIColor(hex: 0xF7C948)
            back.lineWidth = 2
            back.zPosition = -1
            label.addChild(back)
            let spot = PadSpot(pad: pad, node: n, label: label)
            pads.append(spot)
            refreshPad(spot)
        }
    }

    func refreshPad(_ p: PadSpot) {
        let show = state.isAvailable(p.pad)
        if show != p.shown {
            p.shown = show
            if show {
                root.addChildNode(p.node)
                overlay.addChild(p.label)
            } else {
                p.node.removeFromParentNode()
                p.label.removeFromParent()
            }
        }
        guard show else { return }
        let left = p.pad.cost - state.paid(p.pad)
        let text = "\(p.pad.title)\n🪙 \(Money.short(left))"
        if p.label.text != text { p.label.text = text }
    }

    func updatePads(_ dt: Double) {
        payTimer = max(0, payTimer - dt)
        for p in pads where p.shown {
            guard p.pad.spot.distance(to: heroPos) < 0.8 else { continue }
            if heroSpeed > 0.6 { continue }
            setActivity(.buying(p.pad.title))
            guard state.coins > 0 else {
                if payTimer <= 0 {
                    payTimer = 3
                    model.toast("Te faltan monedas: vende más carne", "banknote", tint: Palette.bad)
                }
                continue
            }
            let rate = max(50, Double(p.pad.cost) / 1.6)
            payCarry += rate * dt
            let amount = Int(payCarry)
            guard amount > 0 else { continue }
            payCarry -= Double(amount)
            let result = state.pay(p.pad, upTo: amount)
            if payTimer <= 0 && result.paid > 0 {
                payTimer = 0.08
                fly(Props.bills(), from: pos3(heroPos, lift: 0.7), to: { [weak self] in self?.pos3(p.pad.spot, lift: 0.05) ?? SCNVector3Zero }, duration: 0.25, arc: 0.5) {}
                Sound.shared.play(.coin, volume: 0.3)
            }
            refreshPad(p)
            // The coin counter follows within 0.2 s (the HUD refresh); syncing every frame redrew the HUD at 120 Hz.
            if result.done { bought(p.pad); syncHUD() }
        }
    }

    private func bought(_ pad: Pad) {
        Sound.shared.play(.unlock)
        model.hapticsTick += 1
        effect(Particles.reused("confetti", Particles.confetti), at: pos3(pad.spot, lift: 0.5))
        switch pad {
        case .zone(let z):
            setGate(z, open: true, animated: true)
            populate(z, initial: false)
            model.celebrate("¡\(z.name) abierto!", z.blurb, z.symbol, tint: Palette.accent)
        case .station(let s):
            refreshStation(s)
            stations[s]?.kiosk?.scale = v3(0.01, 0.01, 0.01)
            stations[s]?.kiosk?.runAction(.sequence([.scale(to: 1.08, duration: 0.35), .scale(to: 1, duration: 0.15)]))
            model.celebrate("¡\(s.name) abierta!", "\(s.tagline). Tráele \(s.input.plural) y atiende a la cola.", s.symbol, tint: Palette.accent)
        }
        for p in pads { refreshPad(p) }
        markProgress()
    }

    // MARK: Truck

    func updateTruck(_ dt: Double) {
        if state.truck != nil && truckNode == nil {
            let t = Props.truck()
            t.eulerAngles.y = .pi
            truckX = 15
            truckLeaving = false
            t.position = pos3(MapPoint(truckX, Map.roadY))
            root.addChildNode(t)
            truckNode = t
        }
        guard let truck = truckNode else { return }
        if state.truck == nil && !truckLeaving { truckLeaving = true }
        let target = truckLeaving ? -16.0 : Map.truckBay.x
        if abs(truckX - target) > 0.02 {
            truckX += max(-5 * dt, min(5 * dt, target - truckX))
        }
        truck.position = pos3(MapPoint(truckX, Map.roadY))
        if truckLeaving && truckX <= -15.9 {
            truck.removeFromParentNode()
            truckNode = nil
            truckLabel.isHidden = true
            return
        }
        if let order = state.truck {
            truckLabel.isHidden = false
            // Only when it changes: every new text is drawn again into a texture.
            let text = "\(order.good.emoji) \(order.loaded)/\(order.count) · \(Int(order.timeLeft)) s"
            if truckLabel.text != text { truckLabel.text = text }
        } else {
            truckLabel.isHidden = true
        }
        // Loading.
        guard !truckLeaving, abs(truckX - target) < 0.1, heroPos.distance(to: Map.truckBay) < 1.3, let order = state.truck,
              state.count(order.good) > 0 else { return }
        setActivity(.truck)
        let result = state.loadTruck()
        let dest = SCNVector3(truck.position.x - 0.4, truck.position.y + 1.0, truck.position.z)
        for k in 0..<result.loaded {
            fly(Props.good(order.good), from: stackTop(-k - 1), to: { dest }, duration: 0.3, delay: Double(k) * 0.04, arc: 0.7) {
                Sound.shared.play(.pop, volume: 0.3)
            }
        }
        refreshStack()
        if result.reward > 0 {
            truckLeaving = true
            Sound.shared.play(.cash)
            floating("+\(Money.short(result.reward))", at: dest + v3(0, 0.6, 0), color: UIColor(hex: 0xFFD24A), size: 22, life: 1.3)
            effect(Particles.reused("confetti", Particles.confetti), at: dest)
            model.toast("¡Camión lleno! +\(Money.short(result.reward)) monedas", "truck.box.fill", tint: Palette.gold)
        }
        markProgress()
        syncHUD()
    }

    // MARK: Hired hunters

    func refreshHunters() {
        for h in state.helpers {
            if let existing = hunters.first(where: { $0.helper.id == h.id }) {
                if existing.helper.zone != h.zone {
                    existing.helper = h
                    existing.mode = existing.carry.isEmpty ? .toZone : .returning
                    existing.path = []
                    existing.prey = nil
                }
                continue
            }
            let hunter = Hunter(helper: h, at: MapPoint(Map.office.x - 1, Map.office.y))
            hunter.rig.node.position = pos3(hunter.pos)
            root.addChildNode(hunter.rig.node)
            hunters.append(hunter)
        }
    }

    /// Walks along the central path through the gates.
    private func route(from a: MapPoint, to b: MapPoint, lane: Double) -> [MapPoint] {
        if Map.zone(at: a) == Map.zone(at: b) && (Map.zone(at: a) != .river || (a.y < Map.riverY(x: a.x)) == (b.y < Map.riverY(x: b.x))) {
            return [b]
        }
        return [MapPoint(lane, a.y), MapPoint(lane, b.y), b]
    }

    func updateHunters(_ dt: Double, playing: Bool) {
        guard playing else {
            for h in hunters { h.rig.update(dt: dt, speed: 0) }
            return
        }
        for h in hunters {
            let lane = Double(h.helper.id % 3) * 0.35 - 0.35
            h.cooldown = max(0, h.cooldown - dt)
            var speed = 0.0
            switch h.mode {
            case .toZone:
                if h.path.isEmpty {
                    if Map.zone(at: h.pos) == h.helper.zone && h.pos.y > h.helper.zone.south + 0.8 {
                        h.mode = .hunting
                    } else {
                        h.path = route(from: h.pos, to: MapPoint(lane * 4, h.helper.zone.south + 3), lane: lane)
                    }
                }
            case .hunting:
                if h.prey == nil || h.prey?.alive == false {
                    h.prey = animals.filter { $0.alive && !$0.kind.isBoss && $0.zone == h.helper.zone }
                        .min { $0.pos.distance(to: h.pos) < $1.pos.distance(to: h.pos) }
                }
                h.rig.aiming = false
                if let prey = h.prey {
                    let d = prey.pos.distance(to: h.pos)
                    if d > 4 {
                        h.path = [prey.pos]
                    } else {
                        h.path = []
                        h.rig.aiming = true
                        h.rig.heading = World3D.heading(from: h.pos, to: prey.pos)
                        if h.cooldown <= 0 {
                            h.cooldown = 1.3
                            h.rig.fire()
                            Sound.shared.play(.rifle, volume: 0.18)
                            let muzzle = pos3(h.pos, lift: 0.62)
                            let tracer = SCNNode(geometry: Self.tracer)
                            fly(tracer, from: muzzle, to: { [weak self, weak prey] in
                                guard let self, let prey else { return muzzle }
                                return self.pos3(prey.pos, lift: 0.3)
                            }, duration: max(0.05, d / 40), arc: 0, spin: false) { [weak self, weak prey, weak h] in
                                guard let self, let prey, let h, prey.alive else { return }
                                self.helperHit(prey, by: h)
                            }
                        }
                    }
                } else if h.path.isEmpty {
                    h.path = [randomSpot(in: h.helper.zone)]
                }
                if h.carry.count >= 8 {
                    h.mode = .returning
                    h.path = []
                }
            case .returning:
                h.rig.aiming = false
                if h.path.isEmpty {
                    if let g = h.carry.last, let dest = state.destination(for: g) {
                        let spot = MapPoint(dest.workSpot.x - 0.9, dest.workSpot.y + 0.1)
                        if spot.distance(to: h.pos) < 0.3 {
                            let n = h.carry.filter { $0 == g }.count
                            let moved = state.deliver(g, n, to: dest)
                            var left = moved
                            h.carry.removeAll { item in
                                guard item == g, left > 0 else { return false }
                                left -= 1
                                return true
                            }
                            if moved < n { h.carry.removeAll { $0 == g } }
                            refreshStation(dest)
                            refreshHunterStack(h)
                        } else {
                            h.path = route(from: h.pos, to: spot, lane: lane)
                        }
                    } else {
                        // Nowhere to take it (business closed or full): it goes to waste.
                        h.carry.removeAll()
                        refreshHunterStack(h)
                    }
                    if h.carry.isEmpty { h.mode = .toZone; h.path = [] }
                }
            case .delivering:
                h.mode = .returning
            }
            if let next = h.path.first {
                let d = SIMD2(next.x - h.pos.x, next.y - h.pos.y)
                let l = simd_length(d)
                if l < 0.1 {
                    h.path.removeFirst()
                } else {
                    let step = d / l * min(l, 2.6 * dt)
                    h.pos = MapPoint(h.pos.x + step.x, h.pos.y + step.y)
                    if !h.rig.aiming { h.rig.heading = Float(atan2(step.x, -step.y)) }
                    speed = 0.85
                }
            }
            h.rig.carrying = !h.carry.isEmpty
            h.rig.far = h.pos.distance(to: heroPos) > 7.5
            h.rig.offscreen = !inView(h.pos)
            h.rig.update(dt: dt, speed: speed)
            h.rig.node.position = pos3(h.pos)
        }
    }

    private func helperHit(_ a: Animal, by h: Hunter) {
        let dmg = 28 + 18 * Double(h.helper.zone.index)
        a.health -= dmg
        a.rig.hit()
        burst(at: pos3(a.pos, lift: 0.3), color: UIColor(hex: a.rig.fur), count: 6, speed: 1.1, size: 0.04)
        if !a.kind.aggressive && !a.kind.defends { a.mode = .flee; a.timer = 2 }
        guard a.health <= 0 else {
            a.barBack.alpha = 1
            a.barFill.xScale = CGFloat(max(0, a.health / a.kind.health))
            return
        }
        a.mode = .dead
        a.rig.dead = true
        a.barBack.alpha = 0
        let drops = state.hunted(a.kind)
        for (g, n) in drops.sorted(by: { $0.key.rawValue < $1.key.rawValue }) {
            for k in 0..<n where h.carry.count < 10 {
                h.carry.append(g)
                let from = pos3(a.pos, lift: 0.3)
                fly(Props.good(g), from: from, to: { [weak self, weak h] in
                    guard let self, let h else { return from }
                    return self.pos3(h.pos, lift: 0.9)
                }, duration: 0.4, delay: Double(k) * 0.06, arc: 0.8) { [weak self, weak h] in
                    guard let self, let h else { return }
                    self.refreshHunterStack(h)
                }
            }
        }
        markProgress()
    }

    private func refreshHunterStack(_ h: Hunter) {
        h.stack.childNodes.forEach { $0.removeFromParentNode() }
        for (i, g) in h.carry.enumerated() {
            let n = Props.good(g)
            n.position = v3(0, Float(i) * Props.stackStep, 0)
            n.eulerAngles.y = .pi / 2
            h.stack.addChildNode(n)
        }
    }

    // MARK: Guide

    /// Where the hunter should go next: the current mission, or the businesses when the backpack is full.
    func guideTarget() -> MapPoint? {
        if state.isFull || (state.carried > 0 && Map.zone(at: heroPos) == nil) {
            let goods = Set(state.backpack)
            if let s = state.openStations.filter({ goods.contains($0.input) && (state.stations[$0]?.tableRoom ?? 0) > 0 })
                .min(by: { $0.workSpot.distance(to: heroPos) < $1.workSpot.distance(to: heroPos) }) {
                return s.workSpot
            }
            if let t = state.truck, goods.contains(t.good) { return Map.truckBay }
        }
        guard let quest = state.currentQuest else { return nil }
        func nearest(_ kind: AnimalKind?) -> MapPoint? {
            animals.filter { $0.alive && (kind == nil || $0.kind == kind) }
                .min { $0.pos.distance(to: heroPos) < $1.pos.distance(to: heroPos) }?.pos
        }
        switch quest.goal {
        case .hunt(let kind, _):
            if state.carried > 0 && state.isFull { return StationKind.butcher.workSpot }
            return nearest(kind) ?? kind.flatMap { state.zones.contains($0.zone) ? $0.zone.center : nil }
        case .unload, .sell(nil, _):
            return state.carried > 0 ? StationKind.butcher.workSpot : nearest(nil)
        case .sell(let good?, _):
            return StationKind.allCases.first { $0.output == good }?.workSpot
        case .openStation(let s): return state.isAvailable(.station(s)) ? s.workSpot : nil
        case .unlockZone(let z): return state.isAvailable(.zone(z)) ? z.padSpot : nil
        case .gear: return Map.armory
        case .hunters, .cashiers: return Map.office
        case .defeat(let boss): return animals.first { $0.kind == boss && $0.alive }?.pos ?? (state.zones.contains(boss.zone) ? MapPoint(0, boss.zone.north - 3) : nil)
        case .fish: return Map.piers.min { $0.distance(to: heroPos) < $1.distance(to: heroPos) }
        case .trucks: return state.truck != nil ? Map.truckBay : nil
        default: return nil
        }
    }

    func updateGuide() {
        guard model.started, let target = guideTarget() else {
            guide.isHidden = true
            marker.isHidden = true
            return
        }
        let d = SIMD2(target.x - heroPos.x, target.y - heroPos.y)
        let l = simd_length(d)
        guide.isHidden = l < 2.2
        if !guide.isHidden {
            let n = d / l
            let bob = Float(sin(time * 6)) * 0.08
            guide.position = pos3(MapPoint(heroPos.x + n.x * (1.15 + Double(bob)), heroPos.y + n.y * (1.15 + Double(bob))), lift: 0.06)
            guide.eulerAngles.y = Float(atan2(n.x, -n.y))
        }
        marker.isHidden = false
        marker.position = pos3(target, lift: 1.55 + Float(abs(sin(time * 3.2))) * 0.25)
        marker.eulerAngles.y = Float(time * 2)
    }
}

extension SCNParticleSystem {
    func then(_ f: (SCNParticleSystem) -> Void) -> SCNParticleSystem {
        f(self)
        return self
    }
}
