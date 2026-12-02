import SceneKit
import UIKit

/// Every 3D model of the valley, built from simple solids with physically based materials.
/// One tile is about two metres. Each model is built once (flattened into a single mesh where possible)
/// and then cloned, so a whole forest shares a handful of meshes.
@MainActor
enum Props {
    typealias H = Look.Hex
    static var prototypes: [String: SCNNode] = [:]

    static func m(_ hex: UInt32, _ roughness: CGFloat = 0.85, metal: CGFloat = 0) -> SCNMaterial {
        Look.material(hex, roughness: roughness, metalness: metal)
    }

    static func proto(_ key: String, flatten: Bool = true, _ build: () -> SCNNode) -> SCNNode {
        if let p = prototypes[key] { return p.clone() }
        let built = build()
        let p = flatten ? built.flattenedClone() : built
        p.name = key
        prototypes[key] = p
        return p.clone()
    }

    static func sphere(_ r: CGFloat, _ segments: Int = 16) -> SCNSphere {
        let s = SCNSphere(radius: r)
        s.segmentCount = segments
        return s
    }

    static func cyl(_ r: CGFloat, _ h: CGFloat, _ segments: Int = 12) -> SCNCylinder {
        let c = SCNCylinder(radius: r, height: h)
        c.radialSegmentCount = segments
        return c
    }

    static func cone(_ top: CGFloat, _ bottom: CGFloat, _ h: CGFloat, _ segments: Int = 12) -> SCNCone {
        let c = SCNCone(topRadius: top, bottomRadius: bottom, height: h)
        c.radialSegmentCount = segments
        return c
    }

    static func box(_ w: CGFloat, _ h: CGFloat, _ l: CGFloat, _ chamfer: CGFloat = 0) -> SCNBox {
        SCNBox(width: w, height: h, length: l, chamferRadius: chamfer)
    }

    static func v(_ x: Float, _ y: Float, _ z: Float) -> SCNVector3 { SCNVector3(x, y, z) }

    // MARK: Trees

    static func oak(_ variant: Int) -> SCNNode {
        proto("oak-\(variant % 4)") {
            let n = SCNNode()
            var rng = SplitMix(seed: UInt64(variant % 4 * 97 + 11))
            let tall = Float(rng.r(0.9, 1.15))
            n.add(cone(0.085, 0.15, CGFloat(1.15 * tall)), m(H.bark), at: v(0, 0.57 * tall, 0))
            for k in 0..<3 {
                let a = Float(k) * 2.1 + Float(rng.r(0, 0.5))
                n.add(cone(0.02, 0.07, 0.22), m(H.barkDark), at: v(cos(a) * 0.12, 0.05, sin(a) * 0.12), euler: v(sin(a) * 0.9, 0, -cos(a) * 0.9))
            }
            n.add(cyl(0.045, 0.6, 8), m(H.bark), at: v(0.17, 1.0 * tall, 0.02), euler: v(0, 0, -0.75))
            n.add(cyl(0.04, 0.55, 8), m(H.bark), at: v(-0.15, 0.95 * tall, -0.05), euler: v(0.2, 0, 0.8))
            let leaves = Look.Hex.leaves
            for _ in 0..<10 {
                let a = rng.r(0, 2 * .pi), d = rng.r(0, 0.48)
                let r = CGFloat(rng.r(0.3, 0.48))
                n.add(sphere(r, 14), m(rng.pick(leaves), 0.9), at: v(Float(cos(a) * d), Float(1.4 * Double(tall) + rng.r(0, 0.5)), Float(sin(a) * d)),
                      scale: v(1, 0.86, 1))
            }
            return n
        }
    }

    static func pine(_ variant: Int) -> SCNNode {
        proto("pine-\(variant % 3)") {
            let n = SCNNode()
            var rng = SplitMix(seed: UInt64(variant % 3 * 53 + 5))
            n.add(cyl(0.075, 0.6, 10), m(H.bark), at: v(0, 0.3, 0))
            let tiers = 5
            let tall = Float(rng.r(0.95, 1.2))
            for i in 0..<tiers {
                let f = Float(i) / Float(tiers)
                let radius = CGFloat(0.66 - 0.48 * Double(f) + rng.r(-0.03, 0.03))
                n.add(cone(0, radius, CGFloat(0.72 - 0.1 * Double(f)), 10), m(H.pines[i % H.pines.count], 0.9),
                      at: v(0, (0.62 + f * 1.55) * tall, 0), euler: v(0, Float(rng.r(0, 1)), 0))
            }
            return n
        }
    }

