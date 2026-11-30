import SceneKit
import simd
import UIKit

/// The valley as a real 3D surface: gentle meadows, a village clearing, worn footpaths, sandy banks,
/// rivers cut into the ground and hills closing the horizon. Colours are painted per vertex and blend smoothly.
///
/// Map coordinates (used by the game logic): x grows east, y grows north, one unit per tile, tile `col` spans x ∈ [col, col+1).
/// World coordinates (SceneKit): x = map x, z = −map y, y is up.
@MainActor
enum Ground {
    static let margin = 10
    static let resolution = 3
    static let waterLevel: Float = -0.2
    /// Heights sampled when the mesh is built, so the game never recomputes the noise.
    private static var grid: [Double] = []
    private static var gridCols = 0
    private static var gridRows = 0

    /// Ground height at a map point from the sampled grid (bilinear), or computed if not built yet.
    static func sampledHeight(_ p: SIMD2<Double>) -> Double {
        guard !grid.isEmpty else { return height(p) }
        let fx = (p.x + Double(margin)) * Double(resolution), fy = (p.y + Double(margin)) * Double(resolution)
        let i = min(max(Int(fx.rounded(.down)), 0), gridCols - 2), j = min(max(Int(fy.rounded(.down)), 0), gridRows - 2)
        let tx = min(max(fx - Double(i), 0), 1), ty = min(max(fy - Double(j), 0), 1)
        let a = grid[j * gridCols + i], b = grid[j * gridCols + i + 1]
        let c = grid[(j + 1) * gridCols + i], d = grid[(j + 1) * gridCols + i + 1]
        return (a + (b - a) * tx) + ((c + (d - c) * tx) - (a + (b - a) * tx)) * ty
    }

    // MARK: Shape

    /// Worn trails, in tile coordinates: village → first bridge, and through the Old Forest to the bear's lair.
    static let footpaths: [[SIMD2<Double>]] = [
        [SIMD2(12.4, 15.2), SIMD2(14.4, 15.6), SIMD2(16.6, 15.1), SIMD2(18.6, 14.6), SIMD2(20.4, 14.5)],
        [SIMD2(23.6, 14.5), SIMD2(25.8, 14.3), SIMD2(28.6, 13.2), SIMD2(31.6, 12.6), SIMD2(34.6, 11.2), SIMD2(37.6, 10.3), SIMD2(40.2, 9.5)],
    ]

    static var campfire: SIMD2<Double> { SIMD2(Double(WorldMap.campfire.col) + 0.5, Double(WorldMap.campfire.row) + 0.5) }
    static var lair: SIMD2<Double> { SIMD2(Double(WorldMap.bossLair.col) + 0.5, Double(WorldMap.bossLair.row) + 0.5) }

    /// Centre line of a river at map height `y` (smooth between rows).
    static func riverX(_ river: Int, _ y: Double) -> Double {
        let r = y - 0.5
        let r0 = Int(r.rounded(.down))
        let f = r - Double(r0)
        func c(_ row: Int) -> Double { Double(WorldMap.riverCenter(river: river, row: min(max(row, 0), WorldMap.rows - 1))) }
        let s = f * f * (3 - 2 * f)
        return c(r0) + (c(r0 + 1) - c(r0)) * s
    }

    static func riverDistance(_ p: SIMD2<Double>) -> Double {
        min(abs(p.x - riverX(0, p.y)), abs(p.x - riverX(1, p.y)))
    }

    static func pathDistance(_ p: SIMD2<Double>) -> Double {
        var best = 99.0
        for path in footpaths {
            for (a0, b0) in zip(path, path.dropFirst()) {
                let a = a0 + SIMD2(0.5, 0.5), b = b0 + SIMD2(0.5, 0.5)
                let ab = b - a
                let t = max(0, min(1, simd_dot(p - a, ab) / simd_dot(ab, ab)))
                best = min(best, simd_length(p - (a + ab * t)))
            }
        }
        return min(best, max(0, simd_length(p - lair) - 2.0))
    }

