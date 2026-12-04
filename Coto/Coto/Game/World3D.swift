import SceneKit
import simd
import SpriteKit
import SwiftUI
import UIKit

/// An animal in the world.
@MainActor
final class Animal {
    enum Mode { case wander, flee, chase, telegraph, dash, dead }
    let kind: AnimalKind
    let rig: BeastRig
    let zone: Zone
    var pos: MapPoint
    var home: MapPoint
    var health: Double
    var mode = Mode.wander
    var target: MapPoint
    var timer = Double.random(in: 1...4)
    var attackTimer = 0.0
    var angryFor = 0.0
    var speedNow = 0.0
    var dashDir = SIMD2<Double>(0, 0)
    var heldByDog = false
    var deadFor = 0.0
    var dropped = false
    let slot: Int
    let barBack: SKSpriteNode
    let barFill: SKSpriteNode

    /// A rare golden animal: shines, leaves three times the pieces and a pile of coins.
    let golden: Bool

    init(kind: AnimalKind, zone: Zone, at p: MapPoint, slot: Int, golden: Bool = false) {
        self.kind = kind
        self.golden = golden
        self.zone = zone
        self.slot = slot
        pos = p
        home = p
        target = p
        health = kind.health
        rig = golden ? BeastRig.golden(kind) : BeastRig.make(kind)
        let width: CGFloat = kind.isBoss ? 0 : 34
        barBack = SKSpriteNode(color: UIColor(white: 0, alpha: 0.55), size: CGSize(width: width, height: 5))
        barFill = SKSpriteNode(color: UIColor(hex: 0x7AE06A), size: CGSize(width: max(0, width - 2), height: 3))
        barFill.anchorPoint = CGPoint(x: 0, y: 0.5)
        barFill.position = CGPoint(x: -(width - 2) / 2, y: 0)
        barBack.addChild(barFill)
        barBack.alpha = 0
    }

    var alive: Bool { mode != .dead }
}

/// Someone queueing at a business.
@MainActor
final class Shopper {
    enum Mode { case arriving, queued, leaving }
    let id: Int
    let station: StationKind
    let rig: HumanRig
    var pos: MapPoint
    var path: [MapPoint] = []
    var mode = Mode.arriving
    let bubble: SKLabelNode
    let vip: Bool
    var bag: SCNNode?

    init(id: Int, station: StationKind, customer: Customer, at p: MapPoint) {
        self.id = id
        self.station = station
        var rng = SplitMix(seed: customer.seed)
        rig = HumanRig.customer(look: HeroLook.random(&rng), seed: customer.seed)
        pos = p
        vip = customer.vip
        bubble = SKLabelNode(text: "")
        bubble.fontName = "AvenirNext-Heavy"
        bubble.fontSize = 15
        bubble.verticalAlignmentMode = .center
        let back = SKShapeNode(rectOf: CGSize(width: 58, height: 24), cornerRadius: 12)
        back.fillColor = UIColor(white: 1, alpha: 0.92)
        back.strokeColor = customer.vip ? UIColor(hex: 0xF7C948) : UIColor(white: 0, alpha: 0.12)
        back.lineWidth = customer.vip ? 2.5 : 1
        back.zPosition = -1
        back.name = "back"
        bubble.addChild(back)
        bubble.fontColor = UIColor(hex: 0x2A2420)
    }

    private var icon: SKSpriteNode?

    /// Shows the 3D icon of the wanted good at the bubble's left (nil hides it).
    func setIcon(_ good: Good?) {
        guard let good else { icon?.isHidden = true; return }
        let sprite = icon ?? SKSpriteNode()
        sprite.texture = GoodIcons.texture(good)
        sprite.size = CGSize(width: 24, height: 24)
        sprite.position = CGPoint(x: vip ? -8 : -12, y: 0)
        sprite.isHidden = false
        if icon == nil { bubble.addChild(sprite); icon = sprite }
    }
}

/// A hired hunter going about their work.
@MainActor
final class Hunter {
    enum Mode { case toZone, hunting, returning, delivering }
    var helper: Helper
    let rig: HumanRig
    var pos: MapPoint
    var path: [MapPoint] = []
    var mode = Mode.toZone
    var carry: [Good] = []
    var stack = SCNNode()
    weak var prey: Animal?
    var cooldown = 1.0
    var kills = 0

    init(helper: Helper, at p: MapPoint) {
        self.helper = helper
        pos = p
        rig = HumanRig(look: helper.look, role: .helper, seed: UInt64(helper.id + 5))
        rig.hold(.weapon(.rifle))
        rig.stackAnchor.addChildNode(stack)
        stack.scale = v3(1 / rig.unitScale, 1 / rig.unitScale, 1 / rig.unitScale)
    }
}

/// A piece moving through the air (meat to the back, a steak to a customer, bills to a pad).
struct Flight {
    let node: SCNNode
    let from: SCNVector3
    let to: () -> SCNVector3
    let start: Double
    let duration: Double
    let arc: Float
    let spin: Bool
    let land: () -> Void
}

/// A piece lying on the ground (the backpack was full).
@MainActor
struct Loose {
    let good: Good
    let node: SCNNode
    let pos: MapPoint
    var age = 0.0
}

/// Text floating up from the world, drawn crisp in the 2D overlay.
struct Floater {
    let label: SKLabelNode
    var world: SCNVector3
    var age = 0.0
    let life: Double
}

