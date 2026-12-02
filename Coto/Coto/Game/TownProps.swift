import SceneKit
import UIKit

extension Look {
    /// A painted sign: rounded board, optional SF Symbol and text. Cached by its content.
    static func signImage(_ text: String, symbol: String? = nil, background: UInt32, foreground: UInt32 = 0xFFFFFF,
                          size: CGSize = CGSize(width: 512, height: 160), border: UInt32? = nil) -> UIImage {
        image("sign-\(text)-\(symbol ?? "")-\(background)-\(foreground)-\(size.width)x\(size.height)-\(border ?? 0)", size: size) { cg, size in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 6, dy: 6)
            let path = UIBezierPath(roundedRect: rect, cornerRadius: size.height * 0.22)
            UIColor(hex: background).setFill()
            path.fill()
            if let border {
                UIColor(hex: border).setStroke()
                path.lineWidth = 10
                path.stroke()
            }
            // Soft top light.
            let gloss = UIBezierPath(roundedRect: CGRect(x: rect.minX, y: rect.minY, width: rect.width, height: rect.height * 0.45), cornerRadius: size.height * 0.22)
            UIColor(white: 1, alpha: 0.12).setFill()
            gloss.fill()
            let fg = UIColor(hex: foreground)
            var x = rect.minX + size.height * 0.28
            let font = UIFont.systemFont(ofSize: size.height * 0.42, weight: .heavy).rounded()
            let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: fg]
            let textSize = (text as NSString).size(withAttributes: attrs)
            var symbolWidth: CGFloat = 0
            var symbolImage: UIImage?
            if let symbol, let img = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: size.height * 0.42, weight: .bold)) {
                symbolImage = img.withTintColor(fg, renderingMode: .alwaysOriginal)
                symbolWidth = img.size.width + size.height * 0.14
            }
            x = (size.width - textSize.width - symbolWidth) / 2
            if let symbolImage {
                symbolImage.draw(at: CGPoint(x: x, y: (size.height - symbolImage.size.height) / 2))
                x += symbolWidth
            }
            (text as NSString).draw(at: CGPoint(x: x, y: (size.height - textSize.height) / 2), withAttributes: attrs)
            _ = cg
        }
    }

    /// Material showing an image, lit like paint.
    static func painted(_ image: UIImage, emission: CGFloat = 0.25) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = image
        m.emission.contents = image
        m.emission.intensity = emission
        m.roughness.contents = NSNumber(value: 0.6)
        m.isDoubleSided = false
        m.transparencyMode = .aOne
        return m
    }

    /// Glowing ring pad texture: where the hunter stands to buy something.
    static func padImage(symbol: String, tint: UInt32) -> UIImage {
        image("pad-\(symbol)-\(tint)", size: CGSize(width: 256, height: 256)) { cg, size in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 10, dy: 10)
            let path = UIBezierPath(roundedRect: rect, cornerRadius: 46)
            UIColor(hex: tint, alpha: 0.35).setFill()
            path.fill()
            UIColor(white: 1, alpha: 0.95).setStroke()
            path.lineWidth = 12
            path.setLineDash([34, 18], count: 2, phase: 0)
            path.stroke()
            if let img = UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: 92, weight: .bold)) {
                let tinted = img.withTintColor(.white, renderingMode: .alwaysOriginal)
                tinted.draw(at: CGPoint(x: (size.width - tinted.size.width) / 2, y: (size.height - tinted.size.height) / 2))
            }
            _ = cg
        }
    }
}

extension UIFont {
    func rounded() -> UIFont {
        guard let d = fontDescriptor.withDesign(.rounded) else { return self }
        return UIFont(descriptor: d, size: pointSize)
    }
}

/// The goods, the businesses and the town furniture.
@MainActor
extension Props {
    // MARK: Goods (one unit ≈ two metres, so these are life size)

    static let stackStep: Float = 0.085

