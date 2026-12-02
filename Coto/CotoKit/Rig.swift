import Foundation

/// A skinned 3D model or a set of animations in Coto's compact `.rig` format (made by `Coto/tools/rigconvert.py`
/// from Quaternius' CC0 glTF characters and animals). Plain Foundation: parsed and sampled here, drawn by SceneKit.
struct RigHeader: Decodable, Sendable {
    struct Joint: Decodable, Sendable {
        let name: String
        let parent: Int
        let t: [Float]?
        let r: [Float]?
        let s: [Float]?
    }
    struct Material: Decodable, Sendable {
        let name: String
        let color: [Float]
        let metal: Float
        let rough: Float
        let texture: String?
        /// Normal map (relief) and alpha cut-out (leaves, petals), for textured static models.
        let normal: String?
        let cutout: Bool?
    }
    struct Part: Decodable, Sendable {
        let material: Int
        let start: Int
        let count: Int
    }
    struct Track: Decodable, Sendable {
        let joint: Int
        let t: Int?
        let r: Int?
        let s: Int?
    }
    struct Clip: Decodable, Sendable {
        let name: String
        let frames: Int
        let duration: Float
        let tracks: [Track]
    }
    struct Attachment: Decodable, Sendable {
        let name: String
        let joint: Int
        let r: [Float]
        let world: [Float]
    }

    let kind: String
    let joints: [Joint]
    let skin: [Int]?
    let inverseBind: Int?
    let materials: [Material]?
    let parts: [Part]?
    let vertexCount: Int?
    let positions: Int?
    let normals: Int?
    let weights: Int?
    let colors: Int?
    let uvs: Int?
    let boneIndices: Int?
    let bounds: [Float]?
    let clips: [Clip]
    let attachments: [Attachment]?
    let floatCount: Int
    let shortCount: Int
    let intCount: Int
}

enum RigError: Error { case badMagic, truncated }

final class RigFile: @unchecked Sendable {
    let header: RigHeader
    let floats: [Float]
    let shorts: [UInt16]
    let ints: [UInt32]

    init(data: Data) throws {
        guard data.count > 12, data.prefix(4) == Data("CRIG".utf8) else { throw RigError.badMagic }
        func u32(_ at: Int) -> UInt32 {
            data.withUnsafeBytes { UInt32(littleEndian: $0.loadUnaligned(fromByteOffset: at, as: UInt32.self)) }
        }
        let jsonLength = Int(u32(8))
        guard data.count >= 12 + jsonLength else { throw RigError.truncated }
        header = try JSONDecoder().decode(RigHeader.self, from: data.subdata(in: 12..<(12 + jsonLength)))
        var offset = 12 + jsonLength
        offset += (4 - offset % 4) % 4
        let need = offset + header.floatCount * 4 + header.shortCount * 2 + (header.shortCount % 2) * 2 + header.intCount * 4
        guard data.count >= need else { throw RigError.truncated }
        let h = header
        floats = data.withUnsafeBytes { raw in
            (0..<h.floatCount).map { Float(bitPattern: UInt32(littleEndian: raw.loadUnaligned(fromByteOffset: offset + $0 * 4, as: UInt32.self))) }
        }
        offset += h.floatCount * 4
        shorts = data.withUnsafeBytes { raw in
            (0..<h.shortCount).map { UInt16(littleEndian: raw.loadUnaligned(fromByteOffset: offset + $0 * 2, as: UInt16.self)) }
        }
        offset += h.shortCount * 2 + (h.shortCount % 2) * 2
        ints = data.withUnsafeBytes { raw in
            (0..<h.intCount).map { UInt32(littleEndian: raw.loadUnaligned(fromByteOffset: offset + $0 * 4, as: UInt32.self)) }
        }
    }

    var height: Float {
        guard let b = header.bounds, b.count == 6 else { return 1 }
        return b[4] - min(0, b[1])
    }

    /// Longest side of the bounding box.
    var extent: Float {
        guard let b = header.bounds, b.count == 6 else { return 1 }
        return max(b[3] - b[0], b[4] - b[1], b[5] - b[2])
    }

    func clip(named name: String) -> RigHeader.Clip? { header.clips.first { $0.name == name } }
}

/// Local transforms of every joint: translation, rotation (x, y, z, w) and scale, packed.
struct Pose: Sendable {
    var t: [Float]
    var r: [Float]
    var s: [Float]

    init(rest joints: [RigHeader.Joint]) {
        t = joints.flatMap { $0.t ?? [0, 0, 0] }
        r = joints.flatMap { $0.r ?? [0, 0, 0, 1] }
        s = joints.flatMap { $0.s ?? [1, 1, 1] }
    }

    /// Blends towards another pose (w = 1 gives `other`). Rotations by normalised lerp the short way round.
    mutating func blend(towards other: Pose, _ w: Float) {
        guard w > 0 else { return }
        if w >= 1 { self = other; return }
        for i in t.indices { t[i] += (other.t[i] - t[i]) * w }
        for i in s.indices { s[i] += (other.s[i] - s[i]) * w }
        var j = 0
        while j < r.count {
            var dot: Float = 0
            for k in 0..<4 { dot += r[j + k] * other.r[j + k] }
            let sign: Float = dot < 0 ? -1 : 1
            var len: Float = 0
            for k in 0..<4 {
                let target: Float = other.r[j + k] * sign
                r[j + k] += (target - r[j + k]) * w
                len += r[j + k] * r[j + k]
            }
            let l: Float = max(1e-6, len.squareRoot())
            for k in 0..<4 { r[j + k] /= l }
            j += 4
        }
    }
}

