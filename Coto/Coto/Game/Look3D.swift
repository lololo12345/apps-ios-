import SceneKit
import UIKit

/// Materials, palettes and small generated images shared by the 3D world.
/// Everything is physically based: light, shadows and reflections behave like the real thing.
@MainActor
enum Look {
    // MARK: Palette

    enum Hex {
        static let bark: UInt32 = 0x5B3E26, barkDark: UInt32 = 0x3E2A19, barkLight: UInt32 = 0x7A5634
        static let wood: UInt32 = 0x8A5A32, woodLight: UInt32 = 0xB07A48, woodDark: UInt32 = 0x5E3C20, plank: UInt32 = 0x9C6B3E
        static let leaves: [UInt32] = [0x4F8A2E, 0x5E9A3C, 0x3F7426, 0x6FA84A, 0x46802C]
        static let pines: [UInt32] = [0x2F5E35, 0x3A6E3E, 0x264E2C]
        static let stone: UInt32 = 0x8E8C84, stoneDark: UInt32 = 0x6A6862, stoneLight: UInt32 = 0xB3B0A6, moss: UInt32 = 0x5E7F34
        static let roof: UInt32 = 0x8E4A32, roofDark: UInt32 = 0x6E3424, thatch: UInt32 = 0xB89A5A
        static let cloth: UInt32 = 0xB03A2E, linen: UInt32 = 0xE8DFC8, leather: UInt32 = 0x6B4528, leatherDark: UInt32 = 0x4A2F1A
        static let gold: UInt32 = 0xE8B53A, iron: UInt32 = 0x707579, berry: UInt32 = 0x3A47A8, cap: UInt32 = 0xC8402C
        static let soil: UInt32 = 0x5A3F28, glass: UInt32 = 0xFFC966
        static let meat: UInt32 = 0xB8443A, meatDark: UInt32 = 0x8A2A24, fat: UInt32 = 0xF2E2D2, bone: UInt32 = 0xF1E9DA
        static let money: UInt32 = 0x5FA85A, moneyDark: UInt32 = 0x3E7A3A, snow: UInt32 = 0xF2F6FA, ice: UInt32 = 0xBFE0F2
    }

    static let skins: [UInt32] = [0xF1D2B6, 0xE2B48C, 0xC68E64, 0x9A6844, 0x6B4630]
    static let hairColors: [UInt32] = [0x2A1E16, 0x5A3A22, 0x9C6B3A, 0xD8B46A, 0x8C3A1E]
    /// Jacket, trousers, vest and an accent (scarf, hat band) for every outfit.
    static let outfits: [(jacket: UInt32, trousers: UInt32, vest: UInt32, accent: UInt32)] = [
        (0x46603A, 0x4A3E30, 0x6B4A2C, 0xB8432E),
        (0x5B4636, 0x3E3A36, 0xF07A1E, 0x2E2A26),
        (0x5E6838, 0x4C4A32, 0x3F4A2A, 0x8A6A3A),
        (0xC9B48A, 0x6E5A40, 0x8A6A44, 0x3A5A7A),
        (0x5E4A7A, 0x3B3B44, 0x7A5A3A, 0xE0B04A),
        (0x5A6470, 0x2E3238, 0x3A4048, 0xC0392B),
    ]
    /// Customers wear everyday clothes: shirt, trousers.
    static let everyday: [(shirt: UInt32, trousers: UInt32)] = [
        (0xE8E2D4, 0x3A4A6A), (0x3A7AB0, 0x40382E), (0xC0503A, 0x2E3440), (0x6AA06A, 0x5A4A3A), (0xF2C14E, 0x3A3A44),
        (0x8A5AA8, 0x2A2A30), (0x2E2E34, 0x5A6A7A), (0xE07A9A, 0x3A4A6A), (0x4ABAB0, 0x40382E), (0xF4F4F0, 0x6A5A44),
    ]

    // MARK: Materials

    private static var materials: [String: SCNMaterial] = [:]