    /// Raw meat (marbled), fur and fat: the materials of the goods.
    private static func meatMaterial(_ tone: UInt32 = 0xFFFFFF) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = Look.texture("T_Meat") ?? UIColor(hex: H.meat)
        m.multiply.contents = UIColor(hex: tone)
        m.roughness.contents = NSNumber(value: 0.38)
        m.shaderModifiers = [.fragment: Look.rimLight]
        return m
    }

    private static func furMaterial(_ hex: UInt32) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = Look.tinted("T_Fur", hex) ?? UIColor(hex: hex)
        m.diffuse.wrapS = .repeat
        m.diffuse.wrapT = .repeat
        m.roughness.contents = NSNumber(value: 0.95)
        return m
    }

    /// The goods, big and unmistakable like in the arcade games: a meat haunch with its bone, a T-bone steak,
    /// a fur pelt, a fish, a burger, a coat with a fur collar and a plate of fried fish.
    static func good(_ g: Good) -> SCNNode {
        switch g {
        case .fish: if let n = model("Prop_Fish", size: 0.36) { return n }
        case .burger: if let n = model("Prop_Cheeseburger", size: 0.22) { return n }
        default: break
        }
        return proto("good2-\(g.rawValue)") {
            let n = SCNNode()
            let fat = m(0xF4E4CC, 0.55), bone = m(0xF6EFE2, 0.45)
            switch g {
            case .meat:
                // "Manga" meat: a round haunch of raw red meat, a cap of fat, the bone poking out both sides.
                n.add(sphere(0.12, 20), meatMaterial(), at: v(0, 0.04, 0), scale: v(1.25, 0.34, 0.92))
                n.add(sphere(0.11, 18), fat, at: v(-0.02, 0.052, -0.012), scale: v(1.12, 0.22, 0.8))
                n.add(sphere(0.1, 18), meatMaterial(0xE8D8D8), at: v(0.01, 0.06, 0.008), scale: v(1.05, 0.2, 0.72))
                n.add(cyl(0.02, 0.4, 10), bone, at: v(0, 0.045, 0), euler: v(0, 0, .pi / 2))
                for x in ([-0.2, 0.2] as [Float]) {
                    n.add(sphere(0.028, 10), bone, at: v(x, 0.045, 0.016))
                    n.add(sphere(0.028, 10), bone, at: v(x, 0.045, -0.016))
                }
            case .steak:
                // A thick T-bone: red marbled meat, a rim of fat and the white T.
                n.add(cyl(0.125, 0.045, 24), fat, at: v(0, 0.023, 0), scale: v(1.25, 1, 0.92))
                n.add(cyl(0.115, 0.05, 24), meatMaterial(), at: v(0.006, 0.026, 0.004), scale: v(1.22, 1, 0.86))
                n.add(box(0.025, 0.054, 0.2, 0.008), bone, at: v(-0.02, 0.027, 0))
                n.add(box(0.1, 0.054, 0.022, 0.008), bone, at: v(-0.07, 0.027, -0.09))
            case .hide:
                // A pelt lying flat: brown fur, lighter belly, four legs and a tail.
                let furA = furMaterial(0x8A5A36), furB = furMaterial(0xC8A47A)
                n.add(sphere(0.14, 18), furA, at: v(0, 0.02, 0), scale: v(1.25, 0.16, 0.95))
                n.add(sphere(0.1, 14), furB, at: v(0, 0.032, 0), scale: v(1.1, 0.12, 0.6))
                for (x, z) in [(-0.13, 0.13), (0.13, 0.13), (-0.13, -0.13), (0.13, -0.13)] as [(Float, Float)] {
                    n.add(sphere(0.045, 10), furA, at: v(x, 0.018, z), scale: v(0.8, 0.3, 1.5))
                }
                n.add(sphere(0.04, 10), furA, at: v(0.2, 0.02, 0), scale: v(1.8, 0.4, 0.7))
            case .coat:
                // A folded coat: leather, a thick fur collar and two horn buttons.
                n.add(box(0.28, 0.07, 0.22, 0.03), m(0x7A4A2C, 0.7), at: v(0, 0.035, 0))
                n.add(box(0.24, 0.02, 0.2, 0.02), m(0x8E5A36, 0.75), at: v(0, 0.075, 0))
                n.add(capsule(0.035, 0.3, 10), furMaterial(0xEFE4D2), at: v(0, 0.085, 0.09), euler: v(0, 0, .pi / 2))
                for x in ([-0.05, 0.05] as [Float]) { n.add(sphere(0.014, 8), m(0x2A1A10, 0.3), at: v(x, 0.088, -0.02)) }
            case .fishPlate:
                // A plate of golden fried fish with a lemon wedge.
                n.add(cyl(0.13, 0.016, 24), m(0xF8F6F0, 0.25), at: v(0, 0.008, 0))
                n.add(cyl(0.108, 0.004, 24), m(0xE6E2D8, 0.3), at: v(0, 0.018, 0))
                let batter = m(0xD99A38, 0.75)
                for k in 0..<5 {
                    let a = Float(k) * 1.25
                    let x = cos(a) * 0.055, z = sin(a) * 0.05
                    n.add(sphere(0.03, 10), batter, at: v(x, 0.032, z), scale: v(1.9, 0.6, 0.85))
                    n.add(cone(0, 0.022, 0.04, 6), batter, at: v(x - cos(a) * 0.0 - 0.055, 0.032, z), euler: v(0, 0, .pi / 2), scale: v(1, 1, 0.4))
                }
                n.add(sphere(0.025, 10), m(0xF2E040, 0.4), at: v(0.07, 0.04, -0.06), scale: v(1.4, 0.8, 0.9))
            default:
                break
            }
            return n
        }
    }

    /// A bundle of banknotes.
    static func bills() -> SCNNode {
        proto("bills") {
            let n = SCNNode()
            n.add(box(0.15, 0.035, 0.08, 0.004), m(H.money, 0.7), at: v(0, 0.0175, 0))
            n.add(box(0.03, 0.037, 0.082, 0.002), m(0xE8D8A0, 0.6), at: v(0, 0.0175, 0))
            n.add(box(0.15, 0.001, 0.05, 0), m(H.moneyDark, 0.7), at: v(0, 0.036, 0))
            return n
        }
    }

    // MARK: Businesses

    /// Colours of each business.
    static func theme(_ s: StationKind) -> (awning: UInt32, stripe: UInt32, counter: UInt32, sign: UInt32) {
        switch s {
        case .butcher: (0xC8362E, 0xF6F0E6, 0xF2EEE6, 0xB8302A)
        case .grill: (0x2E2A28, 0xE87A2A, 0x5A3A22, 0xD8601E)
        case .tannery: (0x3E6A46, 0xE8DCC6, 0x8A5A32, 0x2E5A38)
        case .beachBar: (0xC8A060, 0xE8C890, 0x3A8AB8, 0x2A86B8)
        }
    }

    /// The kiosk of a business: deck, counter facing the street (+z), work area behind, roof and sign.
    static func kiosk(_ s: StationKind) -> SCNNode {
        proto("kiosk-\(s.rawValue)", flatten: false) {
            let n = SCNNode()
            let t = theme(s)
            let wood = m(H.wood), dark = m(H.woodDark)
            // Deck.
            n.add(box(3.1, 0.07, 2.5, 0.02), m(H.plank, 0.85), at: v(0, 0.035, -0.75))
            for k in 0..<9 { n.add(box(0.01, 0.072, 2.5), dark, at: v(-1.4 + Float(k) * 0.35, 0.036, -0.75)) }
            // Counter with a front panel and a worktop.
            n.add(box(2.7, 0.5, 0.46, 0.03), m(t.counter, 0.7), at: v(0, 0.3, 0))
            n.add(box(2.8, 0.05, 0.56, 0.015), m(s == .beachBar ? 0xE8D8B0 : 0xD8D2C8, 0.35), at: v(0, 0.575, 0))
            for k in 0..<5 { n.add(box(0.02, 0.46, 0.01), m(t.awning, 0.6), at: v(-1.08 + Float(k) * 0.54, 0.3, 0.235)) }
            // Till at the right end.
            n.add(box(0.26, 0.16, 0.22, 0.03), m(0x2E3036, 0.4, metal: 0.4), at: v(1.12, 0.68, -0.02))
            n.add(box(0.2, 0.09, 0.02, 0.01), Look.material(0x6AE08A, roughness: 0.2, emission: 0x2A8A4A), at: v(1.12, 0.75, 0.095))
            // Back table for the raw goods.
            n.add(box(1.1, 0.06, 0.55, 0.015), m(H.woodLight), at: v(-0.85, 0.47, -1.05))
            for (x, z) in [(-1.32, -1.25), (-0.38, -1.25), (-1.32, -0.85), (-0.38, -0.85)] as [(Float, Float)] {
                n.add(cyl(0.025, 0.46, 6), dark, at: v(x, 0.23, z))
            }
            // Posts.
            let postM = s == .beachBar ? m(0xB89A5A, 0.8) : wood
            for (x, z) in [(-1.45, 0.3), (1.45, 0.3), (-1.45, -1.9), (1.45, -1.9)] as [(Float, Float)] {
                n.add(cyl(0.05, 1.75, 10), postM, at: v(x, 0.875, z))
                if s == .beachBar { for y in ([0.4, 0.9, 1.4] as [Float]) { n.add(cyl(0.056, 0.03, 10), m(0x8A6A3A), at: v(x, y, z)) } }
            }
            // Roof: a striped awning, or palm thatch for the chiringuito. It lives in its own node so the
            // world can fade it while the hero works underneath.
            let body = n
            let roof = SCNNode()
            roof.name = "roof"
            body.addChildNode(roof)
            do {
            let n = roof
            if s == .beachBar {
                for k in 0..<3 {
                    n.add(box(CGFloat(3.5 - Double(k) * 0.35), 0.09, CGFloat(3.0 - Double(k) * 0.3), 0.04), m([H.thatch, 0xA88A4A, 0xC8AA6A][k], 0.95),
                          at: v(0, 1.8 + Float(k) * 0.12, -0.8))
                }
                for k in 0..<24 {
                    let a = Float(k) / 24 * 2 * .pi
                    n.add(box(0.05, 0.14, 0.02), m(0xB0904E, 0.95), at: v(cos(a) * 1.7, 1.72, -0.8 + sin(a) * 1.45), euler: v(0, -a, 0))
                }
            } else {
                for k in 0..<9 {
                    let x = -1.6 + Float(k) * 0.4
                    n.add(box(0.4, 0.035, 2.75), m(k.isMultiple(of: 2) ? t.awning : t.stripe, 0.9), at: v(x + 0.2, 1.84, -0.78), euler: v(-0.1, 0, 0))
                    // Scalloped front edge.
                    n.add(cyl(0.2, 0.035, 12), m(k.isMultiple(of: 2) ? t.awning : t.stripe, 0.9), at: v(x + 0.2, 1.7, 0.6), euler: v(.pi / 2 - 0.1, 0, 0), scale: v(1, 1, 0.6))
                }
            }
            }
            // Sign over the front.
            let sign = SCNPlane(width: 1.9, height: 0.52)
            sign.materials = [Look.painted(Look.signImage(s.name, symbol: s.symbol, background: t.sign, border: 0xF6E7C8))]
            let signNode = SCNNode(geometry: sign)
            signNode.position = v(0, 2.18, 0.42)
            signNode.eulerAngles = v(-0.12, 0, 0)
            n.addChildNode(signNode)
            n.add(box(2.0, 0.6, 0.04, 0.02), dark, at: v(0, 2.18, 0.39), euler: v(-0.12, 0, 0))

            // Equipment of each trade.
            switch s {
            case .butcher:
                n.add(cyl(0.3, 0.45, 18), m(0x8A5A32, 0.8), at: v(0.85, 0.225, -1.05))
                n.add(cyl(0.3, 0.02, 18), m(0xC8A070, 0.7), at: v(0.85, 0.455, -1.05))
                n.add(cyl(0.015, 2.6, 6), m(H.iron, 0.4, metal: 0.8), at: v(0, 1.55, -1.75), euler: v(0, 0, .pi / 2))
                for k in 0..<5 {
                    let x = -1.0 + Float(k) * 0.5
                    n.add(cyl(0.004, 0.18, 4), m(0x8A8E92, 0.4, metal: 0.9), at: v(x, 1.45, -1.75))
                    n.add(sphere(0.1, 12), m(H.meat, 0.5), at: v(x, 1.28, -1.75), scale: v(0.8, 1.35, 0.7))
                    n.add(sphere(0.07, 10), m(H.fat, 0.6), at: v(x, 1.2, -1.72), scale: v(0.8, 1.2, 0.6))
                }
                // Glass display under the counter top.
                n.add(box(1.7, 0.2, 0.02, 0.005), Look.material(0xCFE8F4, roughness: 0.05, metalness: 0.2, alpha: 0.35), at: v(-0.25, 0.7, 0.24))
            case .grill:
                n.add(box(1.0, 0.5, 0.6, 0.04), m(0x2A2A2E, 0.35, metal: 0.7), at: v(0.75, 0.25, -1.05))
                n.add(box(0.95, 0.03, 0.55, 0.005), m(0x1A1A1A, 0.5, metal: 0.8), at: v(0.75, 0.52, -1.05))
                for k in 0..<8 { n.add(cyl(0.006, 0.55, 4), m(0x5A5E62, 0.3, metal: 0.9), at: v(0.4 + Float(k) * 0.1, 0.54, -1.05), euler: v(.pi / 2, 0, 0)) }
                n.add(box(0.3, 0.9, 0.3, 0.02), m(0x3A3A3E, 0.4, metal: 0.6), at: v(1.25, 0.95, -1.5))
            case .tannery:
                // Stretching frame with a hide, and a rack of coats.
                for x in ([0.35, 1.25] as [Float]) { n.add(cyl(0.035, 1.3, 8), m(H.wood), at: v(x, 0.65, -1.6)) }
                n.add(cyl(0.03, 1.0, 8), m(H.wood), at: v(0.8, 1.28, -1.6), euler: v(0, 0, .pi / 2))
                n.add(cyl(0.03, 1.0, 8), m(H.wood), at: v(0.8, 0.25, -1.6), euler: v(0, 0, .pi / 2))
                n.add(box(0.75, 0.85, 0.02, 0.1), m(0x8A6040, 0.95), at: v(0.8, 0.76, -1.6))
                n.add(cyl(0.015, 1.1, 6), m(H.iron, 0.4, metal: 0.8), at: v(1.0, 1.45, -0.6), euler: v(.pi / 2, 0, 0))
                for k in 0..<3 {
                    n.add(box(0.36, 0.62, 0.08, 0.05), m([0x8A5A3A, 0x6A4630, 0xA87A52][k], 0.9), at: v(1.0, 1.1, -0.95 + Float(k) * 0.3))
                    n.add(box(0.38, 0.08, 0.1, 0.03), m(0xE8DCC8, 1), at: v(1.0, 1.4, -0.95 + Float(k) * 0.3))
                }
            case .beachBar:
                n.add(box(0.8, 0.45, 0.5, 0.03), m(0xD8DCE0, 0.3, metal: 0.6), at: v(0.85, 0.225, -1.05))
                n.add(box(0.6, 0.06, 0.38, 0.01), m(0xE8B040, 0.3, metal: 0.2), at: v(0.85, 0.46, -1.05))
                for k in 0..<6 {
                    let x = -1.25 + Float(k) * 0.5
                    n.add(sphere(0.045, 8), Look.material([0xFF6A5A, 0xFFD24A, 0x6AD0FF, 0x8AE07A][k % 4], roughness: 0.3, emission: [0x6A1A10, 0x6A5010, 0x104A6A, 0x205A10][k % 4]),
                          at: v(x, 1.62, 0.36))
                }
            }
            // Props from the fantasy kit at the back of the stall: barrels, buckets, pots, a chest; mugs on the bar.
            if RigModel.named("Fantasy_Barrel") != nil {
                let extras: [(String, Float, Float, Float)]
                switch s {
                case .butcher: extras = [("Barrel", -1.2, -1.7, 0), ("Bucket_Wooden_1", -0.45, -1.65, 0.4)]
                case .grill: extras = [("Pot_1", -1.15, -1.65, 0), ("Barrel", -0.5, -1.75, 1)]
                case .tannery: extras = [("Bag", -1.15, -1.65, 0.3), ("Chest_Wood", -0.35, -1.7, 0)]
                case .beachBar: extras = [("Barrel_Apples", -1.2, -1.7, 0), ("Bucket_Wooden_1", -0.5, -1.65, 0)]
                }
                for e in extras {
                    let k = Props.kit(e.0, tints: Props.apples)
                    k.position = v(e.1, 0.07, e.2)
                    k.eulerAngles.y = e.3
                    n.addChildNode(k)
                }
                if s == .beachBar {
                    for k in 0..<3 {
                        let mug = Props.kit("Mug")
                        mug.position = v(-1.05 + Float(k) * 0.28, 0.6, -0.05)
                        mug.scale = v(1.6, 1.6, 1.6)
                        n.addChildNode(mug)
                    }
                }
            }
            return n
        }
    }

    /// The wooden frame shown before a business is bought.
    static func construction() -> SCNNode {
        proto("construction") {
            let n = SCNNode()
            n.add(box(3.1, 0.06, 2.5, 0.02), m(0xA88A5A, 0.9), at: v(0, 0.03, -0.75))
            for (x, z) in [(-1.45, 0.3), (1.45, 0.3), (-1.45, -1.9), (1.45, -1.9)] as [(Float, Float)] {
                n.add(box(0.1, 1.3, 0.1), m(0xC8A070), at: v(x, 0.65, z))
            }
            n.add(box(3.0, 0.08, 0.08), m(0xC8A070), at: v(0, 1.3, 0.3))
            n.add(box(3.0, 0.08, 0.08), m(0xC8A070), at: v(0, 1.3, -1.9))
            n.add(box(0.06, 0.06, 2.4), m(0xC8A070), at: v(0, 0.6, -0.8), euler: v(0.5, 0, 0))
            // Planks and a cone.
            for k in 0..<4 { n.add(box(1.2, 0.04, 0.16, 0.01), m(H.plank), at: v(-0.6, 0.08 + Float(k) * 0.04, -1.3 + Float(k % 2) * 0.05), euler: v(0, Float(k) * 0.08, 0)) }
            n.add(cone(0.02, 0.12, 0.35, 12), m(0xF07A1E, 0.6), at: v(1.0, 0.175, 0.45))
            n.add(cyl(0.12, 0.03, 12), m(0x2A2A2A), at: v(1.0, 0.015, 0.45))
            return n
        }
    }

    // MARK: Town

    static func fence(length: Float) -> SCNNode {
        proto("fence-\(length)") {
            let n = SCNNode()
            let posts = max(2, Int(length / 0.9) + 1)
            for k in 0..<posts {
                let x = -length / 2 + Float(k) * length / Float(posts - 1)
                n.add(box(0.09, 0.62, 0.09, 0.015), m(H.wood), at: v(x, 0.31, 0))
                n.add(cone(0, 0.065, 0.08, 4), m(H.woodDark), at: v(x, 0.66, 0), euler: v(0, .pi / 4, 0))
            }
            for y in ([0.22, 0.46] as [Float]) { n.add(box(CGFloat(length), 0.06, 0.035, 0.01), m(H.woodLight), at: v(0, y, 0.05)) }
            return n
        }
    }

    static func gatePost() -> SCNNode {
        proto("gatePost") {
            let n = SCNNode()
            n.add(box(0.2, 1.3, 0.2, 0.03), m(H.stone, 0.95), at: v(0, 0.65, 0))
            n.add(box(0.26, 0.08, 0.26, 0.02), m(H.stoneDark, 0.95), at: v(0, 1.34, 0))
            n.add(sphere(0.09, 10), m(H.stoneLight, 0.9), at: v(0, 1.46, 0))
            return n
        }
    }

    /// One door of the gate, hinged at its local origin, 1.1 units wide.
    static func gateDoor() -> SCNNode {
        proto("gateDoor") {
            let n = SCNNode()
            for y in ([0.2, 0.75] as [Float]) { n.add(box(1.1, 0.07, 0.05, 0.01), m(H.woodDark), at: v(0.55, y, 0)) }
            for k in 0..<6 { n.add(box(0.12, 0.8, 0.04, 0.01), m(k.isMultiple(of: 2) ? H.wood : H.woodLight), at: v(0.1 + Float(k) * 0.18, 0.47, 0.03)) }
            n.add(box(1.2, 0.06, 0.04, 0.01), m(H.woodDark), at: v(0.55, 0.47, 0.06), euler: v(0, 0, 0.6))
            return n
        }
    }

    static func lampPost() -> SCNNode {
        proto("lamp") {
            let n = SCNNode()
            let iron = m(0x2A2E32, 0.4, metal: 0.8)
            n.add(cyl(0.07, 0.12, 10), iron, at: v(0, 0.06, 0))
            n.add(cyl(0.03, 1.7, 8), iron, at: v(0, 0.9, 0))
            n.add(box(0.2, 0.26, 0.2, 0.03), iron, at: v(0, 1.85, 0))
            let glass = SCNNode(geometry: box(0.15, 0.2, 0.15, 0.02))
            glass.geometry?.materials = [Look.window]
            glass.position = v(0, 1.85, 0)
            n.addChildNode(glass)
            n.add(cone(0, 0.16, 0.12, 4), iron, at: v(0, 2.04, 0), euler: v(0, .pi / 4, 0))
            return n
        }
    }

    static func bench() -> SCNNode {
        proto("bench") {
            let n = SCNNode()
            for k in 0..<3 { n.add(box(0.9, 0.03, 0.08, 0.01), m(H.woodLight), at: v(0, 0.24, -0.1 + Float(k) * 0.1)) }
            for k in 0..<2 { n.add(box(0.9, 0.08, 0.03, 0.01), m(H.woodLight), at: v(0, 0.36 + Float(k) * 0.1, -0.17), euler: v(-0.2, 0, 0)) }
            for x in ([-0.38, 0.38] as [Float]) { n.add(box(0.05, 0.24, 0.3, 0.01), m(0x2A2E32, 0.4, metal: 0.8), at: v(x, 0.12, 0)) }
            return n
        }
    }

    static func planter(_ variant: Int) -> SCNNode {
        proto("planter-\(variant % 3)") {
            let n = SCNNode()
            n.add(box(0.5, 0.3, 0.5, 0.04), m(H.stoneLight, 0.9), at: v(0, 0.15, 0))
            n.add(box(0.44, 0.04, 0.44, 0.02), m(H.soil, 0.95), at: v(0, 0.3, 0))
            var rng = SplitMix(seed: UInt64(variant % 3 + 3))
            let petals: [UInt32] = [[0xE8475A, 0xF7D44C], [0xF2A2C8, 0xFAF6EC], [0x7C86D9, 0xF2C14E]][variant % 3]
            for _ in 0..<7 {
                let p = v(Float(rng.r(-0.15, 0.15)), Float(rng.r(0.36, 0.44)), Float(rng.r(-0.15, 0.15)))
                n.add(sphere(0.07, 10), m(rng.pick(H.leaves), 0.9), at: p - v(0, 0.04, 0))
                n.add(sphere(0.035, 8), m(rng.pick(petals), 0.6), at: p + v(0, 0.03, 0))
            }
            return n
        }
    }

    static func barrel() -> SCNNode {
        proto("barrel") {
            let n = SCNNode()
            n.add(cyl(0.18, 0.5, 14), m(H.wood), at: v(0, 0.25, 0))
            n.add(sphere(0.19, 14), m(H.wood), at: v(0, 0.25, 0), scale: v(1, 1.2, 1))
            for y in ([0.08, 0.42] as [Float]) { n.add(cyl(0.195, 0.03, 14), m(H.iron, 0.4, metal: 0.8), at: v(0, y, 0)) }
            return n
        }
    }

    static func crate() -> SCNNode {
        proto("crate") {
            let n = SCNNode()
            n.add(box(0.42, 0.42, 0.42, 0.02), m(H.woodLight), at: v(0, 0.21, 0))
            for y in ([0.06, 0.36] as [Float]) { n.add(box(0.44, 0.06, 0.44, 0.01), m(H.wood), at: v(0, y, 0)) }
            n.add(box(0.44, 0.06, 0.44, 0.01), m(H.wood), at: v(0, 0.21, 0), euler: v(0, 0, 0.8), scale: v(1.2, 1, 1.01))
            return n
        }
    }

    static func fountain() -> SCNNode {
        proto("fountain", flatten: false) {
            let n = SCNNode()
            n.add(cyl(0.85, 0.3, 28), m(H.stoneLight, 0.85), at: v(0, 0.15, 0))
            n.add(cyl(0.72, 0.02, 28), Look.water, at: v(0, 0.27, 0))
            n.add(cyl(0.12, 0.8, 12), m(H.stone, 0.85), at: v(0, 0.5, 0))
            n.add(cyl(0.38, 0.08, 20), m(H.stoneLight, 0.85), at: v(0, 0.85, 0))
            n.add(cyl(0.32, 0.02, 20), Look.water, at: v(0, 0.89, 0))
            n.add(sphere(0.09, 12), m(H.gold, 0.3, metal: 0.9), at: v(0, 1.02, 0))
            return n
        }
    }

    /// Gun shop or hiring office: a small building with its door facing the square (+x for the gun shop).
    static func shop(gunShop: Bool) -> SCNNode {
        proto("shop-\(gunShop)", flatten: false) {
            let n = SCNNode()
            let wall = m(gunShop ? 0x9A8E80 : 0xE8D8B8, 0.9)
            n.add(box(1.6, 1.4, 2.0, 0.03), wall, at: v(0, 0.7, 0))
            n.add(box(1.75, 0.12, 2.15, 0.02), m(H.stoneDark, 0.95), at: v(0, 0.06, 0))
            let roof = SCNPyramid(width: 1.95, height: 0.75, length: 2.35)
            n.add(roof, m(gunShop ? 0x4A5A6A : H.roof, 0.85), at: v(0, 1.4, 0))
            // Door and windows on the +x side.
            n.add(box(0.05, 0.75, 0.42, 0.01), m(H.woodDark), at: v(0.8, 0.42, 0))
            for z in ([-0.6, 0.6] as [Float]) {
                let frame = n.add(box(0.05, 0.36, 0.42, 0.01), m(H.woodDark), at: v(0.8, 0.85, z))
                let glass = SCNNode(geometry: box(0.03, 0.28, 0.34))
                glass.geometry?.materials = [Look.window]
                glass.position = v(0.02, 0, 0)
                frame.addChildNode(glass)
            }
            let sign = SCNPlane(width: 1.5, height: 0.42)
            sign.materials = [Look.painted(Look.signImage(gunShop ? "Armería" : "Oficina", symbol: gunShop ? "scope" : "person.badge.plus",
                                                          background: gunShop ? 0x2E3E4E : 0x3E6A46, border: 0xF6E7C8))]
            let s = SCNNode(geometry: sign)
            s.position = v(0.84, 1.62, 0)
            s.eulerAngles = v(0, .pi / 2, 0)
            n.addChildNode(s)
            n.add(box(0.12, 0.5, 1.6, 0.02), m(H.woodDark), at: v(0.82, 1.62, 0))
            // Awning over the door.
            n.add(box(0.5, 0.04, 0.7, 0.01), m(gunShop ? 0x2E3E4E : 0x3E6A46, 0.8), at: v(1.05, 1.15, 0), euler: v(0, 0, -0.3))
            return n
        }
    }

    static func truck() -> SCNNode {
        proto("truck", flatten: false) {
            let n = SCNNode()
            let paint = m(0xC8362E, 0.3, metal: 0.4)
            // Chassis along x (drives east-west), cab at +x.
            n.add(box(2.6, 0.12, 0.8, 0.03), m(0x2A2A2E, 0.5, metal: 0.6), at: v(0, 0.32, 0))
            n.add(box(0.75, 0.7, 0.82, 0.12), paint, at: v(0.95, 0.72, 0))
            n.add(box(0.06, 0.32, 0.7, 0.03), m(0x1A2A34, 0.05, metal: 0.6), at: v(1.32, 0.86, 0))
            n.add(box(0.5, 0.3, 0.84, 0.03), m(0x1A2A34, 0.05, metal: 0.6), at: v(0.92, 0.88, 0))
            n.add(box(0.2, 0.2, 0.84, 0.05), paint, at: v(1.33, 0.48, 0))
            for z in ([-0.3, 0.3] as [Float]) {
                n.add(cyl(0.05, 0.02, 10), Look.material(0xFFF6D8, roughness: 0.1, emission: 0xFFE8A0), at: v(1.43, 0.5, z), euler: v(0, 0, .pi / 2))
            }
            // Cargo box with the brand.
            n.add(box(1.75, 1.05, 0.9, 0.03), m(0xF4F2EC, 0.6), at: v(-0.45, 0.92, 0))
            for side in ([1, -1] as [Float]) {
                let logo = SCNPlane(width: 1.5, height: 0.42)
                logo.materials = [Look.painted(Look.signImage("Coto Dorado", symbol: "crown.fill", background: 0xC8362E, border: 0xF6E7C8))]
                let l = SCNNode(geometry: logo)
                l.position = v(-0.45, 1.0, side * 0.456)
                l.eulerAngles = v(0, side > 0 ? 0 : .pi, 0)
                n.addChildNode(l)
            }
            for x in ([-1.0, -0.25, 0.95] as [Float]) {
                for z in ([-0.4, 0.4] as [Float]) {
                    n.add(cyl(0.19, 0.14, 16), m(0x1A1A1C, 0.8), at: v(x, 0.19, z), euler: v(.pi / 2, 0, 0))
                    n.add(cyl(0.1, 0.15, 10), m(0xB8BCC0, 0.3, metal: 0.9), at: v(x, 0.19, z), euler: v(.pi / 2, 0, 0))
                }
            }
            return n
        }
    }

    static func pier() -> SCNNode {
        proto("pier") {
            let n = SCNNode()
            // Runs north (−z) out over the water.
            for k in 0..<8 { n.add(box(0.9, 0.05, 0.2, 0.01), m(k.isMultiple(of: 2) ? H.plank : H.wood), at: v(0, 0.12, -Float(k) * 0.22)) }
            for (x, z) in [(-0.4, 0.0), (0.4, 0.0), (-0.4, -1.5), (0.4, -1.5)] as [(Float, Float)] {
                n.add(cyl(0.05, 0.8, 8), m(H.bark), at: v(x, -0.18, z))
            }
            n.add(box(0.36, 0.28, 0.26, 0.02), m(0x3A6A8A, 0.6), at: v(0.25, 0.28, -0.2))
            return n
        }
    }

    // MARK: Nature of the new zones

    static func acacia(_ variant: Int) -> SCNNode {
        proto("acacia-\(variant % 3)") {
            let n = SCNNode()
            var rng = SplitMix(seed: UInt64(variant % 3 * 31 + 7))
            n.add(cone(0.06, 0.12, 1.3, 10), m(0x6A4A30), at: v(0, 0.65, 0), euler: v(0, 0, 0.12))
            n.add(cyl(0.05, 0.8, 8), m(0x6A4A30), at: v(0.3, 1.35, 0), euler: v(0, 0, -0.7))
            n.add(cyl(0.05, 0.8, 8), m(0x6A4A30), at: v(-0.2, 1.4, 0.1), euler: v(0.2, 0, 0.6))
            for _ in 0..<7 {
                let a = rng.r(0, 2 * .pi), d = rng.r(0.1, 0.9)
                n.add(sphere(CGFloat(rng.r(0.4, 0.6)), 12), m(rng.pick([0x6A8A3A, 0x7A9A44, 0x5A7A32]), 0.9),
                      at: v(Float(cos(a) * d), Float(1.75 + rng.r(0, 0.15)), Float(sin(a) * d * 0.7)), scale: v(1.3, 0.3, 1.1))
            }
            return n
        }
    }

    static func snowPine(_ variant: Int) -> SCNNode {
        proto("snowPine-\(variant % 3)") {
            let n = SCNNode()
            var rng = SplitMix(seed: UInt64(variant % 3 * 41 + 3))
            n.add(cyl(0.075, 0.6, 10), m(H.bark), at: v(0, 0.3, 0))
            let tall = Float(rng.r(0.95, 1.25))
            for i in 0..<5 {
                let f = Float(i) / 5
                let r = CGFloat(0.66 - 0.48 * Double(f))
                n.add(cone(0, r, CGFloat(0.72 - 0.1 * Double(f)), 10), m([0x2A4E3A, 0x325A44, 0x24463A][i % 3], 0.9), at: v(0, (0.62 + f * 1.55) * tall, 0))
                n.add(cone(0, r * 0.82, CGFloat(0.3), 10), m(H.snow, 0.7), at: v(0, (0.62 + f * 1.55) * tall + 0.22, 0))
            }
            return n
        }
    }

    static func termiteMound() -> SCNNode {
        proto("mound") {
            let n = SCNNode()
            n.add(cone(0.06, 0.32, 0.95, 10), m(0xA8724A, 0.95), at: v(0, 0.47, 0))
            n.add(cone(0.03, 0.14, 0.45, 8), m(0x9A6440, 0.95), at: v(0.2, 0.22, 0.05))
            return n
        }
    }

    static func dryBush(_ variant: Int) -> SCNNode {
        proto("dryBush-\(variant % 2)") {
            let n = SCNNode()
            var rng = SplitMix(seed: UInt64(variant % 2 * 9 + 5))
            for _ in 0..<5 {
                n.add(sphere(CGFloat(rng.r(0.12, 0.2)), 8), m(rng.pick([0x9A8A4A, 0xA89A5A, 0x8A7A3A]), 0.95),
                      at: v(Float(rng.r(-0.15, 0.15)), Float(rng.r(0.1, 0.22)), Float(rng.r(-0.15, 0.15))), scale: v(1, 0.7, 1))
            }
            return n
        }
    }

    static func snowRock(_ variant: Int) -> SCNNode {
        proto("snowRock-\(variant % 3)") {
            let n = SCNNode()
            var rng = SplitMix(seed: UInt64(variant % 3 * 13 + 2))
            n.add(sphere(0.4, 6), m(rng.pick([H.stone, H.stoneDark]), 0.9), at: v(0, 0.18, 0), euler: v(Float(rng.r(0, 1)), Float(rng.r(0, 3)), 0), scale: v(1.2, 0.8, 1))
            n.add(sphere(0.36, 10), m(H.snow, 0.7), at: v(0, 0.36, 0), scale: v(1.1, 0.25, 0.9))
            return n
        }
    }

    static func haystack() -> SCNNode {
        proto("hay") {
            let n = SCNNode()
            n.add(cyl(0.32, 0.5, 18), m(0xD8B860, 0.95), at: v(0, 0.25, 0), euler: v(0, 0, .pi / 2))
            for x in ([-0.15, 0.15] as [Float]) { n.add(cyl(0.325, 0.03, 18), m(0xB89A4A, 0.9), at: v(x, 0.25, 0), euler: v(0, 0, .pi / 2)) }
            return n
        }
    }

    /// Bobber floating on the line while fishing.
    static func bobber() -> SCNNode {
        proto("bobber") {
            let n = SCNNode()
            n.add(sphere(0.035, 10), m(0xE8362E, 0.3), at: v(0, 0.02, 0))
            n.add(sphere(0.03, 10), m(0xF6F4EE, 0.3), at: v(0, -0.005, 0))
            return n
        }
    }

    /// The bouncing guide arrow.
    static func guideArrow() -> SCNNode {
        proto("guide", flatten: true) {
            let n = SCNNode()
            let glow = Look.material(0xFFD24A, roughness: 0.3, emission: 0xC89000)
            n.add(cone(0, 0.22, 0.3, 4), glow, at: v(0, 0, 0.15), euler: v(.pi / 2, .pi / 4, 0), scale: v(1, 1, 0.35))
            n.add(box(0.12, 0.03, 0.25, 0.01), glow, at: v(0, 0, -0.1))
            return n
        }
    }

    static func marker() -> SCNNode {
        proto("marker", flatten: true) {
            let n = SCNNode()
            let glow = Look.material(0xFFD24A, roughness: 0.3, emission: 0xC89000)
            n.add(cone(0.0, 0.16, 0.3, 4), glow, at: v(0, 0, 0), euler: v(.pi, .pi / 4, 0))
            return n
        }
    }
}