    static func goldenTree() -> SCNNode {
        let tree = proto("goldenTree") {
            let n = SCNNode()
            var rng = SplitMix(seed: 404)
            n.add(cone(0.09, 0.16, 1.2), m(H.bark), at: v(0, 0.6, 0))
            for _ in 0..<11 {
                let a = rng.r(0, 2 * .pi), d = rng.r(0, 0.5)
                n.add(sphere(CGFloat(rng.r(0.3, 0.46)), 14), Look.material(rng.pick([0xF2C14E, 0xE8B53A, 0xFFD978]), roughness: 0.45, metalness: 0.35, emission: 0x3A2A00),
                      at: v(Float(cos(a) * d), Float(1.45 + rng.r(0, 0.5)), Float(sin(a) * d)), scale: v(1, 0.86, 1))
            }
            return n
        }
        let sparkle = Particles.sparkles()
        tree.addParticleSystem(sparkle)
        return tree
    }

    static func stump() -> SCNNode {
        proto("stump") {
            let n = SCNNode()
            n.add(cone(0.13, 0.17, 0.2), m(H.bark), at: v(0, 0.1, 0))
            n.add(cyl(0.128, 0.012), m(0xD9B47E, 0.7), at: v(0, 0.205, 0))
            n.add(cyl(0.05, 0.014), m(0xB08A56, 0.7), at: v(0, 0.207, 0))
            return n
        }
    }

    // MARK: Plants and rocks

    static func bush(berries: Bool, variant: Int) -> SCNNode {
        proto("bush-\(berries)-\(variant % 2)") {
            let n = SCNNode()
            var rng = SplitMix(seed: UInt64(variant % 2 * 17 + 3))
            var balls: [(SCNVector3, Float)] = []
            for _ in 0..<6 {
                let p = v(Float(rng.r(-0.2, 0.2)), Float(rng.r(0.17, 0.32)), Float(rng.r(-0.18, 0.18)))
                let r = Float(rng.r(0.17, 0.25))
                balls.append((p, r))
                n.add(sphere(CGFloat(r), 12), m(rng.pick(H.leaves), 0.9), at: p, scale: v(1, 0.85, 1))
            }
            if berries {
                for _ in 0..<18 {
                    let (c, r) = rng.pick(balls)
                    let a = rng.r(0, 2 * .pi), b = rng.r(0.1, 1.2)
                    let dir = v(Float(cos(a) * cos(b)), Float(sin(b)), Float(sin(a) * cos(b)))
                    n.add(sphere(0.034, 8), Look.material(H.berry, roughness: 0.25), at: c + dir * (r * 0.95))
                }
            }
            return n
        }
    }

    static func rock(small: Bool, variant: Int, mossy: Bool) -> SCNNode {
        proto("rock-\(small)-\(variant % 3)-\(mossy)") {
            let n = SCNNode()
            var rng = SplitMix(seed: UInt64(variant % 3 * 29 + 1))
            let s: Float = small ? 0.55 : 1
            n.add(sphere(0.36, 6), m(rng.pick([H.stone, H.stoneDark, H.stoneLight]), 0.92), at: v(0, 0.16 * s, 0),
                  euler: v(Float(rng.r(0, 1)), Float(rng.r(0, 3)), 0), scale: v(1.2 * s, 0.75 * s, 1 * s))
            n.add(sphere(0.2, 5), m(H.stoneDark, 0.92), at: v(0.3 * s, 0.08 * s, 0.18 * s), euler: v(0.4, 1, 0), scale: v(s, 0.8 * s, s))
            if mossy {
                n.add(sphere(0.3, 10), m(H.moss, 0.95), at: v(-0.04 * s, 0.33 * s, -0.02 * s), scale: v(0.95 * s, 0.22 * s, 0.85 * s))
            }
            return n
        }
    }

    static func mushrooms() -> SCNNode {
        proto("mushrooms") {
            let n = SCNNode()
            for (x, z, s) in [(-0.1, 0.02, 0.8), (0.07, -0.04, 1.0), (0.02, 0.1, 0.6)] as [(Float, Float, Float)] {
                n.add(cyl(CGFloat(0.03 * s), CGFloat(0.13 * s), 8), m(H.linen, 0.7), at: v(x, 0.065 * s, z))
                n.add(sphere(CGFloat(0.085 * s), 12), m(H.cap, 0.55), at: v(x, 0.13 * s, z), scale: v(1, 0.62, 1))
                for (dx, dz) in [(0.03, 0.02), (-0.02, 0.04), (0.0, -0.035)] as [(Float, Float)] {
                    n.add(sphere(CGFloat(0.012 * s), 6), m(0xFFFFFF, 0.6), at: v(x + dx * s, 0.175 * s, z + dz * s))
                }
            }
            return n
        }
    }

    // MARK: Decoration (merged by the world into a few meshes)

