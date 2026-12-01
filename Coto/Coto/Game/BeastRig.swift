import SceneKit
import UIKit

/// The shape of one species, in metres: the rig is built from it, so every animal shares the same skeleton
/// (four jointed legs, a neck that can graze, a head that looks around, ears, tail, horns or antlers).
struct BeastSpec {
    enum Ears { case pointy, long, round, floppy, small }
    enum Tail { case short, bushy, tuft, puff, none }
    enum Horns { case none, antlers, palmate, reindeer, curved, buffalo, straight, tusks }
    enum Gait { case trot, hop }

    var legLength: Float          // ground to the bottom of the body
    var bodyLength: Float
    var girth: Float              // body radius
    var chest: Float = 1.1        // chest radius relative to girth
    var rump: Float = 1.0
    var neckLength: Float
    var neckRadius: Float
    var neckPitch: Float          // radians above horizontal
    var headRadius: Float
    var snoutLength: Float
    var snoutRadius: Float
    var legRadius: Float
    var ears: Ears = .pointy
    var earSize: Float = 0.1
    var tail: Tail = .short
    var tailLength: Float = 0.15
    var horns: Horns = .none
    var hornSize: Float = 0.5
    var hump: Float = 0
    var mane = false
    var gait: Gait = .trot
    var paws = false
    var fur: UInt32
    var belly: UInt32
    var dark: UInt32
    var accent: UInt32? = nil
    var spots = false
    var metal: CGFloat = 0
    var glow: UInt32? = nil
    var scale: Float = 1

