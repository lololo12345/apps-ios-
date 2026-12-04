import SceneKit
import UIKit

/// Anything that walks in the world.
@MainActor
protocol Creature: AnyObject {
    var node: SCNNode { get }
    /// Smoothly turns towards this angle (radians around y; 0 faces south, towards the camera).
    var heading: Float { get set }
    /// `speed` is 0…1 of a full run.
    func update(dt: Double, speed: Double)
}

func v3(_ x: Float, _ y: Float, _ z: Float) -> SCNVector3 { SCNVector3(x, y, z) }

func capsule(_ r: CGFloat, _ h: CGFloat, _ seg: Int = 14) -> SCNCapsule {
    let c = SCNCapsule(capRadius: r, height: max(h, r * 2))
    c.radialSegmentCount = seg
    c.heightSegmentCount = 1
    c.capSegmentCount = 8
    return c
}

func ball(_ r: CGFloat, _ segments: Int = 16) -> SCNSphere {
    let s = SCNSphere(radius: r)
    s.segmentCount = segments
    return s
}

func block(_ w: CGFloat, _ h: CGFloat, _ l: CGFloat, _ c: CGFloat = 0) -> SCNBox { SCNBox(width: w, height: h, length: l, chamferRadius: c) }

func tube(_ r: CGFloat, _ h: CGFloat, _ seg: Int = 12) -> SCNCylinder {
    let c = SCNCylinder(radius: r, height: h)
    c.radialSegmentCount = seg
    return c
}

/// Eases an angle towards a target the short way round.
func approachAngle(_ current: Float, _ target: Float, _ k: Float) -> Float {
    var d = target - current
    while d > .pi { d -= 2 * .pi }
    while d < -.pi { d += 2 * .pi }
    return current + d * min(1, k)
}

enum HeldItem: Equatable {
    case none, weapon(Weapon), rod, cleaver, spatula
}

/// A person: one of Quaternius' rigged characters (CC0), skinned and animated with motion-captured style clips,
/// recoloured for the chosen skin, hair and outfit, with the weapon and the pile of goods attached to the bones.
@MainActor
final class HumanRig: Creature {
    enum Role { case hunter, helper, customer, cook, cashier }
    enum Mood { case calm, happy, angry }

    let node = SCNNode()
    var heading: Float = 0
    /// Where the pile of goods sits (follows the chest, so it leans and bobs with the walk).
    let stackAnchor = SCNNode()
    let role: Role
    /// Model units → map units. Children added to `stackAnchor` should be scaled by `1 / unitScale` to keep map sizes.
    let unitScale: Float
    private let body = SCNNode()
    private let rig: RigInstance?
    private var mount: SCNNode?
    private var held: SCNNode?
    private(set) var item: HeldItem = .none
    private var oneShot: String?
    private var recoil = 0.0
    private var lastSpeed = 0.0
    var aiming = false
    var carrying = false
    var mood: Mood = .calm {
        didSet { if mood == .angry && oldValue != .angry { play("HitRecieve") } }
    }
    var fishing = false
    /// Far from the camera: animate at a lower rate.
    var far = false { didSet { rig?.lowDetail = far } }
    /// Out of the camera's view: neither posed nor drawn (no skinning, no shadow) until it comes back.
    var offscreen = false {
        didSet {
            guard offscreen != oldValue else { return }
            rig?.offscreen = offscreen
            node.isHidden = offscreen
        }
    }

    static let customerModels = ["Man_Casual_2", "Man_Casual_Hoodie", "Man_Suit", "Man_Beach", "Man_Punk", "Woman_Casual", "Woman_Formal",
                                 "Woman_Suit", "Woman_Punk", "Woman_Casual", "Man_Casual_2", "Woman_Formal"]