// MARK: - More particles

@MainActor
extension Particles {
    static func snow() -> SCNParticleSystem {
        let p = base(UIColor(white: 1, alpha: 0.95), size: 0.05, life: 5)
        p.birthRate = 40
        p.particleVelocity = 0.2
        p.acceleration = SCNVector3(0.2, -0.5, 0)
        p.emitterShape = SCNBox(width: 16, height: 0.1, length: 14, chamferRadius: 0)
        p.blendMode = .alpha
        p.propertyControllers = [.opacity: fade([0, 1, 1, 0], [0, 0.1, 0.85, 1])]
        return p
    }

    static func motes() -> SCNParticleSystem {
        let p = base(UIColor(hex: 0xF8E0A0, alpha: 0.7), size: 0.03, life: 4)
        p.birthRate = 10
        p.particleVelocity = 0.15
        p.spreadingAngle = 180
        p.emitterShape = SCNBox(width: 14, height: 1.5, length: 12, chamferRadius: 0)
        p.blendMode = .additive
        p.propertyControllers = [.opacity: fade([0, 0.8, 0], [0, 0.5, 1])]
        return p
    }

    static func muzzle() -> SCNParticleSystem {
        let p = base(UIColor(hex: 0xFFD27A), size: 0.09, life: 0.12)
        p.loops = false
        p.emissionDuration = 0.02
        p.birthRate = 8 / 0.02
        p.particleVelocity = 0.8
        p.spreadingAngle = 25
        p.emittingDirection = SCNVector3(0, 0, 1)
        p.blendMode = .additive
        p.propertyControllers = [.opacity: fade([1, 0], [0, 1]), .size: fade([0.12, 0.02], [0, 1])]
        return p
    }