    static func of(_ kind: AnimalKind) -> BeastSpec {
        switch kind {
        case .rabbit:
            return BeastSpec(legLength: 0.08, bodyLength: 0.26, girth: 0.11, chest: 0.95, rump: 1.25, neckLength: 0.05, neckRadius: 0.06, neckPitch: 0.9,
                             headRadius: 0.075, snoutLength: 0.05, snoutRadius: 0.04, legRadius: 0.025, ears: .long, earSize: 0.13, tail: .puff, tailLength: 0.05,
                             gait: .hop, paws: true, fur: 0x9C8268, belly: 0xE8DCCB, dark: 0x6A5440)
        case .deer:
            return BeastSpec(legLength: 0.62, bodyLength: 0.95, girth: 0.21, chest: 1.08, neckLength: 0.42, neckRadius: 0.08, neckPitch: 0.95,
                             headRadius: 0.1, snoutLength: 0.2, snoutRadius: 0.05, legRadius: 0.035, ears: .pointy, earSize: 0.13, tail: .short, tailLength: 0.1,
                             horns: .antlers, hornSize: 0.45, fur: 0xA06A3C, belly: 0xE8D8C0, dark: 0x3A2A1E, accent: 0xF4ECE0)
        case .antelope:
            return BeastSpec(legLength: 0.6, bodyLength: 0.85, girth: 0.19, neckLength: 0.38, neckRadius: 0.065, neckPitch: 1.0,
                             headRadius: 0.085, snoutLength: 0.17, snoutRadius: 0.045, legRadius: 0.03, ears: .pointy, earSize: 0.11, tail: .tuft, tailLength: 0.16,
                             horns: .straight, hornSize: 0.5, fur: 0xC48A4A, belly: 0xF4ECE0, dark: 0x3A2A1E, accent: 0x4A3020)
        case .boar:
            return BeastSpec(legLength: 0.28, bodyLength: 0.95, girth: 0.3, chest: 1.12, rump: 0.92, neckLength: 0.12, neckRadius: 0.18, neckPitch: 0.1,
                             headRadius: 0.17, snoutLength: 0.22, snoutRadius: 0.075, legRadius: 0.05, ears: .pointy, earSize: 0.09, tail: .tuft, tailLength: 0.16,
                             horns: .tusks, hornSize: 0.5, hump: 0.12, mane: true, fur: 0x4A3626, belly: 0x5E4632, dark: 0x2A1E16)
        case .wolf:
            return BeastSpec(legLength: 0.45, bodyLength: 0.85, girth: 0.18, chest: 1.2, rump: 0.9, neckLength: 0.22, neckRadius: 0.11, neckPitch: 0.5,
                             headRadius: 0.11, snoutLength: 0.18, snoutRadius: 0.05, legRadius: 0.035, ears: .pointy, earSize: 0.09, tail: .bushy, tailLength: 0.4,
                             mane: true, paws: true, fur: 0x7E786C, belly: 0xD6D0C4, dark: 0x3E3A34)
        case .duck:
            return BeastSpec(legLength: 0.08, bodyLength: 0.3, girth: 0.12, neckLength: 0.12, neckRadius: 0.04, neckPitch: 1.3,
                             headRadius: 0.06, snoutLength: 0.07, snoutRadius: 0.025, legRadius: 0.012, ears: .small, earSize: 0, tail: .short, tailLength: 0.08,
                             paws: true, fur: 0x8A7A62, belly: 0xB8A68A, dark: 0xE8902E, accent: 0x1F6A3A)
        case .buffalo, .ironBuffalo:
            var s = BeastSpec(legLength: 0.6, bodyLength: 1.5, girth: 0.42, chest: 1.18, rump: 0.9, neckLength: 0.2, neckRadius: 0.3, neckPitch: 0.15,
                              headRadius: 0.22, snoutLength: 0.22, snoutRadius: 0.12, legRadius: 0.075, ears: .floppy, earSize: 0.12, tail: .tuft, tailLength: 0.5,
                              horns: .buffalo, hornSize: 0.7, hump: 0.25, mane: true, fur: 0x3A2E26, belly: 0x4A3E34, dark: 0x1E1814)
            if kind == .ironBuffalo { s.fur = 0x5A6068; s.belly = 0x6A7078; s.dark = 0x2A2E34; s.metal = 0.75; s.glow = 0x401010; s.scale = 1.5 }
            return s
        case .goat:
            return BeastSpec(legLength: 0.42, bodyLength: 0.75, girth: 0.2, neckLength: 0.24, neckRadius: 0.08, neckPitch: 0.85,
                             headRadius: 0.1, snoutLength: 0.15, snoutRadius: 0.05, legRadius: 0.035, ears: .pointy, earSize: 0.08, tail: .short, tailLength: 0.08,
                             horns: .curved, hornSize: 0.5, fur: 0xC8BCA8, belly: 0xEDE6DA, dark: 0x4A4238, accent: 0x6A5E50)
        case .elk, .goldenElk:
            var s = BeastSpec(legLength: 0.85, bodyLength: 1.35, girth: 0.32, chest: 1.12, neckLength: 0.42, neckRadius: 0.14, neckPitch: 0.7,
                              headRadius: 0.15, snoutLength: 0.32, snoutRadius: 0.09, legRadius: 0.055, ears: .pointy, earSize: 0.12, tail: .short, tailLength: 0.08,
                              horns: .palmate, hornSize: 0.85, hump: 0.15, mane: true, fur: 0x5A3E28, belly: 0x7A5E44, dark: 0x2A1E16)
            if kind == .goldenElk { s.fur = 0xE0B040; s.belly = 0xF2D27A; s.dark = 0x8A6420; s.metal = 0.85; s.glow = 0x3A2800; s.scale = 1.45 }
            return s
        case .reindeer:
            return BeastSpec(legLength: 0.6, bodyLength: 1.05, girth: 0.26, neckLength: 0.32, neckRadius: 0.11, neckPitch: 0.8,
                             headRadius: 0.11, snoutLength: 0.2, snoutRadius: 0.065, legRadius: 0.045, ears: .pointy, earSize: 0.09, tail: .short, tailLength: 0.08,
                             horns: .reindeer, hornSize: 0.7, mane: true, fur: 0x8A7460, belly: 0xEAE2D6, dark: 0x3A2E24, accent: 0xF4EEE6)
        case .bear, .giantBear:
            var s = BeastSpec(legLength: 0.5, bodyLength: 1.3, girth: 0.42, chest: 1.1, rump: 1.05, neckLength: 0.2, neckRadius: 0.26, neckPitch: 0.25,
                              headRadius: 0.24, snoutLength: 0.17, snoutRadius: 0.1, legRadius: 0.11, ears: .round, earSize: 0.08, tail: .none,
                              hump: 0.2, paws: true, fur: 0x5A3A22, belly: 0x6A4A30, dark: 0x2A1A10)
            if kind == .giantBear { s.scale = 1.55; s.fur = 0x4A2E1A; s.glow = 0x2A0A00 }
            return s
        }
    }

