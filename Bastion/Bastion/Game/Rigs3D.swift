import SceneKit
import UIKit

/// Anything that walks and fights in the world.
@MainActor
protocol Creature: AnyObject {
    var node: SCNNode { get }
    /// Smoothly turns towards this angle (radians around y; 0 faces south, towards the camera).
    var heading: Float { get set }
    /// `speed` is 0…1 of a full run.
    func update(dt: Double, speed: Double)
    /// Starts an attack or work swing.
    func strike()
}

enum HeldTool: Equatable {
    case none, axe, pickaxe, sword, sickle, rod, club
}

private func v(_ x: Float, _ y: Float, _ z: Float) -> SCNVector3 { SCNVector3(x, y, z) }

private func capsule(_ r: CGFloat, _ h: CGFloat) -> SCNCapsule {
    let c = SCNCapsule(capRadius: r, height: h)
    c.radialSegmentCount = 14
    c.heightSegmentCount = 1
    c.capSegmentCount = 8
    return c
}

private func ball(_ r: CGFloat, _ segments: Int = 16) -> SCNSphere {
    let s = SCNSphere(radius: r)
    s.segmentCount = segments
    return s
}

private func box(_ w: CGFloat, _ h: CGFloat, _ l: CGFloat, _ c: CGFloat = 0) -> SCNBox { SCNBox(width: w, height: h, length: l, chamferRadius: c) }

/// Eases an angle towards a target the short way round.
private func approach(_ current: Float, _ target: Float, _ k: Float) -> Float {
    var d = target - current
    while d > .pi { d -= 2 * .pi }
    while d < -.pi { d += 2 * .pi }
    return current + d * min(1, k)
}

// MARK: - People

/// A person built like a real one (about 1.8 m, half a tile wide), with jointed arms and legs.
@MainActor
final class HumanRig: Creature {
    enum Role { case hero, villager, bandit }

    let node = SCNNode()
    var heading: Float = 0
    private let body = SCNNode()
    private let hips: SCNNode
    private let torso: SCNNode
    private let head: SCNNode
    private let shoulderL: SCNNode, shoulderR: SCNNode
    private let elbowL: SCNNode, elbowR: SCNNode
    private let hipL: SCNNode, hipR: SCNNode
    private let kneeL: SCNNode, kneeR: SCNNode
    private let hand: SCNNode
    private var toolNode: SCNNode?
    private(set) var tool: HeldTool = .none
    private var phase = 0.0
    private var breath = 0.0
    private var swing: Double?
    private var swingDuration = 0.45