    static func confetti() -> SCNParticleSystem {
        let p = base(.white, size: 0.05, life: 1.6, image: Look.leafSprite())
        p.loops = false
        p.emissionDuration = 0.08
        p.birthRate = 80 / 0.08
        p.particleVelocity = 4
        p.particleVelocityVariation = 1.5
        p.emittingDirection = SCNVector3(0, 1, 0)
        p.spreadingAngle = 40
        p.acceleration = SCNVector3(0, -6, 0)
        p.particleColorVariation = SCNVector4(1, 0.3, 0.1, 0)
        p.particleColor = UIColor(hex: 0xFF6A5A)
        p.particleAngularVelocity = 400
        p.particleAngularVelocityVariation = 300
        p.blendMode = .alpha
        p.propertyControllers = [.opacity: fade([1, 1, 0], [0, 0.75, 1])]
        return p
    }

    static func splash() -> SCNParticleSystem {
        let p = base(UIColor(hex: 0xDDF2FF, alpha: 0.9), size: 0.05, life: 0.6)
        p.loops = false
        p.emissionDuration = 0.03
        p.birthRate = 18 / 0.03
        p.particleVelocity = 1.4
        p.spreadingAngle = 35
        p.emittingDirection = SCNVector3(0, 1, 0)
        p.acceleration = SCNVector3(0, -5, 0)
        p.blendMode = .alpha
        p.propertyControllers = [.opacity: fade([1, 0], [0, 1])]
        return p
    }

