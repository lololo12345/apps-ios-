import Foundation

enum CotoInfo {
    static let name = "Coto Dorado"
    static let urlScheme = "coto"
}

/// Reproducible randomness: the same seed gives the same daily orders on every iPhone.
struct SplitMix: RandomNumberGenerator, Sendable {
    private var state: UInt64
    init(seed: UInt64) { state = seed }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }

    mutating func unit() -> Double { Double(next() >> 11) / Double(1 << 53) }
    mutating func int(_ n: Int) -> Int { n <= 1 ? 0 : Int(next() % UInt64(n)) }
}

enum Calendar2 {
    /// Days since 1970 in the iPhone's time zone: the key of daily orders and the daily gift.
    static func dayNumber(_ date: Date, calendar: Calendar = .current) -> Int {
        let start = calendar.startOfDay(for: date)
        let offset = Double(calendar.timeZone.secondsFromGMT(for: start))
        return Int(((start.timeIntervalSince1970 + offset) / 86_400).rounded())
    }
}

/// A 2D point of the map, in world units (one unit is about two metres).
struct MapPoint: Codable, Equatable, Hashable, Sendable {
    var x: Double
    var y: Double
    init(_ x: Double, _ y: Double) { self.x = x; self.y = y }

    func distance(to o: MapPoint) -> Double { ((x - o.x) * (x - o.x) + (y - o.y) * (y - o.y)).squareRoot() }
}

/// Compact money text: 950, 12,4 mil, 3,1 M.
enum Money {
    static func short(_ value: Int) -> String {
        let v = Double(value)
        func f(_ x: Double) -> String {
            let s = x >= 100 ? String(format: "%.0f", x) : String(format: "%.1f", x)
            return s.replacingOccurrences(of: ".", with: ",").replacingOccurrences(of: ",0", with: "")
        }
        switch abs(v) {
        case 1_000_000...: return "\(f(v / 1_000_000)) M"
        case 10_000...: return "\(f(v / 1_000)) mil"
        default:
            // 1.234 style for small numbers.
            let n = abs(value), sign = value < 0 ? "-" : ""
            return n >= 1000 ? "\(sign)\(n / 1000).\(String(format: "%03d", n % 1000))" : "\(value)"
        }
    }
}
