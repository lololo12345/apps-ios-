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

/// A person with real proportions (1.75 m, built in metres and scaled to the map), jointed arms and legs,
/// a face with eyes, brows, nose and mouth, and clothes in layers.
@MainActor
final class HumanRig: Creature {
    enum Role { case hunter, helper, customer, cook }
    enum Mood { case calm, happy, angry }

    let node = SCNNode()
    var heading: Float = 0
    /// Where the pile of goods sits (child of the torso, so it leans and bobs with the walk).
    let stackAnchor = SCNNode()
    let role: Role
    private let body = SCNNode()
    private let hips: SCNNode
    private let torso: SCNNode
    private let neck: SCNNode
    private let head: SCNNode
    private let shoulderL: SCNNode, shoulderR: SCNNode
    private let elbowL: SCNNode, elbowR: SCNNode
    private let handR: SCNNode, handL: SCNNode
    private let hipL: SCNNode, hipR: SCNNode
    private let kneeL: SCNNode, kneeR: SCNNode
    private var held: SCNNode?
    private(set) var item: HeldItem = .none
    private var phase = 0.0
    private var clock = Double.random(in: 0...10)
    private var recoil = 0.0
    private var work: Double?
    private var cheer: Double?
    private var hurt = 0.0
    /// 0…1: arms up holding a weapon towards the target.
    private var aim: Float = 0
    var aiming = false
    /// Holding the pile on the back: hands on the straps.
    var carrying = false
    var mood: Mood = .calm
    /// Looking down at the line (fishing).
    var fishing = false