    init(look: HeroLook, role: Role, seed: UInt64 = 0) {
        self.role = role
        var woman = look.body == 1
        let name: String
        switch role {
        case .hunter: name = woman ? "Woman_Adventurer" : "Man_Adventurer"
        case .helper: name = woman ? "Woman_Adventurer" : "Man_Farmer"
        case .customer:
            name = Self.customerModels[Int(seed % UInt64(Self.customerModels.count))]
            woman = name.hasPrefix("Woman")
        case .cook: name = woman ? "Woman_Worker" : "Man_Worker"
        case .cashier: name = woman ? "Woman_Suit" : "Man_Suit"
        }
        var tints: [String: UInt32] = [:]
        let skin = Look.skins[look.skin % Look.skins.count]
        tints["Skin"] = skin
        tints["Skin_Darker"] = HumanRig.shade(skin, 0.9)
        let hair = Look.hairColors[look.hairColor % Look.hairColors.count]
        for key in ["Hair", "Hair_Brown", "Hair_Blond", "Eyebrows", "Moustache"] { tints[key] = key == "Eyebrows" ? HumanRig.shade(hair, 0.8) : hair }
        if role == .hunter || role == .helper && woman {
            let outfit = Look.outfits[look.outfit % Look.outfits.count]
            tints["Green"] = outfit.vest
            tints["LightGreen"] = HumanRig.shade(outfit.vest, 0.8)
            tints["Brown_02"] = outfit.trousers
        }
        if role == .customer {
            // Same clothes, different people.
            var r = SplitMix(seed: seed &+ 3)
            if r.chance(0.6) {
                let shirt = Look.everyday[r.int(Look.everyday.count)].shirt
                for key in ["Purple", "Red_Dark", "Orange", "Pink", "LimeGreen"] { tints[key] = shirt }
            }
        }
        // The textured characters (Universal Base Characters with the fantasy outfits) when bundled.
        var people: String
        switch role {
        case .hunter: people = woman ? "Person_Hunter_F" : (look.hat == 0 && look.hairColor % 2 == 1 ? "Person_Hunter_M_Beard" : "Person_Hunter_M")
        case .helper: people = woman ? "Person_Helper_F" : "Person_Helper_M"
        case .customer: people = ["Person_Peasant_M1", "Person_Peasant_F1", "Person_Peasant_M2", "Person_Peasant_F2"][Int(seed % 4)]
        case .cook: people = woman ? "Person_Peasant_F1" : "Person_Peasant_M1"
        case .cashier: people = woman ? "Person_Peasant_F2" : "Person_Peasant_M2"
        }
        if role == .customer { woman = people.contains("_F") }
        let modern = RigModel.named(people) != nil && RigModel.animations("People") != nil
        if modern {
            tints = [:]
            // The painted skin is light: darker tones multiply it. Hair is painted grey: its colour multiplies it.
            let base: UInt32 = 0xF1D2B6
            func ratio(_ c: UInt32) -> UInt32 {
                func ch(_ s: Int) -> UInt32 { UInt32(min(255, Double((c >> s) & 0xFF) / max(1, Double((base >> s) & 0xFF)) * 255)) << UInt32(s) }
                return ch(16) | ch(8) | ch(0)
            }
            for key in ["MI_Superhero_Male", "MI_Superhero_Female", "MI_Regular_Male", "MI_Regular_Female"] { tints[key] = ratio(skin) }
            var hairTone = Look.hairColors[look.hairColor % Look.hairColors.count]
            if role == .customer || role == .cook || role == .cashier {
                var r = SplitMix(seed: seed &+ 11)
                hairTone = Look.hairColors[r.int(Look.hairColors.count)]
                tints["MI_Superhero_Male"] = ratio(Look.skins[r.int(Look.skins.count)])
                tints["MI_Superhero_Female"] = tints["MI_Superhero_Male"]
                tints["MI_Regular_Male"] = tints["MI_Superhero_Male"]
                tints["MI_Regular_Female"] = tints["MI_Superhero_Male"]
            }
            for key in ["MI_Hair_1", "MI_Hair_2"] { tints[key] = HumanRig.shade(hairTone, 1.25) }
            if role == .hunter {
                // The outfit colour tints the ranger's leather and cloth lightly.
                let vest = Look.outfits[look.outfit % Look.outfits.count].vest
                func soft(_ c: UInt32) -> UInt32 {
                    func ch(_ s: UInt32) -> UInt32 { UInt32(Double((c >> s) & 0xFF) * 0.45 + 255 * 0.55) << s }
                    return ch(16) | ch(8) | ch(0)
                }
                tints["MI_Ranger"] = soft(vest)
            }
        }
        if let model = RigModel.named(modern ? people : name) {
            let anims = RigModel.animations(modern ? "People" : woman ? "HumanFemale" : "HumanMale")
            let instance = RigInstance(model: model, animations: anims, tints: tints)
            rig = instance
            unitScale = 0.9 / model.file.height
            body.addChildNode(instance.node)
            mount = instance.attachment("gun")
            if let back = instance.attachment("back") {
                stackAnchor.position = v3(0, -0.18, -0.32)
                back.addChildNode(stackAnchor)
            }
            if let head = instance.attachment("head") {
                // The textured people's head bone sits lower in the skull: their hats go down onto the hair.
                let top = model.file.height - instance.attachmentHeight("head") - (modern ? 0.12 : 0)
                Self.addHat(look: look, role: role, to: head, top: top)
            }
            instance.animator.play("Idle")
            instance.update(Double.random(in: 0...1))
        } else {
            // Without the model files (should not happen): a simple figure so the game still works.
            rig = nil
            unitScale = 0.5
            body.add(capsule(0.25, 1.7), Look.material(Look.outfits[look.outfit % Look.outfits.count].jacket), at: v3(0, 0.85, 0))
            body.add(ball(0.13), Look.material(skin), at: v3(0, 1.75, 0))
            stackAnchor.position = v3(0, 1.3, -0.3)
            body.addChildNode(stackAnchor)
        }
        body.scale = v3(unitScale, unitScale, unitScale)
        node.addChildNode(body)
        node.addChildNode(Look.contactShadow(radius: 0.3))
        node.castsShadow = true
    }