    static func tuft(_ variant: Int, forest: Bool) -> SCNNode {
        proto("tuft-\(variant % 3)-\(forest)") {
            let n = SCNNode()
            var rng = SplitMix(seed: UInt64(variant % 3 * 7 + (forest ? 40 : 0)))
            let colors: [UInt32] = forest ? [0x3A6A2A, 0x4E7E34, 0x2F5A24] : [0x5E9A3C, 0x7AAE48, 0x4F8A2E, 0x9DBA5A]
            for _ in 0..<7 {
                n.add(cone(0, 0.014, CGFloat(rng.r(0.14, 0.24)), 4), m(rng.pick(colors), 0.9),
                      at: v(Float(rng.r(-0.06, 0.06)), 0.08, Float(rng.r(-0.06, 0.06))), euler: v(Float(rng.r(-0.4, 0.4)), 0, Float(rng.r(-0.4, 0.4))))
            }
            return n
        }
    }

    static func flowers(_ variant: Int) -> SCNNode {
        proto("flowers-\(variant % 4)") {
            let n = SCNNode()
            var rng = SplitMix(seed: UInt64(variant % 4 * 13 + 2))
            let petal: UInt32 = [0xFAF6EC, 0xF7D44C, 0x7C86D9, 0xD9473B][variant % 4]
            for _ in 0..<4 {
                let x = Float(rng.r(-0.08, 0.08)), z = Float(rng.r(-0.08, 0.08)), h = Float(rng.r(0.1, 0.18))
                n.add(cyl(0.005, CGFloat(h), 4), m(0x4F8A2E), at: v(x, h / 2, z))
                n.add(sphere(0.026, 8), m(petal, 0.7), at: v(x, h, z), scale: v(1, 0.5, 1))
                n.add(sphere(0.011, 6), m(variant % 4 == 3 ? 0x2A1A14 : 0xE8B53A, 0.7), at: v(x, h + 0.01, z))
            }
            return n
        }
    }

    static func pebbles(_ variant: Int) -> SCNNode {
        proto("pebbles-\(variant % 2)") {
            let n = SCNNode()
            var rng = SplitMix(seed: UInt64(variant % 2 * 3 + 77))
            for _ in 0..<3 {
                let r = CGFloat(rng.r(0.03, 0.06))
                n.add(sphere(r, 6), m(rng.pick([H.stone, H.stoneDark, H.stoneLight]), 0.9),
                      at: v(Float(rng.r(-0.1, 0.1)), Float(r) * 0.5, Float(rng.r(-0.1, 0.1))), scale: v(1.2, 0.7, 1))
            }
            return n
        }
    }

    static func fern(_ variant: Int) -> SCNNode {
        proto("fern-\(variant % 2)") {
            let n = SCNNode()
            var rng = SplitMix(seed: UInt64(variant % 2 * 19 + 4))
            for i in 0..<7 {
                let a = Float(i) / 7 * 2 * .pi + Float(rng.r(0, 0.4))
                let frond = SCNNode()
                frond.eulerAngles = v(0, a, 0)
                frond.add(box(0.06, 0.006, 0.34, 0.003), m(rng.pick([0x4E8A34, 0x5E9A3C, 0x3E7428]), 0.9), at: v(0, 0.1, 0.16), euler: v(-0.55, 0, 0))
                n.addChildNode(frond)
            }
            return n
        }
    }

    static func reeds(_ variant: Int) -> SCNNode {
        proto("reeds-\(variant % 2)") {
            let n = SCNNode()
            var rng = SplitMix(seed: UInt64(variant % 2 * 23 + 9))
            for i in 0..<6 {
                let x = Float(rng.r(-0.1, 0.1)), z = Float(rng.r(-0.1, 0.1)), h = Float(rng.r(0.35, 0.55))
                n.add(cyl(0.007, CGFloat(h), 4), m(0x5E8A3C), at: v(x, h / 2, z), euler: v(Float(rng.r(-0.12, 0.12)), 0, Float(rng.r(-0.12, 0.12))))
                if i < 3 { n.add(SCNCapsule(capRadius: 0.018, height: 0.1), m(0x6B4528), at: v(x, h - 0.02, z)) }
            }
            return n
        }
    }

    static func lilyPad(_ variant: Int) -> SCNNode {
        proto("lily-\(variant % 2)") {
            let n = SCNNode()
            n.add(cyl(0.12, 0.008, 14), m(0x4F8A2E, 0.5), at: v(0, 0, 0))
            if variant % 2 == 0 {
                for k in 0..<6 {
                    let a = Float(k) / 6 * 2 * .pi
                    n.add(sphere(0.03, 6), m(0xF7C6D9, 0.6), at: v(cos(a) * 0.03, 0.03, sin(a) * 0.03), scale: v(1, 0.6, 1))
                }
                n.add(sphere(0.016, 6), m(0xE8B53A), at: v(0, 0.04, 0))
            }
            return n
        }
    }

    static func fallenLog() -> SCNNode {
        proto("log") {
            let n = SCNNode()
            n.add(cyl(0.1, 0.95, 12), m(H.bark), at: v(0, 0.09, 0), euler: v(0, 0.4, .pi / 2))
            n.add(sphere(0.12, 10), m(H.moss, 0.95), at: v(0.1, 0.17, -0.04), scale: v(1.4, 0.25, 0.9))
            return n
        }
    }

