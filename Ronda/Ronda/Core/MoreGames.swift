import Foundation

// MARK: - El Impostor

/// «El Impostor»: every player sees the secret word except one, who only knows the category.
/// Cards are written «Categoría|Palabra».
struct ImpostorRound: Equatable, Sendable {
    let category: String
    let word: String
    /// Index (in table order) of the impostor.
    let impostor: Int
    /// Who gives the first clue: never the impostor, who would have nothing to go on.
    let starter: Int

    static func parse(_ card: String) -> (category: String, word: String)? {
        let parts = card.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty, parts[0] != parts[1] else { return nil }
        return (parts[0], parts[1])
    }

    init?(card: String, playerCount: Int, using generator: inout some RandomNumberGenerator) {
        guard playerCount >= 3, let parsed = Self.parse(card) else { return nil }
        category = parsed.category
        word = parsed.word
        let impostor = Int.random(in: 0..<playerCount, using: &generator)
        self.impostor = impostor
        let offset = Int.random(in: 1..<playerCount, using: &generator)
        starter = (impostor + offset) % playerCount
    }

    func isImpostor(_ index: Int) -> Bool { index == impostor }

    enum Outcome: Equatable, Sendable {
        /// Caught, and could not name the word: the impostor drinks.
        case caught
        /// Caught, but named the word: everyone else drinks.
        case caughtButGuessed
        /// The table accused someone innocent: everyone else drinks, and the wrongly accused too.
        case escaped
    }

    static func outcome(accusedImpostor: Bool, impostorGuessedWord: Bool) -> Outcome {
        guard accusedImpostor else { return .escaped }
        return impostorGuessedWord ? .caughtButGuessed : .caught
    }

    /// Sips for each outcome.
    static let impostorPenalty = 3
    static let tablePenalty = 1
    static let escapePenalty = 2
}

// MARK: - En la frente

/// «En la frente»: the phone on your forehead, the others give clues; tilt down when you get it, up to pass.
enum Forehead {
    static let seconds: Double = 60

    static func progress(elapsed: Double, total: Double = seconds) -> Double { min(1, max(0, elapsed / total)) }
    static func remaining(elapsed: Double, total: Double = seconds) -> Int { max(0, Int((total - elapsed).rounded(.up))) }
    static func isHurry(elapsed: Double, total: Double = seconds) -> Bool { total - elapsed <= 10 }

    enum Tilt: Equatable, Sendable {
        /// Screen towards the floor: got it.
        case correct
        /// Screen towards the ceiling: pass.
        case pass
    }

    /// Turns the gravity's z component into gestures. A tilt only counts once: the phone has to come back
    /// upright (screen facing the others) before the next one.
    struct TiltDetector: Sendable {
        static let trigger = 0.72
        static let rearm = 0.38
        /// Starts disarmed: the phone must first be upright on the forehead, so lifting it off the table never counts.
        private(set) var armed = false

        /// `z` is `CMDeviceMotion.gravity.z`: +1 with the screen facing down, −1 facing up, 0 upright.
        mutating func feed(z: Double) -> Tilt? {
            if armed {
                if z >= Self.trigger { armed = false; return .correct }
                if z <= -Self.trigger { armed = false; return .pass }
            } else if abs(z) <= Self.rearm {
                armed = true
            }
            return nil
        }
    }

    enum Verdict: Equatable, Sendable {
        /// The star mark or more (six in a minute): hand out sips.
        case star(give: Int)
        /// Between the two marks: nothing happens.
        case fine
        /// Under the safe mark (three in a minute): drink.
        case flop(drink: Int)
    }

    /// The two marks follow the length of the round (Ajustes → Rondas): 6 and 3 in a minute, 3 and 2 in 30 seconds,
    /// 9 and 5 in 90. The same pace of words, whatever the clock.
    static func marks(seconds: Int) -> (star: Int, safe: Int) {
        let minutes = Double(seconds) / 60
        return (star: max(2, Int((6 * minutes).rounded())), safe: max(1, Int((3 * minutes).rounded())))
    }

    static func verdict(correct: Int, seconds: Int = 60) -> Verdict {
        let marks = marks(seconds: seconds)
        if correct >= marks.star { return .star(give: 3) }
        return correct >= marks.safe ? .fine : .flop(drink: 2)
    }
}

// MARK: - Termómetro

/// «Termómetro»: a scale between two ends and a hidden point on it. Cards are written «Izquierda|Derecha».
struct Spectrum: Equatable, Sendable {
    let left: String
    let right: String

    init?(_ raw: String) {
        guard let parts = ImpostorRound.parse(raw) else { return nil }
        left = parts.category
        right = parts.word
    }
}

enum Thermometer {
    /// The hidden point never sits right at an end, so every clue has room on both sides.
    static let targetRange = 6...94

    static func target(using generator: inout some RandomNumberGenerator) -> Int {
        Int.random(in: targetRange, using: &generator)
    }

    enum Score: Equatable, Sendable {
        case bullseye
        case close
        case near
        case far
    }

    /// Half-widths of the bands around the target, in points of the 0–100 scale.
    static let bullseye = 4
    static let close = 10
    static let near = 18

    static func score(target: Int, guess: Int) -> Score {
        let distance = abs(target - guess)
        if distance <= bullseye { return .bullseye }
        if distance <= close { return .close }
        if distance <= near { return .near }
        return .far
    }