/// A purchase spot (zone gate or closed business).
@MainActor
final class PadSpot {
    let pad: Pad
    let node: SCNNode
    let label: SKLabelNode
    var shown = false
    init(pad: Pad, node: SCNNode, label: SKLabelNode) {
        self.pad = pad
        self.node = node
        self.label = label
    }
}

/// What each business shows: goods on the table and counter, the money pile, cook and cashier.
@MainActor
final class StationView {
    let kind: StationKind
    let root: SCNNode
    var kiosk: SCNNode?
    var construction: SCNNode?
    var inputs: [SCNNode] = []
    var outputs: [SCNNode] = []
    var bills: [SCNNode] = []
    var cook: HumanRig?
    var cashier: HumanRig?
    var smoke: SCNNode?
    init(kind: StationKind, root: SCNNode) {
        self.kind = kind
        self.root = root
    }
}

@MainActor
private final class FrameTicker: NSObject {
    weak var world: World3D?
    @objc func tick(_ link: CADisplayLink) { world?.step(link) }
}

/// The whole 3D game: terrain, town, businesses, customers, animals, helpers, light and weather.
/// The rules live in `GameState`; this class shows them and tells it what happens.
@MainActor
final class World3D: NSObject {
    let model: GameModel
    let scene = SCNScene()
    let overlay = SKScene(size: CGSize(width: 400, height: 800))
    let cameraNode = SCNNode()
    weak var view: SCNView?
    var zoneRoots: [Zone: SCNNode] = [:]
    /// Frame pacing: true while the game runs at a steady 60 Hz because 120 Hz was not being met.
    private var paced60 = false
    /// The hunter has been standing still for a moment: 60 Hz are enough (the picture hardly moves) and the iPhone
    /// stays cool. Back to 120 Hz the moment they move.
    private var restful = false
    /// How warm the iPhone is (0 normal, 1 warm, 2 hot, 3 very hot): the warmer, the lighter the drawing.
    private var heat = 0
    private var stillFor = 0.0
    private var pacingFrames = 0
    private var pacingMisses = 0
    private var pacingSince = 0.0
    /// Fun: kill streaks, the town's rush hour and treasure chests.
    var streak = Streak()
    var rush = RushHour()
    var chests: [(node: SCNNode, pos: MapPoint, zone: Zone)] = []
    var chestTimer = 40.0
    private var resolutionSet = LaunchOptions.isUITesting
    private var viewProjection = matrix_identity_float4x4
    private var transientEffects: [(system: SCNParticleSystem, until: Double)] = []
    private var prepared = LaunchOptions.isUITesting
    private(set) var ready = false

    let root = SCNNode()
    let sun = SCNNode()
    let ambient = SCNNode()
    var hero: HumanRig
    var heroPos: MapPoint
    var heroSpeed = 0.0
    var heroLook: HeroLook
    let heroStack = SCNNode()
    var stackNodes: [SCNNode] = []
    var stackGoods: [Good] = []
    var dog: BeastRig?
    var dogPos = MapPoint(0, 9)
    weak var dogTarget: Animal?
    var dogBite = 0.0
    var dogLook = 0.0
    var animals: [Animal] = []
    var respawns: [(zone: Zone, slot: Int, at: Double)] = []
    var bossRespawn: [AnimalKind: Double] = [:]
    var shoppers: [Int: Shopper] = [:]
    var leavingShoppers: [Shopper] = []
    var hunters: [Hunter] = []
    var flights: [Flight] = []
    var loose: [Loose] = []
    var floaters: [Floater] = []
    var pads: [PadSpot] = []
    var stations: [StationKind: StationView] = [:]
    var gates: [Zone: (left: SCNNode, right: SCNNode, sign: SCNNode?)] = [:]
    var obstacles: [(p: MapPoint, r: Double)] = []
    var fadeTrees: [(node: SCNNode, p: MapPoint)] = []
    /// Kiosk roofs, faded while the hero stands behind the counter so the camera sees them work.
    var fadeRoofs: [(node: SCNNode, p: MapPoint)] = []
    var lamps: [SCNNode] = []
    var truckNode: SCNNode?
    var truckX = 14.0
    var truckLeaving = false
    let truckLabel = SKLabelNode(text: "")
    let guide = SCNNode()
    let marker = SCNNode()
    let bobber = SCNNode()
    let snowEmitter = SCNNode()
    let moteEmitter = SCNNode()
    let leafEmitter = SCNNode()
    let fireflyEmitter = SCNNode()

    var ticker: AnyObject?
    var link: CADisplayLink?
    var lastTimestamp: CFTimeInterval = 0
    var time = 0.0
    var clock = 40.0
    var shootTimer = 0.0
    var aimHold = 0.0
    var fishTimer = 3.0
    var payTimer = 0.0
    var payCarry = 0.0
    var hudTimer = 0.0
    var saveTimer = 0.0
    var regenDelay = 0.0
    var regenCarry = 0.0
    var invulnerable = 0.0
    var shake = 0.0
    var night: Float = 0
    var camTarget = SIMD3<Float>(0, 0, 0)
    var lastPanelSpot: String?
    var inFlightToBack = 0
    var pendingActivity: Activity?
    var progressDirty = false
    var heroHealth: Double
    var lastDebug = MapPoint(-99, -99)
    var rng = SplitMix(seed: UInt64(Date().timeIntervalSince1970))
    var timers: [(at: Double, action: () -> Void)] = []
    static let dayLength = 300.0
    static let nightLength = 80.0

    var state: GameState {
        get { model.state }
        _modify { yield &model.state }
    }