    /// Ground height at a map point.
    static func height(_ p: SIMD2<Double>) -> Double {
        var h = 0.07 * Noise.fbm(p.x * 0.35, p.y * 0.35) + 0.14 * Noise.fbm(p.x * 0.11 + 7, p.y * 0.11 - 3)
        // Hills beyond the edges of the map.
        let out = max(0, max(-p.x, p.x - Double(WorldMap.columns), -p.y, p.y - Double(WorldMap.rows)))
        if out > 0 { h += out * 0.42 + out * 0.35 * Noise.fbm(p.x * 0.3, p.y * 0.3) }
        // Village clearing and trails are trodden flat.
        let flat = max(smooth(5.8, 4.6, simd_length(p - campfire)), smooth(0.8, 0.35, pathDistance(p)))
        h += (0.02 - h) * flat * 0.85
        // Rivers: banks slope down, then the bed.
        let d = riverDistance(p)
        if d < 2.4 { h += (-0.04 - h) * smooth(2.4, 1.2, d) }
        if d < 1.3 {
            let t = (1.3 - d) / 1.3
            h = -0.05 - 0.78 * pow(t, 1.15)
        }
        return h
    }

    private static func smooth(_ edge0: Double, _ edge1: Double, _ x: Double) -> Double {
        let t = max(0, min(1, (x - edge0) / (edge1 - edge0)))
        return t * t * (3 - 2 * t)
    }

    private static func mix(_ a: SIMD3<Double>, _ b: SIMD3<Double>, _ t: Double) -> SIMD3<Double> { a + (b - a) * max(0, min(1, t)) }

    /// Ground colour at a map point.
    static func color(_ p: SIMD2<Double>, height h: Double, slope: Double) -> SIMD3<Double> {
        let zone = WorldMap.zone(col: p.x - 0.5, row: p.y - 0.5)
        let n = Noise.fbm(p.x * 0.9, p.y * 0.9)
        let big = Noise.fbm(p.x * 0.18 + 30, p.y * 0.18)
        var c: SIMD3<Double>
        switch zone {
        case .clearing: c = mix(SIMD3(0.36, 0.55, 0.22), SIMD3(0.50, 0.66, 0.28), 0.5 + n * 0.8)
        case .oldForest: c = mix(SIMD3(0.24, 0.40, 0.18), SIMD3(0.34, 0.50, 0.23), 0.5 + n * 0.8)
        case .quarry: c = mix(SIMD3(0.46, 0.46, 0.40), SIMD3(0.58, 0.57, 0.50), 0.5 + n * 0.8)
        }
        // Dry, yellowish patches in the meadow.
        c = mix(c, SIMD3(0.62, 0.64, 0.32), max(0, big - 0.15) * 1.3)
        // Hills: rocky where steep.
        c = mix(c, SIMD3(0.45, 0.43, 0.38), smooth(0.35, 0.9, slope))
        // Earth in the village and on the trails.
        let earth = mix(SIMD3(0.50, 0.38, 0.25), SIMD3(0.60, 0.47, 0.32), 0.5 + n)
        let dirt = max(smooth(5.4, 4.4, simd_length(p - campfire)), smooth(0.62, 0.38, pathDistance(p)))
        c = mix(c, earth, dirt)
        // Banks, wet sand and the riverbed.
        let d = riverDistance(p)
        c = mix(c, mix(SIMD3(0.78, 0.70, 0.50), SIMD3(0.84, 0.77, 0.57), 0.5 + n), smooth(2.15, 1.55, d))
        c = mix(c, SIMD3(0.52, 0.46, 0.33), smooth(1.35, 1.08, d))
        c = mix(c, SIMD3(0.22, 0.30, 0.24), smooth(1.05, 0.6, d))
        _ = h
        return c
    }

    // MARK: Mesh

