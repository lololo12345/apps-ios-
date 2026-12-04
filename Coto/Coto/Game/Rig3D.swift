import SceneKit
import simd
import UIKit

/// A `.rig` model ready for SceneKit: its skinned geometry is built once and shared by every instance.
@MainActor
final class RigModel {
    let file: RigFile
    let geometry: SCNGeometry
    let materialNames: [String]
    private static var cache: [String: RigModel] = [:]
    private static var animations: [String: RigFile] = [:]

    static func named(_ name: String) -> RigModel? {
        if let m = cache[name] { return m }
        guard let url = Bundle.main.url(forResource: name, withExtension: "rig") ?? Bundle.main.url(forResource: name, withExtension: "rig", subdirectory: "Models"),
              let data = try? Data(contentsOf: url), let file = try? RigFile(data: data) else { return nil }
        let model = RigModel(file: file)
        cache[name] = model
        return model
    }

    static func animations(_ name: String) -> RigFile? {
        if let a = animations[name] { return a }
        guard let url = Bundle.main.url(forResource: name, withExtension: "anim") ?? Bundle.main.url(forResource: name, withExtension: "anim", subdirectory: "Models"),
              let data = try? Data(contentsOf: url), let file = try? RigFile(data: data) else { return nil }
        animations[name] = file
        return file
    }

    private init(file: RigFile) {
        self.file = file
        let h = file.header
        let n = h.vertexCount ?? 0
        let f = file.floats
        func floatData(_ offset: Int?, _ count: Int) -> Data {
            guard let offset else { return Data() }
            return f[offset..<(offset + count)].withUnsafeBufferPointer { Data(buffer: $0) }
        }
        let positions = SCNGeometrySource(data: floatData(h.positions, n * 3), semantic: .vertex, vectorCount: n, usesFloatComponents: true,
                                          componentsPerVector: 3, bytesPerComponent: 4, dataOffset: 0, dataStride: 12)
        let normals = SCNGeometrySource(data: floatData(h.normals, n * 3), semantic: .normal, vectorCount: n, usesFloatComponents: true,
                                        componentsPerVector: 3, bytesPerComponent: 4, dataOffset: 0, dataStride: 12)
        var sources = [positions, normals]
        if let uv = h.uvs {
            sources.append(SCNGeometrySource(data: floatData(uv, n * 2), semantic: .texcoord, vectorCount: n, usesFloatComponents: true,
                                             componentsPerVector: 2, bytesPerComponent: 4, dataOffset: 0, dataStride: 8))
        }
        if let c = h.colors, c >= 0 {
            sources.append(SCNGeometrySource(data: floatData(c, n * 4), semantic: .color, vectorCount: n, usesFloatComponents: true,
                                             componentsPerVector: 4, bytesPerComponent: 4, dataOffset: 0, dataStride: 16))
        }
        var elements: [SCNGeometryElement] = []
        var materials: [SCNMaterial] = []
        var names: [String] = []
        let small = n < 65_535
        for part in h.parts ?? [] {
            let slice = file.ints[part.start..<(part.start + part.count)]
            let element: SCNGeometryElement
            if small {
                let shorts = slice.map { UInt16($0) }
                element = SCNGeometryElement(data: shorts.withUnsafeBufferPointer { Data(buffer: $0) }, primitiveType: .triangles,
                                             primitiveCount: part.count / 3, bytesPerIndex: 2)
            } else {
                element = SCNGeometryElement(data: Array(slice).withUnsafeBufferPointer { Data(buffer: $0) }, primitiveType: .triangles,
                                             primitiveCount: part.count / 3, bytesPerIndex: 4)
            }
            elements.append(element)
            let info = h.materials?[part.material]
            names.append(info?.name ?? "")
            if info?.name.contains("WindowGlass") == true {
                materials.append(Look.window)
            } else if let texture = info?.texture {
                materials.append(Self.textured(texture, normal: info?.normal, cutout: info?.cutout ?? false))
            } else {
                materials.append(Self.material(info?.color ?? [1, 1, 1, 1], rough: info?.rough ?? 0.8, metal: info?.metal ?? 0))
            }
        }
        let g = SCNGeometry(sources: sources, elements: elements)
        g.materials = materials
        geometry = g
        materialNames = names
    }

    private static var textures: [String: SCNMaterial] = [:]

    static func image(_ file: String) -> UIImage? {
        let name = (file as NSString).deletingPathExtension, ext = (file as NSString).pathExtension
        guard let url = Bundle.main.url(forResource: name, withExtension: ext) ?? Bundle.main.url(forResource: name, withExtension: ext, subdirectory: "Models")
        else { return nil }
        return UIImage(contentsOfFile: url.path)
    }