    init(look: Appearance, role: Role) {
        let bandit = role == .bandit
        let woman = look.body == 1 && !bandit
        let skin = Look.material(Look.skins[look.skin % Look.skins.count], roughness: 0.55)
        let hair = Look.material(Look.hairColors[look.hairColor % Look.hairColors.count], roughness: 0.7)
        let outfit = bandit ? (tunic: UInt32(0x3A2C2C), trousers: UInt32(0x2A2420), accent: UInt32(0x6E2A22)) : Look.outfits[look.outfit % Look.outfits.count]
        let tunic = Look.material(outfit.tunic, roughness: 0.92)
        let trousers = Look.material(outfit.trousers, roughness: 0.9)
        let accent = Look.material(outfit.accent, roughness: 0.75)
        let leather = Look.material(Look.Hex.leatherDark, roughness: 0.65)

        body.scale = v(0.5, 0.5, 0.5)
        node.addChildNode(body)
        hips = body.pivot(at: v(0, 0.94, 0))
        hips.add(box(woman ? 0.31 : 0.29, 0.2, 0.2, 0.07), trousers)
        hips.add(box(0.32, 0.06, 0.22, 0.025), leather, at: v(0, 0.08, 0))
        hips.add(box(0.06, 0.05, 0.02, 0.01), Look.material(Look.Hex.gold, roughness: 0.3, metalness: 0.9), at: v(0, 0.08, 0.115))
        torso = hips.pivot(at: v(0, 0.08, 0))
        torso.add(box(woman ? 0.31 : 0.37, 0.5, 0.22, 0.09), tunic, at: v(0, 0.27, 0))
        if woman {
            torso.add(SCNCone(topRadius: 0.16, bottomRadius: 0.24, height: 0.3), tunic, at: v(0, -0.09, 0))
        } else {
            torso.add(box(0.35, 0.14, 0.21, 0.05), tunic, at: v(0, -0.02, 0))
        }
        torso.add(box(woman ? 0.2 : 0.24, 0.04, 0.23, 0.015), accent, at: v(0, 0.5, 0))
        torso.add(SCNCylinder(radius: 0.055, height: 0.1), skin, at: v(0, 0.56, 0))

        head = torso.pivot(at: v(0, 0.6, 0))
        head.add(ball(0.115, 24), skin, at: v(0, 0.12, 0), scale: v(0.94, 1.1, 1))
        for x in [Float(-0.04), 0.04] {
            head.add(ball(0.017, 10), Look.material(0xF6F2EA, roughness: 0.3), at: v(x, 0.14, 0.096))
            head.add(ball(0.01, 8), Look.material(0x1E1610, roughness: 0.2), at: v(x, 0.14, 0.111))
            head.add(box(0.045, 0.009, 0.012, 0.004), hair, at: v(x, 0.172, 0.103), euler: v(0, 0, x > 0 ? -0.12 : 0.12))
            head.add(ball(0.024, 8), skin, at: v(x * 2.75, 0.12, -0.005), scale: v(0.5, 1, 0.8))
        }
        head.add(ball(0.02, 10), skin, at: v(0, 0.115, 0.112), scale: v(0.8, 1, 1.1))
        head.add(box(0.04, 0.007, 0.006, 0.003), Look.material(0x9A5A4A, roughness: 0.6), at: v(0, 0.075, 0.104))
        if bandit {
            let hood = Look.material(0x2E2424, roughness: 0.95)
            head.add(ball(0.145, 18), hood, at: v(0, 0.15, -0.045), scale: v(1.02, 1.04, 1.05))
            head.add(box(0.2, 0.06, 0.04, 0.02), Look.material(0x1E1816, roughness: 0.9), at: v(0, 0.085, 0.095))
        } else {
            head.add(ball(0.125, 18), hair, at: v(0, 0.19, -0.03), scale: v(1.03, 0.72, 1.02))
            switch (woman, look.hair % Appearance.hairStyles) {
            case (true, 0):
                head.add(box(0.25, 0.32, 0.08, 0.04), hair, at: v(0, 0.03, -0.085))
            case (true, 1):
                head.add(ball(0.065, 12), hair, at: v(0, 0.22, -0.13))
            case (true, _):
                head.add(capsule(0.032, 0.34), hair, at: v(0, -0.04, -0.12))
            case (false, 1):
                head.add(box(0.17, 0.09, 0.07, 0.035), hair, at: v(0, 0.05, 0.075))
                head.add(box(0.09, 0.02, 0.02, 0.01), hair, at: v(0, 0.092, 0.11))
            case (false, 2):
                head.add(ball(0.13, 16), hair, at: v(0, 0.21, -0.025), scale: v(1.05, 0.6, 1.05))
            default:
                break
            }
        }

        let shoulderW: Float = woman ? 0.185 : 0.22
        shoulderL = torso.pivot(at: v(-shoulderW, 0.46, 0))
        shoulderR = torso.pivot(at: v(shoulderW, 0.46, 0))
        func arm(_ shoulder: SCNNode) -> SCNNode {
            shoulder.add(capsule(0.05, 0.3), tunic, at: v(0, -0.14, 0))
            let elbow = shoulder.pivot(at: v(0, -0.28, 0))
            elbow.add(capsule(0.042, 0.27), bandit ? tunic : skin, at: v(0, -0.12, 0))
            elbow.add(ball(0.047, 12), skin, at: v(0, -0.27, 0.005))
            return elbow
        }
        elbowL = arm(shoulderL)
        elbowR = arm(shoulderR)
        hand = elbowR.pivot(at: v(0, -0.28, 0))

        hipL = hips.pivot(at: v(-0.085, -0.05, 0))
        hipR = hips.pivot(at: v(0.085, -0.05, 0))
        func leg(_ hip: SCNNode) -> SCNNode {
            hip.add(capsule(0.07, 0.44), trousers, at: v(0, -0.2, 0))
            let knee = hip.pivot(at: v(0, -0.42, 0))
            knee.add(capsule(0.056, 0.4), trousers, at: v(0, -0.17, 0))
            knee.add(box(0.11, 0.13, 0.23, 0.04), leather, at: v(0, -0.39, 0.035))
            return knee
        }
        kneeL = leg(hipL)
        kneeR = leg(hipR)

        if role == .hero {
            torso.add(box(0.27, 0.33, 0.13, 0.04), Look.material(Look.Hex.leather, roughness: 0.7), at: v(0, 0.3, -0.17))
            torso.add(SCNCylinder(radius: 0.055, height: 0.32), Look.material(Look.Hex.linen, roughness: 0.95), at: v(0, 0.5, -0.17), euler: v(0, 0, .pi / 2))
            torso.add(box(0.04, 0.42, 0.02, 0.01), leather, at: v(-0.1, 0.27, 0.115), euler: v(0, 0, 0.35))
        }
        if role == .villager {
            torso.add(box(woman ? 0.26 : 0.3, 0.4, 0.02, 0.01), Look.material(Look.Hex.linen, roughness: 0.95), at: v(0, 0.08, 0.115))
        }
        node.castsShadow = true
    }

