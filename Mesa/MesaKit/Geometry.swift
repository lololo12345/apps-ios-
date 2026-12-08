import Foundation

/// Plain geometry in desktop points (Foundation-only so the window logic is testable on Linux).
struct DPoint: Codable, Hashable, Sendable {
    var x: Double
    var y: Double

    static let zero = DPoint(x: 0, y: 0)

    static func + (a: DPoint, b: DPoint) -> DPoint { DPoint(x: a.x + b.x, y: a.y + b.y) }
    static func - (a: DPoint, b: DPoint) -> DPoint { DPoint(x: a.x - b.x, y: a.y - b.y) }
    static func * (a: DPoint, k: Double) -> DPoint { DPoint(x: a.x * k, y: a.y * k) }

    var length: Double { (x * x + y * y).squareRoot() }

    func distance(to other: DPoint) -> Double { (self - other).length }
}

struct DSize: Codable, Hashable, Sendable {
    var width: Double
    var height: Double

    static let zero = DSize(width: 0, height: 0)
}

struct DRect: Codable, Hashable, Sendable {
    var x: Double
    var y: Double
    var width: Double
    var height: Double

    init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    init(origin: DPoint, size: DSize) {
        self.init(x: origin.x, y: origin.y, width: size.width, height: size.height)
    }

    /// The rectangle spanned by two corners, in any order (rubber-band selection).
    init(corner a: DPoint, _ b: DPoint) {
        self.init(x: min(a.x, b.x), y: min(a.y, b.y), width: abs(a.x - b.x), height: abs(a.y - b.y))
    }

    static let zero = DRect(x: 0, y: 0, width: 0, height: 0)

    var origin: DPoint {
        get { DPoint(x: x, y: y) }
        set { x = newValue.x; y = newValue.y }
    }

    var size: DSize {
        get { DSize(width: width, height: height) }
        set { width = newValue.width; height = newValue.height }
    }

    var minX: Double { x }
    var minY: Double { y }
    var maxX: Double { x + width }
    var maxY: Double { y + height }
    var midX: Double { x + width / 2 }
    var midY: Double { y + height / 2 }
    var center: DPoint { DPoint(x: midX, y: midY) }
    var area: Double { max(0, width) * max(0, height) }

    func contains(_ p: DPoint) -> Bool {
        p.x >= minX && p.x <= maxX && p.y >= minY && p.y <= maxY
    }

    func intersects(_ other: DRect) -> Bool {
        minX < other.maxX && other.minX < maxX && minY < other.maxY && other.minY < maxY
    }

    func insetBy(_ d: Double) -> DRect {
        DRect(x: x + d, y: y + d, width: max(0, width - 2 * d), height: max(0, height - 2 * d))
    }

    func offsetBy(_ d: DPoint) -> DRect {
        DRect(x: x + d.x, y: y + d.y, width: width, height: height)
    }

    /// Linear blend between two frames (0 = self, 1 = other), for minimise / maximise animations.
    func lerp(to other: DRect, _ t: Double) -> DRect {
        DRect(x: x + (other.x - x) * t, y: y + (other.y - y) * t,
              width: width + (other.width - width) * t, height: height + (other.height - height) * t)
    }
}

extension Double {
    func clamped(_ low: Double, _ high: Double) -> Double { Swift.min(Swift.max(self, low), Swift.max(low, high)) }
}

extension Int {
    func clamped(_ low: Int, _ high: Int) -> Int { Swift.min(Swift.max(self, low), Swift.max(low, high)) }
}

/// Small deterministic generator (games, demo data): same seed, same sequence on every device.
struct SplitMix: RandomNumberGenerator, Codable, Sendable {
    private var state: UInt64

    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}
