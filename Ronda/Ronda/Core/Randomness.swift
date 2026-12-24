import Foundation

/// Deterministic generator (SplitMix64) so game logic can be tested with fixed seeds.
struct SeededGenerator: RandomNumberGenerator, Sendable {
    private var state: UInt64

    init(seed: UInt64) {
        state = seed
    }

    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// Draws items in random order without repeating any until all have been used, then reshuffles.
/// Avoids the classic party-game annoyance of seeing the same card twice in a night.
struct ShuffledDeck<Element> {
    private(set) var items: [Element]
    private var order: [Int] = []
    private(set) var drawnCount = 0

    init(_ items: [Element]) {
        self.items = items
    }

    /// Cards already played (`playedAt` says yes to their position) go to the back of the first round, so a new night starts with the ones nobody
    /// has seen yet. After that first round the deck reshuffles normally. Every card is asked once: a game opens with up to two thousand of them.
    init(_ items: [Element], playedAt: (Int) -> Bool, using generator: inout some RandomNumberGenerator) {
        self.items = items
        var fresh: [Int] = []
        var old: [Int] = []
        fresh.reserveCapacity(items.count)
        for index in items.indices {
            if playedAt(index) { old.append(index) } else { fresh.append(index) }
        }
        // `draw` takes from the end: old cards first in the array, fresh ones last.
        order = old.shuffled(using: &generator) + fresh.shuffled(using: &generator)
    }

    var isEmpty: Bool { items.isEmpty }
    var remainingInCycle: Int { order.count }

    mutating func draw(using generator: inout some RandomNumberGenerator) -> Element? {
        guard !items.isEmpty else { return nil }
        if order.isEmpty {
            order = Array(items.indices).shuffled(using: &generator)
        }
        drawnCount += 1
        return items[order.removeLast()]
    }

    mutating func draw() -> Element? {
        var generator = SystemRandomNumberGenerator()
        return draw(using: &generator)
    }
}

/// Remembers which cards of each deck have come out, across games and app launches, so no card repeats until
/// the whole deck has been played. Cards are stored as short fingerprints, not text.
struct DeckMemory: @unchecked Sendable {
    private let defaults: UserDefaults?

    /// `nil` defaults keeps nothing (UI tests start every game the same way).
    init(defaults: UserDefaults?) {
        self.defaults = defaults
    }

    private static let uiTesting = ProcessInfo.processInfo.arguments.contains("-uiTesting")

    static var standard: DeckMemory {
        DeckMemory(defaults: uiTesting ? nil : .standard)
    }

    /// Writes go to a background queue (in order): dealing a card never waits for the played list to be stored.
    private static let writer = DispatchQueue(label: "ronda.deck-memory", qos: .utility)

    /// The card as a number. Looking up a whole deck this way takes a fraction of the time that the texts would: to compare two of them Swift
    /// first puts every accent in order.
    static func number(_ card: String) -> UInt64 {
        var hash: UInt64 = 0xCBF2_9CE4_8422_2325
        for byte in card.utf8 { hash = (hash ^ UInt64(byte)) &* 0x100_0000_01B3 }
        return hash
    }

    private func storageKey(_ deck: String) -> String { "deck.seen." + deck }

    /// On disk each number goes as text, in base 36: as the first version kept them, and as they are on every iPhone that has played.
    private static let radix = 36

    /// The cards of a deck that have come out, as numbers.
    func seen(in deck: String) -> Set<UInt64> {
        guard let defaults else { return [] }
        // Any write still queued lands first: what was just dealt always counts as played.
        Self.writer.sync {}
        return Set((defaults.stringArray(forKey: storageKey(deck)) ?? []).compactMap { UInt64($0, radix: Self.radix) })
    }

    /// Notes a card as played; once every card of the deck has come out, the memory starts over. `played` are the ones of that deck, already in
    /// memory: nothing is read back from disk while a card is dealt.
    func remember(_ card: String, in key: String, deckSize: Int, played: inout Set<UInt64>) {
        guard let defaults else { return }
        played.insert(Self.number(card))
        if played.count >= deckSize { played = [] }
        // The set goes as it is (copying it is free) and becomes a list on the writer: dealing a card never walks
        // a thousand of them on the main thread.
        let snapshot = played, storage = storageKey(key)
        nonisolated(unsafe) let target = defaults
        Self.writer.async { target.set(snapshot.map { String($0, radix: Self.radix) }, forKey: storage) }
    }

    func forgetAll() {
        guard let defaults else { return }
        // Pending writes land first, so nothing reappears after the reset.
        Self.writer.sync {}
        for key in defaults.dictionaryRepresentation().keys where key.hasPrefix("deck.seen.") {
            defaults.removeObject(forKey: key)
        }
    }
}

/// A game's deck of cards that remembers, across nights, which cards have already come out.
struct CardDeck {
    private var deck: ShuffledDeck<String>
    private let key: String
    private let memory: DeckMemory
    /// The played cards, read once when the game opens and kept up to date in memory.
    private var played: Set<UInt64>

    init() {
        deck = ShuffledDeck([])
        key = ""
        memory = DeckMemory(defaults: nil)
        played = []
    }

    init(_ cards: [String], key: String, memory: DeckMemory = .standard) {
        self.key = key
        self.memory = memory
        // This runs as the game opens, while the zoom starts. The system is asked for one number, and the rest come from it: asked for one a card,
        // it took longer than everything else.
        var generator = SeededGenerator(seed: .random(in: .min ... .max))
        let stored = memory.seen(in: key)
        // Nothing played yet: no card is even read.
        guard !stored.isEmpty else {
            deck = ShuffledDeck(cards, playedAt: { _ in false }, using: &generator)
            played = []
            return
        }
        // Only the ones still in the deck: an edited card, or a deleted custom one, never makes the memory think that the whole deck has come out
        // before it really has.
        var seen = Set<UInt64>(minimumCapacity: stored.count)
        deck = ShuffledDeck(cards, playedAt: {
            let number = DeckMemory.number(cards[$0])
            guard stored.contains(number) else { return false }
            seen.insert(number)
            return true
        }, using: &generator)
        played = seen
    }

    var count: Int { deck.items.count }

    mutating func draw() -> String? {
        guard let card = deck.draw() else { return nil }
        memory.remember(card, in: key, deckSize: deck.items.count, played: &played)
        return card
    }
}

enum DeckKey {
    static func of(_ game: String, mode: String, intensity: String) -> String { "\(game).\(mode).\(intensity)" }
}