    static let dog = BeastSpec(legLength: 0.4, bodyLength: 0.72, girth: 0.16, chest: 1.15, rump: 0.92, neckLength: 0.2, neckRadius: 0.09, neckPitch: 0.75,
                               headRadius: 0.1, snoutLength: 0.14, snoutRadius: 0.05, legRadius: 0.032, ears: .floppy, earSize: 0.1, tail: .short, tailLength: 0.3,
                               paws: true, fur: 0xA8743C, belly: 0xF0E2CC, dark: 0x4A2E1A, accent: 0xF4ECE0)
}

/// A four-legged animal (or a duck) built from a `BeastSpec`.
@MainActor
final class BeastRig: Creature {
    let node = SCNNode()
    var heading: Float = 0
    let spec: BeastSpec
    private let body = SCNNode()
    private let trunk: SCNNode
    private let neck: SCNNode
    private let head: SCNNode
    private let jaw: SCNNode?
    private var legs: [(hip: SCNNode, knee: SCNNode, front: Bool, left: Bool)] = []
    private var tail: SCNNode?
    private var ears: [SCNNode] = []
    private var phase = Double.random(in: 0...6)
    private var clock = Double.random(in: 0...20)
    private var lunge: Double?
    private var pop = 0.0
    /// Head down eating grass (idle animals).
    var grazing = false
    private var graze: Float = 0
    /// 0 standing … 1 lying on the side.
    private(set) var fallen: Float = 0
    var dead = false
    let isDuck: Bool

    convenience init(kind: AnimalKind) {
        self.init(spec: BeastSpec.of(kind), duck: kind == .duck)
    }