    init(model: GameModel) {
        self.model = model
        heroPos = model.spawn ?? Map.spawn
        let look = model.state.hero ?? HeroLook()
        heroLook = look
        hero = HumanRig(look: look, role: .hunter, seed: 1)
        heroHealth = Double(model.state.maxHealth)
        super.init()
    }

    // MARK: Building

    func build() {
        guard !ready else { return }
        scene.rootNode.addChildNode(root)
        setupSky()
        root.addChildNode(Ground.build())
        setupLights()
        buildTown()
        buildStations()
        buildZones()
        buildPads()
        root.addChildNode(hero.node)
        hero.node.position = pos3(heroPos)
        hero.stackAnchor.addChildNode(heroStack)
        heroStack.scale = v3(1 / hero.unitScale, 1 / hero.unitScale, 1 / hero.unitScale)
        hero.hold(.weapon(state.weapon))
        refreshStack()
        refreshDog()
        refreshHunters()
        for kind in StationKind.allCases { refreshStation(kind) }
        guide.addChildNode(Props.guideArrow())
        guide.isHidden = true
        root.addChildNode(guide)
        marker.addChildNode(Props.marker())
        marker.isHidden = true
        root.addChildNode(marker)
        bobber.addChildNode(Props.bobber())
        bobber.isHidden = true
        root.addChildNode(bobber)
        setupWeather()
        truckLabel.fontName = "AvenirNext-Heavy"
        truckLabel.fontSize = 15
        truckLabel.fontColor = .white
        truckLabel.isHidden = true
        overlay.addChild(truckLabel)
        overlay.scaleMode = .resizeFill
        setupCamera()
        for zone in Zone.allCases where state.zones.contains(zone) { populate(zone, initial: true) }
        updateDayCycle(0)
        // A few customers of every kind, built now (behind the loading screen) and kept for when they are needed.
        if !LaunchOptions.isUITesting {
            HumanRig.prewarmCustomers()
            Sound.shared.warmUp()
            // The goods' icons are photographed once now, not when the first panel or bubble needs them.
            for g in Good.allCases { _ = GoodIcons.texture(g) }
        }
        ready = true
        model.loading = false
        let ticker = FrameTicker()
        ticker.world = self
        let link = CADisplayLink(target: ticker, selector: #selector(FrameTicker.tick(_:)))
        applyQuality(to: link)
        link.add(to: .main, forMode: .common)
        self.ticker = ticker
        self.link = link
    }

    func applyQuality(to link: CADisplayLink? = nil) {
        let l = link ?? self.link
        // The warmer the iPhone, the lighter the drawing: «Alta» drops to «Equilibrada» when it is warm, everything
        // to «Ahorro» when it is hot, and to 30 Hz when it is very hot. It goes back by itself once it cools down.
        let chosen = model.quality
        let q: Quality = heat >= 2 ? .battery : heat == 1 && chosen == .high ? .balanced : chosen
        if LaunchOptions.isUITesting {
            l?.preferredFrameRateRange = CAFrameRateRange(minimum: 4, maximum: 8, preferred: 6)
        } else {
            // 120 Hz only in «Alta» (and while the hunter moves). «Equilibrada» and «Ahorro»: a steady 60, half the work
            // of 120 for the GPU and the CPU (the biggest saving there is); 30 only when the iPhone is very hot.
            let fps: Float = heat >= 3 ? 30
                : q != .high || paced60 || restful || ProcessInfo.processInfo.isLowPowerModeEnabled ? 60 : 120
            l?.preferredFrameRateRange = fps == 120 ? CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120)
                                                    : CAFrameRateRange(minimum: fps, maximum: fps, preferred: fps)
            view?.preferredFramesPerSecond = Int(fps)
        }
        let fancy = q == .high && !LaunchOptions.isUITesting
        if let camera = cameraNode.camera {
            // HDR (a float picture and a tone-mapping pass) only in «Alta», where the bloom needs it.
            camera.wantsHDR = fancy
            camera.bloomIntensity = fancy ? 0.45 : 0
            // Soft contact darkening in corners and under eaves (only in high quality).
            camera.screenSpaceAmbientOcclusionIntensity = fancy ? 1.1 : 0
            camera.screenSpaceAmbientOcclusionRadius = 0.35
            camera.screenSpaceAmbientOcclusionBias = 0.03
            camera.screenSpaceAmbientOcclusionDepthThreshold = 0.25
            camera.screenSpaceAmbientOcclusionNormalThreshold = 0.3
        }
        if let light = sun.light {
            light.shadowMapSize = fancy ? CGSize(width: 2048, height: 2048) : CGSize(width: 1024, height: 1024)
            light.shadowSampleCount = fancy ? 4 : 1
            // «Ahorro» and the CI simulator: no shadow pass at all (every creature keeps its soft blob underneath).
            light.castsShadow = q != .battery && !LaunchOptions.isUITesting
        }
        view?.antialiasingMode = fancy ? .multisampling4X : .none
        // Pixels drawn: native (3×) in high quality, 2× in balanced (more than half the GPU work saved, the leaves and
        // grass cost the most), 1.5× when saving battery. The interface on top stays sharp.
        if let view, !LaunchOptions.isUITesting, let screen = view.window?.screen {
            let native = screen.nativeScale
            let wanted: CGFloat = q == .high ? native : q == .balanced ? min(native, 2) : min(native, 1.5)
            if abs(view.contentScaleFactor - wanted) > 0.01 { view.contentScaleFactor = wanted }
            resolutionSet = true
        }
    }

    func stop() {
        link?.invalidate()
        link = nil
        timers = []
    }

