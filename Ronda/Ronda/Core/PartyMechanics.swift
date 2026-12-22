import Foundation

/// "La Bomba": the phone ticks while being passed around and explodes at a random moment.
/// The tick interval shrinks as the fuse burns, so tension builds.
struct BombFuse: Sendable {
    static let durationRange: ClosedRange<Double> = 15...40

    let duration: Double

    init(using generator: inout some RandomNumberGenerator, range: ClosedRange<Double> = durationRange) {
        duration = Double.random(in: range, using: &generator)
    }

    init(duration: Double) {
        self.duration = duration
    }

    /// Seconds until the next tick, given the elapsed time. From ~1 s at the start down to 0.15 s at the end.
    func tickInterval(elapsed: Double) -> Double {
        let progress = min(1, max(0, elapsed / duration))
        return max(0.15, 1.0 - 0.85 * progress * progress)
    }

    func hasExploded(elapsed: Double) -> Bool { elapsed >= duration }
}

/// Head-to-head mini games played on one screen, one player per half.
enum Duel {
    enum Kind: String, CaseIterable, Identifiable, Sendable {
        case reflex, taps, colors

        var id: String { rawValue }

        var title: String {
            switch self {
            case .reflex: "Reflejos"
            case .taps: "Toques"
            case .colors: "Colores"
            }
        }

        var instructions: String {
            switch self {
            case .reflex: "Espera a que tu mitad se ponga verde y toca. Si tocas antes, pierdes."
            case .taps: "Toca tu mitad todas las veces que puedas en 5 segundos."
            case .colors: "Toca solo cuando el color de la palabra coincida con lo que dice. Si fallas, pierdes."
            }
        }

        var symbol: String {
            switch self {
            case .reflex: "bolt.fill"
            case .taps: "hand.tap.fill"
            case .colors: "paintpalette.fill"
            }
        }
    }

    enum Side: Sendable { case top, bottom

        var other: Side { self == .top ? .bottom : .top }
    }

    enum Result: Equatable, Sendable {
        case winner(Side)
        case tie
    }

    /// Reflex duel: a tap before "go" loses immediately; otherwise the first tap after "go" wins.
    static func resolveReflex(tap side: Side, beforeGo: Bool) -> Result {
        beforeGo ? .winner(side.other) : .winner(side)
    }

    static let tapDuration: Double = 5

    static func resolveTaps(top: Int, bottom: Int) -> Result {
        top == bottom ? .tie : .winner(top > bottom ? .top : .bottom)
    }

    /// Colour-word duel (Stroop effect). A round matches when the ink colour equals the written word.
    struct ColorRound: Equatable, Sendable {
        static let palette = ["ROJO", "AZUL", "VERDE", "AMARILLO"]

        let word: Int
        let ink: Int
        var matches: Bool { word == ink }
    }

    /// Sequence of rounds that guarantees a match appears within the first `maxRounds`.
    static func colorRounds(count: Int = 12, using generator: inout some RandomNumberGenerator) -> [ColorRound] {
        let palette = ColorRound.palette.count
        var rounds: [ColorRound] = []
        let guaranteedMatch = Int.random(in: 2..<max(3, min(count, 7)), using: &generator)
        for index in 0..<count {
            let word = Int.random(in: 0..<palette, using: &generator)
            if index == guaranteedMatch {
                rounds.append(ColorRound(word: word, ink: word))
            } else {
                var ink = Int.random(in: 0..<palette, using: &generator)
                // Keep matches rare (~1 in 4) so the duel tests attention, not luck.
                if ink == word, Int.random(in: 0..<3, using: &generator) != 0 {
                    ink = (ink + 1 + Int.random(in: 0..<(palette - 1), using: &generator)) % palette
                }
                rounds.append(ColorRound(word: word, ink: ink))
            }
        }
        return rounds
    }

    static func resolveColorTap(side: Side, round: ColorRound) -> Result {
        round.matches ? .winner(side) : .winner(side.other)
    }
}

/// "La Ruleta": weighted wheel of outcomes.
struct Roulette: Sendable {
    struct Segment: Equatable, Sendable {
        let title: String
        let detail: String
        /// Sips for the spinner, applied automatically.
        let spinnerSips: Int
        /// Sips for everyone, applied automatically.
        let everyoneSips: Int
        let weight: Int
    }

    let segments: [Segment]

    var totalWeight: Int { segments.reduce(0) { $0 + $1.weight } }