    /// A textured material: colour map, optional normal map (relief) and alpha cut-out for leaves and petals
    /// (no blending, so no sorting problems).
    static func textured(_ file: String, normal: String? = nil, cutout: Bool = false) -> SCNMaterial {
        let key = "\(file)|\(normal ?? "")|\(cutout)"
        if let m = textures[key] { return m }
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        if let image = image(file) {
            m.diffuse.contents = image
        } else {
            m.diffuse.contents = UIColor(hex: file.contains("Leaves") ? 0x4F8A2E : 0x5B3E26)
        }
        m.diffuse.wrapS = .repeat
        m.diffuse.wrapT = .repeat
        m.diffuse.mipFilter = .linear
        m.diffuse.maxAnisotropy = 4
        if let normal, let map = image(normal) {
            m.normal.contents = map
            m.normal.wrapS = .repeat
            m.normal.wrapT = .repeat
            m.normal.mipFilter = .linear
            m.normal.intensity = 0.9
        }
        m.roughness.contents = NSNumber(value: 0.85)
        if file.hasPrefix("C_") {
            // People: skin, cloth and hair keep the warm rim light of the characters.
            m.shaderModifiers = [.fragment: Look.rimLight]
            m.roughness.contents = NSNumber(value: 0.7)
        }
        let leafy = cutout || file.contains("Leaves") || file.contains("Leaf_")
        if leafy {
            m.isDoubleSided = true
            m.blendMode = .replace
            m.shaderModifiers = [.fragment: "if (_output.color.a < 0.45) { discard_fragment(); }"]
        } else if file.contains("Grass") {
            m.isDoubleSided = true
        }
        textures[key] = m
        return m
    }

    /// A model without bones (trees, rocks): its geometry, ready to share.
    static func plant(_ name: String) -> SCNGeometry? { RigModel.named(name)?.geometry }

    /// glTF colours are linear; SceneKit expects sRGB colours.
    static func material(_ linear: [Float], rough: Float, metal: Float, tint: UInt32? = nil, emission: UInt32? = nil) -> SCNMaterial {
        let m = SCNMaterial()
        m.lightingModel = .physicallyBased
        if let tint {
            m.diffuse.contents = UIColor(hex: tint)
        } else {
            func g(_ c: Float) -> CGFloat { CGFloat(pow(max(0, c), 1 / 2.2)) }
            m.diffuse.contents = UIColor(red: g(linear[0]), green: g(linear[1]), blue: g(linear[2]), alpha: 1)
        }
        m.roughness.contents = NSNumber(value: Double(max(0.55, rough)))
        m.metalness.contents = NSNumber(value: Double(metal))
        if let emission { m.emission.contents = UIColor(hex: emission) }
        // Flat-coloured models (the animals): lighter on the back, darker underneath, like fur lit from the sky.
        m.shaderModifiers = [.surface: Look.skyGradient, .fragment: Look.rimLight]
        return m
    }

    /// Skinning data shared by all the instances of this model.
    lazy var skinData: (weights: SCNGeometrySource, indices: SCNGeometrySource, inverse: [NSValue]) = {
        let h = file.header
        let f = file.floats
        let ibmOffset = h.inverseBind ?? 0
        let inverse: [NSValue] = (h.skin ?? []).indices.map { k in
            let o = ibmOffset + k * 16
            let c0 = SIMD4<Float>(f[o], f[o + 1], f[o + 2], f[o + 3])
            let c1 = SIMD4<Float>(f[o + 4], f[o + 5], f[o + 6], f[o + 7])
            let c2 = SIMD4<Float>(f[o + 8], f[o + 9], f[o + 10], f[o + 11])
            let c3 = SIMD4<Float>(f[o + 12], f[o + 13], f[o + 14], f[o + 15])
            return NSValue(scnMatrix4: SCNMatrix4(simd_float4x4(columns: (c0, c1, c2, c3))))
        }
        let n = h.vertexCount ?? 0
        let w = h.weights ?? 0
        let weights = f[w..<(w + n * 4)].withUnsafeBufferPointer { Data(buffer: $0) }
        let bi = h.boneIndices ?? 0
        let indices = file.shorts[bi..<(bi + n * 4)].withUnsafeBufferPointer { Data(buffer: $0) }
        return (SCNGeometrySource(data: weights, semantic: .boneWeights, vectorCount: n, usesFloatComponents: true,
                                  componentsPerVector: 4, bytesPerComponent: 4, dataOffset: 0, dataStride: 16),
                SCNGeometrySource(data: indices, semantic: .boneIndices, vectorCount: n, usesFloatComponents: false,
                                  componentsPerVector: 4, bytesPerComponent: 2, dataOffset: 0, dataStride: 8),
                inverse)
    }()

    func index(ofMaterial name: String) -> [Int] {
        materialNames.indices.filter { materialNames[$0] == name }
    }
}