    /// A shared physically based material. Same arguments, same instance: SceneKit can batch it.
    static func material(_ hex: UInt32, roughness: CGFloat = 0.85, metalness: CGFloat = 0, emission: UInt32? = nil, alpha: CGFloat = 1) -> SCNMaterial {
        let key = "\(hex)-\(roughness)-\(metalness)-\(emission ?? 0)-\(alpha)"
        if let cached = materials[key] { return cached }
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = UIColor(hex: hex, alpha: alpha)
        // Wood, roofs, stone and straw get a hand-painted texture tinted with their colour.
        if alpha == 1, emission == nil, metalness < 0.3, let family = Self.family(hex), let image = tinted(family, hex) {
            m.diffuse.contents = image
            m.diffuse.wrapS = .repeat
            m.diffuse.wrapT = .repeat
            m.diffuse.mipFilter = .linear
        }
        m.roughness.contents = NSNumber(value: Double(roughness))
        m.metalness.contents = NSNumber(value: Double(metalness))
        if let emission {
            m.emission.contents = UIColor(hex: emission)
        }
        if alpha < 1 {
            m.blendMode = .alpha
            m.transparencyMode = .dualLayer
        }
        materials[key] = m
        return m
    }

    /// Which painted texture a colour of the palette wears.
    private static func family(_ hex: UInt32) -> String? {
        switch hex {
        case Hex.wood, Hex.woodLight, Hex.woodDark, Hex.plank: "T_Planks"
        case Hex.roof, Hex.roofDark: "T_Roof"
        case Hex.stone, Hex.stoneDark, Hex.stoneLight: "T_Stone"
        case Hex.thatch: "T_Thatch"
        default: nil
        }
    }

    private static var textures: [String: UIImage] = [:]

    /// A texture painted by `tools/paint_textures.py` (tileable, 512 px).
    static func texture(_ name: String) -> UIImage? {
        if let t = textures[name] { return t }
        guard let url = Bundle.main.url(forResource: name, withExtension: "jpg") ?? Bundle.main.url(forResource: name, withExtension: "jpg", subdirectory: "Textures")
                ?? Bundle.main.url(forResource: name, withExtension: "jpg", subdirectory: "Models"),
              let image = UIImage(contentsOfFile: url.path) else { return nil }
        textures[name] = image
        return image
    }

    /// A neutral painted texture multiplied by a colour (the colour stays what the palette says, the strokes add detail).
    static func tinted(_ name: String, _ hex: UInt32) -> UIImage? {
        let key = "\(name)-\(hex)"
        if let t = textures[key] { return t }
        guard let base = texture(name) else { return nil }
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let size = base.size
        // The strokes darken a little on average: lift the colour so the tone stays the same.
        let c = UIColor(hex: hex)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        c.getRed(&r, green: &g, blue: &b, alpha: &a)
        let lift = UIColor(red: min(1, r * 1.12), green: min(1, g * 1.12), blue: min(1, b * 1.12), alpha: 1)
        let image = UIGraphicsImageRenderer(size: size, format: format).image { ctx in
            lift.setFill()
            ctx.fill(CGRect(origin: .zero, size: size))
            base.draw(in: CGRect(origin: .zero, size: size), blendMode: .multiply, alpha: 1)
        }
        textures[key] = image
        return image
    }