    // MARK: Village

    /// Log cabin with stone footing, gable roof, chimney, porch and glowing windows. `scale` makes the villagers' smaller ones.
    static func cabin(big: Bool) -> SCNNode {
        proto("cabin-\(big)", flatten: false) {
            let n = SCNNode()
            let w: Float = big ? 2.1 : 1.6, d: Float = big ? 1.5 : 1.2
            let r: Float = 0.08, logs = big ? 6 : 5
            n.add(box(CGFloat(w + 0.2), 0.12, CGFloat(d + 0.2), 0.03), m(H.stoneDark, 0.95), at: v(0, 0.06, 0))
            var y: Float = 0.12 + r
            for i in 0..<logs {
                let tone = i.isMultiple(of: 2) ? H.wood : H.woodLight
                n.add(cyl(CGFloat(r), CGFloat(w + 0.22), 10), m(tone), at: v(0, y, d / 2), euler: v(0, 0, .pi / 2))
                n.add(cyl(CGFloat(r), CGFloat(w + 0.22), 10), m(tone), at: v(0, y, -d / 2), euler: v(0, 0, .pi / 2))
                n.add(cyl(CGFloat(r), CGFloat(d + 0.22), 10), m(tone), at: v(w / 2, y + r * 0.9, 0), euler: v(.pi / 2, 0, 0))
                n.add(cyl(CGFloat(r), CGFloat(d + 0.22), 10), m(tone), at: v(-w / 2, y + r * 0.9, 0), euler: v(.pi / 2, 0, 0))
                y += r * 1.9
            }
            let wallTop = y
            // Gable ends: shorter logs up to the ridge.
            let rise: Float = big ? 0.75 : 0.6
            for k in 0..<4 {
                let f = 1 - Float(k + 1) / 5
                n.add(cyl(CGFloat(r), CGFloat(d * f + 0.05), 10), m(H.wood), at: v(w / 2, wallTop + Float(k) * r * 1.9 * (rise / 0.6) * 0.8, 0), euler: v(.pi / 2, 0, 0))
                n.add(cyl(CGFloat(r), CGFloat(d * f + 0.05), 10), m(H.wood), at: v(-w / 2, wallTop + Float(k) * r * 1.9 * (rise / 0.6) * 0.8, 0), euler: v(.pi / 2, 0, 0))
            }
            // Roof: two slopes and a ridge beam.
            let run = d / 2 + 0.28
            let slant = sqrt(run * run + rise * rise)
            let angle = atan2(rise, run)
            let roofColor = big ? H.roof : H.thatch
            n.add(box(CGFloat(w + 0.45), 0.08, CGFloat(slant), 0.02), m(roofColor, 0.9), at: v(0, wallTop + rise / 2, run / 2), euler: v(angle, 0, 0))
            n.add(box(CGFloat(w + 0.45), 0.08, CGFloat(slant), 0.02), m(roofColor, 0.9), at: v(0, wallTop + rise / 2, -run / 2), euler: v(-angle, 0, 0))
            for k in 1..<5 {
                let t = Float(k) / 5
                for side in ([1, -1] as [Float]) {
                    n.add(box(CGFloat(w + 0.47), 0.02, 0.03), m(big ? H.roofDark : 0x8C7440), at: v(0, wallTop + rise * (1 - t) + 0.05, side * run * t), euler: v(side * angle, 0, 0))
                }
            }
            n.add(cyl(0.06, CGFloat(w + 0.5), 8), m(H.woodDark), at: v(0, wallTop + rise + 0.03, 0), euler: v(0, 0, .pi / 2))
            // Door and windows on the front (+z).
            n.add(box(0.36, 0.62, 0.05, 0.02), m(H.woodDark), at: v(big ? 0.2 : 0, 0.43, d / 2 + 0.08))
            n.add(sphere(0.022, 6), Look.material(H.gold, roughness: 0.3, metalness: 0.9), at: v((big ? 0.2 : 0) + 0.12, 0.43, d / 2 + 0.11))
            let windows: [Float] = big ? [-0.55] : [-0.5, 0.5]
            for x in windows {
                let frame = n.add(box(0.34, 0.28, 0.05, 0.01), m(H.woodDark), at: v(x, 0.6, d / 2 + 0.08))
                let glass = SCNNode(geometry: box(0.26, 0.2, 0.02))
                glass.geometry?.materials = [Look.window]
                glass.position = v(0, 0, 0.02)
                frame.addChildNode(glass)
                frame.add(box(0.03, 0.22, 0.03), m(H.woodDark), at: v(0, 0, 0.03))
                frame.add(box(0.28, 0.03, 0.03), m(H.woodDark), at: v(0, 0, 0.03))
            }
            if big {
                n.add(box(0.32, 1.3, 0.32, 0.02), m(H.stone, 0.95), at: v(w / 2 - 0.4, wallTop + 0.25, -0.25))
                n.add(box(0.38, 0.06, 0.38, 0.01), m(H.stoneDark, 0.95), at: v(w / 2 - 0.4, wallTop + 0.92, -0.25))
                n.add(box(CGFloat(w + 0.2), 0.05, 0.45, 0.01), m(H.plank), at: v(0, 0.14, d / 2 + 0.33))
                for x in [-w / 2, w / 2] { n.add(cyl(0.04, 0.9, 8), m(H.wood), at: v(x, 0.6, d / 2 + 0.5)) }
                n.add(box(CGFloat(w + 0.3), 0.05, 0.55, 0.01), m(H.roofDark, 0.9), at: v(0, 1.05, d / 2 + 0.38), euler: v(0.25, 0, 0))
            }
            return n.flattenedClone()
        }
    }

