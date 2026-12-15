import Foundation

/// «¿Qué prefieres?»: a card is two options written «A|B».
struct Dilemma: Equatable, Sendable {
    let first: String
    let second: String

    init?(_ raw: String) {
        let parts = raw.split(separator: "|", omittingEmptySubsequences: false).map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count == 2, !parts[0].isEmpty, !parts[1].isEmpty, parts[0] != parts[1] else { return nil }
        first = parts[0]
        second = parts[1]
    }

    enum Side: Sendable { case first, second }

    /// Who drinks after the vote: the smaller side. A tie (or a unanimous vote) means nobody drinks.
    static func minority(first: Int, second: Int) -> Side? {
        guard first != second, first > 0, second > 0 else { return nil }
        return first < second ? .first : .second
    }
}

/// «Mímica»: one minute to act a word out without speaking.
enum Charades {
    static let seconds: Double = 60

    /// 0 at the start, 1 when time is up.
    static func progress(elapsed: Double, total: Double = seconds) -> Double { min(1, max(0, elapsed / total)) }

    static func remaining(elapsed: Double, total: Double = seconds) -> Int { max(0, Int((total - elapsed).rounded(.up))) }

    /// The last ten seconds tick on the phone.
    static func isHurry(elapsed: Double, total: Double = seconds) -> Bool { total - elapsed <= 10 }
}
