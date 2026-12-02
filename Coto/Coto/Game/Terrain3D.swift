import SceneKit
import simd
import UIKit

/// The ground of the whole map as one smooth, vertex-coloured mesh: a paved town square, then meadow,
/// forest, river, savanna, mountain and snow going north, with hills closing the sides.
///
/// Map coordinates: x grows east, y grows north. SceneKit: x = map x, z = −map y, y is up.
@MainActor
enum Ground {
    static let margin = 9.0
    static let resolution = 3.0
    static let waterLevel: Float = -0.22
    private static var grid: [Double] = []
    private static var gridCols = 0
    private static var gridRows = 0
    private static let minX = -Map.halfWidth - margin, minY = -margin

    static func sampledHeight(_ p: MapPoint) -> Double {
        guard !grid.isEmpty else { return height(p) }
        let fx = (p.x - minX) * resolution, fy = (p.y - minY) * resolution
        let i = min(max(Int(fx.rounded(.down)), 0), gridCols - 2), j = min(max(Int(fy.rounded(.down)), 0), gridRows - 2)
        let tx = min(max(fx - Double(i), 0), 1), ty = min(max(fy - Double(j), 0), 1)
        let a = grid[j * gridCols + i], b = grid[j * gridCols + i + 1]
        let c = grid[(j + 1) * gridCols + i], d = grid[(j + 1) * gridCols + i + 1]
        return (a + (b - a) * tx) + ((c + (d - c) * tx) - (a + (b - a) * tx)) * ty
    }

    static func smooth(_ edge0: Double, _ edge1: Double, _ x: Double) -> Double {
        let t = max(0, min(1, (x - edge0) / (edge1 - edge0)))
        return t * t * (3 - 2 * t)
    }

    /// 0…1 weight of each zone at a point (soft borders over a couple of units).
    static func zoneWeight(_ zone: Zone, _ y: Double) -> Double {
        let soft = 1.2
        return smooth(zone.south - soft, zone.south + soft, y) * (zone == .snow ? 1 : 1 - smooth(zone.north - soft, zone.north + soft, y))
    }

    static func riverDistance(_ p: MapPoint) -> Double { abs(p.y - Map.riverY(x: p.x)) }

    /// Ground height at a map point.
    static func height(_ p: MapPoint) -> Double {
        let n = Noise.fbm(p.x * 0.33, p.y * 0.33)
        var h = 0.06 * n + 0.1 * Noise.fbm(p.x * 0.1 + 7, p.y * 0.1 - 3)
        // Rolling mountain and snow fields.
        let high = zoneWeight(.mountain, p.y) + zoneWeight(.snow, p.y) * 0.7
        h += high * (0.35 * Noise.fbm(p.x * 0.18, p.y * 0.18 + 11) + 0.25)
        // Hills beyond the sides and the north, a gentle slope beyond the south road.
        let side = max(0, abs(p.x) - (Map.halfWidth - 0.6))
        if side > 0 { h += side * (0.55 + high * 0.6) + side * 0.4 * Noise.fbm(p.x * 0.3, p.y * 0.3) }
        let north = max(0, p.y - Map.northEdge + 0.5)
        if north > 0 { h += north * 0.8 }
        if p.y < 0 { h += -p.y * 0.12 }
        // The town is flat.
        let town = 1 - smooth(Map.zoneStart - 1.5, Map.zoneStart + 0.5, p.y)
        h += (0.0 - h) * town * (1 - smooth(Map.halfWidth - 1.2, Map.halfWidth, abs(p.x)))
        // The river: banks slope down to the bed.
        if zoneWeight(.river, p.y) > 0.01 {
            let d = riverDistance(p)
            if d < 2.4 { h += (-0.05 - h) * smooth(2.4, 1.2, d) }
            if d < 1.25 { h = -0.06 - 0.7 * pow((1.25 - d) / 1.25, 1.1) }
        }
        // The gate path stays walkable and smooth.
        h *= 1 - 0.5 * (1 - smooth(0.8, 1.8, abs(p.x)))
        return h
    }

    private static func mix(_ a: SIMD3<Double>, _ b: SIMD3<Double>, _ t: Double) -> SIMD3<Double> { a + (b - a) * max(0, min(1, t)) }

