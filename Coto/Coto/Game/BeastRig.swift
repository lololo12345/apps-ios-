import SceneKit
import UIKit

/// How each species looks: which Quaternius model (CC0), how tall in map units, and how it is recoloured.
struct BeastLook {
    let model: String
    let height: Float
    var tints: [String: UInt32] = [:]
    var metal: [String: (UInt32, CGFloat)] = [:]
    var emission: [String: UInt32] = [:]
    /// Colour of the fur tufts when hit.
    let fur: UInt32

    static func of(_ kind: AnimalKind) -> BeastLook {
        switch kind {
        case .fox: BeastLook(model: "Animal_Fox", height: 0.36, fur: 0xB47244)
        case .deer: BeastLook(model: "Animal_Deer", height: 0.82, fur: 0x926345)
        case .stag: BeastLook(model: "Animal_Stag", height: 1.02, fur: 0x856846)
        case .wolf: BeastLook(model: "Animal_Wolf", height: 0.5, fur: 0x767771)
        case .buffalo:
            BeastLook(model: "Animal_Bull", height: 0.88, tints: ["Main": 0x3A2E26, "Main_Light": 0x5A4A3C, "Horns": 0x2A2420], fur: 0x3A2E26)
        case .antelope:
            BeastLook(model: "Animal_Deer", height: 0.74, tints: ["Main": 0xC8904A, "Main_Dark": 0x4A3020, "Main_Light": 0xF2EADC], fur: 0xC8904A)
        case .llama: BeastLook(model: "Animal_Alpaca", height: 0.98, tints: ["Main": 0xE8DCC6, "Main_Light": 0xF6F0E4], fur: 0xE8DCC6)
        case .elk: BeastLook(model: "Animal_Stag", height: 1.3, tints: ["Material": 0x5A3E28, "Material.010": 0x3A2A1E, "Material.003": 0x8A6E52], fur: 0x5A3E28)
        case .reindeer:
            BeastLook(model: "Animal_Stag", height: 0.98, tints: ["Material": 0x9A8C7C, "Material.010": 0x5A4E44, "Material.003": 0xF4F0EA], fur: 0x9A8C7C)
        case .arcticWolf: BeastLook(model: "Animal_Wolf", height: 0.54, tints: ["Main": 0xE6E8EA, "Main_Light": 0xFFFFFF], fur: 0xE6E8EA)
        case .giantWolf:
            BeastLook(model: "Animal_Wolf", height: 1.15, tints: ["Main": 0x2E2C30, "Main_Light": 0x55525A], emission: ["Eyes_Black": 0xFF2A10], fur: 0x2E2C30)
        case .ironBuffalo:
            BeastLook(model: "Animal_Bull", height: 1.55, metal: ["Main": (0x5A6068, 0.85), "Main_Light": (0x8A9098, 0.8), "Horns": (0xC8C8C8, 1)],
                      emission: ["Eye_Black": 0xFF3010], fur: 0x8A9098)
        case .goldenElk:
            BeastLook(model: "Animal_Stag", height: 2.2, metal: ["Material": (0xE8B53A, 0.9), "Material.010": (0xC89030, 0.9), "Material.003": (0xFFE08A, 0.8),
                                                                 "Material.001": (0xFFF0B0, 1)], fur: 0xE8B53A)
        }
    }
}

/// An animal: a rigged, animated model (walk, gallop, graze, attack, hit, death) recoloured per species.
@MainActor
final class BeastRig: Creature {
    let node = SCNNode()
    var heading: Float = 0
    let fur: UInt32
    private let body = SCNNode()
    private let rig: RigInstance?
    private var oneShot: String?
    private var pop = 0.0
    private var scale: Float = 1
    var grazing = false
    var dead = false
    var far = false { didSet { rig?.lowDetail = far } }
    /// Out of the camera's view: neither posed nor drawn (no skinning, no shadow) until it comes back.
    var offscreen = false {
        didSet {
            guard offscreen != oldValue else { return }
            rig?.offscreen = offscreen
            node.isHidden = offscreen
        }
    }

    convenience init(kind: AnimalKind) {
        self.init(look: BeastLook.of(kind))
    }