    static func build() -> SCNNode {
        let node = SCNNode()
        node.name = "terrain"
        let cols = (WorldMap.columns + margin * 2) * resolution + 1
        let rows = (WorldMap.rows + margin * 2) * resolution + 1
        let step = 1.0 / Double(resolution)
        var heights = [Double](repeating: 0, count: cols * rows)
        func mapPoint(_ i: Int, _ j: Int) -> SIMD2<Double> {
            SIMD2(Double(i) * step - Double(margin), Double(j) * step - Double(margin))
        }
        for j in 0..<rows { for i in 0..<cols { heights[j * cols + i] = height(mapPoint(i, j)) } }
        grid = heights
        gridCols = cols
        gridRows = rows
        var vertices: [SCNVector3] = []
        var normals: [SCNVector3] = []
        var colors: [SIMD4<Float>] = []
        vertices.reserveCapacity(cols * rows)
        normals.reserveCapacity(cols * rows)
        colors.reserveCapacity(cols * rows)
        for j in 0..<rows {
            for i in 0..<cols {
                let p = mapPoint(i, j)
                let h = heights[j * cols + i]
                let hl = heights[j * cols + max(i - 1, 0)], hr = heights[j * cols + min(i + 1, cols - 1)]
                let hd = heights[max(j - 1, 0) * cols + i], hu = heights[min(j + 1, rows - 1) * cols + i]
                // Normal in world axes: x east, z south (so the northern neighbour lowers z).
                let nx = (hl - hr) / (2 * step), nz = (hu - hd) / (2 * step)
                let normal = simd_normalize(SIMD3(nx, 1, nz))
                let slope = 1 - normal.y
                vertices.append(SCNVector3(Float(p.x), Float(h), Float(-p.y)))
                normals.append(SCNVector3(Float(normal.x), Float(normal.y), Float(normal.z)))
                let c = color(p, height: h, slope: slope * 6)
                colors.append(SIMD4(Float(c.x), Float(c.y), Float(c.z), 1))
            }
        }
        var indices: [UInt32] = []
        indices.reserveCapacity((cols - 1) * (rows - 1) * 6)
        for j in 0..<(rows - 1) {
            for i in 0..<(cols - 1) {
                let a = UInt32(j * cols + i), b = a + 1, c = a + UInt32(cols), d = c + 1
                // Counter-clockwise seen from above (y up, z flipped).
                indices += [a, b, c, b, d, c]
            }
        }
        let colorData = colors.withUnsafeBufferPointer { Data(buffer: $0) }
        let colorSource = SCNGeometrySource(data: colorData, semantic: .color, vectorCount: colors.count, usesFloatComponents: true,
                                            componentsPerVector: 4, bytesPerComponent: MemoryLayout<Float>.size,
                                            dataOffset: 0, dataStride: MemoryLayout<SIMD4<Float>>.stride)
        let geometry = SCNGeometry(sources: [SCNGeometrySource(vertices: vertices), SCNGeometrySource(normals: normals), colorSource],
                                   elements: [SCNGeometryElement(indices: indices, primitiveType: .triangles)])
        geometry.materials = [Look.ground]
        let ground = SCNNode(geometry: geometry)
        ground.castsShadow = true
        node.addChildNode(ground)

        let width = CGFloat(WorldMap.columns + margin * 2), depth = CGFloat(WorldMap.rows + margin * 2)
        let plane = SCNPlane(width: width, height: depth)
        plane.materials = [Look.water]
        let water = SCNNode(geometry: plane)
        water.name = "water"
        water.eulerAngles.x = -.pi / 2
        water.position = SCNVector3(Float(WorldMap.columns) / 2, waterLevel, -Float(WorldMap.rows) / 2)
        water.castsShadow = false
        node.addChildNode(water)
        return node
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

    /// −1…1, three octaves.
    static func fbm(_ x: Double, _ y: Double) -> Double {
        (value(x, y) * 0.57 + value(x * 2.03, y * 2.03) * 0.29 + value(x * 4.1, y * 4.1) * 0.14)
    }
}