    /// Ground colour of a zone at a point.
    private static func tone(_ zone: Zone, _ p: MapPoint, n: Double, big: Double) -> SIMD3<Double> {
        switch zone {
        case .meadow:
            let c = mix(SIMD3(0.38, 0.60, 0.22), SIMD3(0.52, 0.70, 0.28), 0.5 + n * 0.9)
            return mix(c, SIMD3(0.66, 0.70, 0.32), max(0, big - 0.2) * 1.2)
        case .forest: return mix(SIMD3(0.20, 0.36, 0.15), SIMD3(0.31, 0.47, 0.20), 0.5 + n * 0.9)
        case .river: return mix(SIMD3(0.33, 0.56, 0.26), SIMD3(0.44, 0.64, 0.30), 0.5 + n * 0.9)
        case .savanna: return mix(SIMD3(0.74, 0.62, 0.32), SIMD3(0.83, 0.71, 0.40), 0.5 + n * 0.9 + big * 0.4)
        case .mountain: return mix(SIMD3(0.40, 0.48, 0.30), SIMD3(0.50, 0.50, 0.42), 0.5 + n * 0.9 + big)
        case .snow: return mix(SIMD3(0.86, 0.90, 0.95), SIMD3(0.97, 0.98, 1.0), 0.5 + n * 0.9)
        }
    }

    static func color(_ p: MapPoint, height h: Double, slope: Double) -> SIMD3<Double> {
        let n = Noise.fbm(p.x * 0.9, p.y * 0.9)
        let big = Noise.fbm(p.x * 0.17 + 30, p.y * 0.17)
        var c = SIMD3<Double>(0, 0, 0)
        var total = 0.0
        for zone in Zone.allCases {
            let w = zoneWeight(zone, p.y)
            guard w > 0.001 else { continue }
            c += tone(zone, p, n: n, big: big) * w
            total += w
        }
        let grass = tone(.meadow, p, n: n, big: big)
        c = total > 0 ? c / total : grass
        if total < 1 { c = mix(grass, c, total) }
        // Rock on steep slopes (snow keeps a little white).
        c = mix(c, mix(SIMD3(0.46, 0.44, 0.40), SIMD3(0.56, 0.54, 0.50), 0.5 + n), smooth(0.4, 1.0, slope))
        // Town: paving stones, the road and the sidewalk.
        if p.y < Map.zoneStart + 0.5 {
            let town = 1 - smooth(Map.zoneStart - 1.2, Map.zoneStart + 0.2, p.y)
            let inside = 1 - smooth(Map.halfWidth - 0.8, Map.halfWidth + 0.2, abs(p.x))
            let cobble = Noise.value(p.x * 4.2, p.y * 4.2)
            var paving = mix(SIMD3(0.66, 0.60, 0.52), SIMD3(0.76, 0.70, 0.60), 0.5 + cobble * 0.6)
            // Joints between slabs.
            let gx = abs(p.x * 1.6 - (p.x * 1.6).rounded()), gy = abs(p.y * 1.6 - (p.y * 1.6).rounded())
            if min(gx, gy) < 0.06 { paving *= 0.86 }
            let road = 1 - smooth(1.05, 1.25, abs(p.y - Map.roadY))
            var asphalt = mix(SIMD3(0.24, 0.24, 0.26), SIMD3(0.30, 0.30, 0.32), 0.5 + n)
            if abs(p.y - Map.roadY) < 0.05 && Int((p.x + 30).rounded(.down)) % 2 == 0 { asphalt = SIMD3(0.92, 0.86, 0.62) }
            let curb = 1 - smooth(1.25, 1.32, abs(p.y - Map.roadY))
            var town3 = mix(paving, SIMD3(0.78, 0.78, 0.76), curb)
            town3 = mix(town3, asphalt, road)
            c = mix(c, town3, town * inside)
        }
        // Path to the gates: trodden earth along x = 0.
        if p.y > Map.zoneStart - 0.5 {
            let path = 1 - smooth(0.55, 0.95, abs(p.x + 0.25 * sin(p.y * 0.4)))
            let earth = zoneWeight(.snow, p.y) > 0.5 ? SIMD3(0.80, 0.82, 0.86) : mix(SIMD3(0.52, 0.40, 0.27), SIMD3(0.62, 0.49, 0.34), 0.5 + n)
            c = mix(c, earth, path * 0.85)
        }
        // River banks and bed.
        if zoneWeight(.river, p.y) > 0.01 {
            let d = riverDistance(p)
            c = mix(c, mix(SIMD3(0.80, 0.72, 0.52), SIMD3(0.86, 0.78, 0.58), 0.5 + n), smooth(2.1, 1.55, d))
            c = mix(c, SIMD3(0.50, 0.44, 0.32), smooth(1.3, 1.05, d))
            c = mix(c, SIMD3(0.20, 0.30, 0.26), smooth(1.0, 0.55, d))
        }
        _ = h
        return c
    }