    /// Animals that died and faded, kept to come back as new ones of their kind (no hitch when they respawn).
    private static var pool: [AnimalKind: [BeastRig]] = [:]

    /// A rare golden one: the same animal in shining gold (eyes kept), worth much more.
    static func golden(_ kind: AnimalKind) -> BeastRig {
        var look = BeastLook.of(kind)
        if let model = RigModel.named(look.model) {
            for name in Set(model.materialNames) where !name.lowercased().contains("eye") {
                let light = name.contains("Light") || name.hasSuffix(".003")
                look.metal[name] = (light ? 0xFFE08A : 0xE8B53A, 0.9)
            }
        }
        let rig = BeastRig(look: look)
        rig.isGolden = true
        return rig
    }

    private(set) var isGolden = false

    static func make(_ kind: AnimalKind) -> BeastRig {
        if !kind.isBoss, let rig = pool[kind]?.popLast() { return rig }
        return BeastRig(kind: kind)
    }

    func recycle(as kind: AnimalKind) {
        offscreen = false
        node.removeFromParentNode()
        node.removeAllActions()
        node.opacity = 1
        node.scale = v3(1, 1, 1)
        dead = false
        grazing = false
        oneShot = nil
        pop = 0
        rig?.animator.play("Idle", fade: 0.01, restart: true)
        guard !kind.isBoss, !isGolden, (Self.pool[kind]?.count ?? 0) < 8 else { return }
        Self.pool[kind, default: []].append(self)
    }

    static func dog() -> BeastRig {
        BeastRig(look: BeastLook(model: "Animal_ShibaInu", height: 0.4, fur: 0x976F3E))
    }

    init(look: BeastLook) {
        fur = look.fur
        if let model = RigModel.named(look.model) {
            let instance = RigInstance(model: model, tints: look.tints, metal: look.metal, emission: look.emission)
            rig = instance
            scale = look.height / model.file.height
            body.addChildNode(instance.node)
            instance.animator.play("Idle")
            instance.update(Double.random(in: 0...2))
        } else {
            rig = nil
            scale = 1
            body.add(capsule(CGFloat(look.height * 0.3), CGFloat(look.height)), Look.material(look.fur), at: v3(0, look.height * 0.6, 0), euler: v3(.pi / 2, 0, 0))
        }
        body.scale = v3(scale, scale, scale)
        node.addChildNode(body)
        node.addChildNode(Look.contactShadow(radius: max(0.22, look.height * 0.75)))
        node.castsShadow = true
    }

    private func play(_ names: String..., fade: Float = 0.1) {
        guard let rig else { return }
        for n in names where rig.animator.play(n, loop: false, fade: fade, restart: true) {
            oneShot = n
            return
        }
    }

    /// Lunge or bite.
    func strike() { play("Attack", "Attack_Headbutt") }

    /// A hit: flinches (or just a jolt while running).
    func hit() {
        pop = 1
        if oneShot == nil && !dead { play("Idle_HitReact1", fade: 0.05) }
    }

    func update(dt: Double, speed: Double) {
        guard let rig else { return }
        pop = max(0, pop - dt * 6)
        let squash = 1 + Float(pop) * 0.08
        body.scale = v3(scale * squash, scale / squash, scale * squash)
        if dead {
            if rig.animator.currentName != "Death" { rig.animator.play("Death", loop: false, fade: 0.1) }
            rig.update(dt)
            return
        }
        node.eulerAngles.y = approachAngle(node.eulerAngles.y, heading, Float(dt * 9))
        if let shot = oneShot, rig.animator.currentName != shot || rig.animator.progress > 0.9 || speed > 0.5 {
            oneShot = nil
        }
        if oneShot == nil {
            let s = Float(speed)
            if s > 0.5 {
                rig.animator.play("Gallop", fade: 0.2, speed: 0.8 + 0.4 * s)
            } else if s > 0.04 {
                rig.animator.play("Walk", fade: 0.2, speed: 0.6 + 1.6 * s)
            } else {
                rig.animator.play(grazing ? "Eating" : "Idle", fade: 0.35)
            }
        }
        rig.update(dt)
    }
}