    /// Top of the big cabin's chimney, relative to the cabin (for the smoke).
    static let chimneyTop = SCNVector3(0.65, 2.05, -0.25)

    static func stall() -> SCNNode {
        proto("stall") {
            let n = SCNNode()
            for (x, z) in [(-0.8, -0.35), (0.8, -0.35), (-0.8, 0.35), (0.8, 0.35)] as [(Float, Float)] {
                n.add(cyl(0.04, 1.2, 8), m(H.wood), at: v(x, 0.6, z))
            }
            n.add(box(1.7, 0.5, 0.6, 0.02), m(H.woodLight), at: v(0, 0.25, 0.1))
            n.add(box(1.76, 0.05, 0.66, 0.01), m(H.plank), at: v(0, 0.52, 0.1))
            var rng = SplitMix(seed: 5)
            let goods: [UInt32] = [0xC8402C, 0xE8862E, H.berry, 0x6FA84A]
            for (i, color) in goods.enumerated() {
                let x = -0.6 + Float(i) * 0.4
                n.add(box(0.34, 0.12, 0.3, 0.01), m(H.wood), at: v(x, 0.61, 0.12))
                for _ in 0..<6 {
                    n.add(sphere(0.045, 8), Look.material(color, roughness: 0.4), at: v(x + Float(rng.r(-0.11, 0.11)), 0.69, 0.12 + Float(rng.r(-0.09, 0.09))))
                }
            }
            // Striped awning.
            for k in 0..<6 {
                let x = -0.85 + Float(k) * 0.34
                n.add(box(0.34, 0.03, 1.0), m(k.isMultiple(of: 2) ? H.cloth : H.linen, 0.95), at: v(x + 0.17, 1.22, 0.05), euler: v(0.28, 0, 0))
            }
            return n
        }
    }

    static func board() -> SCNNode {
        proto("board") {
            let n = SCNNode()
            for x in ([-0.45, 0.45] as [Float]) { n.add(cyl(0.04, 1.2, 8), m(H.wood), at: v(x, 0.6, 0)) }
            n.add(box(1.0, 0.65, 0.06, 0.02), m(H.woodLight), at: v(0, 0.85, 0))
            n.add(box(1.15, 0.05, 0.3, 0.01), m(H.roof, 0.9), at: v(0, 1.22, 0.02), euler: v(0.3, 0, 0))
            for (x, y, r) in [(-0.28, 0.9, -0.06), (0.02, 0.8, 0.05), (0.3, 0.92, -0.02)] as [(Float, Float, Float)] {
                n.add(box(0.2, 0.25, 0.01), m(0xF4EEDF, 0.9), at: v(x, y, 0.04), euler: v(0, 0, r))
            }
            return n
        }
    }

    static func workshop() -> SCNNode {
        proto("workshop") {
            let n = SCNNode()
            n.add(box(1.9, 0.85, 1.3, 0.02), m(H.stone, 0.95), at: v(0, 0.425, -0.1))
            n.add(box(0.9, 0.62, 0.05), m(0x2A1C12), at: v(0.3, 0.31, 0.56))
            n.add(box(2.2, 0.08, 1.7, 0.02), m(H.wood), at: v(0, 1.05, 0.0), euler: v(0.2, 0, 0))
            n.add(box(0.3, 0.6, 0.3), m(H.stoneDark, 0.95), at: v(0.6, 1.2, -0.4))
            // Saw bench in front.
            n.add(box(0.7, 0.05, 0.35), m(H.plank), at: v(-0.4, 0.38, 0.85))
            for x in ([-0.68, -0.12] as [Float]) { n.add(box(0.05, 0.38, 0.3), m(H.wood), at: v(x, 0.19, 0.85)) }
            n.add(cyl(0.16, 0.01, 18), Look.material(H.iron, roughness: 0.35, metalness: 0.9), at: v(-0.4, 0.48, 0.85), euler: v(.pi / 2, 0, 0))
            for (x, y) in [(0.75, 0.08), (0.9, 0.08), (0.82, 0.21)] as [(Float, Float)] {
                n.add(cyl(0.075, 0.55, 10), m(H.bark), at: v(x, y, 0.7), euler: v(.pi / 2, 0, 0))
            }
            return n
        }
    }