/// Plays a model's clips (from its own file or a shared animation file matched by joint names), with cross-fades.
final class RigAnimator: @unchecked Sendable {
    struct Playing {
        let clip: Int
        var time: Float
        var speed: Float
        let loop: Bool
    }

    private let rest: Pose
    private let source: RigFile
    /// For each clip track, the joint of the model it moves (or -1).
    private let map: [Int]
    private(set) var current: Playing?
    private var previous: Playing?
    private var fade: Float = 1
    private var fadeLength: Float = 0.2
    private(set) var pose: Pose
    private var scratch: Pose

    init(model: RigFile, animations: RigFile? = nil) {
        rest = Pose(rest: model.header.joints)
        pose = rest
        scratch = rest
        let src = animations ?? model
        source = src
        var byName: [String: Int] = [:]
        for (i, j) in model.header.joints.enumerated() { byName[j.name] = i }
        map = src.header.joints.map { byName[$0.name] ?? -1 }
    }

    var clipNames: [String] { source.header.clips.map(\.name) }
    var currentName: String? { current.map { source.header.clips[$0.clip].name } }

    /// Time into the current clip, 0…1 (for one-shots).
    var progress: Float {
        guard let c = current else { return 1 }
        let d = max(0.001, source.header.clips[c.clip].duration)
        return min(1, c.time / d)
    }

    var finished: Bool { (current.map { !$0.loop } ?? false) && progress >= 1 }

    /// Starts a clip (the first name that exists). Does nothing if it is already playing.
    @discardableResult
    func play(_ names: String..., loop: Bool = true, fade length: Float = 0.2, speed: Float = 1, restart: Bool = false) -> Bool {
        guard let index = names.lazy.compactMap({ n in self.source.header.clips.firstIndex { $0.name == n } }).first else { return false }
        if let c = current, c.clip == index, !restart {
            current?.speed = speed
            return true
        }
        previous = current
        fade = previous == nil ? 1 : 0
        fadeLength = max(0.01, length)
        current = Playing(clip: index, time: 0, speed: speed, loop: loop)
        return true
    }

    func setSpeed(_ speed: Float) { current?.speed = speed }

    func update(_ dt: Float) {
        advance(&current, dt)
        advance(&previous, dt)
        fade = min(1, fade + dt / fadeLength)
        if fade >= 1 { previous = nil }
        pose = rest
        if let p = previous {
            sample(p, into: &pose)
            scratch = rest
            if let c = current { sample(c, into: &scratch) }
            pose.blend(towards: scratch, fade)
        } else if let c = current {
            sample(c, into: &pose)
        }
    }

    private func advance(_ p: inout Playing?, _ dt: Float) {
        guard var x = p else { return }
        let d = max(0.001, source.header.clips[x.clip].duration)
        x.time += dt * x.speed
        if x.loop { x.time = x.time.truncatingRemainder(dividingBy: d) } else { x.time = min(x.time, d) }
        p = x
    }

    private func sample(_ p: Playing, into out: inout Pose) {
        let clip = source.header.clips[p.clip]
        let f = source.floats
        let last = clip.frames - 1
        let pos = max(0, min(Float(last), p.time / max(0.001, clip.duration) * Float(last)))
        let a = min(last, Int(pos)), b = min(last, a + 1)
        let u = pos - Float(a)
        for track in clip.tracks {
            let j = map[track.joint]
            guard j >= 0 else { continue }
            if let o = track.t {
                for k in 0..<3 { out.t[j * 3 + k] = f[o + a * 3 + k] + (f[o + b * 3 + k] - f[o + a * 3 + k]) * u }
            }
            if let o = track.s {
                for k in 0..<3 { out.s[j * 3 + k] = f[o + a * 3 + k] + (f[o + b * 3 + k] - f[o + a * 3 + k]) * u }
            }
            if let o = track.r {
                let qa = o + a * 4, qb = o + b * 4
                let dot = f[qa] * f[qb] + f[qa + 1] * f[qb + 1] + f[qa + 2] * f[qb + 2] + f[qa + 3] * f[qb + 3]
                let sign: Float = dot < 0 ? -1 : 1
                var x = f[qa] + (f[qb] * sign - f[qa]) * u
                var y = f[qa + 1] + (f[qb + 1] * sign - f[qa + 1]) * u
                var z = f[qa + 2] + (f[qb + 2] * sign - f[qa + 2]) * u
                var w = f[qa + 3] + (f[qb + 3] * sign - f[qa + 3]) * u
                let l = max(1e-6, (x * x + y * y + z * z + w * w).squareRoot())
                x /= l; y /= l; z /= l; w /= l
                out.r[j * 4] = x; out.r[j * 4 + 1] = y; out.r[j * 4 + 2] = z; out.r[j * 4 + 3] = w
            }
        }
    }
}