    /// A tiled colour texture for large flat surfaces (paving, asphalt). `tile` is the size in map units of one repeat.
    static func tiled(_ name: String, normal: String? = nil, width: Float, depth: Float, tile: Float, roughness: CGFloat = 0.9) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = texture(name) ?? UIColor.gray
        m.diffuse.wrapS = .repeat
        m.diffuse.wrapT = .repeat
        m.diffuse.mipFilter = .linear
        m.diffuse.maxAnisotropy = 8
        m.diffuse.contentsTransform = SCNMatrix4MakeScale(width / tile, depth / tile, 1)
        if let normal, let map = texture(normal) {
            m.normal.contents = map
            m.normal.wrapS = .repeat
            m.normal.wrapT = .repeat
            m.normal.mipFilter = .linear
            m.normal.contentsTransform = m.diffuse.contentsTransform
        }
        m.roughness.contents = NSNumber(value: Double(roughness))
        return m
    }

    /// A soft dark disc under a character or an animal, so they sit on the ground even without shadows.
    static func contactShadow(radius: Float) -> SCNNode {
        let plane = SCNPlane(width: CGFloat(radius * 2), height: CGFloat(radius * 2))
        let m = SCNMaterial()
        m.lightingModel = .constant
        m.diffuse.contents = blob()
        m.blendMode = .alpha
        m.writesToDepthBuffer = false
        plane.materials = [m]
        let n = SCNNode(geometry: plane)
        n.eulerAngles.x = -.pi / 2
        n.position = SCNVector3(0, 0.02, 0)
        n.castsShadow = false
        n.renderingOrder = -1
        n.name = "contactShadow"
        return n
    }

    private static func blob() -> UIImage {
        image("blob", size: CGSize(width: 64, height: 64)) { cg, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let colors = [UIColor(white: 0, alpha: 0.42).cgColor, UIColor(white: 0, alpha: 0.25).cgColor, UIColor(white: 0, alpha: 0).cgColor] as CFArray
            let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.5, 1])!
            cg.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: size.width / 2, options: [])
        }
    }

    /// Warm light on the edges facing away from the camera: characters and animals pop out of the ground,
    /// like in the best mobile games.
    static let rimLight = """
    float rimTerm = 1.0 - saturate(dot(_surface.normal, _surface.view));
    _output.color.rgb += float3(1.0, 0.9, 0.7) * (pow(rimTerm, 3.0) * 0.32);
    """

    /// Darkens what faces down and brightens what faces the sky (soft fake occlusion for flat colours).
    static let skyGradient = """
    float3 skyNormal = normalize((scn_frame.inverseViewTransform * float4(_surface.normal, 0.0)).xyz);
    _surface.diffuse.rgb *= mix(0.68, 1.08, saturate(skyNormal.y * 0.5 + 0.5));
    """

    /// Windows glow at night: one material for all, its emission turned up after sunset.
    static let window: SCNMaterial = {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = UIColor(hex: 0x3A2A18)
        m.emission.contents = UIColor(hex: Hex.glass)
        m.emission.intensity = 0.15
        m.roughness.contents = NSNumber(value: 0.3)
        return m
    }()

    /// Terrain: white diffuse so the vertex colours show as they are.
    static let ground: SCNMaterial = {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        // Painted grass strokes, multiplied by the vertex colours of each zone.
        m.diffuse.contents = texture("T_Grass") ?? UIColor.white
        m.diffuse.wrapS = .repeat
        m.diffuse.wrapT = .repeat
        m.diffuse.mipFilter = .linear
        m.diffuse.maxAnisotropy = 8
        m.roughness.contents = NSNumber(value: 0.95)
        m.metalness.contents = NSNumber(value: 0)
        return m
    }()

    static let snowGround: SCNMaterial = {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = texture("T_Snow") ?? UIColor.white
        m.diffuse.wrapS = .repeat
        m.diffuse.wrapT = .repeat
        m.diffuse.mipFilter = .linear
        m.roughness.contents = NSNumber(value: 0.75)
        m.metalness.contents = NSNumber(value: 0)
        return m
    }()

    static let water: SCNMaterial = {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        m.diffuse.contents = UIColor(hex: 0x2A93B8, alpha: 0.8)
        m.roughness.contents = NSNumber(value: 0.12)
        m.metalness.contents = NSNumber(value: 0.15)
        m.normal.contents = waterNormals()
        m.normal.wrapS = .repeat
        m.normal.wrapT = .repeat
        m.normal.intensity = 0.55
        m.normal.contentsTransform = SCNMatrix4MakeScale(18, 11, 1)
        m.blendMode = .alpha
        m.transparencyMode = .dualLayer
        m.writesToDepthBuffer = true
        return m
    }()

    // MARK: Images

    private static var images: [String: UIImage] = [:]

    static func image(_ key: String, size: CGSize, scale: CGFloat = 1, draw: (CGContext, CGSize) -> Void) -> UIImage {
        if let cached = images[key] { return cached }
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: size, format: format).image { draw($0.cgContext, size) }
        images[key] = image
        return image
    }

    /// Soft round sprite for particles.
    static func softDot() -> UIImage {
        image("softDot", size: CGSize(width: 64, height: 64)) { cg, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let colors = [UIColor.white.cgColor, UIColor(white: 1, alpha: 0.5).cgColor, UIColor(white: 1, alpha: 0).cgColor] as CFArray
            let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.35, 1])!
            cg.drawRadialGradient(g, startCenter: c, startRadius: 0, endCenter: c, endRadius: size.width / 2, options: [])
        }
    }

    static func leafSprite() -> UIImage {
        image("leafSprite", size: CGSize(width: 32, height: 32)) { cg, _ in
            let leaf = CGMutablePath()
            leaf.move(to: CGPoint(x: 4, y: 16))
            leaf.addQuadCurve(to: CGPoint(x: 28, y: 16), control: CGPoint(x: 16, y: 2))
            leaf.addQuadCurve(to: CGPoint(x: 4, y: 16), control: CGPoint(x: 16, y: 30))
            cg.addPath(leaf)
            cg.setFillColor(UIColor.white.cgColor)
            cg.fillPath()
        }
    }

    /// Tileable ripple normals for the river.
    static func waterNormals() -> UIImage {
        image("waterNormals", size: CGSize(width: 128, height: 128)) { cg, size in
            let w = Int(size.width), h = Int(size.height)
            var pixels = [UInt8](repeating: 0, count: w * h * 4)
            for y in 0..<h {
                for x in 0..<w {
                    let fx = Double(x) / Double(w) * 2 * .pi, fy = Double(y) / Double(h) * 2 * .pi
                    let dx = 0.5 * cos(fx * 2 + sin(fy * 3)) + 0.3 * cos(fx * 5 + fy * 2)
                    let dy = 0.5 * cos(fy * 3 + sin(fx * 2)) + 0.3 * sin(fy * 4 - fx * 3)
                    let i = (y * w + x) * 4
                    pixels[i] = UInt8(max(0, min(255, 128 + dx * 60)))
                    pixels[i + 1] = UInt8(max(0, min(255, 128 + dy * 60)))
                    pixels[i + 2] = 230
                    pixels[i + 3] = 255
                }
            }
            let provider = CGDataProvider(data: Data(pixels) as CFData)!
            if let img = CGImage(width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
                                 space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                                 provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent) {
                cg.draw(img, in: CGRect(origin: .zero, size: size))
            }
        }
    }

    /// Sky for reflections and the horizon: blue above, hazy near the ground.
    static func sky(night: Bool) -> UIImage {
        image("sky-\(night)", size: CGSize(width: 16, height: 256)) { cg, size in
            let top = night ? UIColor(hex: 0x0B1230) : UIColor(hex: 0x6FA8DC)
            let mid = night ? UIColor(hex: 0x1C2650) : UIColor(hex: 0xBFDCEB)
            let low = night ? UIColor(hex: 0x2A3050) : UIColor(hex: 0xE8EBDD)
            let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [top.cgColor, mid.cgColor, low.cgColor] as CFArray, locations: [0, 0.55, 1])!
            cg.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
        }
    }
}