    private func setupSky() {
        scene.background.contents = Look.sky(night: false)
        scene.lightingEnvironment.contents = Look.sky(night: false)
        scene.lightingEnvironment.intensity = 1.1
        scene.fogStartDistance = 22
        scene.fogEndDistance = 60
        scene.fogDensityExponent = 1.4
        scene.fogColor = UIColor(hex: 0xCFE0E4)
    }

    func omni(color: UIColor, intensity: CGFloat, range: CGFloat) -> SCNLight? {
        guard !LaunchOptions.isUITesting else { return nil }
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
        light.intensity = 1050
        light.castsShadow = true
        light.shadowRadius = 2.5
        light.shadowColor = UIColor(red: 0.12, green: 0.12, blue: 0.3, alpha: 0.42)
        light.orthographicScale = 14
        light.zNear = 1
        light.zFar = 60
        light.automaticallyAdjustsShadowProjection = false
        light.shadowMode = .forward
        sun.light = light
        sun.eulerAngles = SCNVector3(-0.95, -0.45, 0)
        root.addChildNode(sun)
        let soft = SCNLight()
        soft.type = .ambient
        soft.intensity = 300
        soft.color = UIColor(hex: 0xC6D6EE)
        ambient.light = soft
        root.addChildNode(ambient)
    }

    private func setupCamera() {
        let camera = SCNCamera()
        camera.projectionDirection = .horizontal
        camera.fieldOfView = 52
        camera.zNear = 0.1
        camera.zFar = 60
        camera.wantsExposureAdaptation = false
        camera.exposureOffset = 0.1
        camera.bloomThreshold = 0.9
        camera.bloomBlurRadius = 8
        camera.vignettingIntensity = 0.3
        camera.vignettingPower = 0.8
        camera.saturation = 1.18
        camera.contrast = 0.1
        cameraNode.camera = camera
        scene.rootNode.addChildNode(cameraNode)
        applyQuality()
        let p = pos3(heroPos)
        camTarget = SIMD3(p.x, p.y, p.z)
        placeCamera(dt: 1, snap: true)
    }

    private func setupWeather() {
        snowEmitter.addParticleSystem(Particles.snow())
        moteEmitter.addParticleSystem(Particles.motes())
        let leaves = Particles.fallingLeaves()
        leafEmitter.addParticleSystem(leaves)
        fireflyEmitter.addParticleSystem(Particles.fireflies(area: 12))
        for e in [snowEmitter, moteEmitter, leafEmitter, fireflyEmitter] {
            e.isHidden = true
            root.addChildNode(e)
        }
    }

    // MARK: Coordinates

    func height(_ p: MapPoint) -> Float {
        // The bridge.
        if abs(p.x) < 1.3, Map.zone(at: p) == .river, abs(p.y - Map.riverY(x: p.x)) < Map.riverHalfWidth + 0.6 { return 0.08 }
        return Float(Ground.sampledHeight(p))
    }

    func pos3(_ p: MapPoint, lift: Float = 0) -> SCNVector3 {
        SCNVector3(Float(p.x), height(p) + lift, Float(-p.y))
    }

    func walkable(_ p: MapPoint) -> Bool {
        guard Map.walkable(p, open: state.zones) else { return false }
        for o in obstacles where abs(o.p.x - p.x) < o.r && abs(o.p.y - p.y) < o.r {
            if o.p.distance(to: p) < o.r { return false }
        }
        return true
    }

    /// Heading so a creature at `from` faces `to` (0 faces south, the camera).
    static func heading(from: MapPoint, to: MapPoint) -> Float {
        Float(atan2(to.x - from.x, -(to.y - from.y)))
    }

    // MARK: Frame loop

    func step(_ link: CADisplayLink) {
        guard ready else { return }
        let now = link.timestamp
        let raw = lastTimestamp == 0 ? 1.0 / 60 : now - lastTimestamp
        let dt = min(raw, LaunchOptions.isUITesting ? 0.2 : 1.0 / 20)
        pace(raw)
        lastTimestamp = now
        time += dt
        runTimers()
        syncOverlaySize()
        handleCommands()
        if !prepared, let view {
            // Upload every texture and compile every shader before they are first seen (no hitch when the hunter
            // walks into a new zone or a new kind of customer arrives).
            prepared = true
            applyQuality()  // now the view is on screen and knows its resolution
            var objects: [Any] = [scene]
            objects += HumanRig.pooledNodes
            view.prepare(objects, completionHandler: nil)
        }
        if let view, view.showsStatistics != model.showStats { view.showsStatistics = model.showStats }
        let frozen = model.panel != nil || model.showCreator || model.suspended
        if let view, view.rendersContinuously == frozen {
            view.rendersContinuously = !frozen
            view.isPlaying = !frozen
        }
        if frozen { return }
        let playing = model.started
        if playing {
            moveHero(dt)
            updateHunting(dt)
            updateDog(dt)
            updateFishing(dt)
            updateTown(dt)
            updatePads(dt)
            updateTruck(dt)
            updateLoose(dt)
            updateHealth(dt)
            updateFun(dt)
            if pendingActivity == nil && state.isFull { pendingActivity = .full }
            if model.activity != pendingActivity { model.activity = pendingActivity }
            pendingActivity = nil
        } else {
            hero.update(dt: dt, speed: 0)
        }
        updateAnimals(dt)
        updateBusinesses(dt, playing: playing)
        updateShoppers(dt)
        updateHunters(dt, playing: playing)
        updateFlights()
        updateStackSway(dt)
        updateDayCycle(dt)
        updateGuide()
        updateTreeFade()
        placeCamera(dt: dt, snap: false)
        cullZones()
        updateFloaters(dt)
        animateWater(dt)
        cleanEffects()
        hudTimer += dt
        if hudTimer > 0.2 {
            hudTimer = 0
            if !resolutionSet { applyQuality() }
            syncHUD()
        }
        saveTimer += dt
        if saveTimer > 20 {
            saveTimer = 0
            model.save()
        }
    }