    /// Sips the clue giver hands out for each score (`far` means the whole table drinks 1).
    static func reward(for score: Score) -> Int {
        switch score {
        case .bullseye: 4
        case .close: 2
        case .near, .far: 0
        }
    }

    /// Value 0–100 for a point, given the centre of the dial (the middle of its flat edge). Points below the
    /// centre snap to the nearest end.
    static func position(dx: Double, dy: Double) -> Double {
        // dy grows downwards on screen: above the centre is negative.
        var angle = atan2(-dy, dx) // 0 at the right end, π at the left end
        if angle < 0 { angle = dx >= 0 ? 0 : .pi }
        return (1 - angle / .pi) * 100
    }

    static func value(dx: Double, dy: Double) -> Int {
        Int(position(dx: dx, dy: dy).rounded())
    }
}

// MARK: - Jurado secreto

/// «Jurado secreto»: everyone votes in secret for a player; nobody ever sees who voted for whom.
struct JuryTally: Equatable, Sendable {
    private(set) var votes: [UUID: Int] = [:]
    private(set) var ballots = 0

    mutating func vote(for player: UUID) {
        votes[player, default: 0] += 1
        ballots += 1
    }

    func count(for player: UUID) -> Int { votes[player] ?? 0 }

    /// The most voted player (all of them on a tie). Empty if nobody voted.
    var verdict: Set<UUID> {
        guard let top = votes.values.max(), top > 0 else { return [] }
        return Set(votes.filter { $0.value == top }.keys)
    }

    /// Players ordered for the results: most votes first, then table order.
    func ranking(of players: [UUID]) -> [UUID] {
        players.enumerated()
            .sorted { lhs, rhs in
                let (a, b) = (count(for: lhs.element), count(for: rhs.element))
                return a != b ? a > b : lhs.offset < rhs.offset
            }
            .map(\.element)
    }

    static let penalty = 2
}

// MARK: - El Dedo

/// «El Dedo»: everyone keeps a finger on the screen; after a few still seconds the phone picks.
enum FingerPick {
    /// Seconds the fingers have to stay put before the phone chooses.
    static let settle: Double = 2.4
    static let minimumFingers = 2

    enum Mode: String, CaseIterable, Identifiable, Sendable {
        case one
        case teams

        var id: String { rawValue }
        var title: String { self == .one ? "Elige a uno" : "Dos equipos" }
        var symbol: String { self == .one ? "hand.point.up.fill" : "person.2.fill" }
    }

    static func ready(fingers: Int, stillFor seconds: Double) -> Bool {
        fingers >= minimumFingers && seconds >= settle
    }

    /// Progress of the suspense ring, 0…1.
    static func progress(stillFor seconds: Double) -> Double { min(1, max(0, seconds / settle)) }

    static func chooseOne<T>(_ fingers: [T], using generator: inout some RandomNumberGenerator) -> T? {
        fingers.randomElement(using: &generator)
    }

    /// Splits the fingers into two teams whose sizes differ by one at most.
    static func teams<T>(_ fingers: [T], using generator: inout some RandomNumberGenerator) -> (first: [T], second: [T]) {
        let shuffled = fingers.shuffled(using: &generator)
        let half = (shuffled.count + 1) / 2
        return (Array(shuffled[..<half]), Array(shuffled[half...]))
    }

    /// How far down a circle is on the board, and how far it reaches.
    struct Mark: Equatable, Sendable {
        let y: Double
        let radius: Double
    }

    /// Where the result goes on a board `height` tall: how far down its middle is. It must not hide who has been chosen, so it goes at
    /// the bottom if there is room there, or else at the top, or else in the widest gap between the circles; and if they are
    /// everywhere, wherever it hides the least.
    static func clearSpot(on height: Double, for result: Double, margin: Double = 12, marks: [Mark]) -> Double {
        let half = result / 2
        let top = min(margin + half, height / 2), bottom = max(height - margin - half, height / 2)
        let sorted = marks.sorted { $0.y < $1.y }
        let gaps = zip(sorted, sorted.dropFirst()).map { above, below in
            min(bottom, max(top, (above.y + above.radius + below.y - below.radius) / 2))
        }
        func hidden(_ middle: Double) -> Double {
            marks.reduce(0) { sum, mark in
                sum + max(0, min(middle + half, mark.y + mark.radius) - max(middle - half, mark.y - mark.radius))
            }
        }
        return ([bottom, top] + gaps).min { hidden($0) < hidden($1) } ?? bottom
    }
}

// MARK: - Confesiones anónimas

/// «Confesiones anónimas»: everyone answers the same question in secret; the answers are read out shuffled and the
/// table guesses who wrote each one.
struct Confession: Identifiable, Equatable, Sendable {
    let id = UUID()
    let author: UUID
    let text: String

    static let maxLength = 140

    /// Trimmed, single-spaced, at most `maxLength` characters; nil if empty.
    static func clean(_ raw: String) -> String? {
        let words = raw.split(whereSeparator: \.isWhitespace)
        guard !words.isEmpty else { return nil }
        return String(words.joined(separator: " ").prefix(maxLength))
    }

    enum Verdict: Equatable, Sendable {
        /// The table got the author: the author drinks.
        case caught
        /// Wrong guess: the author gets away and hands out sips.
        case hidden
    }

    static func verdict(guess: UUID, author: UUID) -> Verdict {
        guess == author ? .caught : .hidden
    }

    static let penalty = 2

    static func shuffled(_ confessions: [Confession], using generator: inout some RandomNumberGenerator) -> [Confession] {
        confessions.shuffled(using: &generator)
    }
}