    // MARK: Mesh

    static func build() -> SCNNode {
        let node = SCNNode()
        node.name = "terrain"
        let width = Map.halfWidth * 2 + margin * 2, depth = Map.northEdge + margin * 2
        let cols = Int(width * resolution) + 1, rows = Int(depth * resolution) + 1
        let step = 1.0 / resolution
        var heights = [Double](repeating: 0, count: cols * rows)
        func point(_ i: Int, _ j: Int) -> MapPoint { MapPoint(minX + Double(i) * step, minY + Double(j) * step) }
        for j in 0..<rows { for i in 0..<cols { heights[j * cols + i] = height(point(i, j)) } }
        grid = heights
        gridCols = cols
        gridRows = rows
        var vertices: [SCNVector3] = [], normals: [SCNVector3] = [], colors: [SIMD4<Float>] = [], uvs: [CGPoint] = []
        uvs.reserveCapacity(cols * rows)
        vertices.reserveCapacity(cols * rows)
        normals.reserveCapacity(cols * rows)
        colors.reserveCapacity(cols * rows)
        for j in 0..<rows {
            for i in 0..<cols {
                let p = point(i, j)
                let h = heights[j * cols + i]
                let hl = heights[j * cols + max(i - 1, 0)], hr = heights[j * cols + min(i + 1, cols - 1)]
                let hd = heights[max(j - 1, 0) * cols + i], hu = heights[min(j + 1, rows - 1) * cols + i]
                let normal = simd_normalize(SIMD3((hl - hr) / (2 * step), 1, (hu - hd) / (2 * step)))
                vertices.append(SCNVector3(Float(p.x), Float(h), Float(-p.y)))
                normals.append(SCNVector3(Float(normal.x), Float(normal.y), Float(normal.z)))
                // The grass texture darkens by ~12 % on average: lift the colours to keep the tones.
                let c = color(p, height: h, slope: (1 - normal.y) * 6) * 1.12
                colors.append(SIMD4(Float(min(c.x, 1)), Float(min(c.y, 1)), Float(min(c.z, 1)), 1))
                uvs.append(CGPoint(x: p.x / 2.6, y: -p.y / 2.6))
            }
        }
        // Two parts: the grass-painted ground and the snowfield (soft snow texture instead of grass strokes).
        var indices: [UInt32] = [], snowIndices: [UInt32] = []
        indices.reserveCapacity((cols - 1) * (rows - 1) * 6)
        let snowRow = Int(((Zone.snow.south + 0.6) - minY) * resolution)
        for j in 0..<(rows - 1) {
            for i in 0..<(cols - 1) {
                let a = UInt32(j * cols + i), b = a + 1, c = a + UInt32(cols), d = c + 1
                if j >= snowRow { snowIndices += [a, b, c, b, d, c] } else { indices += [a, b, c, b, d, c] }
            }
        }
        let colorData = colors.withUnsafeBufferPointer { Data(buffer: $0) }
        let colorSource = SCNGeometrySource(data: colorData, semantic: .color, vectorCount: colors.count, usesFloatComponents: true,
                                            componentsPerVector: 4, bytesPerComponent: MemoryLayout<Float>.size,
                                            dataOffset: 0, dataStride: MemoryLayout<SIMD4<Float>>.stride)
        let geometry = SCNGeometry(sources: [SCNGeometrySource(vertices: vertices), SCNGeometrySource(normals: normals), colorSource,
                                             SCNGeometrySource(textureCoordinates: uvs)],
                                   elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles),
                                              SCNGeometryElement(indices: snowIndices, primitiveType: .triangles)])
        geometry.materials = [Look.ground, Look.snowGround]
        let ground = SCNNode(geometry: geometry)
        // The gentle hills barely shade themselves: leaving the big ground mesh out of the shadow pass saves a lot of
        // GPU work every frame (it still receives every shadow).
        ground.castsShadow = false
        node.addChildNode(ground)

        node.addChildNode(townFloor())

        let plane = SCNPlane(width: CGFloat(width), height: CGFloat(Map.zoneDepth + 2))
        plane.materials = [Look.water]
        let water = SCNNode(geometry: plane)
        water.name = "water"
        water.eulerAngles.x = -.pi / 2
        water.position = SCNVector3(0, waterLevel, Float(-Zone.river.center.y))
        water.castsShadow = false
        node.addChildNode(water)
        return node
    }
}

