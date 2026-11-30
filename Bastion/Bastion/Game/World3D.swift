import SceneKit
import simd
import SpriteKit
import SwiftUI
import UIKit

/// A creature walking the map.
@MainActor
final class Enemy {
    let kind: EnemyKind
    let rig: any Creature
    var health: Double
    var pos: SIMD2<Double>
    let home: SIMD2<Double>
    let raid: Bool
    var attackTimer = 0.0
    var wanderTarget: SIMD2<Double>
    var wanderTimer = 0.0
    var speedNow = 0.0
    // Bear charge: telegraph, then a fast dash.
    var dashTimer = 3.5
    var telegraph = 0.0
    var dashLeft = 0.0
    var dashDirection = SIMD2<Double>(0, 0)
    var summoned = false
    var hitThisDash = false
    let barBack = SKSpriteNode(color: UIColor(white: 0, alpha: 0.55), size: CGSize(width: 40, height: 6))
    let barFill = SKSpriteNode(color: UIColor(hex: 0xFF5A5A), size: CGSize(width: 38, height: 4))

    init(kind: EnemyKind, at point: SIMD2<Double>, raid: Bool) {
        self.kind = kind
        self.raid = raid
        pos = point
        home = point
        wanderTarget = point
        health = Double(kind.health)
        if kind == .bandit {
            var rng = SplitMix(seed: UInt64(abs(Int(point.x * 977 + point.y * 131))) + 1)
            let rig = HumanRig(look: HeroLook.random(&rng), role: .bandit)
            rig.setTool(.club)
            self.rig = rig
        } else {
            self.rig = BeastRig(kind: kind)
        }
        let width: CGFloat = kind.isBoss ? 90 : 40
        barBack.size = CGSize(width: width, height: 6)
        barFill.size = CGSize(width: width - 2, height: 4)
        barFill.anchorPoint = CGPoint(x: 0, y: 0.5)
        barFill.position = CGPoint(x: -(width - 2) / 2, y: 0)
        barBack.addChild(barFill)
        barBack.alpha = 0
    }
}

/// Live state of one gatherable thing.
@MainActor
struct NodeLive {
    let node: ResourceNode
    let holder: SCNNode
    var hitsLeft: Int
    var respawnAt: Double?
    var point: SIMD2<Double> { SIMD2(node.x + 0.5, node.y + 0.5) }
}

/// A villager walking between the village and their work.
@MainActor
final class Walker {
    enum State { case toWork, working, toStore, resting }
    let villager: Villager
    let rig: HumanRig
    var pos: SIMD2<Double>
    var state = State.toWork
    var timer = 0.0
    var swingTimer = 0.0
    let work: SIMD2<Double>
    let store: SIMD2<Double>

    init(villager: Villager, at pos: SIMD2<Double>, work: SIMD2<Double>, store: SIMD2<Double>) {
        self.villager = villager
        self.pos = pos
        self.work = work
        self.store = store
        rig = HumanRig(look: villager.look, role: .villager)
        switch villager.job {
        case .woodcutter: rig.setTool(.axe)
        case .forager: rig.setTool(.sickle)
        case .quarrier: rig.setTool(.pickaxe)
        case .fisher: rig.setTool(.rod)
        }
    }
}

/// Text that floats up from a point of the world, drawn crisp in the 2D overlay.
private struct Floater {
    let label: SKLabelNode
    var world: SCNVector3
    var age = 0.0
    let life: Double
}

/// Drives the drop-in display link without keeping the world alive.
@MainActor
private final class FrameTicker: NSObject {
    weak var world: World3D?
    @objc func tick(_ link: CADisplayLink) {
        world?.step(link)
    }
}

/// The whole 3D valley: terrain, village, people, animals, bandits, light and weather.
/// The game rules live in `GameState`; this class only shows them and feeds in what happens.
@MainActor
final class World3D: NSObject {
    let model: GameModel
    let scene = SCNScene()
    let overlay = SKScene(size: CGSize(width: 800, height: 400))
    let cameraNode = SCNNode()
    weak var view: SCNView?
    private(set) var ready = false

    private let root = SCNNode()
    private let sun = SCNNode()
    private let ambient = SCNNode()
    private var hero: HumanRig
    private var heroPos: SIMD2<Double>
    private var heroSpeed = 0.0
    private let lantern = SCNNode()
    private var nodes: [NodeLive] = []
    private var enemies: [Enemy] = []
    private var walkers: [Walker] = []
    private var floaters: [Floater] = []
    private var towerNodes: [SCNNode] = []
    private var towerLights: [SCNNode] = []
    private var stakes: [SCNNode] = []
    private var cabinNodes: [SCNNode] = []
    private var gardenNode: SCNNode?
    private var bridgeNodes: [Int: SCNNode] = [:]
    private var signs: [Int: SCNNode] = [:]
    private var mist: [SCNNode] = []
    private let campfire = SCNNode()
    private let campLight = SCNNode()
    private let fireflies = Particles.fireflies(area: 12)
    private let leaves = Particles.fallingLeaves()
    private let leafEmitter = SCNNode()
    private var fireSystem = Particles.fire()
    private var heroLook: HeroLook

    private var ticker: FrameTicker?
    private var link: CADisplayLink?
    private var lastTimestamp: CFTimeInterval = 0
    private var time = 0.0
    private var clock: Double
    private var gatherTimer = 0.0
    private var attackTimer = 0.0
    private var heavyTimer = 0.0
    private var combo = 0
    private var lastGather = -10.0
    private var fullWarned = -100.0
    private var inBase = true
    private var raidPlan: RaidPlan?
    private var raidSpawned = 0
    private var raidSpawnTimer = 0.0
    private var campfireHealth = 0
    private var forestSpawnTimer = 0.0
    private var slowTimer = 0.0
    private var dustTimer = 0.0
    private var reportedSeconds = -1
    private var invulnerable = 0.0
    private var shake = 0.0
    private var night: Float = 0
    private var camTarget = SIMD3<Float>(0, 0, 0)
    private var lastDebug = SIMD2<Double>(-99, -99)
    private var rng = SplitMix(seed: UInt64(Date().timeIntervalSince1970))
    private var timers: [(at: Double, action: () -> Void)] = []
    private var tweens: [(node: SCNNode, start: Double, duration: Double, apply: (SCNNode, Float) -> Void)] = []

    private static var c: SIMD2<Double> { Ground.campfire }

    init(model: GameModel) {
        self.model = model
        clock = model.state.clock
        let spawn = model.spawn.map { SIMD2(Double($0.x) + 0.5, Double($0.y) + 0.5) }
        heroPos = spawn ?? Ground.campfire + SIMD2(1.4, -1.2)
        let look = model.state.hero ?? HeroLook()
        heroLook = look
        hero = HumanRig(look: look, role: .hero)
        super.init()
    }

    // MARK: Building the valley