    func pick(using generator: inout some RandomNumberGenerator) -> Int {
        var roll = Int.random(in: 0..<max(1, totalWeight), using: &generator)
        for (index, segment) in segments.enumerated() {
            if roll < segment.weight { return index }
            roll -= segment.weight
        }
        return segments.count - 1
    }

    /// Final wheel rotation (degrees, clockwise) so that `index` stops under the pointer at the top,
    /// after a few full turns from `currentRotation`.
    func rotation(landingOn index: Int, from currentRotation: Double, extraTurns: Int = 5, jitter: Double = 0) -> Double {
        let slice = 360.0 / Double(segments.count)
        // Segment i is drawn starting at angle i*slice (clockwise from the top), centred at (i + 0.5)*slice.
        let target = 360 - (Double(index) + 0.5) * slice + jitter * slice * 0.35
        let base = currentRotation - currentRotation.truncatingRemainder(dividingBy: 360)
        return base + Double(extraTurns) * 360 + target
    }

    /// When a slice goes past the pointer during a spin from `start` to `end` degrees, from 0 (the wheel sets off) to 1
    /// (it stops), braking along 1 − (1 − t)³. The line between two slices is under the pointer every time the wheel has
    /// turned a whole number of slices.
    func crossings(from start: Double, to end: Double) -> [Double] {
        let slice = 360.0 / Double(segments.count)
        let first = Int((start / slice).rounded(.down)) + 1
        let last = Int((end / slice).rounded(.down))
        guard end > start, first <= last else { return [] }
        return (first...last).map { line in
            let turned = (Double(line) * slice - start) / (end - start)
            return 1 - pow(max(0, 1 - turned), 1.0 / 3.0)
        }
    }

    /// The crossings that can be felt in the hand, at least `gap` apart: while the wheel flies, slices go past faster than the
    /// motor can tap.
    static func felt(_ crossings: [Double], apart gap: Double) -> [Double] {
        var felt: [Double] = []
        for moment in crossings where moment - (felt.last ?? -.infinity) >= gap { felt.append(moment) }
        return felt
    }

    /// Which segment is under the top pointer for a given rotation.
    func segment(atRotation rotation: Double) -> Int {
        let slice = 360.0 / Double(segments.count)
        var angle = (360 - rotation.truncatingRemainder(dividingBy: 360)).truncatingRemainder(dividingBy: 360)
        if angle < 0 { angle += 360 }
        return min(segments.count - 1, Int(angle / slice))
    }
}

/// How the pointer over the wheel moves during a whole spin, known from the start: every slice that goes past pushes its tip
/// aside and, until the next one comes, it springs back as far as it has time to. So it is held aside while the wheel flies,
/// quivers more and more as it brakes, and swings freely after the last slice.
struct PointerSwing: Hashable, Sendable {
    /// When each slice goes past, in seconds from the start of the spin.
    let moments: [Double]

    /// How far aside a slice pushes the tip, in degrees.
    static let push = 14.0
    /// How long the push takes.
    static let rise = 0.012
    /// The spring that takes it back: turns (in radians) per second, and how soon it calms down.
    private static let pace = 28.0, calm = 10.0
    /// By then a swing is less than a twentieth of a degree.
    private static let rest = 0.6

    /// Seconds from the start of the spin until the pointer is still again.
    var end: Double { moments.last.map { $0 + Self.rise + Self.rest } ?? 0 }

    /// Degrees away from pointing straight down.
    func angle(at time: Double) -> Double {
        // The last slice that has gone past.
        var low = 0, high = moments.count
        while low < high {
            let middle = (low + high) / 2
            if moments[middle] <= time { low = middle + 1 } else { high = middle }
        }
        guard low > 0 else { return 0 }
        let since = time - moments[low - 1]
        guard since < Self.rise else { return Self.released(since - Self.rise) }
        // Being pushed aside, from wherever the one before had let it get to.
        let from = low > 1 ? Self.released(moments[low - 1] - moments[low - 2] - Self.rise) : 0
        return from + (Self.push - from) * since / Self.rise
    }

    /// A spring let go `seconds` ago from as far aside as it goes: it comes back, goes past, and calms down.
    private static func released(_ seconds: Double) -> Double {
        guard seconds > 0 else { return push }
        guard seconds < rest else { return 0 }
        return push * exp(-calm * seconds) * (cos(pace * seconds) + calm / pace * sin(pace * seconds))
    }
}