    init(look: HeroLook, role: Role, seed: UInt64 = 0) {
        self.role = role
        let woman = look.body == 1
        var rng = SplitMix(seed: seed &+ 77)
        let skinHex = Look.skins[look.skin % Look.skins.count]
        let skin = Look.material(skinHex, roughness: 0.52)
        let lip = Look.material(Self.shade(skinHex, 0.78, red: 0.08), roughness: 0.45)
        let hairHex = Look.hairColors[look.hairColor % Look.hairColors.count]
        let hair = Look.material(hairHex, roughness: 0.62)
        let brow = Look.material(Self.shade(hairHex, 0.85), roughness: 0.7)
        let outfit = Look.outfits[look.outfit % Look.outfits.count]
        let casual = Look.everyday[Int(seed % UInt64(Look.everyday.count))]
        let isCustomer = role == .customer
        let isCook = role == .cook
        let jacket = Look.material(isCustomer ? casual.shirt : isCook ? 0xF4F2EC : outfit.jacket, roughness: 0.9)
        let trousers = Look.material(isCustomer ? casual.trousers : isCook ? 0x2E3238 : outfit.trousers, roughness: 0.88)
        let vest = Look.material(outfit.vest, roughness: 0.8)
        let accent = Look.material(outfit.accent, roughness: 0.8)
        let leather = Look.material(Look.Hex.leatherDark, roughness: 0.6)
        let sole = Look.material(0x2A2420, roughness: 0.9)
        let shoes = Look.material(isCustomer ? [0x2A2A2E, 0xE8E4DA, 0x6B4528, 0x3A4A6A][Int(seed % 4)] : 0x5A3A22, roughness: 0.55)
        let irisHex: UInt32 = [0x4A2E1A, 0x3A6A9A, 0x4A7A4A, 0x2A1A10][Int((seed >> 3) % 4)]

        body.scale = v3(0.5, 0.5, 0.5)
        node.addChildNode(body)

        // Hips and legs.
        hips = body.pivot(at: v3(0, 0.95, 0))
        hips.add(block(woman ? 0.33 : 0.31, 0.2, 0.2, 0.085), trousers)
        hips.add(block(woman ? 0.34 : 0.32, 0.05, 0.215, 0.022), leather, at: v3(0, 0.075, 0))
        hips.add(block(0.055, 0.045, 0.02, 0.008), Look.material(Look.Hex.gold, roughness: 0.3, metalness: 0.9), at: v3(0, 0.075, 0.11))

        hipL = hips.pivot(at: v3(-0.088, -0.06, 0))
        hipR = hips.pivot(at: v3(0.088, -0.06, 0))
        func leg(_ hip: SCNNode) -> SCNNode {
            hip.add(capsule(0.07, 0.46), trousers, at: v3(0, -0.21, 0))
            let knee = hip.pivot(at: v3(0, -0.43, 0))
            knee.add(capsule(0.057, 0.42), trousers, at: v3(0, -0.19, -0.005))
            // Boot: upper, foot and sole.
            knee.add(tube(0.062, 0.14), shoes, at: v3(0, -0.36, -0.005))
            knee.add(block(0.108, 0.1, 0.22, 0.045), shoes, at: v3(0, -0.425, 0.04))
            knee.add(block(0.11, 0.025, 0.23, 0.01), sole, at: v3(0, -0.47, 0.04))
            return knee
        }
        kneeL = leg(hipL)
        kneeR = leg(hipR)

        // Torso in two rounded volumes, with a vest on top for hunters.
        torso = hips.pivot(at: v3(0, 0.06, 0))
        torso.add(block(woman ? 0.29 : 0.31, 0.26, 0.2, 0.09), jacket, at: v3(0, 0.13, 0))
        torso.add(block(woman ? 0.33 : 0.38, 0.3, woman ? 0.22 : 0.23, 0.1), jacket, at: v3(0, 0.34, 0))
        for x in [Float(-0.185), 0.185] {
            torso.add(ball(0.078, 14), jacket, at: v3(woman ? x * 0.9 : x, 0.43, 0))
        }
        if role == .hunter || role == .helper {
            let vestHex = outfit.vest
            let vestW: CGFloat = woman ? 0.34 : 0.39
            torso.add(block(vestW, 0.42, 0.245, 0.095), vest, at: v3(0, 0.25, 0))
            // Pockets, zip and the shoulder straps of the carrier.
            for x in [Float(-0.09), 0.09] {
                torso.add(block(0.09, 0.07, 0.02, 0.01), Look.material(Self.shade(vestHex, 0.82), roughness: 0.8), at: v3(x, 0.13, 0.125))
                torso.add(block(0.045, 0.44, 0.02, 0.01), leather, at: v3(x * 1.05, 0.3, 0.12), euler: v3(0, 0, x > 0 ? -0.05 : 0.05))
            }
            torso.add(block(0.012, 0.36, 0.01), Look.material(Self.shade(vestHex, 0.6), roughness: 0.6), at: v3(0, 0.27, 0.124))
        } else if isCook {
            torso.add(block(woman ? 0.3 : 0.34, 0.52, 0.02, 0.01), Look.material(0xF8F8F4, roughness: 0.95), at: v3(0, 0.16, 0.118))
            for y in [Float(0.3), 0.38] {
                torso.add(ball(0.012, 8), Look.material(0x2E2E34, roughness: 0.4), at: v3(0.06, y, 0.12))
            }
        } else {
            // Customers: shirt collar and buttons.
            torso.add(block(0.008, 0.3, 0.006), Look.material(Self.shade(casual.shirt, 0.7), roughness: 0.8), at: v3(0, 0.3, 0.117))
        }
        // Collar / scarf.
        torso.add(tube(0.085, 0.06, 16), role == .hunter ? accent : jacket, at: v3(0, 0.5, 0))
        neck = torso.pivot(at: v3(0, 0.52, 0))
        neck.add(tube(0.052, 0.12), skin, at: v3(0, 0.04, 0))

        // Head: skull, cheeks and jaw, chin, nose, ears, eyes with iris and pupil, brows, lips.
        head = neck.pivot(at: v3(0, 0.09, 0))
        head.add(ball(0.104, 24), skin, at: v3(0, 0.125, -0.004), scale: v3(0.9, 1, 1.0))
        head.add(ball(0.085, 20), skin, at: v3(0, 0.07, 0.018), scale: v3(woman ? 0.9 : 0.96, 0.86, 0.95))
        head.add(ball(0.036, 12), skin, at: v3(0, 0.02, 0.07), scale: v3(1.1, 0.9, 0.9))
        head.add(block(0.026, 0.05, 0.036, 0.012), skin, at: v3(0, 0.092, 0.1), euler: v3(-0.18, 0, 0))
        head.add(ball(0.018, 10), skin, at: v3(0, 0.07, 0.112), scale: v3(1.3, 0.8, 0.9))
        for x in [Float(-1), 1] {
            head.add(ball(0.026, 10), skin, at: v3(x * 0.096, 0.1, -0.005), scale: v3(0.45, 1, 0.75))
            let eye = head.pivot(at: v3(x * 0.036, 0.116, 0.082))
            eye.add(ball(0.0165, 12), Look.material(0xF6F3EE, roughness: 0.25), scale: v3(1.15, 0.85, 0.7))
            eye.add(ball(0.0095, 10), Look.material(irisHex, roughness: 0.2), at: v3(0, 0, 0.0095))
            eye.add(ball(0.0048, 8), Look.material(0x0A0806, roughness: 0.1), at: v3(0, 0, 0.0145))
            // Upper lid gives the eye a shape.
            eye.add(ball(0.0175, 10), skin, at: v3(0, 0.0065, -0.001), scale: v3(1.2, 0.5, 0.75))
            head.add(block(0.042, 0.009, 0.012, 0.004), brow, at: v3(x * 0.037, 0.142, 0.09), euler: v3(0.1, 0, x * -0.1))
            head.add(ball(0.03, 10), Look.material(Self.shade(skinHex, 0.93, red: 0.05), roughness: 0.6), at: v3(x * 0.05, 0.072, 0.07), scale: v3(1, 0.7, 0.5))
        }
        head.add(block(0.042, 0.008, 0.01, 0.004), lip, at: v3(0, 0.046, 0.094))
        head.add(block(0.034, 0.008, 0.01, 0.004), lip, at: v3(0, 0.038, 0.091))

        // Hair.
        let hairCap = ball(0.111, 20)
        head.add(hairCap, hair, at: v3(0, 0.145, -0.02), scale: v3(0.95, 0.82, 1.03))
        let style = look.hair % HeroLook.hairStyles
        if woman {
            switch style {
            case 0:
                head.add(block(0.21, 0.3, 0.07, 0.035), hair, at: v3(0, 0.02, -0.075))
                for x in [Float(-0.09), 0.09] { head.add(block(0.04, 0.2, 0.09, 0.02), hair, at: v3(x, 0.06, -0.02)) }
            case 1:
                head.add(ball(0.055, 12), hair, at: v3(0, 0.215, -0.1))
            default:
                head.add(capsule(0.03, 0.26), hair, at: v3(0, 0.0, -0.13), euler: v3(0.25, 0, 0))
                head.add(ball(0.03, 8), accent, at: v3(0, 0.12, -0.115))
            }
            head.add(block(0.17, 0.035, 0.05, 0.017), hair, at: v3(0, 0.19, 0.075), euler: v3(0.3, 0, 0.12))
        } else {
            switch style {
            case 1:
                head.add(block(0.15, 0.07, 0.08, 0.03), hair, at: v3(0, 0.205, 0.05), euler: v3(-0.2, 0, 0))
            case 2:
                head.add(ball(0.112, 18), hair, at: v3(0, 0.152, -0.03), scale: v3(0.98, 0.78, 1.0))
            default:
                head.add(block(0.15, 0.035, 0.05, 0.015), hair, at: v3(0, 0.2, 0.07), euler: v3(0.25, 0, 0))
            }
            switch look.beard % HeroLook.beards {
            case 1:
                head.add(ball(0.084, 16), Look.material(Self.shade(hairHex, 1.0), roughness: 0.95, alpha: 0.55), at: v3(0, 0.058, 0.02), scale: v3(0.99, 0.8, 0.96))
            case 2:
                head.add(ball(0.072, 14), hair, at: v3(0, 0.035, 0.05), scale: v3(1.08, 0.95, 0.85))
                head.add(block(0.06, 0.016, 0.02, 0.008), hair, at: v3(0, 0.06, 0.1))
            default:
                break
            }
        }
        // Hats.
        let hatColor = role == .customer ? Look.material(0x3A4A6A, roughness: 0.8) : accent
        switch isCook ? 4 : look.hat % HeroLook.hats {
        case 1:
            head.add(ball(0.116, 18), hatColor, at: v3(0, 0.158, -0.01), scale: v3(1, 0.62, 1.02))
            head.add(block(0.15, 0.012, 0.1, 0.005), hatColor, at: v3(0, 0.17, 0.11), euler: v3(-0.12, 0, 0))
        case 2:
            let felt = Look.material(role == .hunter ? 0x6B4A2E : 0x5A4632, roughness: 0.85)
            head.add(tube(0.2, 0.012, 24), felt, at: v3(0, 0.19, 0), euler: v3(0.05, 0, 0))
            head.add(tube(0.096, 0.11, 18), felt, at: v3(0, 0.25, 0))
            head.add(ball(0.096, 14), felt, at: v3(0, 0.3, 0), scale: v3(1, 0.3, 1))
            head.add(tube(0.098, 0.022, 18), accent, at: v3(0, 0.21, 0))
        case 3:
            head.add(ball(0.118, 18), accent, at: v3(0, 0.155, -0.008), scale: v3(1, 0.82, 1.02))
            head.add(tube(0.118, 0.04, 18), Look.material(Self.shade(outfit.accent, 0.8), roughness: 0.9), at: v3(0, 0.12, -0.008))
            head.add(ball(0.035, 10), Look.material(0xF2EEE6, roughness: 1), at: v3(0, 0.255, -0.01))
        case 4:
            let white = Look.material(0xFAFAF6, roughness: 0.95)
            head.add(tube(0.11, 0.06, 18), white, at: v3(0, 0.2, -0.01))
            head.add(ball(0.13, 16), white, at: v3(0, 0.28, -0.01), scale: v3(1, 0.55, 1))
        default:
            break
        }

        // Arms: sleeves, cuffs and hands with a thumb.
        let shoulderW: Float = woman ? 0.17 : 0.2
        shoulderL = torso.pivot(at: v3(-shoulderW, 0.43, 0))
        shoulderR = torso.pivot(at: v3(shoulderW, 0.43, 0))
        func arm(_ shoulder: SCNNode, side: Float) -> (SCNNode, SCNNode) {
            shoulder.add(capsule(0.05, 0.3), jacket, at: v3(0, -0.14, 0))
            let elbow = shoulder.pivot(at: v3(0, -0.28, 0))
            elbow.add(capsule(0.043, 0.25), jacket, at: v3(0, -0.11, 0))
            elbow.add(tube(0.046, 0.03), role == .hunter ? leather : jacket, at: v3(0, -0.22, 0))
            let hand = elbow.pivot(at: v3(0, -0.25, 0))
            hand.add(block(0.055, 0.085, 0.032, 0.014), skin, at: v3(0, -0.04, 0.005))
            hand.add(capsule(0.012, 0.05), skin, at: v3(-side * 0.03, -0.03, 0.02), euler: v3(0.3, 0, side * 0.4))
            return (elbow, hand)
        }
        let left = arm(shoulderL, side: -1)
        let right = arm(shoulderR, side: 1)
        elbowL = left.0
        handL = left.1
        elbowR = right.0
        handR = right.1

        // The carrier frame on the back of hunters: the pile sits on it.
        if role == .hunter || role == .helper {
            let frame = Look.material(Look.Hex.woodDark, roughness: 0.7)
            torso.add(block(0.3, 0.36, 0.05, 0.015), leather, at: v3(0, 0.27, -0.14))
            torso.add(block(0.34, 0.025, 0.2, 0.008), frame, at: v3(0, 0.08, -0.21))
            for x in [Float(-0.15), 0.15] { torso.add(tube(0.012, 0.5), frame, at: v3(x, 0.3, -0.18)) }
            stackAnchor.position = v3(0, 0.1, -0.24)
        } else {
            stackAnchor.position = v3(0, 0.1, -0.2)
        }
        torso.addChildNode(stackAnchor)
        _ = rng.next()
        node.castsShadow = true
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
        guard let model else { return }
        // Bows are held in the left hand, everything else in the right.
        if case .weapon(let w) = new, w == .bow {
            model.position = v3(0, -0.05, 0.02)
            handL.addChildNode(model)
        } else {
            model.position = v3(0, -0.05, 0.02)
            handR.addChildNode(model)
        }
        held = model
    }

