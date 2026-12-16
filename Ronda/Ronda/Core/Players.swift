import Foundation

struct Player: Identifiable, Codable, Hashable, Sendable {
    var id: UUID
    var name: String

    init(id: UUID = UUID(), name: String) {
        self.id = id
        self.name = name
    }
}

enum PlayerRules {
    static let maxNameLength = 16
    static let maxPlayers = 16

    /// Trims, collapses inner whitespace and limits length. Returns nil for empty or duplicate names.
    /// Braces are dropped: cards use {1} and {2} for the players' names.
    static func sanitize(_ raw: String, existing: [Player]) -> String? {
        let collapsed = raw
            .filter { $0 != "{" && $0 != "}" }
            .split(whereSeparator: \.isWhitespace)
            .joined(separator: " ")
        // The cut can land right after a space («Ana María Gonz »): never keep it at the end.
        let name = String(collapsed.prefix(maxNameLength)).trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty else { return nil }
        let taken = existing.contains { $0.name.compare(name, options: [.caseInsensitive, .diacriticInsensitive]) == .orderedSame }
        return taken ? nil : name
    }
}

/// Seat order around the table: who is on your left and right, whose turn is next.
struct TurnOrder: Sendable {
    let count: Int
    private(set) var current: Int = 0

    init(count: Int, start: Int = 0) {
        self.count = count
        current = count > 0 ? ((start % count) + count) % count : 0
    }

    /// Seats that have already had their turn in the current random cycle.
    private var used: Set<Int> = []

    mutating func advance() {
        guard count > 0 else { return }
        current = (current + 1) % count
    }

    /// Ajustes → Turnos al azar: a random player, never twice until everyone at the table has had a turn.
    mutating func advanceRandomly(using generator: inout some RandomNumberGenerator) {
        guard count > 1 else { return }
        used.insert(current)
        var candidates = (0..<count).filter { !used.contains($0) }
        if candidates.isEmpty {
            // New cycle: everyone again, but never the same player twice in a row.
            used = []
            candidates = (0..<count).filter { $0 != current }
        }
        current = candidates.randomElement(using: &generator) ?? current
    }

    func left(of index: Int) -> Int {
        guard count > 0 else { return 0 }
        return (index + 1) % count
    }

    func right(of index: Int) -> Int {
        guard count > 0 else { return 0 }
        return (index - 1 + count) % count
    }
}