    func build() {
        guard !ready else { return }
        scene.rootNode.addChildNode(root)
        setupSky()
        root.addChildNode(Ground.build())
        setupLights()
        buildNodes()
        buildDecor()
        buildVillage()
        buildBridges()
        buildMist()
        root.addChildNode(hero.node)
        hero.node.position = pos3(heroPos)
        lantern.light = omni(color: UIColor(hex: 0xFFD08A), intensity: 0, range: 4)
        lantern.position = SCNVector3(0, 0.9, 0.2)
        hero.node.addChildNode(lantern)
        leafEmitter.addParticleSystem(leaves)
        leaves.birthRate = 0
        root.addChildNode(leafEmitter)
        refreshVillagers()
        spawnBossIfNeeded()
        setupCamera()
        updateDayCycle(0)
        ready = true
        model.loading = false
        let ticker = FrameTicker()
        ticker.world = self
        let link = CADisplayLink(target: ticker, selector: #selector(FrameTicker.tick(_:)))
        link.preferredFrameRateRange = LaunchOptions.isUITesting
            ? CAFrameRateRange(minimum: 20, maximum: 30, preferred: 30)
            : CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        link.add(to: .main, forMode: .common)
        self.ticker = ticker
        self.link = link
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    private func setupSky() {
        scene.background.contents = Look.sky(night: false)
        scene.lightingEnvironment.contents = Look.sky(night: false)
        scene.lightingEnvironment.intensity = 1.1
        scene.fogStartDistance = 20
        scene.fogEndDistance = 55
        scene.fogDensityExponent = 1.4
        scene.fogColor = UIColor(hex: 0xC9DCE0)
    }

    /// Point lights are the costliest thing at night; the CI simulator (no real GPU) does without them.
    private func omni(color: UIColor, intensity: CGFloat, range: CGFloat) -> SCNLight? {
        guard !LaunchOptions.isUITesting else { return nil }
        return makeOmni(color: color, intensity: intensity, range: range)
    }

    private func makeOmni(color: UIColor, intensity: CGFloat, range: CGFloat) -> SCNLight {
        let light = SCNLight()
        light.type = .omni
        light.color = color
        light.intensity = intensity
        light.attenuationStartDistance = 0
        light.attenuationEndDistance = range
        light.attenuationFalloffExponent = 2
        return light
    }

    private func setupLights() {
        let light = SCNLight()
        light.type = .directional
        light.intensity = 1000
        light.castsShadow = true
        // The CI simulator has no real GPU: keep tests light there; full quality on the iPhone.
        let lite = LaunchOptions.isUITesting
        light.shadowMapSize = lite ? CGSize(width: 1024, height: 1024) : CGSize(width: 2048, height: 2048)
        light.shadowSampleCount = lite ? 1 : 4
        light.shadowRadius = 2.5
        light.shadowColor = UIColor(white: 0, alpha: 0.55)
        light.orthographicScale = 13
        light.zNear = 1
        light.zFar = 60
        light.automaticallyAdjustsShadowProjection = false
        light.shadowMode = .forward
        sun.light = light
        sun.eulerAngles = SCNVector3(-0.95, -0.55, 0)
        root.addChildNode(sun)
        let soft = SCNLight()
        soft.type = .ambient
        soft.intensity = 280
        soft.color = UIColor(hex: 0xC6D6EE)
        ambient.light = soft
        root.addChildNode(ambient)
    }

    private func setupCamera() {
        let camera = SCNCamera()
        camera.fieldOfView = 38
        camera.zNear = 0.1
        camera.zFar = 140
        let lite = LaunchOptions.isUITesting
        camera.wantsHDR = !lite
        camera.wantsExposureAdaptation = false
        camera.exposureOffset = 0.1
        camera.bloomIntensity = lite ? 0 : 0.5
        camera.bloomThreshold = 0.9
        camera.bloomBlurRadius = 8
        camera.vignettingIntensity = 0.35
        camera.vignettingPower = 0.9
        camera.saturation = 1.08
        camera.contrast = 0.06
        cameraNode.camera = camera
        scene.rootNode.addChildNode(cameraNode)
        let p = pos3(heroPos)
        camTarget = SIMD3(p.x, p.y, p.z)
        placeCamera(dt: 1, snap: true)
    }

    /// Ground height under a map point (bridges count as ground once built).
    func height(_ p: SIMD2<Double>) -> Float {
        if case .bridge(let id) = WorldMap.terrain(Tile(col: Int((p.x - 0.5).rounded()), row: Int((p.y - 0.5).rounded()))),
           model.state.bridges.contains(id) {
            return Ground.waterLevel + 0.3
        }
        return Float(Ground.sampledHeight(p))
    }

    func pos3(_ p: SIMD2<Double>, lift: Float = 0) -> SCNVector3 {
        SCNVector3(Float(p.x), height(p) + lift, Float(-p.y))
    }

    private func tileOf(_ p: SIMD2<Double>) -> (x: Double, y: Double) { (p.x - 0.5, p.y - 0.5) }

    private func walkable(_ p: SIMD2<Double>) -> Bool {
        let t = tileOf(p)
        return WorldMap.isWalkable(col: t.x, row: t.y, builtBridges: model.state.bridges)
    }

    // MARK: Village layout

    private static let cabinSpots: [SIMD2<Double>] = [SIMD2(-6.4, 2.6), SIMD2(-6.6, -1.2), SIMD2(-5.8, -4.6), SIMD2(-2.8, 6.3), SIMD2(2.6, 6.5)]
    private static let towerSpots: [SIMD2<Double>] = [SIMD2(-4.1, -0.4), SIMD2(4.3, 0.2), SIMD2(0, -4.2), SIMD2(1.9, 4.5)]
    private static let stallSpot = SIMD2(-3.0, 1.3)
    private static let boardSpot = SIMD2(3.1, 1.6)
    private static let workshopSpot = SIMD2(2.9, -2.4)
    private static let gardenSpot = SIMD2(-2.9, -2.6)
    private static let houseSpot = SIMD2(0.0, 2.9)

    private func placeProp(_ prop: SCNNode, at offset: SIMD2<Double>, turn: Float = 0) -> SCNNode {
        let p = Self.c + offset
        prop.position = pos3(p)
        prop.eulerAngles.y = turn
        root.addChildNode(prop)
        return prop
    }

    private func buildVillage() {
        campfire.addChildNode(Props.campfire())
        campfire.position = pos3(Self.c)
        let flame = SCNNode()
        flame.position = SCNVector3(0, 0.12, 0)
        flame.addParticleSystem(fireSystem)
        flame.addParticleSystem(Particles.embers())
        let smoke = SCNNode()
        smoke.position = SCNVector3(0, 0.6, 0)
        smoke.addParticleSystem(Particles.smoke(strength: 0.8))
        campfire.addChildNode(flame)
        campfire.addChildNode(smoke)
        campLight.light = omni(color: UIColor(hex: 0xFF9A4A), intensity: 0, range: 6)
        campLight.position = SCNVector3(0, 0.6, 0)
        campfire.addChildNode(campLight)
        let flies = SCNNode()
        flies.position = SCNVector3(0, 0.7, 0)
        flies.addParticleSystem(fireflies)
        fireflies.birthRate = 0
        campfire.addChildNode(flies)
        root.addChildNode(campfire)

        let house = placeProp(Props.cabin(big: true), at: Self.houseSpot)
        let chimney = SCNNode()
        chimney.position = Props.chimneyTop
        chimney.addParticleSystem(Particles.smoke())
        house.addChildNode(chimney)
        _ = placeProp(Props.stall(), at: Self.stallSpot, turn: 0.15)
        _ = placeProp(Props.board(), at: Self.boardSpot, turn: -0.2)
        _ = placeProp(Props.workshop(), at: Self.workshopSpot, turn: -0.35)
        refreshBuildings()
    }

    /// Garden, towers, palisade and cabins appear and grow with their level.
    private func refreshBuildings() {
        let state = model.state
        gardenNode?.removeFromParentNode()
        let garden = state.level(.garden)
        gardenNode = garden > 0 ? placeProp(Props.garden(stage: min(garden, 3)), at: Self.gardenSpot) : placeProp(Props.sign(), at: Self.gardenSpot)
        towerNodes.forEach { $0.removeFromParentNode() }
        towerLights = []
        towerNodes = Self.towerSpots.prefix(state.level(.tower)).map { spot in
            let tower = placeProp(Props.tower(), at: spot)
            let torch = SCNNode()
            torch.position = Props.towerTorch
            torch.addParticleSystem(Particles.fire(scale: 0.45))
            torch.light = omni(color: UIColor(hex: 0xFF9A4A), intensity: 0, range: 4)
            tower.addChildNode(torch)
            towerLights.append(torch)
            return tower
        }
        stakes.forEach { $0.removeFromParentNode() }
        stakes = []
        if state.level(.palisade) > 0 {
            for i in 0..<40 {
                let a = Double(i) / 40 * 2 * .pi
                if abs(cos(a)) > 0.93 { continue }
                stakes.append(placeProp(Props.stake(), at: SIMD2(cos(a) * 5.15, sin(a) * 4.8), turn: Float(a)))
            }
        }
        cabinNodes.forEach { $0.removeFromParentNode() }
        cabinNodes = Self.cabinSpots.prefix(state.level(.cabin)).enumerated().map { i, spot in
            placeProp(Props.cabin(big: false), at: spot, turn: Float(atan2(-spot.x, -spot.y)) + (i.isMultiple(of: 2) ? 0.1 : -0.1))
        }
    }

    // MARK: Nature

    private func prop(for node: ResourceNode, depleted: Bool) -> SCNNode {
        switch node.kind {
        case .tree: depleted ? Props.stump() : node.zone == .clearing ? Props.oak(node.id) : Props.pine(node.id)
        case .goldenTree: depleted ? Props.stump() : Props.goldenTree()
        case .bush: Props.bush(berries: !depleted, variant: node.id)
        case .rock: Props.rock(small: depleted, variant: node.id, mossy: node.zone == .oldForest)
        case .mushroom: Props.mushrooms()
        }
    }

    private func buildNodes() {
        for node in WorldMap.nodes {
            let p = SIMD2(node.x + 0.5, node.y + 0.5)
            if Self.cabinSpots.contains(where: { simd_length(Self.c + $0 - p) < 1.5 }) { continue }
            let holder = SCNNode()
            holder.position = pos3(p)
            holder.eulerAngles.y = Float(node.id % 7) * 0.9
            let s = 0.9 + Float(node.id % 5) * 0.06
            holder.scale = SCNVector3(s, s, s)
            holder.addChildNode(prop(for: node, depleted: false))
            root.addChildNode(holder)
            nodes.append(NodeLive(node: node, holder: holder, hitsLeft: node.kind.hits))
        }
    }

    /// Grass, flowers, ferns, reeds, lily pads, pebbles and logs, merged into a few meshes.
    private func buildDecor() {
        var dr = SplitMix(seed: 2024)
        let container = SCNNode()
        let spots = WorldMap.nodes.map { SIMD2($0.x + 0.5, $0.y + 0.5) }
        func clear(_ p: SIMD2<Double>, _ r: Double) -> Bool { !spots.contains { simd_length($0 - p) < r } }
        var placed = 0
        for _ in 0..<5000 where placed < 1400 {
            let p = SIMD2(dr.r(-4, Double(WorldMap.columns) + 4), dr.r(-4, Double(WorldMap.rows) + 4))
            let zone = WorldMap.zone(col: p.x - 0.5, row: p.y - 0.5)
            if zone == .quarry { continue }
            let v = Int(dr.next() % 4)
            let roll = dr.unit()
            let river = Ground.riverDistance(p)
            let village = simd_length(p - Self.c)
            var prop: SCNNode?
            if river < 0.75 {
                guard roll < 0.12, abs(p.y - 15) > 2.5, abs(p.y - 10) > 2.5 else { continue }
                prop = Props.lilyPad(v)
                prop?.position = SCNVector3(Float(p.x), Ground.waterLevel + 0.005, Float(-p.y))
            } else if river < 1.7 {
                guard river > 1.05 else { continue }
                prop = roll < 0.6 ? Props.reeds(v) : Props.pebbles(v)
            } else if village < 5.6 || Ground.pathDistance(p) < 0.6 {
                guard roll < 0.12 else { continue }
                prop = Props.pebbles(v)
            } else {
                guard clear(p, 0.7) else { continue }
                if zone == .clearing {
                    prop = roll < 0.55 ? Props.tuft(v, forest: false) : roll < 0.85 ? Props.flowers(v) : Props.pebbles(v)
                } else {
                    prop = roll < 0.3 ? Props.fern(v) : roll < 0.75 ? Props.tuft(v, forest: true) : roll < 0.95 ? Props.pebbles(v) : (clear(p, 1.5) ? Props.fallenLog() : nil)
                }
            }
            guard let prop else { continue }
            if prop.position.y == 0 { prop.position = pos3(p) }
            prop.eulerAngles.y = Float(dr.r(0, 6.28))
            let s = Float(dr.r(0.85, 1.2))
            prop.scale = SCNVector3(s, s, s)
            container.addChildNode(prop)
            placed += 1
        }
        let flat = container.flattenedClone()
        flat.castsShadow = false
        root.addChildNode(flat)
    }

    private func bridgeCenter(_ id: Int) -> SIMD2<Double> {
        let site = WorldMap.bridges[id]
        return SIMD2((Double(site.cols.lowerBound) + Double(site.cols.upperBound)) / 2 + 0.5,
                     (Double(site.rows.lowerBound) + Double(site.rows.upperBound)) / 2 + 0.5)
    }

    private func buildBridges() {
        for site in WorldMap.bridges {
            if model.state.bridges.contains(site.id) {
                addBridge(site.id, animated: false)
            } else {
                let p = SIMD2(Double(site.cols.lowerBound) - 1.6, Double(site.rows.lowerBound) + 0.9)
                let sign = Props.sign()
                sign.position = pos3(p)
                sign.eulerAngles.y = 0.3
                root.addChildNode(sign)
                sign.runAction(.repeatForever(.sequence([.moveBy(x: 0, y: 0.06, z: 0, duration: 0.8), .moveBy(x: 0, y: -0.06, z: 0, duration: 0.8)])))
                signs[site.id] = sign
            }
        }
    }

    private func addBridge(_ id: Int, animated: Bool) {
        let site = WorldMap.bridges[id]
        let length = Float(site.cols.count) + 2.6
        let width = Float(site.rows.count) - 0.15
        let bridge = Props.bridge(length: length, width: width)
        let c = bridgeCenter(id)
        bridge.position = SCNVector3(Float(c.x), Ground.waterLevel + 0.27, Float(-c.y))
        root.addChildNode(bridge)
        bridgeNodes[id] = bridge
        if let sign = signs[id] {
            sign.runAction(.sequence([.fadeOut(duration: 0.3), .removeFromParentNode()]))
        }
        guard animated else { return }
        bridge.scale = SCNVector3(0.01, 1, 1)
        tween(bridge, 1.6) { node, k in node.scale = SCNVector3(max(0.01, k), 1, 1) }
        for i in 0..<8 {
            let x = Float(c.x) - length / 2 + Float(i) * length / 8
            let point = SCNVector3(x, Ground.waterLevel + 0.35, Float(-c.y))
            after(Double(i) * 0.2) { [weak self] in
                self?.burst(at: point, color: UIColor(hex: Look.Hex.woodLight), count: 10)
                self?.model.hapticsTick += 1
            }
        }
    }

    private func buildMist() {
        // The Quarry stays in the mist until the next update.
        let material = SCNMaterial()
        material.lightingModel = .constant
        material.diffuse.contents = Look.softDot()
        material.multiply.contents = UIColor(white: 1, alpha: 1)
        material.transparency = 0.75
        material.blendMode = .alpha
        material.writesToDepthBuffer = false
        for i in 0..<22 {
            let plane = SCNPlane(width: 9, height: 5)
            plane.materials = [material]
            let n = SCNNode(geometry: plane)
            let x = 49.5 + Double(i % 4) * 4.2 + rng.unit()
            let y = 1 + Double(i / 4) * 5.5 + rng.unit() * 2
            n.position = SCNVector3(Float(x), 1.6, Float(-y))
            n.constraints = [SCNBillboardConstraint()]
            n.castsShadow = false
            n.runAction(.repeatForever(.sequence([.moveBy(x: 0.8, y: 0, z: 0.2, duration: 6 + rng.unit() * 3),
                                                  .moveBy(x: -0.8, y: 0, z: -0.2, duration: 6 + rng.unit() * 3)])))
            root.addChildNode(n)
            mist.append(n)
        }
    }

    // MARK: Villagers

    private func workSpot(for villager: Villager) -> SIMD2<Double> {
        let wanted: NodeKind? = switch villager.job {
        case .woodcutter: .tree
        case .forager: .bush
        case .quarrier: .rock
        case .fisher: nil
        }
        guard let wanted else {
            let y = 17.5 + Double(villager.id % 4) * 1.6
            return SIMD2(Ground.riverX(0, y) - 1.45, y)
        }
        let near = nodes.filter { $0.node.kind == wanted && $0.node.zone == .clearing }
            .sorted { simd_length($0.point - Self.c) < simd_length($1.point - Self.c) }
        guard !near.isEmpty else { return Self.c + SIMD2(-5, 0) }
        let target = near[villager.id % min(near.count, 5)].point
        let away = simd_normalize(target - Self.c)
        return target - away * 0.6
    }

    private func refreshVillagers() {
        walkers.forEach { $0.rig.node.removeFromParentNode() }
        walkers = model.state.villagers.map { villager in
            let spot = Self.cabinSpots[villager.id / 2 % Self.cabinSpots.count]
            let start = Self.c + spot + SIMD2(0.6, -0.7)
            let walker = Walker(villager: villager, at: start, work: workSpot(for: villager), store: Self.c + Self.stallSpot + SIMD2(0.5, -0.9))
            walker.rig.node.position = pos3(start)
            walker.timer = Double(villager.id) * 1.5
            walker.state = .resting
            root.addChildNode(walker.rig.node)
            return walker
        }
    }

    private func updateVillagers(_ dt: Double) {
        for w in walkers {
            var speed = 0.0
            switch w.state {
            case .toWork, .toStore:
                let target = w.state == .toWork ? w.work : w.store
                let d = target - w.pos
                let len = simd_length(d)
                if len < 0.1 {
                    w.state = w.state == .toWork ? .working : .resting
                    w.timer = w.state == .working ? 6 + Double(w.villager.id % 3) : 2.5
                    if w.state == .working { w.rig.heading = Float(atan2(d.x == 0 ? 0.01 : d.x, -d.y)) }
                } else {
                    let step = min(len, 1.5 * dt)
                    w.pos += d / len * step
                    w.rig.heading = Float(atan2(d.x, -d.y))
                    speed = 0.55
                }
            case .working:
                w.timer -= dt
                w.swingTimer -= dt
                if w.villager.job != .fisher, w.swingTimer <= 0 {
                    w.swingTimer = 0.95
                    w.rig.strike(duration: 0.6)
                }
                if w.timer <= 0 { w.state = .toStore }
            case .resting:
                w.timer -= dt
                if w.timer <= 0 { w.state = .toWork }
            }
            w.rig.update(dt: dt, speed: speed)
            w.rig.node.position = pos3(w.pos)
        }
    }

    // MARK: Frame loop

    func step(_ link: CADisplayLink) {
        guard ready else { return }
        let now = link.timestamp
        let dt = lastTimestamp == 0 ? 1.0 / 60 : min(now - lastTimestamp, 1.0 / 20)
        lastTimestamp = now
        time += dt
        runTimers()
        syncOverlaySize()
        handleCommands()
        let playing = model.started && model.panel == nil
        // Behind a panel the valley stands still: stop redrawing it (saves battery, keeps the panel smooth).
        let frozen = model.panel != nil || model.showCreator
        if let view, view.rendersContinuously == frozen {
            view.rendersContinuously = !frozen
            view.isPlaying = !frozen
        }
        if frozen { return }
        if playing {
            moveHero(dt)
            let fighting = updateCombat(dt)
            if !fighting { updateGathering(dt) }
            updateNodes()
            updateEnemies(dt)
            updateDayCycle(dt)
            updateVillagers(dt)
            slowTimer += dt
            if slowTimer > 1 {
                slowTimer = 0
                everySecond()
            }
        } else {
            hero.update(dt: dt, speed: 0)
            if !model.started { updateVillagers(dt) }
        }
        updateTreeFade()
        placeCamera(dt: dt, snap: false)
        updateFloaters(dt)
        animateWater(dt)
    }

    private func after(_ delay: Double, _ action: @escaping () -> Void) {
        timers.append((at: time + delay, action: action))
    }

    private func tween(_ node: SCNNode, _ duration: Double, _ apply: @escaping (SCNNode, Float) -> Void) {
        tweens.append((node: node, start: time, duration: duration, apply: apply))
    }

    private func runTimers() {
        if !timers.isEmpty {
            let due = timers.filter { $0.at <= time }
            timers.removeAll { $0.at <= time }
            due.forEach { $0.action() }
        }
        for i in tweens.indices.reversed() {
            let t = tweens[i]
            let k = Float(min(1, (time - t.start) / t.duration))
            t.apply(t.node, k)
            if k >= 1 { tweens.remove(at: i) }
        }
    }

    private func syncOverlaySize() {
        guard let view, view.bounds.size != overlay.size, view.bounds.width > 0 else { return }
        overlay.size = view.bounds.size
    }

    private func handleCommands() {
        guard !model.commands.isEmpty else { return }
        let commands = model.commands
        model.commands = []
        for command in commands {
            switch command {
            case .buildingsChanged:
                refreshBuildings()
            case .bridgeBuilt(let id):
                addBridge(id, animated: true)
            case .respawn:
                knockOut()
            case .villagersChanged:
                refreshVillagers()
            case .heroChanged:
                rebuildHero()
            }
        }
    }

    private func rebuildHero() {
        guard let look = model.state.hero, look != heroLook else { return }
        heroLook = look
        let old = hero
        hero = HumanRig(look: look, role: .hero)
        hero.node.position = old.node.position
        hero.heading = old.heading
        old.node.removeFromParentNode()
        lantern.removeFromParentNode()
        hero.node.addChildNode(lantern)
        root.addChildNode(hero.node)
    }

    private var waterNode: SCNNode? { root.childNode(withName: "water", recursively: true) }
    private var waterOffset = 0.0

    private func animateWater(_ dt: Double) {
        waterOffset += dt * 0.018
        let shift = SCNMatrix4MakeTranslation(Float(waterOffset), Float(waterOffset * 0.6), 0)
        Look.water.normal.contentsTransform = SCNMatrix4Mult(SCNMatrix4MakeScale(18, 11, 1), shift)
    }

    // MARK: Hero

    private func moveHero(_ dt: Double) {
        let stick = model.stick
        let length = min(1, Double(hypot(stick.dx, stick.dy)))
        heroSpeed += ((length > 0.08 ? length : 0) - heroSpeed) * min(1, dt * 12)
        if length > 0.08 {
            let speed = Stats.speed(boots: model.state.level(.boots)) * (model.state.isFull ? 0.85 : 1)
            let dir = SIMD2(Double(stick.dx), Double(stick.dy)) / max(length, 0.0001)
            let move = dir * speed * length * dt
            // Slide along obstacles: try each axis on its own.
            if walkable(SIMD2(heroPos.x + move.x, heroPos.y)) { heroPos.x += move.x }
            if walkable(SIMD2(heroPos.x, heroPos.y + move.y)) { heroPos.y += move.y }
            hero.heading = Float(atan2(dir.x, -dir.y))
            dustTimer += dt
            if dustTimer > 0.3 {
                dustTimer = 0
                footDust()
            }
        }
        hero.update(dt: dt, speed: heroSpeed)
        hero.node.position = pos3(heroPos)
        let t = tileOf(heroPos)
        let zone = WorldMap.zone(col: t.x, row: t.y)
        if model.zone != zone { model.zone = zone }
        leaves.birthRate = zone == .oldForest ? 2.5 : 0
        leafEmitter.position = SCNVector3(Float(heroPos.x), 4, Float(-heroPos.y) + 2)
        let nowInBase = simd_length(heroPos - Self.c) < WorldMap.baseRadius + 0.9
        if nowInBase && !inBase { enteredBase() }
        inBase = nowInBase
        var place: Place? = nowInBase ? .base : nil
        for site in WorldMap.bridges where !model.state.bridges.contains(site.id) {
            if simd_length(heroPos - bridgeCenter(site.id)) < 2.7 { place = .bridge(site.id) }
        }
        let river = Ground.riverDistance(heroPos)
        if place == nil, river < 1.85, river > 0.9 { place = .river }
        if model.place != place { withAnimation(.snappy) { model.place = place } }
        if simd_length(heroPos - lastDebug) > 0.15 {
            lastDebug = heroPos
            if LaunchOptions.isUITesting { model.debugPosition = String(format: "%.1f %.1f", heroPos.x, heroPos.y) }
        }
    }

    private func enteredBase() {
        let moved = model.state.unload()
        guard !moved.isEmpty else { return }
        let text = moved.sorted { $0.key.basePrice < $1.key.basePrice }.map { "\($0.key.emoji)\($0.value)" }.joined(separator: " ")
        model.toast("Guardado en el almacén: \(text)", "shippingbox.fill")
        model.hapticsTick += 1
        model.progressChanged()
    }

    private func footDust() {
        let p = pos3(heroPos, lift: 0.02)
        let onEarth = simd_length(heroPos - Self.c) < 5.4 || Ground.pathDistance(heroPos) < 0.5 || Ground.riverDistance(heroPos) < 2
        let system = Particles.dust(onEarth ? UIColor(hex: 0xC9B08A, alpha: 0.8) : UIColor(hex: 0xA8C080, alpha: 0.4))
        scene.addParticleSystem(system, transform: SCNMatrix4MakeTranslation(p.x, p.y, p.z))
    }

    private func knockOut() {
        model.state.knockedOut()
        model.health = model.state.maxHealth
        heroPos = Self.c + SIMD2(1.4, -1.2)
        hero.node.position = pos3(heroPos)
        hero.node.opacity = 0
        hero.node.runAction(.fadeIn(duration: 0.6))
        invulnerable = 2
        model.toast("Te has desmayado: pierdes la mitad de la mochila", "bandage.fill", tint: Palette.bad)
        model.save()
    }

    // MARK: Gathering

    private func updateGathering(_ dt: Double) {
        var best: Int?
        var bestDistance = 1.2
        for (i, live) in nodes.enumerated() where live.respawnAt == nil {
            if live.node.zone != .clearing && !model.state.bridges.contains(0) { continue }
            let d = simd_length(live.point - heroPos)
            if d < bestDistance { bestDistance = d; best = i }
        }
        guard let index = best else {
            gatherTimer = 0
            if heroSpeed > 0.3, hero.tool != .none, time - lastGather > 3 { hero.setTool(.none) }
            return
        }
        let kind = nodes[index].node.kind
        hero.setTool(kind == .rock ? .pickaxe : kind == .tree || kind == .goldenTree ? .axe : .sickle)
        if heroSpeed < 0.2 {
            let d = nodes[index].point - heroPos
            hero.heading = Float(atan2(d.x, -d.y))
        }
        gatherTimer += dt
        let interval = Stats.gatherInterval(axe: model.state.level(.axe))
        guard gatherTimer >= interval else { return }
        gatherTimer = 0
        hero.strike(duration: min(0.5, interval * 0.9))
        let delay = min(0.5, interval * 0.9) * 0.5
        after(delay) { [weak self] in self?.hit(index, strength: 1) }
    }

    private func hit(_ index: Int, strength: Int) {
        guard nodes.indices.contains(index), nodes[index].respawnAt == nil else { return }
        let kind = nodes[index].node.kind
        let item = kind.item
        if model.state.isFull && item != .goldenLog {
            if time - fullWarned > 6 {
                fullWarned = time
                model.toast("Mochila llena: vuelve al pueblo", "backpack.fill", tint: Palette.gold)
            }
            return
        }
        let holder = nodes[index].holder
        holder.removeAction(forKey: "wobble")
        holder.runAction(.sequence([.rotateBy(x: 0.06, y: 0, z: 0.05, duration: 0.06), .rotateBy(x: -0.06, y: 0, z: -0.05, duration: 0.18)]), forKey: "wobble")
        let point = pos3(nodes[index].point, lift: kind == .tree || kind == .goldenTree ? 0.6 : 0.25)
        switch kind {
        case .tree: burst(at: point, color: UIColor(hex: 0xC9A06A), count: 8, leaf: false); burst(at: SCNVector3(point.x, point.y + 0.9, point.z), color: UIColor(hex: 0x6FA84A), count: 7, leaf: true)
        case .goldenTree: burst(at: point, color: UIColor(hex: Look.Hex.gold), count: 14)
        case .rock: burst(at: point, color: UIColor(hex: Look.Hex.stoneLight), count: 10)
        case .bush: burst(at: point, color: UIColor(hex: Look.Hex.berry), count: 8)
        case .mushroom: burst(at: point, color: UIColor(hex: Look.Hex.cap), count: 6)
        }
        combo = time - lastGather < 1.8 ? combo + 1 : 1
        lastGather = time
        var amount = strength
        if combo > 0 && combo.isMultiple(of: 8) {
            amount += 1
            floating("¡Racha ×\(combo)!", at: SCNVector3(Float(heroPos.x), height(heroPos) + 1.4, Float(-heroPos.y)), color: UIColor(hex: Look.Hex.gold), size: 20)
        }
        if combo > model.state.counters.bestCombo { model.state.counters.bestCombo = combo }
        let got = model.state.pick(item, amount)
        if got > 0 { floating("+\(got) \(item.emoji)", at: SCNVector3(point.x, point.y + 0.7, point.z), color: .white) }
        model.hapticsTick += 1
        nodes[index].hitsLeft -= strength
        guard nodes[index].hitsLeft <= 0 else { return }
        if let bonus = kind.bonus {
            model.state.pick(bonus.item, bonus.count)
            model.state.counters.goldenTrees += 1
            floating("+\(bonus.count) \(bonus.item.emoji) ¡Tronco dorado!", at: SCNVector3(point.x, point.y + 1.2, point.z), color: UIColor(hex: Look.Hex.gold), size: 20)
        }
        nodes[index].respawnAt = time + kind.respawn
        holder.childNodes.forEach { $0.removeFromParentNode() }
        if kind == .tree || kind == .goldenTree {
            // The tree topples, then leaves a stump.
            let fallen = prop(for: nodes[index].node, depleted: false)
            let away = simd_normalize(nodes[index].point - heroPos + SIMD2(0.001, 0))
            holder.addChildNode(fallen)
            fallen.runAction(.sequence([.rotateBy(x: CGFloat(-away.y) * 1.5, y: 0, z: CGFloat(-away.x) * 1.5, duration: 0.7),
                                        .fadeOut(duration: 0.4), .removeFromParentNode()]))
            holder.addChildNode(prop(for: nodes[index].node, depleted: true))
        } else if kind != .mushroom {
            holder.addChildNode(prop(for: nodes[index].node, depleted: true))
        }
        model.progressChanged()
    }

    private func updateNodes() {
        for i in nodes.indices {
            guard let at = nodes[i].respawnAt, time >= at else { continue }
            nodes[i].respawnAt = nil
            nodes[i].hitsLeft = nodes[i].node.kind.hits
            let holder = nodes[i].holder
            holder.childNodes.forEach { $0.removeFromParentNode() }
            let grown = prop(for: nodes[i].node, depleted: false)
            grown.scale = SCNVector3(0.1, 0.1, 0.1)
            grown.runAction(.scale(to: 1, duration: 0.5))
            holder.addChildNode(grown)
        }
    }

    // MARK: Combat

    private func updateCombat(_ dt: Double) -> Bool {
        attackTimer += dt
        heavyTimer = max(0, heavyTimer - dt)
        invulnerable = max(0, invulnerable - dt)
        let ready = heavyTimer == 0
        if model.heavyReady != ready { model.heavyReady = ready }
        if model.heavyRequested {
            model.heavyRequested = false
            if ready { heavyStrike() }
        }
        let target = enemies.filter { $0.health > 0 }.min { simd_length($0.pos - heroPos) < simd_length($1.pos - heroPos) }
        guard let enemy = target, simd_length(enemy.pos - heroPos) < Combat.attackRange else { return false }
        hero.setTool(.sword)
        let d = enemy.pos - heroPos
        hero.heading = Float(atan2(d.x, -d.y))
        if attackTimer >= Combat.attackInterval {
            attackTimer = 0
            hero.strike(duration: 0.4)
            let hit = Combat.hit(sword: model.state.level(.sword), roll: rng.unit())
            damage(enemy, Double(hit.damage), critical: hit.critical, knock: 0.3)
        }
        return true
    }

    private func heavyStrike() {
        heavyTimer = Combat.heavyCooldown
        hero.setTool(.sword)
        hero.strike(duration: 0.35)
        let ring = SCNNode(geometry: SCNTorus(ringRadius: 1, pipeRadius: 0.035))
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = UIColor(white: 1, alpha: 0.9)
        m.emission.contents = UIColor.white
        ring.geometry?.materials = [m]
        ring.position = pos3(heroPos, lift: 0.08)
        ring.scale = SCNVector3(0.2, 1, 0.2)
        root.addChildNode(ring)
        let r = Float(Combat.heavyRadius)
        tween(ring, 0.25) { node, k in
            let s = 0.2 + (r - 0.2) * k
            node.scale = SCNVector3(s, 1, s)
        }
        ring.runAction(.sequence([.fadeOut(duration: 0.3), .removeFromParentNode()]))
        burst(at: pos3(heroPos, lift: 0.1), color: UIColor(hex: 0xD9C9A8), count: 18, speed: 2.2)
        shake = 0.18
        model.hapticsTick += 1
        for enemy in enemies where enemy.health > 0 && simd_length(enemy.pos - heroPos) < Combat.heavyRadius {
            damage(enemy, Double(Stats.damage(sword: model.state.level(.sword)) * Combat.heavyMultiplier), critical: true, knock: 1)
        }
        if let index = nodes.indices.filter({ nodes[$0].respawnAt == nil }).min(by: { simd_length(nodes[$0].point - heroPos) < simd_length(nodes[$1].point - heroPos) }),
           simd_length(nodes[index].point - heroPos) < 1.3,
           nodes[index].node.zone == .clearing || model.state.bridges.contains(0) {
            hit(index, strength: min(2, nodes[index].hitsLeft))
        }
    }

    private func damage(_ enemy: Enemy, _ amount: Double, critical: Bool, knock: Double) {
        enemy.health -= amount
        let top = pos3(enemy.pos, lift: enemy.kind.isBoss ? 1.6 : 1.0)
        floating(critical ? "\(Int(amount))!" : "\(Int(amount))", at: top, color: critical ? UIColor(hex: Look.Hex.gold) : .white, size: critical ? 22 : 17)
        burst(at: pos3(enemy.pos, lift: 0.5), color: UIColor(white: 0.92, alpha: 1), count: 5, speed: 1.2, size: 0.035)
        enemy.rig.node.runAction(.sequence([.scale(to: 1.08, duration: 0.05), .scale(to: 1, duration: 0.12)]))
        let away = enemy.pos - heroPos
        let len = max(0.001, simd_length(away))
        let pushed = enemy.pos + away / len * knock * (enemy.kind.isBoss ? 0.2 : 1)
        if walkable(pushed) { enemy.pos = pushed }
        enemy.barBack.alpha = 1
        enemy.barFill.xScale = max(0, CGFloat(enemy.health / Double(enemy.kind.health)))
        if enemy.kind.isBoss { model.boss = (Int(max(0, enemy.health)), enemy.kind.health) }
        if enemy.health <= 0 { kill(enemy) }
    }

    private func kill(_ enemy: Enemy) {
        burst(at: pos3(enemy.pos, lift: 0.4), color: UIColor(hex: 0xBFB6A8), count: enemy.kind.isBoss ? 40 : 14, speed: 1.8)
        floating("+\(enemy.kind.coins) 🪙", at: pos3(enemy.pos, lift: 1.2), color: UIColor(hex: Look.Hex.gold), size: 18)
        enemy.rig.node.runAction(.sequence([.group([.fadeOut(duration: 0.5), .rotateBy(x: 0, y: 0, z: 1.4, duration: 0.5)]), .removeFromParentNode()]))
        enemy.barBack.removeFromParent()
        let drops = model.state.defeated(enemy.kind)
        if !drops.isEmpty {
            let text = drops.map { "+\($0.value) \($0.key.emoji)" }.joined(separator: " ")
            floating(text, at: pos3(enemy.pos, lift: 1.6), color: .white, size: 16)
        }
        model.hapticsTick += 1
        if enemy.kind.isBoss {
            model.boss = nil
            shake = 0.35
            for m in mist { m.runAction(.fadeOpacity(to: 0.6, duration: 3)) }
            model.celebrate("¡Has vencido al Oso Pardo!", "El paso del segundo río queda libre. La Cantera abrirá en la próxima actualización.", "crown.fill", tint: Palette.gold)
        }
        model.progressChanged()
    }

    private func spawnBossIfNeeded() {
        guard model.state.bridges.contains(0), !model.state.counters.bossesDefeated.contains(.bear),
              !enemies.contains(where: { $0.kind == .bear }) else { return }
        add(Enemy(kind: .bear, at: Ground.lair, raid: false))
    }

    private func add(_ enemy: Enemy) {
        enemy.rig.node.position = pos3(enemy.pos)
        enemy.rig.node.scale = SCNVector3(0.2, 0.2, 0.2)
        enemy.rig.node.runAction(.scale(to: 1, duration: 0.35))
        root.addChildNode(enemy.rig.node)
        overlay.addChild(enemy.barBack)
        enemies.append(enemy)
    }

    private func updateEnemies(_ dt: Double) {
        for enemy in enemies where enemy.health > 0 {
            var target: SIMD2<Double>
            var speed = enemy.kind.speed
            let toHero = simd_length(enemy.pos - heroPos)
            if enemy.raid {
                target = toHero < 2.7 ? heroPos : Self.c
            } else if toHero < enemy.kind.sight && !inBase && simd_length(enemy.home - heroPos) < 10 {
                target = heroPos
            } else {
                enemy.wanderTimer -= dt
                if enemy.wanderTimer <= 0 || simd_length(enemy.pos - enemy.wanderTarget) < 0.15 {
                    enemy.wanderTimer = 2 + rng.unit() * 3
                    enemy.wanderTarget = enemy.home + SIMD2(rng.r(-2, 2), rng.r(-2, 2))
                }
                target = enemy.wanderTarget
                speed *= 0.45
            }
            if enemy.kind.isBoss { bossMoves(enemy, dt, target: &target, speed: &speed) }
            let reach = enemy.kind.reach
            var moving = 0.0
            if simd_length(enemy.pos - target) > reach * 0.8 || enemy.dashLeft > 0 {
                var dir = target - enemy.pos
                if enemy.dashLeft > 0 { dir = enemy.dashDirection }
                let len = max(0.001, simd_length(dir))
                let step = enemy.pos + dir / len * speed * dt
                if walkable(step) { enemy.pos = step }
                if speed > 0 {
                    enemy.rig.heading = Float(atan2(dir.x, -dir.y))
                    moving = min(1, speed / 2.2)
                }
            } else {
                let d = heroPos - enemy.pos
                enemy.rig.heading = Float(atan2(d.x, -d.y))
            }
            enemy.speedNow += (moving - enemy.speedNow) * min(1, dt * 10)
            enemy.rig.update(dt: dt, speed: enemy.speedNow)
            enemy.rig.node.position = pos3(enemy.pos)
            // Attacks.
            enemy.attackTimer -= dt
            if enemy.dashLeft > 0 && !enemy.hitThisDash && toHero < reach {
                enemy.hitThisDash = true
                hurt(enemy.kind.damage * 2)
            } else if enemy.attackTimer <= 0 {
                if toHero < reach {
                    enemy.attackTimer = enemy.kind.attackInterval
                    enemy.rig.strike()
                    hurt(enemy.kind.damage)
                } else if enemy.raid && simd_length(enemy.pos - Self.c) < reach + 0.4 && campfireHealth > 0 {
                    enemy.attackTimer = enemy.kind.attackInterval
                    enemy.rig.strike()
                    campfireHealth = max(0, campfireHealth - enemy.kind.damage)
                    burst(at: pos3(Self.c, lift: 0.3), color: UIColor(hex: 0xFF9A4A), count: 6)
                    if campfireHealth == 0 { campfireOut() }
                }
            }
        }
        enemies.removeAll { $0.health <= 0 }
        // The Old Forest keeps a few animals roaming once it is open.
        if model.state.bridges.contains(0) {
            forestSpawnTimer -= dt
            if forestSpawnTimer <= 0 && enemies.filter({ !$0.raid && !$0.kind.isBoss }).count < 7 {
                forestSpawnTimer = 12
                let spots: [SIMD2<Double>] = [SIMD2(27.5, 6.5), SIMD2(30.5, 22.5), SIMD2(35.5, 12.5), SIMD2(38.5, 25.5), SIMD2(41.5, 4.5), SIMD2(33.5, 18.5), SIMD2(26.5, 26.5)]
                let spot = rng.pick(spots)
                if simd_length(spot - heroPos) > 6 {
                    add(Enemy(kind: rng.unit() < 0.55 ? .wolf : .boar, at: spot, raid: false))
                }
            }
        }
    }

    private func bossMoves(_ boss: Enemy, _ dt: Double, target: inout SIMD2<Double>, speed: inout Double) {
        let distance = simd_length(boss.pos - heroPos)
        let near = distance < boss.kind.sight
        if near, model.boss == nil { model.boss = (Int(boss.health), boss.kind.health) }
        if !near, model.boss != nil, distance > boss.kind.sight * 1.6 { model.boss = nil }
        if boss.dashLeft > 0 {
            boss.dashLeft -= dt
            speed = 7.5
            return
        }
        if boss.telegraph > 0 {
            boss.telegraph -= dt
            speed = 0
            target = boss.pos
            if boss.telegraph <= 0 {
                boss.dashLeft = 0.45
                boss.hitThisDash = false
                boss.dashDirection = heroPos - boss.pos
                boss.rig.node.childNode(withName: "warning", recursively: false)?.removeFromParentNode()
            }
            return
        }
        guard near else { return }
        boss.dashTimer -= dt
        if boss.dashTimer <= 0 {
            boss.dashTimer = 4.5
            boss.telegraph = 0.7
            let ring = SCNNode(geometry: SCNCylinder(radius: 1.1, height: 0.01))
            let m = SCNMaterial()
            m.lightingModel = .constant
            m.diffuse.contents = UIColor(hex: 0xFF3B3B, alpha: 0.45)
            m.blendMode = .alpha
            ring.geometry?.materials = [m]
            ring.name = "warning"
            ring.position = SCNVector3(0, 0.05, 0)
            boss.rig.node.addChildNode(ring)
            ring.runAction(.repeatForever(.sequence([.fadeOpacity(to: 0.3, duration: 0.15), .fadeOpacity(to: 1, duration: 0.15)])))
            floating("!", at: pos3(boss.pos, lift: 2.2), color: UIColor(hex: 0xFF5A6E), size: 34)
        }
        if !boss.summoned && boss.health < Double(boss.kind.health) / 2 {
            boss.summoned = true
            for dx in [-1.2, 1.2] { add(Enemy(kind: .wolf, at: boss.pos + SIMD2(dx, 0.8), raid: false)) }
            floating("¡Ruge!", at: pos3(boss.pos, lift: 2.4), color: .white, size: 24)
            shake = 0.2
        }
    }

    private func hurt(_ amount: Int) {
        guard invulnerable == 0 else { return }
        invulnerable = 0.25
        model.health = max(0, model.health - amount)
        model.hurtTick += 1
        shake = max(shake, 0.08)
        hero.flinch(1)
        after(0.15) { [weak self] in self?.hero.flinch(0) }
        if model.health == 0 { knockOut() }
    }

    // MARK: Day, night and raids

    private func updateDayCycle(_ dt: Double) {
        clock += dt
        let isNight = DayCycle.isNight(clock: clock)
        if isNight != model.isNight {
            model.isNight = isNight
            isNight ? nightFalls() : dawn()
        }
        let dark = Float(DayCycle.darkness(clock: clock) / 0.62)
        let t = clock.truncatingRemainder(dividingBy: DayCycle.length)
        var warm: Float = 0
        if t > DayCycle.dayLength - 45, t < DayCycle.dayLength { warm = Float((t - (DayCycle.dayLength - 45)) / 45) }
        if t < 30 { warm = Float(1 - t / 30) * 0.5 }
        warm *= 1 - dark
        if abs(dark - night) > 0.002 || dt == 0 || warm > 0 {
            night = dark
            applyLight(warm: warm)
        }
        // The campfire flickers.
        // The campfire only lights things up once the sun goes down.
        campLight.light?.intensity = CGFloat(night * 38) * CGFloat(0.85 + 0.15 * sin(time * 17) * sin(time * 7.3))
        let seconds = Int(DayCycle.secondsToChange(clock: clock))
        if seconds != reportedSeconds {
            reportedSeconds = seconds
            model.secondsToChange = seconds
        }
        if let plan = raidPlan, raidSpawned < plan.total {
            raidSpawnTimer -= dt
            if raidSpawnTimer <= 0 {
                raidSpawnTimer = 1.6
                let kind: EnemyKind = raidSpawned < plan.bandits ? .bandit : .wolf
                let edges: [SIMD2<Double>] = [SIMD2(2, 6.5), SIMD2(2, 15.5), SIMD2(2, 24.5), SIMD2(8.5, 2), SIMD2(8.5, 28.5), SIMD2(15.5, 2.5), SIMD2(15.5, 28)]
                add(Enemy(kind: kind, at: rng.pick(edges), raid: true))
                raidSpawned += 1
            }
        }
        if let plan = raidPlan {
            let alive = enemies.filter { $0.raid && $0.health > 0 }.count + (plan.total - raidSpawned)
            let full = Stats.campfireHealth(palisade: model.state.level(.palisade))
            if model.raid?.enemies != alive || model.raid?.campfire != campfireHealth { model.raid = (alive, campfireHealth, full) }
            if alive == 0 && raidSpawned == plan.total { endRaid(early: true) }
        }
        towersFire(dt)
    }

    private func mix(_ a: Float, _ b: Float, _ t: Float) -> Float { a + (b - a) * max(0, min(1, t)) }

    private func applyLight(warm: Float) {
        let n = night
        let sunR = mix(mix(1, 1, warm), 0.55, n), sunG = mix(mix(0.96, 0.72, warm), 0.65, n), sunB = mix(mix(0.9, 0.45, warm), 1, n)
        sun.light?.color = UIColor(red: CGFloat(sunR), green: CGFloat(sunG), blue: CGFloat(sunB), alpha: 1)
        sun.light?.intensity = CGFloat(mix(mix(1050, 800, warm), 140, n))
        ambient.light?.intensity = CGFloat(mix(280, 110, n))
        ambient.light?.color = UIColor(red: CGFloat(mix(0.78, 0.35, n)), green: CGFloat(mix(0.84, 0.42, n)), blue: CGFloat(mix(0.93, 0.7, n)), alpha: 1)
        scene.lightingEnvironment.intensity = CGFloat(mix(1.1, 0.18, n))
        let fog = UIColor(red: CGFloat(mix(mix(0.79, 0.95, warm), 0.1, n)), green: CGFloat(mix(mix(0.86, 0.75, warm), 0.13, n)),
                          blue: CGFloat(mix(mix(0.88, 0.6, warm), 0.25, n)), alpha: 1)
        scene.fogColor = fog
        scene.background.contents = fog
        Look.window.emission.intensity = CGFloat(0.12 + n * 1.1)
        fireflies.birthRate = CGFloat(n * 7)
        lantern.light?.intensity = CGFloat(n * 18)
        for torch in towerLights {
            torch.light?.intensity = CGFloat(n * 28)
            torch.isHidden = n < 0.05
        }
    }

    private func nightFalls() {
        guard model.state.tutorialDone else { return }
        let plan = RaidPlan(night: model.state.night + 1)
        raidPlan = plan
        raidSpawned = 0
        raidSpawnTimer = 2
        campfireHealth = Stats.campfireHealth(palisade: model.state.level(.palisade))
        fireSystem.birthRate = 80
        model.toast("¡Anochece! \(plan.total) bandidos y lobos vienen a por la hoguera", "moon.stars.fill", tint: Palette.secondary)
        model.hapticsTick += 1
    }

    private func dawn() {
        if raidPlan != nil { endRaid(early: false) }
    }

    private func endRaid(early: Bool) {
        guard raidPlan != nil else { return }
        let standing = campfireHealth > 0
        for enemy in enemies where enemy.raid {
            enemy.health = 0
            burst(at: pos3(enemy.pos, lift: 0.4), color: UIColor(hex: 0xBFB6A8), count: 8)
            enemy.rig.node.runAction(.sequence([.fadeOut(duration: 0.5), .removeFromParentNode()]))
            enemy.barBack.removeFromParent()
        }
        enemies.removeAll { $0.raid }
        raidPlan = nil
        model.raid = nil
        fireSystem.birthRate = 80
        let reward = model.state.nightEnded(campfireStanding: standing)
        if standing {
            model.celebrate("¡La hoguera resiste!", "Noche \(model.state.night) superada · +\(reward) 🪙", "sun.max.fill", tint: Palette.gold)
        } else {
            model.celebrate("Los bandidos se llevaron parte del almacén", "Mejora la empalizada y construye torres para la próxima noche.", "flame", tint: Palette.bad)
        }
        if early, DayCycle.isNight(clock: clock) {
            clock += DayCycle.secondsToChange(clock: clock)
        }
        model.progressChanged()
    }

    private func campfireOut() {
        fireSystem.birthRate = 8
        shake = 0.15
        model.toast("¡La hoguera se apaga!", "flame", tint: Palette.bad)
        endRaid(early: true)
    }

    private func towersFire(_ dt: Double) {
        guard !towerNodes.isEmpty, raidPlan != nil || enemies.contains(where: { simd_length($0.pos - Self.c) < 6 }) else { return }
        let damage = Double(Stats.towerDamage(level: model.state.level(.tower)))
        for tower in towerNodes {
            if tower.action(forKey: "cooldown") != nil { continue }
            let towerMap = SIMD2(Double(tower.position.x), Double(-tower.position.z))
            guard let enemy = enemies.filter({ $0.health > 0 && simd_length($0.pos - towerMap) < 5 })
                .min(by: { simd_length($0.pos - towerMap) < simd_length($1.pos - towerMap) }) else { continue }
            tower.runAction(.wait(duration: 1.0), forKey: "cooldown")
            let arrow = Props.arrow()
            let from = tower.position + SCNVector3(0, 1.9, 0)
            let to = pos3(enemy.pos, lift: 0.4)
            arrow.position = from
            arrow.look(at: to, up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 0, 1))
            root.addChildNode(arrow)
            arrow.runAction(.sequence([.move(to: to, duration: 0.28), .removeFromParentNode()]))
            after(0.28) { [weak self, weak enemy] in
                guard let self, let enemy, enemy.health > 0 else { return }
                self.damage(enemy, damage, critical: false, knock: 0.1)
            }
        }
    }

    // MARK: Once a second

    private func everySecond() {
        model.state.clock = clock
        let finished = model.state.collectJobs()
        for job in finished {
            model.toast("\(job.count) \(job.item.name.lowercased()) listas en el almacén", Recipe.making(job.item)?.station.symbol ?? "checkmark")
        }
        if !finished.isEmpty { model.progressChanged() }
        model.state.settleGarden()
        model.state.settleVillagers()
        spawnBossIfNeeded()
    }

    // MARK: Camera and effects

    private func placeCamera(dt: Double, snap: Bool) {
        let pitch: Float = 0.92
        var target: SIMD3<Float>
        var distance = Float(7.2 * model.zoom)
        var yaw: Float = 0
        if model.started {
            let ahead = SIMD2(Double(model.stick.dx), Double(model.stick.dy)) * 0.9
            let p = heroPos + ahead
            let cx = min(max(p.x, 5), Double(WorldMap.columns) - 5)
            let cy = min(max(p.y, 3), Double(WorldMap.rows) - 3)
            target = SIMD3(Float(cx), height(heroPos) + 0.5, Float(-cy))
        } else {
            // Title: a slow flight round the village.
            target = SIMD3(Float(Self.c.x), 0.6, Float(-Self.c.y))
            distance = 9
            yaw = Float(time * 0.06)
        }
        let k = snap ? 1 : Float(1 - exp(-dt * 6))
        camTarget += (target - camTarget) * k
        var offset = SIMD3<Float>(sin(yaw) * distance * cos(pitch), distance * sin(pitch), cos(yaw) * distance * cos(pitch))
        if shake > 0 {
            shake = max(0, shake - dt)
            let a = Float(shake) * 0.5
            offset += SIMD3(Float(rng.r(-1, 1)) * a, Float(rng.r(-1, 1)) * a, 0)
        }
        let eye = camTarget + offset
        cameraNode.position = SCNVector3(eye.x, eye.y, eye.z)
        cameraNode.eulerAngles = SCNVector3(-pitch, yaw, 0)
        sun.position = SCNVector3(camTarget.x - 6, camTarget.y + 14, camTarget.z + 8)
    }

    /// Trees between the camera and the hero turn see-through.
    private func updateTreeFade() {
        for live in nodes where live.node.kind == .tree || live.node.kind == .goldenTree {
            let d = live.point - heroPos
            let hides = model.started && d.y < -0.2 && d.y > -2.6 && abs(d.x) < 1.1
            let wanted: CGFloat = hides ? 0.35 : 1
            if abs(live.holder.opacity - wanted) > 0.01 {
                live.holder.opacity += (wanted - live.holder.opacity) * 0.15
            }
        }
    }

    private func burst(at point: SCNVector3, color: UIColor, count: CGFloat, leaf: Bool = false, speed: CGFloat = 1.6, size: CGFloat = 0.05) {
        let system = Particles.burst(color, count: count, speed: speed, size: leaf ? 0.08 : size, leaf: leaf)
        scene.addParticleSystem(system, transform: SCNMatrix4MakeTranslation(point.x, point.y, point.z))
    }

    private func floating(_ text: String, at point: SCNVector3, color: UIColor, size: CGFloat = 16) {
        let label = SKLabelNode(text: text)
        label.fontName = "AvenirNext-Heavy"
        label.fontSize = size
        label.fontColor = color
        label.verticalAlignmentMode = .center
        let shadow = SKLabelNode(text: text)
        shadow.fontName = label.fontName
        shadow.fontSize = size
        shadow.fontColor = UIColor(white: 0, alpha: 0.5)
        shadow.verticalAlignmentMode = .center
        shadow.position = CGPoint(x: 1.5, y: -1.5)
        shadow.zPosition = -1
        label.addChild(shadow)
        label.setScale(0.6)
        label.run(.scale(to: 1, duration: 0.15))
        overlay.addChild(label)
        floaters.append(Floater(label: label, world: point, life: 0.9))
        place(label, at: point)
    }

    private func place(_ node: SKNode, at point: SCNVector3) {
        guard let view else { return }
        let p = view.projectPoint(point)
        node.position = CGPoint(x: CGFloat(p.x), y: overlay.size.height - CGFloat(p.y))
        node.isHidden = p.z < 0 || p.z > 1
    }

    private func updateFloaters(_ dt: Double) {
        for i in floaters.indices.reversed() {
            floaters[i].age += dt
            floaters[i].world.y += Float(dt) * 0.9
            let f = floaters[i]
            place(f.label, at: f.world)
            f.label.alpha = CGFloat(max(0, min(1, (f.life - f.age) / 0.3)))
            if f.age >= f.life {
                f.label.removeFromParent()
                floaters.remove(at: i)
            }
        }
        for enemy in enemies where enemy.barBack.alpha > 0 || enemy.kind.isBoss {
            if enemy.kind.isBoss && enemy.barBack.alpha == 0 && simd_length(enemy.pos - heroPos) < enemy.kind.sight { enemy.barBack.alpha = 1 }
            place(enemy.barBack, at: pos3(enemy.pos, lift: enemy.kind.isBoss ? 1.75 : enemy.kind == .bandit ? 1.15 : 0.75))
        }
    }
}