    // MARK: Reuse

    /// Customers who left, ready to come back as new ones (building a person costs a frame; reusing one costs nothing).
    private static var customerPool: [HumanRig] = []

    static func customer(look: HeroLook, seed: UInt64) -> HumanRig {
        if let rig = customerPool.popLast() { return rig }
        return HumanRig(look: look, role: .customer, seed: seed)
    }

    static func prewarmCustomers() {
        guard customerPool.isEmpty else { return }
        for seed in 0..<8 as Range<UInt64> {
            var r = SplitMix(seed: seed &* 7 &+ 3)
            customerPool.append(HumanRig(look: HeroLook.random(&r), role: .customer, seed: seed))
        }
    }

    static var pooledNodes: [SCNNode] { customerPool.map(\.node) }

    /// Back to the pool: out of the scene, calm, nothing in hand.
    func recycle() {
        offscreen = false
        node.removeFromParentNode()
        node.opacity = 1
        node.removeAllActions()
        oneShot = nil
        aiming = false
        carrying = false
        fishing = false
        mood = .calm
        guard role == .customer, Self.customerPool.count < 30 else { return }
        Self.customerPool.append(self)
    }

    private static func addHat(look: HeroLook, role: Role, to head: SCNNode, top: Float) {
        let hat: Int
        switch role {
        case .hunter: hat = look.hat % HeroLook.hats
        case .cook: hat = 4
        default: hat = 0
        }
        guard hat > 0 else { return }
        let n = SCNNode()
        n.position = v3(0, top - 0.07, 0.0)
        let outfit = Look.outfits[look.outfit % Look.outfits.count]
        let accent = Look.material(outfit.accent, roughness: 0.8)
        switch hat {
        case 1:
            n.add(ball(0.122, 20), accent, at: v3(0, 0.0, -0.005), scale: v3(1, 0.62, 1.04))
            n.add(block(0.17, 0.014, 0.12, 0.006), accent, at: v3(0, 0.005, 0.12), euler: v3(-0.12, 0, 0))
        case 2:
            let felt = Look.material(0x6B4A2E, roughness: 0.85)
            n.add(tube(0.22, 0.014, 28), felt, at: v3(0, 0.0, 0))
            n.add(tube(0.105, 0.12, 20), felt, at: v3(0, 0.06, 0))
            n.add(ball(0.105, 16), felt, at: v3(0, 0.115, 0), scale: v3(1, 0.3, 1))
            n.add(tube(0.107, 0.025, 20), accent, at: v3(0, 0.025, 0))
        case 3:
            n.add(ball(0.124, 18), accent, at: v3(0, 0.0, -0.005), scale: v3(1, 0.85, 1.04))
            n.add(tube(0.124, 0.045, 20), Look.material(shade(outfit.accent, 0.8), roughness: 0.9), at: v3(0, -0.035, -0.005))
            n.add(ball(0.038, 10), Look.material(0xF2EEE6, roughness: 1), at: v3(0, 0.105, -0.01))
        default:
            let white = Look.material(0xFAFAF6, roughness: 0.95)
            n.add(tube(0.115, 0.07, 20), white, at: v3(0, 0.01, -0.01))
            n.add(ball(0.14, 16), white, at: v3(0, 0.1, -0.01), scale: v3(1, 0.55, 1))
        }
        head.addChildNode(n)
    }