    func setTool(_ t: HeldTool) {
        guard t != tool else { return }
        tool = t
        toolNode?.removeFromParentNode()
        toolNode = nil
        guard t != .none else { return }
        let n = SCNNode()
        let wood = Look.material(Look.Hex.woodLight, roughness: 0.8)
        let iron = Look.material(Look.Hex.iron, roughness: 0.35, metalness: 0.9)
        switch t {
        case .axe:
            n.add(SCNCylinder(radius: 0.018, height: 0.56), wood, at: v(0, 0, 0.2), euler: v(.pi / 2, 0, 0))
            n.add(box(0.025, 0.16, 0.11, 0.01), iron, at: v(0, -0.06, 0.44))
        case .pickaxe:
            n.add(SCNCylinder(radius: 0.018, height: 0.56), wood, at: v(0, 0, 0.2), euler: v(.pi / 2, 0, 0))
            n.add(SCNCone(topRadius: 0.004, bottomRadius: 0.022, height: 0.36), iron, at: v(0, 0, 0.46))
        case .sword:
            n.add(SCNCylinder(radius: 0.017, height: 0.12), Look.material(Look.Hex.leatherDark, roughness: 0.6), at: v(0, 0, 0.0), euler: v(.pi / 2, 0, 0))
            n.add(box(0.16, 0.025, 0.03, 0.008), Look.material(Look.Hex.gold, roughness: 0.3, metalness: 0.9), at: v(0, 0, 0.07))
            n.add(box(0.045, 0.012, 0.62, 0.004), Look.material(0xD9DEE2, roughness: 0.2, metalness: 1), at: v(0, 0, 0.39))
        case .sickle:
            n.add(SCNCylinder(radius: 0.017, height: 0.2), wood, at: v(0, 0, 0.06), euler: v(.pi / 2, 0, 0))
            n.add(SCNTorus(ringRadius: 0.1, pipeRadius: 0.01), iron, at: v(0, -0.02, 0.24), euler: v(0, 0, .pi / 2), scale: v(1, 1, 0.8))
        case .rod:
            n.add(SCNCylinder(radius: 0.012, height: 1.3), Look.material(0x9C7A4A, roughness: 0.6), at: v(0, 0.2, 0.6), euler: v(1.2, 0, 0))
        case .club:
            n.add(SCNCone(topRadius: 0.06, bottomRadius: 0.025, height: 0.5), Look.material(Look.Hex.bark, roughness: 0.9), at: v(0, 0, 0.22), euler: v(.pi / 2, 0, 0))
        case .none:
            break
        }
        hand.addChildNode(n)
        toolNode = n
    }

    func strike() { strike(duration: 0.45) }

    func strike(duration: Double) {
        swingDuration = duration
        swing = 0
    }

    func update(dt: Double, speed: Double) {
        node.eulerAngles.y = approach(node.eulerAngles.y, heading, Float(dt * 12))
        let s = Float(min(1, max(0, speed)))
        if s > 0.02 {
            phase += dt * (5.5 + 6.5 * Double(s))
        } else {
            // Settle the legs back to standing.
            let rest = (phase / .pi).rounded() * .pi
            phase += (rest - phase) * min(1, dt * 10)
        }
        breath += dt
        let walk = Float(sin(phase)) * 0.72 * s
        hipL.eulerAngles.x = walk
        hipR.eulerAngles.x = -walk
        kneeL.eulerAngles.x = Float(max(0, sin(phase + 1.3))) * 0.95 * s
        kneeR.eulerAngles.x = Float(max(0, sin(phase + 1.3 + .pi))) * 0.95 * s
        hips.position.y = 0.94 + abs(Float(sin(phase))) * 0.035 * s
        torso.eulerAngles.x = -0.07 * s
        torso.scale = v(1, 1 + Float(sin(breath * 2.2)) * 0.012, 1)
        head.eulerAngles.y = Float(sin(breath * 0.35)) * 0.15 * (1 - s)
        shoulderL.eulerAngles = v(-walk * 0.85, 0, -0.08)
        elbowL.eulerAngles.x = -0.25 - 0.25 * s
        if let p0 = swing {
            let p = p0 + dt / swingDuration
            swing = p < 1 ? p : nil
            let raise: Float, elbow: Float, twist: Float
            switch p {
            case ..<0.4:
                let t = Float(p / 0.4)
                raise = -2.5 * t; elbow = -0.6 * t; twist = 0.25 * t
            case ..<0.58:
                let t = Float((p - 0.4) / 0.18)
                raise = -2.5 + 2.35 * t; elbow = -0.6 + 0.45 * t; twist = 0.25 - 0.55 * t
            default:
                let t = Float((p - 0.58) / 0.42)
                raise = -0.15 * (1 - t); elbow = -0.15 - 0.15 * t; twist = -0.3 * (1 - t)
            }
            shoulderR.eulerAngles = v(raise, 0, 0.05)
            elbowR.eulerAngles.x = elbow
            torso.eulerAngles.y = twist
        } else {
            shoulderR.eulerAngles = v(walk * 0.85 * (tool == .none ? 1 : 0.4), 0, 0.08)
            elbowR.eulerAngles.x = tool == .none ? -0.25 - 0.25 * s : -0.85
            torso.eulerAngles.y = 0
        }
    }