    /// Watches the real frame times. More than 10 % of frames late at 120 Hz over two seconds, or a hot iPhone:
    /// steady 60 Hz for 30 s, then 120 Hz is tried again.
    private func pace(_ interval: Double) {
        guard !LaunchOptions.isUITesting, interval > 0, interval < 0.5 else { return }
        let heat = ProcessInfo.processInfo.thermalState.rawValue
        if heat != self.heat {
            self.heat = heat
            applyQuality()
        }
        let hot = heat >= 1
        // Only «Alta» runs at 120 Hz: the pacing below is for it alone.
        guard model.quality == .high else { return }
        let moving = heroSpeed > 0.05 || model.stick != .zero || shake > 0 || !flights.isEmpty
        stillFor = moving ? 0 : stillFor + interval
        // 60 Hz on the title screen and the character creator too (nothing moves fast there).
        let rest = !model.started || stillFor > 1.2
        if rest != restful {
            restful = rest
            applyQuality()
        }
        if restful { return }
        if paced60 {
            if !hot && time - pacingSince > 30 {
                paced60 = false
                pacingFrames = 0
                pacingMisses = 0
                applyQuality()
            }
            return
        }
        pacingFrames += 1
        if interval > 1.0 / 100 { pacingMisses += 1 }
        if hot || pacingFrames >= 240 {
            if hot || pacingMisses * 10 > pacingFrames {
                paced60 = true
                pacingSince = time
                applyQuality()
            }
            pacingFrames = 0
            pacingMisses = 0
        }
    }

    func after(_ delay: Double, _ action: @escaping () -> Void) {
        timers.append((at: time + delay, action: action))
    }