    /// Darker / lighter version of a colour, optionally warmed towards red.
    static func shade(_ hex: UInt32, _ f: Double, red: Double = 0) -> UInt32 {
        let r = min(255, Double((hex >> 16) & 0xFF) * f + 255 * red)
        let g = min(255, Double((hex >> 8) & 0xFF) * f)
        let b = min(255, Double(hex & 0xFF) * f)
        return UInt32(r) << 16 | UInt32(g) << 8 | UInt32(b)
    }

    func hold(_ new: HeldItem) {
        guard new != item else { return }
        item = new
        held?.removeFromParentNode()
        held = nil
        let model: SCNNode?
        switch new {
        case .none: model = nil
        case .weapon(let w): model = Gear3D.weapon(w)
        case .rod: model = Gear3D.rod()
        case .cleaver: model = Gear3D.cleaver()
        case .spatula: model = Gear3D.spatula()
        }
        guard let model, let mount else { return }
        // The tools are built pointing down the forearm; the mount faces forward in the aiming pose.
        let wrapper = SCNNode()
        wrapper.eulerAngles.x = -.pi / 2
        wrapper.position = v3(0, -0.03, 0.05)
        wrapper.addChildNode(model)
        mount.addChildNode(wrapper)
        held = wrapper
    }

    private func play(_ clip: String, fade: Float = 0.1) {
        guard let rig, rig.animator.play(clip, loop: false, fade: fade, restart: true) else { return }
        oneShot = clip
    }

    /// A shot: the gun kicks back.
    func fire() {
        recoil = 1
        if lastSpeed < 0.1 { play("Idle_Gun_Shoot", fade: 0.05) }
    }
    /// Chop, flip, cast, hand over: a work gesture.
    func strike() { play("Interact") }
    /// Waves happily (a served customer).
    func celebrate() { mood = .happy; play("Wave") }
    func flinch() { play("HitRecieve", fade: 0.05) }

    func update(dt: Double, speed: Double) {
        node.eulerAngles.y = approachAngle(node.eulerAngles.y, heading, Float(dt * 12))
        lastSpeed = speed
        recoil = max(0, recoil - dt * 8)
        body.eulerAngles.x = -Float(recoil) * 0.06
        guard let rig else { return }
        if let shot = oneShot {
            if rig.animator.currentName != shot || rig.animator.progress > 0.92 || speed > 0.3 && shot != "Idle_Gun_Shoot" {
                oneShot = nil
                if mood == .happy { mood = .calm }
            }
        }
        if oneShot == nil {
            let s = Float(speed)
            let armed: Bool = { if case .weapon = item { return true } else { return false } }()
            if aiming && armed {
                rig.animator.play(s > 0.1 ? "Run_Shoot" : "Idle_Gun_Pointing", fade: 0.15, speed: s > 0.1 ? 0.7 + 0.5 * s : 1)
            } else if s > 0.55 {
                rig.animator.play("Run", fade: 0.2, speed: 0.75 + 0.45 * s)
            } else if s > 0.05 {
                rig.animator.play("Walk", fade: 0.2, speed: 0.7 + 1.1 * s)
            } else {
                rig.animator.play(fishing ? "Idle_Gun_Pointing" : "Idle", fade: 0.25)
            }
        }
        // Guns come out to shoot and are put away otherwise (the hands are free to walk and serve).
        if case .weapon = item { held?.isHidden = !(aiming || oneShot == "Idle_Gun_Shoot") }
        rig.update(dt)
    }
}