    static func glowRing() -> SCNParticleSystem {
        let p = base(UIColor(hex: 0xFFE27A, alpha: 0.9), size: 0.05, life: 1.0)
        p.birthRate = 14
        p.particleVelocity = 0.35
        p.emittingDirection = SCNVector3(0, 1, 0)
        p.spreadingAngle = 5
        p.emitterShape = SCNTorus(ringRadius: 0.55, pipeRadius: 0.02)
        p.birthLocation = .surface
        p.blendMode = .additive
        p.propertyControllers = [.opacity: fade([0, 1, 0], [0, 0.3, 1])]
        return p
    }
}

// MARK: - Real trees (Quaternius' textured tree pack, CC0)

@MainActor
extension Props {
    /// A tree from the model files, `height` map units tall (falls back to the hand-built ones without the files).
    static func plant(_ name: String, height: Float) -> SCNNode {
        let node = proto("plant-\(name)", flatten: false) {
            guard let model = RigModel.named("Plant_\(name)") else { return name.hasPrefix("Pine") ? pine(0) : oak(0) }
            let n = SCNNode(geometry: model.geometry)
            // One unit tall; the caller's height scales the holder.
            let s = 1 / max(0.1, model.file.height)
            n.scale = SCNVector3(s, s, s)
            n.castsShadow = true
            let holder = SCNNode()
            holder.addChildNode(n)
            return holder
        }
        let fallback = RigModel.named("Plant_\(name)") == nil
        let k = fallback ? height / 2.4 : height
        node.scale = SCNVector3(k, k, k)
        return node
    }