// MARK: - Small helpers

extension UIColor {
    convenience init(hex: UInt32, alpha: CGFloat = 1) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255, blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
    }
}

extension SplitMix {
    mutating func r(_ a: Double, _ b: Double) -> Double { a + (b - a) * unit() }
    mutating func f(_ a: Float, _ b: Float) -> Float { a + (b - a) * Float(unit()) }
    mutating func chance(_ p: Double) -> Bool { unit() < p }
    mutating func pick<T>(_ items: [T]) -> T { items[Int(next() % UInt64(items.count))] }
}

extension SCNVector3 {
    static func + (a: SCNVector3, b: SCNVector3) -> SCNVector3 { SCNVector3(a.x + b.x, a.y + b.y, a.z + b.z) }
    static func - (a: SCNVector3, b: SCNVector3) -> SCNVector3 { SCNVector3(a.x - b.x, a.y - b.y, a.z - b.z) }
    static func * (a: SCNVector3, s: Float) -> SCNVector3 { SCNVector3(a.x * s, a.y * s, a.z * s) }
}

extension SCNNode {
    /// Adds a child built from a geometry and returns it, for compact model building.
    @discardableResult
    func add(_ geometry: SCNGeometry, _ material: SCNMaterial, at position: SCNVector3 = SCNVector3Zero,
             euler: SCNVector3 = SCNVector3Zero, scale: SCNVector3 = SCNVector3(1, 1, 1)) -> SCNNode {
        geometry.materials = [material]
        let node = SCNNode(geometry: geometry)
        node.position = position
        node.eulerAngles = euler
        node.scale = scale
        addChildNode(node)
        return node
    }

    @discardableResult
    func pivot(at position: SCNVector3) -> SCNNode {
        let node = SCNNode()
        node.position = position
        addChildNode(node)
        return node
    }
}