/// One animated copy of a model: its own bones, skinner and animator.
@MainActor
final class RigInstance {
    let model: RigModel
    /// Put this in the scene; it holds the skeleton and the skinned mesh.
    let node = SCNNode()
    let animator: RigAnimator
    private(set) var joints: [SCNNode] = []
    let mesh: SCNNode
    private var skipped: Float = 0
    /// Far away: the skeleton is posed every few frames only.
    var lowDetail = LaunchOptions.isUITesting
    /// Out of the camera's view: not posed at all (it catches up the moment it comes back into view).
    var offscreen = false
    private var frame = 0

    init(model: RigModel, animations: RigFile? = nil, tints: [String: UInt32] = [:], metal: [String: (UInt32, CGFloat)] = [:], emission: [String: UInt32] = [:]) {
        self.model = model
        let h = model.file.header
        animator = RigAnimator(model: model.file, animations: animations)
        for (i, j) in h.joints.enumerated() {
            let b = SCNNode()
            b.name = j.name
            if let t = j.t { b.simdPosition = SIMD3(t[0], t[1], t[2]) }
            if let r = j.r { b.simdOrientation = simd_quatf(ix: r[0], iy: r[1], iz: r[2], r: r[3]) }
            if let s = j.s { b.simdScale = SIMD3(s[0], s[1], s[2]) }
            if j.parent >= 0 && j.parent < i { joints[j.parent].addChildNode(b) } else { node.addChildNode(b) }
            joints.append(b)
        }
        let geometry = model.geometry.copy() as! SCNGeometry
        var materials = model.geometry.materials
        if !tints.isEmpty || !metal.isEmpty || !emission.isEmpty {
            materials = model.materialNames.enumerated().map { k, name in
                let base = model.geometry.materials[k]
                if let shiny = metal[name] {
                    return RigModel.material([1, 1, 1, 1], rough: 0.3, metal: Float(shiny.1), tint: shiny.0, emission: emission[name])
                }
                if let hex = tints[name] {
                    // Textured: keep the painting and multiply it by the colour. Plain: the colour itself.
                    if base.diffuse.contents is UIImage {
                        let mat = base.copy() as! SCNMaterial
                        mat.multiply.contents = UIColor(hex: hex)
                        return mat
                    }
                    return RigModel.material([1, 1, 1, 1], rough: 0.8, metal: 0, tint: hex, emission: emission[name])
                }
                if let e = emission[name] {
                    let mat = base.copy() as! SCNMaterial
                    mat.emission.contents = UIColor(hex: e)
                    return mat
                }
                return base
            }
        }
        geometry.materials = materials
        mesh = SCNNode(geometry: geometry)
        mesh.castsShadow = true
        let skin = h.skin ?? []
        let bones = skin.map { joints[$0] }
        // Weights, bone indices and inverse binds are the model's: built once and shared by every copy (no copying,
        // no new GPU buffers when someone appears).
        let shared = model.skinData
        let skinner = SCNSkinner(baseGeometry: geometry, bones: bones, boneInverseBindTransforms: shared.inverse,
                                 boneWeights: shared.weights, boneIndices: shared.indices)
        skinner.skeleton = joints.first
        mesh.skinner = skinner
        node.addChildNode(mesh)
        node.castsShadow = true
    }

    /// A node that follows a joint, turned so that its axes match the model's axes in the pose the attachment was made for.
    func attachment(_ name: String) -> SCNNode? {
        guard let a = model.file.header.attachments?.first(where: { $0.name == name }), joints.indices.contains(a.joint) else { return nil }
        let n = SCNNode()
        n.simdOrientation = simd_quatf(ix: a.r[0], iy: a.r[1], iz: a.r[2], r: a.r[3])
        joints[a.joint].addChildNode(n)
        return n
    }

    /// Height of an attachment's joint in the rest pose (model units).
    func attachmentHeight(_ name: String) -> Float {
        model.file.header.attachments?.first { $0.name == name }?.world[1] ?? 0
    }

    func update(_ dt: Double) {
        frame += 1
        skipped += Float(dt)
        if offscreen { return }
        // Near: posed at 60 Hz (smooth to the eye, half the work at 120 Hz). Far: every fourth frame.
        if (lowDetail || LaunchOptions.isUITesting) && frame % 4 != 0 { return }
        if !lowDetail && frame % 2 != 0 && skipped < 1.0 / 100 { return }
        animator.update(skipped)
        skipped = 0
        let p = animator.pose
        // One matrix per bone (translation · rotation · scale) instead of three separate writes: a third of the
        // SceneKit bookkeeping for every animated character.
        for (i, b) in joints.enumerated() {
            let q = simd_quatf(ix: p.r[i * 4], iy: p.r[i * 4 + 1], iz: p.r[i * 4 + 2], r: p.r[i * 4 + 3])
            var m = simd_float4x4(q)
            m.columns.0 *= p.s[i * 3]
            m.columns.1 *= p.s[i * 3 + 1]
            m.columns.2 *= p.s[i * 3 + 2]
            m.columns.3 = SIMD4(p.t[i * 3], p.t[i * 3 + 1], p.t[i * 3 + 2], 1)
            b.simdTransform = m
        }
    }
}