    static func garden(stage: Int) -> SCNNode {
        proto("garden-\(stage)") {
            let n = SCNNode()
            n.add(box(1.7, 0.08, 1.1, 0.03), m(H.soil, 0.95), at: v(0, 0.04, 0))
            for row in 0..<3 {
                let z = -0.35 + Float(row) * 0.35
                n.add(box(1.55, 0.06, 0.16, 0.05), m(0x6B4A2E, 0.95), at: v(0, 0.09, z))
                for col in 0..<6 {
                    let x = -0.62 + Float(col) * 0.25
                    let r = CGFloat(0.05 + 0.03 * Double(stage))
                    n.add(sphere(r, 8), m(H.leaves[(row + col) % 4], 0.9), at: v(x, 0.12 + Float(r) * 0.6, z), scale: v(1, 0.8, 1))
                    if stage >= 3 { n.add(sphere(0.025, 6), Look.material(H.berry, roughness: 0.3), at: v(x + 0.05, 0.17 + Float(r), z + 0.03)) }
                }
            }
            for (x, z) in [(-0.85, -0.55), (0.85, -0.55), (-0.85, 0.55), (0.85, 0.55)] as [(Float, Float)] {
                n.add(cyl(0.03, 0.3, 6), m(H.wood), at: v(x, 0.15, z))
            }
            return n
        }
    }

    /// Watchtower. The torch (fire + light) is added by the world at `towerTorch`.
    static let towerTorch = SCNVector3(0.42, 2.05, 0.42)

    static func tower() -> SCNNode {
        proto("tower") {
            let n = SCNNode()
            for (x, z) in [(-0.4, -0.4), (0.4, -0.4), (-0.4, 0.4), (0.4, 0.4)] as [(Float, Float)] {
                n.add(cyl(0.05, 1.9, 8), m(H.wood), at: v(x * 0.92, 0.95, z * 0.92), euler: v(z * 0.06, 0, -x * 0.06))
            }
            for y in ([0.5, 1.1] as [Float]) {
                n.add(box(0.85, 0.04, 0.04), m(H.woodDark), at: v(0, y, 0.38), euler: v(0, 0, 0.6))
                n.add(box(0.85, 0.04, 0.04), m(H.woodDark), at: v(0, y, -0.38), euler: v(0, 0, -0.6))
            }
            n.add(box(1.1, 0.08, 1.1, 0.02), m(H.plank), at: v(0, 1.62, 0))
            for (x, z, w, l) in [(0.0, 0.52, 1.1, 0.05), (0.0, -0.52, 1.1, 0.05), (0.52, 0.0, 0.05, 1.1), (-0.52, 0.0, 0.05, 1.1)] as [(Float, Float, CGFloat, CGFloat)] {
                n.add(box(w, 0.3, l), m(H.wood), at: v(x, 1.8, z))
            }
            let roof = SCNPyramid(width: 1.4, height: 0.6, length: 1.4)
            n.add(roof, m(H.roof, 0.9), at: v(0, 2.2, 0))
            for (x, z) in [(-0.5, -0.5), (0.5, -0.5), (-0.5, 0.5), (0.5, 0.5)] as [(Float, Float)] {
                n.add(cyl(0.03, 0.55, 6), m(H.woodDark), at: v(x, 1.93, z))
            }
            n.add(cyl(0.025, 0.3, 6), m(H.barkDark), at: v(towerTorch.x, towerTorch.y - 0.15, towerTorch.z))
            return n
        }
    }

    static func stake() -> SCNNode {
        proto("stake") {
            let n = SCNNode()
            n.add(cyl(0.075, 0.75, 8), m(H.bark), at: v(0, 0.375, 0))
            n.add(cone(0, 0.075, 0.2, 8), m(0xD9B47E, 0.8), at: v(0, 0.85, 0))
            n.add(cyl(0.08, 0.04, 8), m(0xC9B48A), at: v(0, 0.5, 0))
            return n
        }
    }

    static func campfire() -> SCNNode {
        proto("campfire") {
            let n = SCNNode()
            var rng = SplitMix(seed: 12)
            for i in 0..<10 {
                let a = Float(i) / 10 * 2 * .pi
                n.add(sphere(CGFloat(rng.r(0.07, 0.1)), 6), m(rng.pick([H.stone, H.stoneDark]), 0.95), at: v(cos(a) * 0.32, 0.04, sin(a) * 0.32), scale: v(1.2, 0.7, 1))
            }
            n.add(cyl(0.25, 0.02, 14), m(0x2A1C12, 0.95), at: v(0, 0.01, 0))
            for a in ([0.3, 1.9, 3.5, 5.0] as [Float]) {
                n.add(cyl(0.04, 0.5, 8), m(H.barkDark), at: v(cos(a) * 0.08, 0.12, sin(a) * 0.08), euler: v(sin(a) * 0.9, 0, -cos(a) * 0.9))
            }
            return n
        }
    }