extension Ground {
    /// The town square in real paving stones, the asphalt road with its kerbs and centre line.
    static func townFloor() -> SCNNode {
        let n = SCNNode()
        n.name = "townFloor"
        let w = Float(Map.halfWidth * 2 - 0.6)
        func slab(_ name: String, from y0: Double, to y1: Double, tile: Float, lift: Float) {
            let d = Float(y1 - y0)
            let plane = SCNPlane(width: CGFloat(w), height: CGFloat(d))
            // The village kit's hand-painted paving (with relief) when present, the painted cobbles otherwise.
            if name == "T_Cobble", Look.texture("V_Plaza") != nil {
                plane.materials = [Look.tiled("V_Plaza", normal: "V_Plaza_Normal", width: w, depth: d, tile: 2.0)]
            } else {
                plane.materials = [Look.tiled(name, width: w, depth: d, tile: tile)]
            }
            let s = SCNNode(geometry: plane)
            s.eulerAngles.x = -.pi / 2
            s.position = SCNVector3(0, lift, Float(-(y0 + y1) / 2))
            s.castsShadow = false
            n.addChildNode(s)
        }
        let road = Map.roadY
        slab("T_Cobble", from: road + 1.28, to: Map.zoneStart - 0.7, tile: 1.3, lift: 0.008)
        slab("T_Cobble", from: road - 4.5, to: road - 1.28, tile: 1.3, lift: 0.008)
        slab("T_Asphalt", from: road - 1.1, to: road + 1.1, tile: 3, lift: 0.006)
        let kerb = Look.material(0xC9C4BA, roughness: 0.8)
        for side in [-1.0, 1.0] {
            let box = SCNBox(width: CGFloat(w), height: 0.07, length: 0.2, chamferRadius: 0.02)
            box.materials = [kerb]
            let k = SCNNode(geometry: box)
            k.position = SCNVector3(0, 0.035, Float(-(road + side * 1.18)))
            n.addChildNode(k)
        }
        // A low stone edge where the square meets the meadow.
        let edge = SCNBox(width: CGFloat(w), height: 0.06, length: 0.22, chamferRadius: 0.03)
        edge.materials = [Look.material(Look.Hex.stoneLight, roughness: 0.85)]
        let e = SCNNode(geometry: edge)
        e.position = SCNVector3(0, 0.03, Float(-(Map.zoneStart - 0.7)))
        n.addChildNode(e)
        let dash = Look.material(0xF2E2A0, roughness: 0.6)
        var x = -Double(w) / 2 + 0.6
        while x < Double(w) / 2 - 0.4 {
            let box = SCNBox(width: 0.7, height: 0.004, length: 0.09, chamferRadius: 0)
            box.materials = [dash]
            let d = SCNNode(geometry: box)
            d.position = SCNVector3(Float(x), 0.009, Float(-road))
            d.castsShadow = false
            n.addChildNode(d)
            x += 1.6
        }
        return n.flattenedClone()
    }
}

/// Smooth value noise, the same on every device.
enum Noise {
    private static func hash(_ x: Int, _ y: Int) -> Double {
        var h = UInt64(bitPattern: Int64(x &* 374_761_393 &+ y &* 668_265_263))
        h = (h ^ (h >> 13)) &* 1_274_126_177
        h ^= h >> 16
        return Double(h & 0xFFFF) / 65_535 * 2 - 1
    }

    static func value(_ x: Double, _ y: Double) -> Double {
        let xi = Int(x.rounded(.down)), yi = Int(y.rounded(.down))
        let fx = x - Double(xi), fy = y - Double(yi)
        let u = fx * fx * (3 - 2 * fx), v = fy * fy * (3 - 2 * fy)
        let a = hash(xi, yi), b = hash(xi + 1, yi), c = hash(xi, yi + 1), d = hash(xi + 1, yi + 1)
        return a + (b - a) * u + (c - a) * v + (a - b - c + d) * u * v
    }

    static func fbm(_ x: Double, _ y: Double) -> Double {
        (value(x, y) * 0.57 + value(x * 2.03, y * 2.03) * 0.29 + value(x * 4.1, y * 4.1) * 0.14)
    }
}