    init(spec: BeastSpec, duck: Bool = false) {
        self.spec = spec
        isDuck = duck
        let s = spec
        let fur = Look.material(s.fur, roughness: s.metal > 0 ? 0.35 : 0.95, metalness: s.metal, emission: s.glow)
        let belly = Look.material(s.belly, roughness: s.metal > 0 ? 0.4 : 0.95, metalness: s.metal * 0.8)
        let dark = Look.material(s.dark, roughness: 0.7, metalness: s.metal * 0.5)
        let accent = s.accent.map { Look.material($0, roughness: 0.9) } ?? belly
        let hornM = Look.material(s.metal > 0.8 ? 0xFFE08A : 0xD8C8A8, roughness: 0.45, metalness: s.metal)
        let eye = Look.material(0x120C08, roughness: 0.08)
        let nose = Look.material(0x1A1412, roughness: 0.35)

        // Real animals are about this big; the map is two metres a unit.
        body.scale = v3(0.5 * s.scale, 0.5 * s.scale, 0.5 * s.scale)
        node.addChildNode(body)
        let y0 = s.legLength + s.girth * 0.9
        trunk = body.pivot(at: v3(0, y0, 0))
        let half = s.bodyLength / 2

        if duck {
            trunk.add(ball(CGFloat(s.girth), 16), fur, at: v3(0, 0, 0), scale: v3(0.85, 0.75, 1.3))
            trunk.add(ball(CGFloat(s.girth * 0.85), 14), belly, at: v3(0, -0.03, 0.02), scale: v3(0.85, 0.7, 1.2))
            for x in [Float(-1), 1] {
                trunk.add(ball(CGFloat(s.girth * 0.7), 12), Look.material(0x6A5A44, roughness: 0.8), at: v3(x * s.girth * 0.62, 0.02, -0.02), scale: v3(0.3, 0.7, 1.4))
                trunk.add(block(0.02, 0.02, 0.05, 0.008), Look.material(0x3A5AC8, roughness: 0.3, emission: 0x0A1440), at: v3(x * s.girth * 0.82, 0.03, -0.05))
            }
            trunk.add(SCNCone(topRadius: 0, bottomRadius: CGFloat(s.girth * 0.5), height: 0.12), fur, at: v3(0, 0.05, -half - 0.02), euler: v3(-1.9, 0, 0))
        } else {
            // Belly, chest and rump blend into one body.
            trunk.add(capsule(CGFloat(s.girth), CGFloat(s.bodyLength), 16), fur, euler: v3(.pi / 2, 0, 0))
            trunk.add(ball(CGFloat(s.girth * s.chest), 18), fur, at: v3(0, 0.02, half * 0.72), scale: v3(0.95, 1.02, 1))
            trunk.add(ball(CGFloat(s.girth * s.rump), 18), fur, at: v3(0, 0.03, -half * 0.75), scale: v3(0.98, 0.98, 1))
            trunk.add(capsule(CGFloat(s.girth * 0.8), CGFloat(s.bodyLength * 0.8), 14), belly, at: v3(0, -s.girth * 0.3, 0), euler: v3(.pi / 2, 0, 0), scale: v3(0.95, 1, 0.7))
            if s.hump > 0 {
                trunk.add(ball(CGFloat(s.girth * 0.9), 14), fur, at: v3(0, s.girth * 0.55, half * 0.5), scale: v3(0.85, 0.6 + s.hump * 2, 1.2))
            }
            if s.mane {
                trunk.add(ball(CGFloat(s.girth * 1.05), 14), Look.material(Self.darker(s.fur), roughness: 0.98, metalness: s.metal), at: v3(0, 0.05, half * 0.78), scale: v3(1.05, 1.08, 0.8))
            }
            if s.spots || s.accent != nil, !s.paws {
                // Pale rump patch, like deer and antelope.
                trunk.add(ball(CGFloat(s.girth * 0.55), 12), accent, at: v3(0, 0.02, -half - s.girth * 0.6), scale: v3(1, 1, 0.4))
            }
        }

        // Neck and head.
        neck = trunk.pivot(at: v3(0, duck ? 0.05 : s.girth * 0.4, duck ? half * 0.9 : half * 0.85))
        neck.eulerAngles.x = -s.neckPitch + .pi / 2
        neck.add(capsule(CGFloat(s.neckRadius), CGFloat(s.neckLength + s.neckRadius), 12), duck ? Look.material(s.accent ?? s.fur, roughness: 0.35) : fur, at: v3(0, s.neckLength / 2, 0))
        if s.mane && !duck {
            neck.add(block(CGFloat(s.neckRadius * 0.6), CGFloat(s.neckLength * 0.95), CGFloat(s.neckRadius * 1.1)), Look.material(Self.darker(s.fur), roughness: 1, metalness: s.metal),
                     at: v3(0, s.neckLength * 0.5, -s.neckRadius * 0.55))
        }
        head = neck.pivot(at: v3(0, s.neckLength, 0))
        // Head looks forward again whatever the neck angle.
        head.eulerAngles.x = s.neckPitch - .pi / 2
        let headM = duck ? Look.material(s.accent ?? s.fur, roughness: 0.3, emission: 0x021208) : fur
        head.add(ball(CGFloat(s.headRadius), 18), headM, scale: v3(0.92, 0.95, 1.05))
        // Muzzle: a tapered snout ending in a dark nose (a flat bill for the duck).
        if duck {
            head.add(block(CGFloat(s.snoutRadius * 2.2), CGFloat(s.snoutRadius * 0.7), CGFloat(s.snoutLength), 0.008), Look.material(0xE8A030, roughness: 0.5),
                     at: v3(0, -0.01, s.headRadius + s.snoutLength * 0.35))
            trunk.add(block(0.004, 0.012, 0.03), Look.material(0xF4F4F0), at: v3(0, 0.0, half + 0.05))
            jaw = nil
        } else {
            let snout = SCNCone(topRadius: CGFloat(s.snoutRadius * 0.85), bottomRadius: CGFloat(s.headRadius * 0.72), height: CGFloat(s.snoutLength))
            snout.radialSegmentCount = 16
            head.add(snout, fur, at: v3(0, -s.headRadius * 0.25, s.headRadius * 0.55 + s.snoutLength / 2), euler: v3(.pi / 2 + 0.12, 0, 0))
            head.add(ball(CGFloat(s.snoutRadius * 0.95), 12), s.paws ? fur : belly, at: v3(0, -s.headRadius * 0.32, s.headRadius * 0.55 + s.snoutLength), scale: v3(1.05, 0.85, 0.75))
            head.add(ball(CGFloat(s.snoutRadius * 0.55), 10), nose, at: v3(0, -s.headRadius * 0.22, s.headRadius * 0.6 + s.snoutLength + s.snoutRadius * 0.4), scale: v3(1.15, 0.75, 0.6))
            let j = head.pivot(at: v3(0, -s.headRadius * 0.55, s.headRadius * 0.45))
            j.add(block(CGFloat(s.snoutRadius * 1.3), CGFloat(s.snoutRadius * 0.45), CGFloat(s.snoutLength * 0.9), CGFloat(s.snoutRadius * 0.2)), belly,
                  at: v3(0, 0, s.snoutLength * 0.45))
            jaw = j
        }
        for x in [Float(-1), 1] {
            let ex = x * s.headRadius * 0.62, ey = s.headRadius * 0.22, ez = s.headRadius * 0.62
            head.add(ball(CGFloat(max(0.012, s.headRadius * 0.16)), 10), eye, at: v3(ex, ey, ez))
            head.add(ball(CGFloat(max(0.004, s.headRadius * 0.05)), 6), Look.material(0xFFFFFF, roughness: 0.05, emission: 0x404040), at: v3(ex * 1.05, ey + s.headRadius * 0.06, ez + s.headRadius * 0.1))
            guard s.ears != .small else { continue }
            let ear = head.pivot(at: v3(x * s.headRadius * 0.55, s.headRadius * 0.62, -s.headRadius * 0.15))
            switch s.ears {
            case .pointy:
                ear.add(SCNCone(topRadius: 0, bottomRadius: CGFloat(s.earSize * 0.45), height: CGFloat(s.earSize)), fur, at: v3(0, s.earSize / 2, 0), scale: v3(1, 1, 0.45))
                ear.add(SCNCone(topRadius: 0, bottomRadius: CGFloat(s.earSize * 0.3), height: CGFloat(s.earSize * 0.8)), Look.material(0xE8C8B8, roughness: 0.9), at: v3(0, s.earSize * 0.45, s.earSize * 0.06), scale: v3(1, 1, 0.3))
                ear.eulerAngles = v3(-0.15, 0, x * -0.5)
            case .long:
                ear.add(capsule(CGFloat(s.earSize * 0.18), CGFloat(s.earSize)), fur, at: v3(0, s.earSize / 2, 0), scale: v3(1, 1, 0.45))
                ear.add(capsule(CGFloat(s.earSize * 0.11), CGFloat(s.earSize * 0.85)), Look.material(0xE8B8B0, roughness: 0.9), at: v3(0, s.earSize / 2, s.earSize * 0.04), scale: v3(1, 1, 0.3))
                ear.eulerAngles = v3(-0.35, 0, x * -0.18)
            case .round:
                ear.add(ball(CGFloat(s.earSize), 10), fur, scale: v3(1, 1, 0.55))
            case .floppy:
                ear.add(capsule(CGFloat(s.earSize * 0.3), CGFloat(s.earSize * 1.2)), Look.material(Self.darker(s.fur), roughness: 0.95), at: v3(0, -s.earSize * 0.35, 0), scale: v3(0.45, 1, 1))
                ear.eulerAngles = v3(0, 0, x * 0.5)
            case .small:
                break
            }
            ears.append(ear)
        }
        // Horns, antlers and tusks.
        let hs = s.hornSize
        switch s.horns {
        case .none: break
        case .tusks:
            for x in [Float(-1), 1] {
                head.add(SCNCone(topRadius: 0, bottomRadius: 0.018, height: CGFloat(0.12 * hs * 2)), Look.material(0xF4ECDA, roughness: 0.35),
                         at: v3(x * s.snoutRadius * 0.9, -s.headRadius * 0.3, s.headRadius * 0.55 + s.snoutLength * 0.8), euler: v3(-0.7, 0, x * -0.5))
            }
        case .antlers, .reindeer, .palmate:
            for x in [Float(-1), 1] {
                let base = head.pivot(at: v3(x * s.headRadius * 0.35, s.headRadius * 0.8, -s.headRadius * 0.1))
                base.eulerAngles = v3(-0.4, 0, x * -0.5)
                let len = hs
                base.add(tube(CGFloat(0.016 * (1 + hs)), CGFloat(len), 8), hornM, at: v3(0, len / 2, 0))
                let tines = s.horns == .palmate ? 2 : 3
                for k in 0..<tines {
                    let t = Float(k + 1) / Float(tines + 1)
                    base.add(tube(0.011 * CGFloat(1 + hs), CGFloat(len * 0.42), 6), hornM, at: v3(0, len * t, len * 0.15), euler: v3(0.9, 0, x * 0.3))
                }
                if s.horns == .palmate {
                    base.add(block(CGFloat(len * 0.12), CGFloat(len * 0.55), CGFloat(len * 0.5), 0.02), hornM, at: v3(x * 0.03, len * 0.85, -0.05), euler: v3(-0.3, 0, x * -0.35))
                    for k in 0..<4 {
                        base.add(tube(0.012, CGFloat(len * 0.2), 6), hornM, at: v3(x * 0.04, len * (0.95 + Float(k) * 0.08), -0.2 + Float(k) * 0.12), euler: v3(-0.3, 0, x * -0.6))
                    }
                }
                if s.horns == .reindeer {
                    base.add(tube(0.01, CGFloat(len * 0.35), 6), hornM, at: v3(0, len * 0.2, len * 0.22), euler: v3(1.4, 0, 0))
                }
            }
        case .curved:
            for x in [Float(-1), 1] {
                let base = head.pivot(at: v3(x * s.headRadius * 0.35, s.headRadius * 0.75, -s.headRadius * 0.1))
                for k in 0..<6 {
                    let a = Float(k) * 0.42
                    base.add(tube(CGFloat(0.03 - Float(k) * 0.004), 0.1, 8), Look.material(0x8A7A62, roughness: 0.6),
                             at: v3(x * Float(k) * 0.01, sin(a) * 0.15 * hs * 2, -(1 - cos(a)) * 0.15 * hs * 2), euler: v3(-a, 0, 0))
                }
            }
        case .buffalo:
            for x in [Float(-1), 1] {
                let base = head.pivot(at: v3(x * s.headRadius * 0.6, s.headRadius * 0.55, -s.headRadius * 0.1))
                base.add(tube(0.05, CGFloat(hs * 0.45), 10), hornM, at: v3(x * hs * 0.2, 0, 0), euler: v3(0, 0, .pi / 2))
                base.add(SCNCone(topRadius: 0.005, bottomRadius: 0.045, height: CGFloat(hs * 0.4)), hornM, at: v3(x * hs * 0.48, hs * 0.13, 0), euler: v3(0, 0, x * -0.6))
            }
            head.add(ball(CGFloat(s.headRadius * 0.85), 12), Look.material(Self.darker(s.fur), roughness: 1, metalness: s.metal), at: v3(0, s.headRadius * 0.5, -0.02), scale: v3(1.2, 0.5, 0.8))
        case .straight:
            for x in [Float(-1), 1] {
                head.add(SCNCone(topRadius: 0.003, bottomRadius: 0.022, height: CGFloat(hs * 0.7)), Look.material(0x2A2018, roughness: 0.5),
                         at: v3(x * s.headRadius * 0.3, s.headRadius * 0.7 + hs * 0.3, -s.headRadius * 0.3), euler: v3(-0.5, 0, x * -0.12))
            }
        }

        // Legs: thigh, shin, hoof or paw. Front legs under the chest, hind legs under the rump.
        let legX = duck ? s.girth * 0.35 : s.girth * 0.62
        for (front, z) in [(true, duck ? Float(0) : half * 0.72), (false, duck ? Float(0) : -half * 0.72)] {
            for left in [true, false] {
                if duck && !front { continue }
                let hip = trunk.pivot(at: v3(left ? -legX : legX, -s.girth * 0.35, z))
                let upper = s.legLength * 0.55 + s.girth * 0.35
                let thighR = CGFloat(s.legRadius * (front ? 1.35 : 1.7))
                hip.add(capsule(thighR, CGFloat(upper), 10), duck ? Look.material(0xE8902E, roughness: 0.5) : fur, at: v3(0, -upper / 2, front ? 0 : -s.legRadius * 0.5))
                let knee = hip.pivot(at: v3(0, -upper, front ? 0 : -s.legRadius))
                let lower = s.legLength * 0.5
                knee.add(capsule(CGFloat(s.legRadius), CGFloat(lower), 8), duck ? Look.material(0xE8902E, roughness: 0.5) : (s.paws ? fur : dark), at: v3(0, -lower / 2, 0))
                if duck {
                    knee.add(block(0.05, 0.008, 0.05, 0.004), Look.material(0xE8902E, roughness: 0.5), at: v3(0, -lower, 0.015))
                } else if s.paws {
                    knee.add(ball(CGFloat(s.legRadius * 1.35), 10), dark, at: v3(0, -lower, s.legRadius * 0.5), scale: v3(1, 0.6, 1.35))
                } else {
                    knee.add(tube(CGFloat(s.legRadius * 1.1), CGFloat(s.legRadius * 1.4), 10), Look.material(0x1E1814, roughness: 0.4), at: v3(0, -lower, 0))
                }
                legs.append((hip, knee, front, left))
            }
        }
        // Tail.
        if s.tail != .none && !duck {
            let t = trunk.pivot(at: v3(0, s.girth * 0.35, -half - s.girth * 0.75))
            switch s.tail {
            case .short:
                t.add(capsule(CGFloat(s.tailLength * 0.3), CGFloat(s.tailLength)), accent, at: v3(0, -s.tailLength * 0.3, -0.02), euler: v3(-0.5, 0, 0))
            case .bushy:
                t.add(capsule(CGFloat(s.tailLength * 0.2), CGFloat(s.tailLength)), fur, at: v3(0, -s.tailLength * 0.35, -s.tailLength * 0.3), euler: v3(-1.0, 0, 0))
                t.add(ball(CGFloat(s.tailLength * 0.12), 8), dark, at: v3(0, -s.tailLength * 0.75, -s.tailLength * 0.5))
            case .tuft:
                t.add(tube(CGFloat(s.tailLength * 0.06), CGFloat(s.tailLength)), fur, at: v3(0, -s.tailLength / 2, -0.02), euler: v3(-0.25, 0, 0))
                t.add(ball(CGFloat(s.tailLength * 0.14), 8), dark, at: v3(0, -s.tailLength, -0.05), scale: v3(0.8, 1.4, 0.8))
            case .puff:
                t.add(ball(CGFloat(s.tailLength), 10), Look.material(0xF4F0EA, roughness: 1))
            case .none:
                break
            }
            tail = t
        }
        node.castsShadow = true
    }