    static func bridge(length: Float, width: Float) -> SCNNode {
        proto("bridge-\(length)-\(width)") {
            let n = SCNNode()
            var rng = SplitMix(seed: 3)
            let planks = Int(length / 0.2)
            for i in 0..<planks {
                let x = -length / 2 + (Float(i) + 0.5) * length / Float(planks)
                n.add(box(CGFloat(length / Float(planks) - 0.02), 0.05, CGFloat(width), 0.01), m(rng.pick([H.plank, H.wood, H.woodLight])), at: v(x, 0, Float(rng.r(-0.02, 0.02))))
            }
            for z in [-width / 2, width / 2] {
                n.add(cyl(0.06, CGFloat(length + 0.2), 10), m(H.bark), at: v(0, 0.32, z), euler: v(0, 0, .pi / 2))
                n.add(cyl(0.07, CGFloat(length + 0.3), 10), m(H.barkDark), at: v(0, -0.08, z), euler: v(0, 0, .pi / 2))
                for x in stride(from: -length / 2, through: length / 2, by: length / 3) {
                    n.add(cyl(0.05, 0.9, 8), m(H.bark), at: v(x, -0.05, z))
                }
            }
            return n
        }
    }

    static func sign() -> SCNNode {
        proto("sign") {
            let n = SCNNode()
            n.add(cyl(0.04, 0.9, 8), m(H.wood), at: v(0, 0.45, 0))
            n.add(box(0.55, 0.3, 0.05, 0.02), m(H.woodLight), at: v(0, 0.78, 0.03))
            n.add(cyl(0.015, 0.3, 6), Look.material(H.gold, roughness: 0.3, metalness: 0.8), at: v(-0.05, 0.78, 0.07), euler: v(0, 0, 0.8))
            n.add(box(0.12, 0.06, 0.04), Look.material(H.iron, roughness: 0.4, metalness: 0.8), at: v(0.05, 0.86, 0.07), euler: v(0, 0, 0.8))
            return n
        }
    }

    static func arrow() -> SCNNode {
        proto("arrow") {
            let n = SCNNode()
            n.add(cyl(0.012, 0.6, 6), m(H.woodLight), at: v(0, 0, 0), euler: v(.pi / 2, 0, 0))
            n.add(cone(0, 0.03, 0.08, 6), Look.material(H.iron, roughness: 0.4, metalness: 0.8), at: v(0, 0, 0.32), euler: v(.pi / 2, 0, 0))
            return n
        }
    }
}

// MARK: - Particles

@MainActor
enum Particles {
    private static var templates: [String: SCNParticleSystem] = [:]

    /// A copy of a one-off effect built once (dust, chips, confetti, splashes fire many times a minute: copying is
    /// far cheaper than building the system and its fade curves again).
    static func reused(_ key: String, _ build: () -> SCNParticleSystem) -> SCNParticleSystem {
        if let t = templates[key], let copy = t.copy() as? SCNParticleSystem { return copy }
        let t = build()
        if templates.count < 64 { templates[key] = t }
        return (t.copy() as? SCNParticleSystem) ?? build()
    }

    static func fade(_ values: [NSNumber], _ times: [NSNumber]) -> SCNParticlePropertyController {
        let anim = CAKeyframeAnimation()
        anim.values = values
        anim.keyTimes = times
        return SCNParticlePropertyController(animation: anim)
    }

    static func base(_ color: UIColor, size: CGFloat, life: CGFloat, image: UIImage = Look.softDot()) -> SCNParticleSystem {
        let p = SCNParticleSystem()
        p.particleImage = image
        p.particleColor = color
        p.particleSize = size
        p.particleLifeSpan = life
        p.isLightingEnabled = false
        p.birthLocation = .volume
        return p
    }

    static func fire(scale: CGFloat = 1) -> SCNParticleSystem {
        let p = base(UIColor(hex: 0xFF8A2E), size: 0.17 * scale, life: 0.6)
        p.birthRate = 80 * scale
        p.particleLifeSpanVariation = 0.2
        p.particleSizeVariation = 0.05 * scale
        p.particleVelocity = 0.65 * scale
        p.particleVelocityVariation = 0.25
        p.emittingDirection = SCNVector3(0, 1, 0)
        p.spreadingAngle = 14
        p.emitterShape = SCNSphere(radius: 0.09 * scale)
        p.blendMode = .additive
        p.particleColorVariation = SCNVector4(0.04, 0.15, 0.2, 0)
        p.acceleration = SCNVector3(0, 0.5, 0)
        p.propertyControllers = [.opacity: fade([0, 1, 0.7, 0], [0, 0.15, 0.6, 1]),
                                 .size: fade([NSNumber(value: Double(0.2 * scale)), NSNumber(value: Double(0.14 * scale)), 0.02], [0, 0.5, 1])]
        return p
    }