    private func runTimers() {
        guard !timers.isEmpty else { return }
        let due = timers.filter { $0.at <= time }
        timers.removeAll { $0.at <= time }
        due.forEach { $0.action() }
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
            case .heroChanged: rebuildHero()
            case .helpersChanged: refreshHunters()
            case .stationsChanged: StationKind.allCases.forEach(refreshStation)
            case .gearChanged:
                hero.hold(.weapon(state.weapon))
                refreshDog()
                refreshStack()
                heroHealth = min(Double(state.maxHealth), heroHealth + 1_000)
            case .teleport(let zone):
                heroPos = MapPoint(0, zone.south + 1.2)
                hero.node.position = pos3(heroPos)
                dogPos = MapPoint(0.8, heroPos.y - 0.6)
                placeCamera(dt: 1, snap: true)
                burst(at: pos3(heroPos, lift: 0.3), color: UIColor(hex: 0xFFE27A), count: 30)
            }
        }
        applyQuality()
        syncHUD()
    }

    private func rebuildHero() {
        guard let look = state.hero, look != heroLook else { return }
        heroLook = look
        let old = hero
        hero = HumanRig(look: look, role: .hunter, seed: 1)
        hero.node.position = old.node.position
        hero.heading = old.heading
        old.node.removeFromParentNode()
        heroStack.removeFromParentNode()
        hero.stackAnchor.addChildNode(heroStack)
        heroStack.scale = v3(1 / hero.unitScale, 1 / hero.unitScale, 1 / hero.unitScale)
        hero.hold(.weapon(state.weapon))
        root.addChildNode(hero.node)
    }

    private var waterOffset = 0.0
    private func animateWater(_ dt: Double) {
        // The river flows: its ripples drift downstream.
        waterOffset += dt * 0.12
        if waterOffset > 1000 { waterOffset -= 1000 }
        let shift = SCNMatrix4MakeTranslation(Float(waterOffset), Float(waterOffset * 0.6), 0)
        Look.water.normal.contentsTransform = SCNMatrix4Mult(SCNMatrix4MakeScale(18, 11, 1), shift)
    }

    // MARK: HUD

    func syncHUD() {
        if progressDirty {
            progressDirty = false
            model.progressChanged(save: false)
        }
        let health = Int(heroHealth.rounded())
        if model.health != health { model.health = health }  // equal writes still wake up SwiftUI
        model.refreshHUD()
        let z = Map.zone(at: heroPos)
        if model.zone != z { model.zone = z }
        if let boss = animals.first(where: { $0.kind.isBoss && $0.alive && $0.pos.distance(to: heroPos) < 9 }) {
            let info = (name: boss.kind.name, health: Int(boss.health), max: Int(boss.kind.health))
            if model.boss?.health != info.health || model.boss?.name != info.name { model.boss = info }
        } else if model.boss != nil {
            model.boss = nil
        }
        let isNight = night > 0.5
        if model.isNight != isNight { model.isNight = isNight }
        if LaunchOptions.isUITesting && heroPos.distance(to: lastDebug) > 0.15 {
            lastDebug = heroPos
            model.debugPosition = String(format: "%.1f %.1f", heroPos.x, heroPos.y)
        }
    }

    // MARK: Hero

    private func moveHero(_ dt: Double) {
        let stick = model.stick
        let length = min(1, Double(hypot(stick.dx, stick.dy)))
        heroSpeed += ((length > 0.08 ? length : 0) - heroSpeed) * min(1, dt * 12)
        if length > 0.08 {
            let speed = state.speed * (state.isFull ? 0.9 : 1)
            let dir = SIMD2(Double(stick.dx), Double(stick.dy)) / max(length, 0.0001)
            let mx = dir.x * speed * length * dt, my = dir.y * speed * length * dt
            if walkable(MapPoint(heroPos.x + mx, heroPos.y)) { heroPos.x += mx }
            if walkable(MapPoint(heroPos.x, heroPos.y + my)) { heroPos.y += my }
            if aimHold <= 0 { hero.heading = Float(atan2(dir.x, -dir.y)) }
            dustTimer += dt
            if dustTimer > 0.28 {
                dustTimer = 0
                footDust()
            }
        }
        hero.carrying = !stackGoods.isEmpty
        hero.update(dt: dt, speed: heroSpeed)
        hero.node.position = pos3(heroPos)
    }

    private var dustTimer = 0.0
    private func footDust() {
        let p = pos3(heroPos, lift: 0.02)
        let z = Map.zone(at: heroPos)
        let color: UIColor = switch z {
        case .some(.snow): UIColor(white: 1, alpha: 0.9)
        case .some(.savanna): UIColor(hex: 0xD8B880, alpha: 0.8)
        case .none: UIColor(hex: 0xC8C0B0, alpha: 0.5)
        default: UIColor(hex: 0xA8C080, alpha: 0.45)
        }
        effect(Particles.reused("dust-\(String(describing: z))") { Particles.dust(color) }, at: p)
    }

    func hurt(_ amount: Int, from: MapPoint) {
        guard invulnerable <= 0 else { return }
        invulnerable = 0.5
        heroHealth -= Double(amount)
        regenDelay = 4
        hero.flinch()
        shake = 0.25
        model.hurtTick += 1
        Sound.shared.play(.hurt)
        floating("-\(amount)", at: pos3(heroPos, lift: 1.1), color: UIColor(hex: 0xFF5A5A), size: 18)
        // A little knock back.
        let d = SIMD2(heroPos.x - from.x, heroPos.y - from.y)
        let l = max(0.01, simd_length(d))
        let push = MapPoint(heroPos.x + d.x / l * 0.35, heroPos.y + d.y / l * 0.35)
        if walkable(push) { heroPos = push }
        if heroHealth <= 0 { knockOut() }
    }

    private func knockOut() {
        let lost = state.knockOut()
        heroHealth = Double(state.maxHealth)
        refreshStack()
        model.toast(lost > 0 ? "¡Te han tumbado! Pierdes \(lost) piezas" : "¡Te han tumbado!", "bandage.fill", tint: Palette.bad)
        heroPos = Map.spawn
        hero.node.position = pos3(heroPos)
        dogPos = MapPoint(0.8, heroPos.y - 0.6)
        for a in animals where a.mode == .chase || a.mode == .dash || a.mode == .telegraph { a.mode = .wander }
        placeCamera(dt: 1, snap: true)
        syncHUD()
    }

    private func updateHealth(_ dt: Double) {
        invulnerable = max(0, invulnerable - dt)
        regenDelay = max(0, regenDelay - dt)
        let maxH = Double(state.maxHealth)
        if regenDelay <= 0 && heroHealth < maxH {
            heroHealth = min(maxH, heroHealth + dt * (Map.zone(at: heroPos) == nil ? 40 : 8))
        }
    }

    // MARK: The pile on the back

    /// Rebuilds the visible pile to match the backpack (reusing the nodes that did not change).
    func refreshStack() {
        let goods = state.backpack
        var i = 0
        while i < goods.count {
            if i < stackGoods.count && stackGoods[i] == goods[i] { i += 1; continue }
            if i < stackNodes.count {
                stackNodes[i].removeFromParentNode()
                stackNodes[i] = Props.good(goods[i])
            } else {
                stackNodes.append(Props.good(goods[i]))
            }
            let n = stackNodes[i]
            n.position = v3(Float(rng.r(-0.012, 0.012)), Float(i) * Props.stackStep, Float(rng.r(-0.01, 0.01)))
            n.eulerAngles.y = Float(rng.r(-0.25, 0.25)) + .pi / 2
            heroStack.addChildNode(n)
            i += 1
        }
        while stackNodes.count > goods.count { stackNodes.removeLast().removeFromParentNode() }
        stackGoods = goods
    }

    /// Where the next piece lands on top of the pile, in world space.
    func stackTop(_ extra: Int = 0) -> SCNVector3 {
        let local = SCNVector3(0, Float(stackNodes.count + extra) * Props.stackStep, 0)
        return heroStack.convertPosition(local, to: root)
    }

    private func updateStackSway(_ dt: Double) {
        let lean = Float(heroSpeed) * 0.06
        let wobble = Float(sin(time * 7)) * 0.01 * Float(heroSpeed)
        heroStack.eulerAngles = v3(-lean, 0, wobble)
        // The higher the piece, the more it lags behind.
        for (i, n) in stackNodes.enumerated() where i > 3 {
            let f = Float(i) / 40
            n.position.z = -lean * f * 0.6
            n.position.x = wobble * f * 2
        }
    }

    // MARK: Flights

    func fly(_ node: SCNNode, from: SCNVector3, to: @escaping () -> SCNVector3, duration: Double = 0.38, delay: Double = 0,
             arc: Float = 0.8, spin: Bool = true, land: @escaping () -> Void) {
        node.position = from
        node.isHidden = delay > 0
        root.addChildNode(node)
        flights.append(Flight(node: node, from: from, to: to, start: time + delay, duration: duration, arc: arc, spin: spin, land: land))
    }

    private func updateFlights() {
        guard !flights.isEmpty else { return }
        var landed: [Int] = []
        for (i, f) in flights.enumerated() {
            let k = Float((time - f.start) / f.duration)
            if k < 0 { continue }
            f.node.isHidden = false
            let t = min(1, k)
            let to = f.to()
            let e = t * t * (3 - 2 * t)
            f.node.position = SCNVector3(f.from.x + (to.x - f.from.x) * e, f.from.y + (to.y - f.from.y) * e + sin(t * .pi) * f.arc,
                                         f.from.z + (to.z - f.from.z) * e)
            if f.spin { f.node.eulerAngles.y = t * 6 }
            if k >= 1 { landed.append(i) }
        }
        for i in landed.reversed() {
            let f = flights.remove(at: i)
            f.node.removeFromParentNode()
            f.land()
        }
    }

    // MARK: Day and night

    func updateDayCycle(_ dt: Double) {
        clock += dt
        let cycle = Self.dayLength + Self.nightLength
        let t = clock.truncatingRemainder(dividingBy: cycle)
        // 0 day … 1 night, with dusk and dawn of 12 s.
        let target: Float
        if t < Self.dayLength - 12 { target = 0 }
        else if t < Self.dayLength { target = Float((t - (Self.dayLength - 12)) / 12) }
        else if t < cycle - 12 { target = 1 }
        else { target = Float(1 - (t - (cycle - 12)) / 12) }
        night = target
        let dusk = 1 - abs(night - 0.5) * 2
        sun.light?.intensity = CGFloat(1050 - 660 * night)
        sun.light?.color = UIColor(red: CGFloat(1 - 0.35 * night), green: CGFloat(0.97 - 0.25 * night - 0.12 * dusk), blue: CGFloat(0.92 + 0.08 * night - 0.25 * dusk), alpha: 1)
        ambient.light?.intensity = CGFloat(300 - 90 * night)
        ambient.light?.color = UIColor(red: CGFloat(0.78 - 0.4 * night), green: CGFloat(0.84 - 0.36 * night), blue: CGFloat(0.93 - 0.2 * night), alpha: 1)
        let sky = night > 0.5
        if (scene.background.contents as? UIImage) !== Look.sky(night: sky) {
            scene.background.contents = Look.sky(night: sky)
            scene.fogColor = sky ? UIColor(hex: 0x1C2440) : UIColor(hex: 0xCFE0E4)
        }
        scene.lightingEnvironment.intensity = CGFloat(1.1 - 0.75 * night)
        Look.window.emission.intensity = CGFloat(0.15 + 1.6 * night)
        for lamp in lamps { lamp.light?.intensity = CGFloat(night * 34) }
    }

    // MARK: Camera

    func placeCamera(dt: Double, snap: Bool) {
        var pitch: Float = 0.92
        var target: SIMD3<Float>
        var distance = Float(5.4 * model.zoom)
        var yaw: Float = 0
        if model.started {
            let ahead = SIMD2(Double(model.stick.dx), Double(model.stick.dy)) * 0.8
            // Lean towards the middle near the edges, but never so much that the hunter leaves the screen.
            let cx = min(max(heroPos.x + ahead.x, -9.6), 9.6)
            let cy = heroPos.y + ahead.y + 0.8
            target = SIMD3(Float(cx), height(heroPos) + 0.4, Float(-cy))
        } else {
            // Title: a slow flight over the town.
            target = SIMD3(0, 0.5, -7)
            distance = 13
            pitch = 0.85
            yaw = Float(sin(time * 0.08)) * 0.5
        }
        let k = snap ? 1 : Float(1 - exp(-dt * 8))
        camTarget += (target - camTarget) * k
        var offset = SIMD3<Float>(sin(yaw) * distance * cos(pitch), distance * sin(pitch), cos(yaw) * distance * cos(pitch))
        if shake > 0 {
            shake = max(0, shake - dt)
            let a = Float(shake) * 0.4
            offset += SIMD3(Float(rng.r(-1, 1)) * a, Float(rng.r(-1, 1)) * a, 0)
        }
        let eye = camTarget + offset
        cameraNode.position = SCNVector3(eye.x, eye.y, eye.z)
        cameraNode.eulerAngles = SCNVector3(-pitch, yaw, 0)
        sun.position = SCNVector3(camTarget.x - 6, camTarget.y + 14, camTarget.z + 8)
        for e in [snowEmitter, moteEmitter, leafEmitter, fireflyEmitter] {
            e.position = SCNVector3(camTarget.x, camTarget.y + (e === fireflyEmitter ? 0.6 : 4), camTarget.z + 1)
        }
    }

    /// Zones more than a screen away from the camera are hidden whole (the title flight sees the town and the first zones).
    private func cullZones() {
        let y = Double(-camTarget.z)
        for (zone, node) in zoneRoots {
            let far = y < zone.south - 9 || y > zone.north + 9
            if node.isHidden != far { node.isHidden = far }
        }
    }

    private func updateTreeFade() {
        guard model.started else { return }
        for r in fadeRoofs {
            let d = MapPoint(heroPos.x - r.p.x, heroPos.y - r.p.y)
            let under = abs(d.x) < 1.9 && d.y > -0.6 && d.y < 2.4
            let wanted: CGFloat = under ? 0.18 : 1
            if abs(r.node.opacity - wanted) > 0.01 { r.node.opacity += (wanted - r.node.opacity) * 0.15 } else { r.node.opacity = wanted }
        }
        for t in fadeTrees where abs(t.p.x - heroPos.x) < 2 && abs(t.p.y - heroPos.y) < 3.5 || t.node.opacity < 1 {
            let d = MapPoint(t.p.x - heroPos.x, t.p.y - heroPos.y)
            let hides = d.y < -0.2 && d.y > -3.2 && abs(d.x) < 1.2
            let wanted: CGFloat = hides ? 0.3 : 1
            if abs(t.node.opacity - wanted) > 0.01 { t.node.opacity += (wanted - t.node.opacity) * 0.15 } else { t.node.opacity = wanted }
        }
    }

    // MARK: Effects

    func burst(at point: SCNVector3, color: UIColor, count: CGFloat, speed: CGFloat = 1.6, size: CGFloat = 0.05, leaf: Bool = false) {
        let key = "burst-\(color.description)-\(count)-\(speed)-\(size)-\(leaf)"
        effect(Particles.reused(key) { Particles.burst(color, count: count, speed: speed, size: size, leaf: leaf) }, at: point)
    }

    /// A one-off effect. It is taken out of the scene once its last particle has gone (SceneKit keeps finished
    /// systems otherwise, and hundreds of them slowed the game down over a long session).
    func effect(_ system: SCNParticleSystem, at point: SCNVector3) {
        scene.addParticleSystem(system, transform: SCNMatrix4MakeTranslation(point.x, point.y, point.z))
        let life = Double(system.emissionDuration + system.particleLifeSpan + system.particleLifeSpanVariation)
        transientEffects.append((system, time + (system.loops ? 3 : life) + 0.3))
    }

    private func cleanEffects() {
        guard let first = transientEffects.first, first.until <= time else { return }
        let done = transientEffects.filter { $0.until <= time }
        transientEffects.removeAll { $0.until <= time }
        for e in done { scene.removeParticleSystem(e.system) }
    }

    func floating(_ text: String, at point: SCNVector3, color: UIColor, size: CGFloat = 16, life: Double = 0.9) {
        let label = SKLabelNode(text: text)
        label.fontName = "AvenirNext-Heavy"
        label.fontSize = size
        label.fontColor = color
        label.verticalAlignmentMode = .center
        let shadow = SKLabelNode(text: text)
        shadow.fontName = label.fontName
        shadow.fontSize = size
        shadow.fontColor = UIColor(white: 0, alpha: 0.55)
        shadow.verticalAlignmentMode = .center
        shadow.position = CGPoint(x: 1.5, y: -1.5)
        shadow.zPosition = -1
        label.addChild(shadow)
        label.setScale(0.5)
        label.run(.sequence([.scale(to: 1.15, duration: 0.12), .scale(to: 1, duration: 0.08)]))
        overlay.addChild(label)
        floaters.append(Floater(label: label, world: point, life: life))
        place(label, at: point)
    }

    /// Screen position of a world point, computed with the camera's matrices (no round trip to SceneKit's renderer,
    /// which `projectPoint` makes and which can stall the frame when called for every bubble and label).
    func place(_ node: SKNode, at point: SCNVector3) {
        let clip = viewProjection * SIMD4<Float>(point.x, point.y, point.z, 1)
        guard clip.w > 0.01 else { node.isHidden = true; return }
        let ndc = SIMD2<Float>(clip.x / clip.w, clip.y / clip.w)
        node.position = CGPoint(x: CGFloat(ndc.x * 0.5 + 0.5) * overlay.size.width, y: CGFloat(ndc.y * 0.5 + 0.5) * overlay.size.height)
        node.isHidden = abs(ndc.x) > 1.3 || abs(ndc.y) > 1.3
    }

    /// Whether a creature standing at `p` can be seen (with a generous margin, so nobody pops in at the edge).
    func inView(_ p: MapPoint, height: Float = 1) -> Bool {
        let base = pos3(p)
        for y in [base.y, base.y + height] {
            let clip = viewProjection * SIMD4<Float>(base.x, y, base.z, 1)
            guard clip.w > 0.01 else { continue }
            let x = clip.x / clip.w, v = clip.y / clip.w
            if abs(x) < 1.35 && abs(v) < 1.35 { return true }
        }
        return false
    }

    private func updateProjection() {
        guard let camera = cameraNode.camera, overlay.size.width > 0 else { return }
        let projection = simd_float4x4(camera.projectionTransform(withViewportSize: overlay.size))
        viewProjection = projection * cameraNode.simdWorldTransform.inverse
    }

    private func updateFloaters(_ dt: Double) {
        updateProjection()
        for i in floaters.indices.reversed() {
            floaters[i].age += dt
            floaters[i].world.y += Float(dt) * 0.8
            let f = floaters[i]
            place(f.label, at: f.world)
            f.label.alpha = CGFloat(max(0, min(1, (f.life - f.age) / 0.3)))
            if f.age >= f.life {
                f.label.removeFromParent()
                floaters.remove(at: i)
            }
        }
        for a in animals where a.barBack.alpha > 0 {
            place(a.barBack, at: pos3(a.pos, lift: Float(a.kind.size) * 0.55 + 0.35))
        }
        for p in pads where p.shown {
            place(p.label, at: pos3(p.pad.spot, lift: 1.0))
        }
        for s in shoppers.values where s.bubble.parent != nil {
            place(s.bubble, at: pos3(s.pos, lift: 1.12))
        }
        if let truckNode, !truckLabel.isHidden {
            place(truckLabel, at: SCNVector3(truckNode.position.x, truckNode.position.y + 1.75, truckNode.position.z))
        }
    }
}