/// Weapons and tools, built once and cloned.
@MainActor
enum Gear3D {
    private static func m(_ hex: UInt32, _ r: CGFloat = 0.6, metal: CGFloat = 0, emission: UInt32? = nil) -> SCNMaterial {
        Look.material(hex, roughness: r, metalness: metal, emission: emission)
    }

    /// Points along +z from the hand (the barrel looks forward when the arm is raised).
    static func weapon(_ w: Weapon) -> SCNNode {
        let real: (String, Float, [String: UInt32])? = switch w {
        case .shotgun: ("Prop_Shotgun_1", 1.0, [:])
        case .rifle: ("Prop_SniperRifle_2", 1.1, [:])
        case .sniper: ("Prop_SniperRifle_5", 1.2, [:])
        case .golden: ("Prop_SniperRifle_6", 1.15, ["DarkMetal": 0xE8B53A, "Grey": 0xF2C94C, "Black": 0xB8862A])
        default: nil
        }
        if let real, let gun = Props.model(real.0, size: real.1, centred: false, metal: real.2) {
            // The gun files point along +x with the grip at the origin; the hand holds the grip and we want +z.
            let holder = SCNNode()
            gun.eulerAngles.y = -.pi / 2
            // Undo the forearm turn that `HumanRig.hold` applies to the hand-built tools.
            let fix = SCNNode()
            fix.eulerAngles.x = .pi / 2
            fix.addChildNode(gun)
            holder.addChildNode(fix)
            return holder
        }
        return weaponBuilt(w)
    }