    static let leafyTrees = ["CommonTree_1", "CommonTree_2", "CommonTree_3", "CommonTree_4", "CommonTree_5"]
    static let pines = ["Pine_1", "Pine_2", "Pine_3", "Pine_4", "Pine_5"]
}

// MARK: - Nature and village (Quaternius' Stylized Nature and Medieval Village MegaKits, CC0)

@MainActor
extension Props {
    /// Ground cover from the nature kit (`Flora_*`): grass, flowers, ferns, bushes, mushrooms, rocks. `size` is its
    /// longest side in map units; each copy can be scaled a little more by the caller.
    static func flora(_ name: String, size: Float) -> SCNNode {
        model("Flora_\(name)", size: size) ?? SCNNode()
    }

    /// Metres of the village kit → map units (a person is 1.8 m and 0.9 units).
    static let villageScale: Float = 0.45

    /// A house assembled from the village kit, door facing +z, standing on its origin.
    static func house(_ name: String) -> SCNNode {
        proto("house-\(name)", flatten: false) {
            let holder = SCNNode()
            guard let model = RigModel.named("House_\(name)") else { return cabin(big: true) }
            let n = SCNNode(geometry: model.geometry)
            n.scale = SCNVector3(villageScale, villageScale, villageScale)
            n.castsShadow = true
            holder.addChildNode(n)
            return holder
        }
    }