    /// Tilts back while hurt or knocked out (0…1).
    func flinch(_ amount: Float) {
        body.eulerAngles.x = -0.35 * amount
    }
}

// MARK: - Animals

/// Wolves, boars and the bear: four jointed legs, a body that bobs and a head that lunges.
@MainActor
final class BeastRig: Creature {
    let node = SCNNode()
    var heading: Float = 0
    private let body = SCNNode()
    private let trunk: SCNNode
    private let head: SCNNode
    private var legs: [SCNNode] = []
    private var tail: SCNNode?
    private var phase = Double.random(in: 0...6)
    private var lunge: Double?
    private let gait: Double

    init(kind: EnemyKind) {
        let fur: UInt32, dark: UInt32, light: UInt32
        let scale: Float
        switch kind {
        case .wolf: fur = 0x7A7468; dark = 0x4E4A44; light = 0xB8B0A2; scale = 0.5; gait = 1.25
        case .boar: fur = 0x4A3626; dark = 0x2E2218; light = 0x7A5A4A; scale = 0.5; gait = 1.5
        case .bear, .bandit: fur = 0x5A3A22; dark = 0x3A2414; light = 0x8A6A4A; scale = 0.62; gait = 0.8
        }
        let furM = Look.material(fur, roughness: 0.95)
        let darkM = Look.material(dark, roughness: 0.95)
        let lightM = Look.material(light, roughness: 0.95)
        let eyeM = Look.material(kind == .bear ? 0x1A120C : 0x2A1A0A, roughness: 0.2, emission: kind == .wolf ? 0x3A2A00 : nil)
        body.scale = v(scale, scale, scale)
        node.addChildNode(body)
        trunk = body.pivot(at: v(0, 0, 0))
        head = SCNNode()
        switch kind {
        case .wolf:
            trunk.add(capsule(0.17, 0.85), furM, at: v(0, 0.62, -0.02), euler: v(.pi / 2, 0, 0))
            trunk.add(ball(0.2), furM, at: v(0, 0.67, 0.24), scale: v(1, 1.05, 1))
            trunk.add(ball(0.15), lightM, at: v(0, 0.55, 0.24), scale: v(0.9, 0.8, 1.1))
            trunk.add(box(0.06, 0.05, 0.6, 0.02), darkM, at: v(0, 0.79, -0.02))
            head.position = v(0, 0.84, 0.46)
            head.add(ball(0.135), furM, scale: v(1, 0.95, 1.05))
            head.add(SCNCone(topRadius: 0.035, bottomRadius: 0.075, height: 0.2), furM, at: v(0, -0.04, 0.16), euler: v(.pi / 2, 0, 0))
            head.add(ball(0.026, 8), Look.material(0x111111, roughness: 0.2), at: v(0, -0.03, 0.265))
            for x in [Float(-0.065), 0.065] {
                head.add(SCNCone(topRadius: 0, bottomRadius: 0.045, height: 0.11), darkM, at: v(x, 0.13, -0.02), euler: v(-0.15, 0, x > 0 ? -0.2 : 0.2))
                head.add(ball(0.018, 8), eyeM, at: v(x * 0.85, 0.035, 0.11))
            }
            let t = trunk.pivot(at: v(0, 0.7, -0.45))
            t.add(capsule(0.055, 0.45), furM, at: v(0, -0.12, -0.12), euler: v(-0.9, 0, 0))
            tail = t
            for (x, z) in [(-0.1, 0.27), (0.1, 0.27), (-0.1, -0.3), (0.1, -0.3)] as [(Float, Float)] {
                let leg = trunk.pivot(at: v(x, 0.55, z))
                leg.add(capsule(0.045, 0.52), furM, at: v(0, -0.25, 0))
                leg.add(ball(0.05, 8), darkM, at: v(0, -0.5, 0.02), scale: v(1, 0.6, 1.3))
                legs.append(leg)
            }
        case .boar:
            trunk.add(ball(0.35), furM, at: v(0, 0.5, 0), scale: v(0.88, 0.86, 1.35))
            trunk.add(box(0.07, 0.09, 0.7, 0.03), darkM, at: v(0, 0.8, 0.02))
            head.position = v(0, 0.47, 0.48)
            head.add(ball(0.2), furM, scale: v(0.9, 0.95, 1.15))
            head.add(SCNCylinder(radius: 0.075, height: 0.14), lightM, at: v(0, -0.06, 0.2), euler: v(.pi / 2, 0, 0))
            head.add(SCNCylinder(radius: 0.06, height: 0.01), Look.material(0x3A2A24, roughness: 0.4), at: v(0, -0.06, 0.275), euler: v(.pi / 2, 0, 0))
            for x in [Float(-0.07), 0.07] {
                head.add(SCNCone(topRadius: 0, bottomRadius: 0.018, height: 0.12), Look.material(0xF2EADA, roughness: 0.4), at: v(x, -0.05, 0.22), euler: v(-0.6, 0, x > 0 ? -0.3 : 0.3))
                head.add(SCNCone(topRadius: 0, bottomRadius: 0.045, height: 0.08), darkM, at: v(x * 1.4, 0.16, -0.02), euler: v(-0.3, 0, x > 0 ? -0.5 : 0.5))
                head.add(ball(0.016, 8), eyeM, at: v(x, 0.06, 0.15))
            }
            for (x, z) in [(-0.15, 0.28), (0.15, 0.28), (-0.15, -0.3), (0.15, -0.3)] as [(Float, Float)] {
                let leg = trunk.pivot(at: v(x, 0.34, z))
                leg.add(capsule(0.05, 0.34), darkM, at: v(0, -0.16, 0))
                legs.append(leg)
            }
        case .bear, .bandit:
            trunk.add(ball(0.55), furM, at: v(0, 0.95, 0), scale: v(1, 0.9, 1.45))
            trunk.add(ball(0.38), furM, at: v(0, 1.28, 0.3))
            head.position = v(0, 1.12, 0.92)
            head.add(ball(0.3), furM)
            head.add(ball(0.14), lightM, at: v(0, -0.07, 0.25), scale: v(1, 0.85, 1.3))
            head.add(ball(0.05, 10), Look.material(0x111111, roughness: 0.25), at: v(0, -0.02, 0.42))
            for x in [Float(-0.19), 0.19] {
                head.add(ball(0.085, 10), furM, at: v(x, 0.24, -0.05))
                head.add(ball(0.025, 8), eyeM, at: v(x * 0.55, 0.08, 0.25))
            }
            for (x, z) in [(-0.33, 0.55), (0.33, 0.55), (-0.33, -0.55), (0.33, -0.55)] as [(Float, Float)] {
                let leg = trunk.pivot(at: v(x, 0.8, z))
                leg.add(capsule(0.15, 0.82), furM, at: v(0, -0.38, 0))
                leg.add(ball(0.15, 10), darkM, at: v(0, -0.76, 0.06), scale: v(1, 0.55, 1.3))
                legs.append(leg)
            }
        }
        trunk.addChildNode(head)
        node.castsShadow = true
    }

    func strike() { lunge = 0 }

    func update(dt: Double, speed: Double) {
        node.eulerAngles.y = approach(node.eulerAngles.y, heading, Float(dt * 9))
        let s = Float(min(1, max(0, speed)))
        phase += dt * (3 + 9 * Double(s)) * gait
        let swing = Float(sin(phase)) * 0.6 * s
        // Diagonal pairs move together, like a real trot.
        for (i, leg) in legs.enumerated() {
            leg.eulerAngles.x = (i == 0 || i == 3) ? swing : -swing
        }
        trunk.position.y = abs(Float(sin(phase))) * 0.04 * s
        tail?.eulerAngles.y = Float(sin(phase * 0.7)) * 0.4
        if let p0 = lunge {
            let p = p0 + dt / 0.35
            lunge = p < 1 ? p : nil
            let t = Float(sin(p * .pi))
            head.eulerAngles.x = 0.45 * t
            trunk.position.z = 0.12 * t
        } else {
            head.eulerAngles.x = Float(sin(phase * 0.5)) * 0.05
            trunk.position.z = 0
        }
    }
}