    static func embers() -> SCNParticleSystem {
        let p = base(UIColor(hex: 0xFFC34D), size: 0.025, life: 1.6)
        p.birthRate = 9
        p.particleVelocity = 0.9
        p.particleVelocityVariation = 0.4
        p.emittingDirection = SCNVector3(0, 1, 0)
        p.spreadingAngle = 25
        p.emitterShape = SCNSphere(radius: 0.12)
        p.blendMode = .additive
        p.propertyControllers = [.opacity: fade([1, 1, 0], [0, 0.6, 1])]
        return p
    }

    static func smoke(strength: CGFloat = 1) -> SCNParticleSystem {
        let p = base(UIColor(white: 0.82, alpha: 0.5), size: 0.2, life: 3.6)
        p.birthRate = 3 * strength
        p.particleVelocity = 0.35
        p.particleVelocityVariation = 0.1
        p.emittingDirection = SCNVector3(0, 1, 0)
        p.spreadingAngle = 10
        p.acceleration = SCNVector3(0.12, 0.05, 0)
        p.blendMode = .alpha
        p.particleAngularVelocity = 20
        p.particleAngularVelocityVariation = 30
        p.propertyControllers = [.opacity: fade([0, 0.45, 0], [0, 0.2, 1]), .size: fade([0.15, 0.45, 0.8], [0, 0.4, 1])]
        return p
    }

    static func fireflies(area: CGFloat) -> SCNParticleSystem {
        let p = base(UIColor(hex: 0xE6FF7A), size: 0.05, life: 4)
        p.birthRate = 7
        p.particleVelocity = 0.15
        p.particleVelocityVariation = 0.15
        p.spreadingAngle = 180
        p.emitterShape = SCNBox(width: area, height: 0.8, length: area, chamferRadius: 0)
        p.blendMode = .additive
        p.propertyControllers = [.opacity: fade([0, 1, 0.3, 1, 0], [0, 0.2, 0.5, 0.7, 1])]
        return p
    }

    static func fallingLeaves() -> SCNParticleSystem {
        let p = base(UIColor(hex: 0xC9822E), size: 0.07, life: 5, image: Look.leafSprite())
        p.birthRate = 2.5
        p.particleColorVariation = SCNVector4(0.06, 0.3, 0.2, 0)
        p.particleVelocity = 0.1
        p.acceleration = SCNVector3(0.15, -0.35, 0)
        p.emitterShape = SCNBox(width: 12, height: 0.1, length: 9, chamferRadius: 0)
        p.particleAngularVelocity = 120
        p.particleAngularVelocityVariation = 120
        p.blendMode = .alpha
        p.isLightingEnabled = true
        p.propertyControllers = [.opacity: fade([0, 1, 1, 0], [0, 0.1, 0.8, 1])]
        return p
    }

    static func sparkles() -> SCNParticleSystem {
        let p = base(UIColor(hex: 0xFFE59A), size: 0.05, life: 1.4)
        p.birthRate = 6
        p.particleVelocity = 0.2
        p.spreadingAngle = 180
        p.emitterShape = SCNSphere(radius: 0.6)
        p.blendMode = .additive
        p.propertyControllers = [.opacity: fade([0, 1, 0], [0, 0.4, 1])]
        return p
    }

    /// One short burst of chips (wood, stone, leaves, blood-free hit sparks…).
    static func burst(_ color: UIColor, count: CGFloat, speed: CGFloat = 1.6, size: CGFloat = 0.05, leaf: Bool = false) -> SCNParticleSystem {
        let p = base(color, size: size, life: 0.6, image: leaf ? Look.leafSprite() : Look.softDot())
        p.loops = false
        p.emissionDuration = 0.03
        p.birthRate = count / 0.03
        p.particleVelocity = speed
        p.particleVelocityVariation = speed * 0.4
        p.emittingDirection = SCNVector3(0, 1, 0)
        p.spreadingAngle = 70
        p.acceleration = SCNVector3(0, -4, 0)
        p.particleAngularVelocity = leaf ? 300 : 0
        p.blendMode = .alpha
        p.isLightingEnabled = leaf
        p.propertyControllers = [.opacity: fade([1, 1, 0], [0, 0.6, 1])]
        return p
    }

    static func dust(_ color: UIColor) -> SCNParticleSystem {
        let p = base(color, size: 0.12, life: 0.6)
        p.loops = false
        p.emissionDuration = 0.03
        p.birthRate = 4 / 0.03
        p.particleVelocity = 0.25
        p.spreadingAngle = 80
        p.emittingDirection = SCNVector3(0, 1, 0)
        p.blendMode = .alpha
        p.propertyControllers = [.opacity: fade([0.55, 0], [0, 1]), .size: fade([0.08, 0.24], [0, 1])]
        return p
    }
}