    /// A prop from the Fantasy Props kit at village scale (metres → map units). `tints` colours parts painted white in the
    /// kit (cloth, apples) by multiplying their texture.
    static func kit(_ name: String, tints: [String: UInt32] = [:]) -> SCNNode {
        let key = "kit-\(name)-" + tints.sorted { $0.key < $1.key }.map { "\($0.key)=\($0.value)" }.joined(separator: ",")
        return proto(key, flatten: false) {
            let holder = SCNNode()
            guard let model = RigModel.named("Fantasy_\(name)") else { return holder }
            var geometry = model.geometry
            if !tints.isEmpty {
                geometry = model.geometry.copy() as! SCNGeometry
                geometry.materials = model.materialNames.enumerated().map { k, material in
                    let base = model.geometry.materials[k]
                    guard let hex = tints[material] else { return base }
                    let m = base.copy() as! SCNMaterial
                    m.multiply.contents = UIColor(hex: hex)
                    return m
                }
            }
            let n = SCNNode(geometry: geometry)
            n.scale = SCNVector3(villageScale, villageScale, villageScale)
            n.castsShadow = true
            holder.addChildNode(n)
            return holder
        }
    }

    static let apples = ["MI_Trim_Props_Vertex": UInt32(0xD0382C)]

    /// The armoury and the hiring office: a village house turned to face the square (+x), with its sign.
    static func villageShop(gunShop: Bool) -> SCNNode {
        guard RigModel.named("House_Shop") != nil else { return shop(gunShop: gunShop) }
        return proto("vshop-\(gunShop)", flatten: false) {
            let n = SCNNode()
            let house = Props.house(gunShop ? "Shop" : "Office")
            house.eulerAngles.y = .pi / 2
            n.addChildNode(house)
            let sign = SCNPlane(width: 1.5, height: 0.42)
            sign.materials = [Look.painted(Look.signImage(gunShop ? "Armería" : "Oficina", symbol: gunShop ? "scope" : "person.badge.plus",
                                                          background: gunShop ? 0x2E3E4E : 0x3E6A46, border: 0xF6E7C8))]
            let s = SCNNode(geometry: sign)
            s.position = v(1.06, 1.72, 0)
            s.eulerAngles = v(0, .pi / 2, 0)
            n.addChildNode(s)
            n.add(box(0.08, 0.5, 1.6, 0.02), m(H.woodDark), at: v(1.0, 1.72, 0))
            return n
        }
    }
}