    private static func darker(_ hex: UInt32) -> UInt32 { HumanRig.shade(hex, 0.72) }

    /// Lunge or peck (attacks, or the dog's bite).
    func strike() { lunge = 0 }
    /// A hit: the body flinches for a moment.
    func hit() { pop = 1 }

    func update(dt: Double, speed: Double) {
        clock += dt
        if dead {
            fallen = min(1, fallen + Float(dt) * 4)
            body.eulerAngles.z = fallen * 1.45
            body.position.y = fallen * spec.girth * 0.25 * spec.scale
            for (i, leg) in legs.enumerated() { leg.hip.eulerAngles.x = Float(i % 2 == 0 ? 0.3 : -0.3) * fallen }
            neck.eulerAngles.z = 0
            return
        }
        node.eulerAngles.y = approachAngle(node.eulerAngles.y, heading, Float(dt * 9))
        let s = Float(min(1, max(0, speed)))
        let gaitRate = spec.gait == .hop ? 9.0 : 4.5 / Double(max(0.4, spec.legLength * spec.scale + 0.3))
        phase += dt * (1.5 + gaitRate * Double(s) * 2.2)
        pop = max(0, pop - dt * 6)
        let base = spec.legLength + spec.girth * 0.9
        if spec.gait == .hop {
            // Rabbit: front and hind legs in pairs, the body arcs up on every hop.
            let hop = Float(max(0, sin(phase))) * s
            trunk.position.y = base + hop * 0.12
            trunk.eulerAngles.x = -Float(cos(phase)) * 0.25 * s
            for leg in legs {
                leg.hip.eulerAngles.x = (leg.front ? -1 : 1) * Float(sin(phase)) * 0.7 * s
                leg.knee.eulerAngles.x = 0
            }
        } else if isDuck {
            trunk.position.y = base + abs(Float(sin(phase))) * 0.01
            trunk.eulerAngles.z = Float(sin(phase)) * 0.12 * max(s, 0.15)
            for leg in legs { leg.hip.eulerAngles.x = (leg.left ? 1 : -1) * Float(sin(phase)) * 0.5 * s }
        } else {
            // Trot: diagonal pairs together; the knee folds as the foot comes forward.
            let swing = Float(sin(phase)) * 0.55 * s
            for leg in legs {
                let diagonal = leg.front == leg.left
                let sgn: Float = diagonal ? 1 : -1
                leg.hip.eulerAngles.x = swing * sgn
                let forward = Float(sin(phase + (diagonal ? 0 : .pi) + 1.2))
                leg.knee.eulerAngles.x = (leg.front ? 1 : -1) * max(0, forward) * 0.8 * s
            }
            trunk.position.y = base + abs(Float(sin(phase))) * 0.03 * s * spec.legLength
            trunk.eulerAngles.x = Float(sin(phase * 2)) * 0.03 * s
        }
        // Grazing: the neck dips to the grass between looks around.
        graze += ((grazing && s < 0.1 ? 1 : 0) - graze) * Float(min(1, dt * 3))
        let look = Float(sin(clock * 0.7)) * 0.35 * (1 - graze) * (1 - s)
        neck.eulerAngles = v3(-spec.neckPitch + .pi / 2 + graze * (spec.neckPitch + 0.5), look * 0.4, 0)
        head.eulerAngles.y = look
        if let p0 = lunge {
            let p = p0 + dt / 0.35
            lunge = p < 1 ? p : nil
            let t = Float(sin(min(1, p) * .pi))
            neck.eulerAngles.x += 0.35 * t
            jaw?.eulerAngles.x = 0.5 * t
            body.position.z = 0.15 * t
        } else {
            jaw?.eulerAngles.x = 0
            body.position.z = 0
        }
        for (i, ear) in ears.enumerated() { ear.eulerAngles.y = Float(sin(clock * 2.3 + Double(i))) * 0.12 }
        tail?.eulerAngles.y = Float(sin(clock * 3)) * 0.35
        let squash = 1 + Float(pop) * 0.1
        body.scale = v3(0.5 * spec.scale * squash, 0.5 * spec.scale / squash, 0.5 * spec.scale * squash)
    }
}