    /// A shot: the shoulders kick back.
    func fire() { recoil = 1 }
    /// Chop, flip, cast: a work swing.
    func strike() { work = 0 }
    /// Jumps with arms up (a happy customer).
    func celebrate() { cheer = 0; mood = .happy }
    func flinch() { hurt = 1 }

    func update(dt: Double, speed: Double) {
        node.eulerAngles.y = approachAngle(node.eulerAngles.y, heading, Float(dt * 12))
        let s = Float(min(1, max(0, speed)))
        clock += dt
        if s > 0.02 {
            phase += dt * (5.2 + 6.8 * Double(s))
        } else {
            let rest = (phase / .pi).rounded() * .pi
            phase += (rest - phase) * min(1, dt * 10)
        }
        aim += ((aiming ? 1 : 0) - aim) * Float(min(1, dt * 14))
        recoil = max(0, recoil - dt * 7)
        hurt = max(0, hurt - dt * 4)

        // Legs: the swing, the knee bend on the way forward, and a little bounce.
        let swing = Float(sin(phase)) * 0.75 * s
        hipL.eulerAngles.x = swing
        hipR.eulerAngles.x = -swing
        kneeL.eulerAngles.x = Float(max(0, sin(phase + 1.4))) * 1.05 * s + 0.04
        kneeR.eulerAngles.x = Float(max(0, sin(phase + 1.4 + .pi))) * 1.05 * s + 0.04
        var lift = abs(Float(sin(phase))) * 0.035 * s
        var lean = -0.08 * s - Float(recoil) * 0.12 + Float(hurt) * 0.25
        let breath = Float(sin(clock * 2.1)) * 0.012

        // Arms.
        let armSwing = -swing * 0.8
        var lx: Float = armSwing, lz: Float = -0.1, le: Float = -0.2 - 0.25 * s
        var rx: Float = -armSwing, rz: Float = 0.1, re: Float = -0.2 - 0.25 * s
        var torsoTwist: Float = 0
        var headPitch: Float = Float(sin(clock * 0.45)) * 0.05
        var headYaw: Float = Float(sin(clock * 0.31)) * 0.2 * (1 - s)

        if carrying && aim < 0.5 {
            // Thumbs under the straps.
            lx = -0.35 + armSwing * 0.15; lz = -0.05; le = -1.55
            rx = -0.35 - armSwing * 0.15; rz = 0.05; re = -1.55
        }
        switch item {
        case .weapon(let w) where w == .bow:
            // Bow arm straight out, the other pulls the string to the cheek.
            let k = aim
            lx = lx + (-1.5 - lx) * k; lz = lz + (0.12 - lz) * k; le = le + (-0.05 - le) * k
            rx = rx + (-1.45 - rx) * k; rz = rz + (0.5 - rz) * k; re = re + (-2.0 - re) * k
            torsoTwist = 0.35 * k
            if aim < 0.5 && !carrying { lx = -0.25 + armSwing * 0.4; le = -0.5 }
        case .weapon:
            let k = aim
            // Rifle shouldered: right hand at the grip, left under the barrel.
            rx = rx + (-1.25 - rx) * k; rz = rz + (0.05 - rz) * k; re = re + (-1.15 - re) * k
            lx = lx + (-1.45 - lx) * k; lz = lz + (0.55 - lz) * k; le = le + (-0.55 - le) * k
            torsoTwist = 0.15 * k
            if aim < 0.5 && !carrying { rx = -0.35 + armSwing * 0.3; re = -0.9 }
        case .rod:
            rx = -0.9; re = -0.6; rz = 0.05
            lx = -0.7; le = -0.9; lz = -0.3
            headPitch = 0.25
        case .cleaver, .spatula:
            rx = -0.5; re = -1.1
        case .none:
            break
        }
        if let w0 = work {
            let w = w0 + dt / 0.42
            work = w < 1 ? w : nil
            let t = Float(sin(min(1, w) * .pi))
            rx = -0.6 - 1.4 * t; re = -1.0 + 0.6 * t
            headPitch = 0.35
        }
        if let c0 = cheer {
            let c = c0 + dt / 0.9
            cheer = c < 1 ? c : nil
            let t = Float(sin(min(1, c) * .pi))
            lift += t * 0.16
            lx = -2.6 * t; lz = -0.35 * t; le = -0.2
            rx = -2.6 * t; rz = 0.35 * t; re = -0.2
            if cheer == nil { mood = .calm }
        }
        if mood == .angry {
            headYaw = Float(sin(clock * 14)) * 0.35
            lx = -0.4; lz = -0.2; le = -1.9
            rx = -0.4; rz = 0.2; re = -1.9
            lean += 0.05
        }
        if fishing { headPitch = 0.3 }
        // Recoil kicks the shooting arm up.
        rx -= Float(recoil) * 0.35
        lx -= Float(recoil) * 0.25

        shoulderL.eulerAngles = v3(lx, 0, lz)
        shoulderR.eulerAngles = v3(rx, 0, rz)
        elbowL.eulerAngles.x = le
        elbowR.eulerAngles.x = re
        hips.position.y = 0.95 + lift
        torso.eulerAngles = v3(lean, torsoTwist, 0)
        torso.scale = v3(1, 1 + breath, 1)
        head.eulerAngles = v3(headPitch, headYaw - torsoTwist * 0.8, 0)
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
                for x in [Float(-0.014), 0.014] { root.add(tube(0.014, 0.6, 10), steel, at: v3(x, 0.015, 0.45), euler: v3(.pi / 2, 0, 0)) }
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
                    for x in [Float(-0.03), 0.03] { root.add(tube(0.006, 0.18, 6), black, at: v3(x, -0.05, 0.42), euler: v3(0.3, 0, x * 8)) }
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