// MARK: - Food and guns (Quaternius' food and gun packs, CC0)

@MainActor
extension Props {
    /// A model from the files, its longest side `size` map units, resting on the ground and centred.
    static func model(_ name: String, size: Float, centred: Bool = true, metal: [String: UInt32] = [:]) -> SCNNode? {
        guard let model = RigModel.named(name) else { return nil }
        let key = "model-\(name)-\(size)-\(metal.keys.sorted().joined())"
        return proto(key, flatten: false) {
            let geometry: SCNGeometry
            if metal.isEmpty {
                geometry = model.geometry
            } else {
                geometry = model.geometry.copy() as! SCNGeometry
                geometry.materials = model.materialNames.enumerated().map { k, name in
                    if let hex = metal[name] { return RigModel.material([1, 1, 1, 1], rough: 0.25, metal: 1, tint: hex, emission: 0x2A1E00) }
                    return model.geometry.materials[k]
                }
            }
            let n = SCNNode(geometry: geometry)
            let s = size / max(0.01, model.file.extent)
            n.scale = SCNVector3(s, s, s)
            if centred, let b = model.file.header.bounds {
                n.position = SCNVector3(-(b[0] + b[3]) / 2 * s, -b[1] * s, -(b[2] + b[5]) / 2 * s)
            }
            n.castsShadow = true
            let holder = SCNNode()
            holder.addChildNode(n)
            return holder
        }
    }
}