    private static func weaponBuilt(_ w: Weapon) -> SCNNode {
        Props.proto("weapon-\(w.rawValue)", flatten: true) {
            let n = SCNNode()
            let walnut = m(0x6A4024, 0.55), steel = m(0x3A3E44, 0.3, metal: 0.95), black = m(0x1E2024, 0.45, metal: 0.4)
            let gold = m(0xE8B53A, 0.22, metal: 1, emission: 0x2A1E00)
            // The hand holds the grip; the gun points forward-down along the forearm, then swings up with the arm.
            let root = SCNNode()
            root.eulerAngles = v3(.pi / 2, 0, 0)
            n.addChildNode(root)
            switch w {
            case .bow:
                let wood = m(0x8A5A32, 0.5)
                for i in 0..<7 {
                    let a = (Float(i) - 3) / 3 * 0.9
                    root.add(tube(0.012, 0.13, 8), wood, at: v3(0, sin(a) * 0.36, (1 - cos(a)) * -0.18 + 0.04), euler: v3(a, 0, 0))
                }
                root.add(tube(0.02, 0.1, 10), m(0x3A2414, 0.8), at: v3(0, 0, 0.04))
                root.add(tube(0.002, 0.62, 4), m(0xF2EEE6, 0.5), at: v3(0, 0, -0.11))
            case .crossbow:
                root.add(block(0.05, 0.05, 0.6, 0.012), walnut, at: v3(0, 0, 0.18))
                root.add(block(0.56, 0.03, 0.04, 0.01), m(0x5A3A22, 0.5), at: v3(0, 0.02, 0.42), euler: v3(0, 0, 0))
                root.add(tube(0.002, 0.5, 4), m(0xF2EEE6), at: v3(0, 0.03, 0.34), euler: v3(0, 0, .pi / 2))
                root.add(block(0.03, 0.06, 0.08, 0.01), steel, at: v3(0, -0.04, 0.05))
            case .shotgun:
                root.add(block(0.055, 0.09, 0.32, 0.02), walnut, at: v3(0, -0.02, -0.12))
                root.add(block(0.05, 0.06, 0.14, 0.01), steel, at: v3(0, 0, 0.1))
                for x in ([-0.014, 0.014] as [Float]) { root.add(tube(0.014, 0.6, 10), steel, at: v3(x, 0.015, 0.45), euler: v3(.pi / 2, 0, 0)) }
                root.add(block(0.05, 0.035, 0.2, 0.01), walnut, at: v3(0, -0.015, 0.3))
            case .rifle, .sniper, .golden:
                let metal = w == .golden ? gold : steel
                let stock = w == .golden ? m(0x2A1A10, 0.4) : walnut
                let long: Float = w == .rifle ? 0.62 : 0.8
                root.add(block(0.05, 0.1, 0.34, 0.02), stock, at: v3(0, -0.03, -0.13))
                root.add(block(0.045, 0.06, 0.3, 0.012), stock, at: v3(0, -0.01, 0.16))
                root.add(block(0.04, 0.05, 0.16, 0.01), metal, at: v3(0, 0.02, 0.06))
                root.add(tube(0.012, CGFloat(long), 10), metal, at: v3(0, 0.025, 0.1 + long / 2), euler: v3(.pi / 2, 0, 0))
                // Scope with lenses.
                let scopeLen: CGFloat = w == .rifle ? 0.2 : 0.3
                root.add(tube(0.022, scopeLen, 12), w == .golden ? gold : black, at: v3(0, 0.08, 0.08), euler: v3(.pi / 2, 0, 0))
                for z in [Float(0.08) - Float(scopeLen) / 2, 0.08 + Float(scopeLen) / 2] {
                    root.add(tube(0.026, 0.03, 12), black, at: v3(0, 0.08, z), euler: v3(.pi / 2, 0, 0))
                    root.add(tube(0.02, 0.005, 12), m(0x6AB0E0, 0.05, metal: 0.5, emission: 0x0A2030), at: v3(0, 0.08, z + (z > 0.08 ? 0.016 : -0.016)), euler: v3(.pi / 2, 0, 0))
                }
                root.add(block(0.012, 0.03, 0.012), black, at: v3(0.03, 0.03, 0.02))
                if w != .rifle {
                    for x in ([-0.03, 0.03] as [Float]) { root.add(tube(0.006, 0.18, 6), black, at: v3(x, -0.05, 0.42), euler: v3(0.3, 0, x * 8)) }
                }
            }
            return n
        }
    }

    static func rod() -> SCNNode {
        Props.proto("rod", flatten: true) {
            let n = SCNNode()
            n.add(tube(0.012, 0.25), m(0x2A2A2A, 0.6), at: v3(0, 0, 0.0), euler: v3(.pi / 2, 0, 0))
            n.add(tube(0.025, 0.04, 10), m(0x8A8E92, 0.3, metal: 0.9), at: v3(0.03, -0.02, 0.05), euler: v3(0, 0, .pi / 2))
            n.add(tube(0.007, 1.4), m(0x9C7A4A, 0.5), at: v3(0, 0.25, 0.75), euler: v3(1.2, 0, 0))
            return n
        }
    }

    static func cleaver() -> SCNNode {
        Props.proto("cleaver", flatten: true) {
            let n = SCNNode()
            n.add(tube(0.016, 0.1), m(0x3A2414), at: v3(0, 0, 0.03), euler: v3(.pi / 2, 0, 0))
            n.add(block(0.006, 0.09, 0.14, 0.003), m(0xC8CDD2, 0.2, metal: 1), at: v3(0, -0.02, 0.14))
            return n
        }
    }

    static func spatula() -> SCNNode {
        Props.proto("spatula", flatten: true) {
            let n = SCNNode()
            n.add(tube(0.012, 0.2), m(0x2A2420), at: v3(0, 0, 0.08), euler: v3(.pi / 2, 0, 0))
            n.add(block(0.08, 0.005, 0.09, 0.002), m(0xC8CDD2, 0.25, metal: 1), at: v3(0, 0, 0.22))
            return n
        }
    }
}
