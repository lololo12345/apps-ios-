import Foundation

/// What a game of questions deals from: the cards of its section or, in Mezcla, those of Fiesta and those of Hot, as many of one as of the other
/// however many each has, and nobody knows which one comes next.
///
/// Each deck keeps its own memory: a card that has come out in Mezcla has come out in Fiesta, or in Hot, too.
struct GameDeck {
    struct Card: Equatable {
        var text = ""
        /// The section it comes from. None yet: the blank one there is until the first is dealt.
        var mode: PartyMode?
    }

    private var decks: [(mode: PartyMode, cards: CardDeck)]
    /// Which deck each of the next cards comes from.
    private var coming: [Int] = []
    private let inOrder: Bool

    init() { self.init([]) }

    /// - Parameter inOrder: one of each, starting with the first, and no surprises: for the screenshots.
    init(_ decks: [(mode: PartyMode, cards: CardDeck)], inOrder: Bool = false) {
        self.decks = decks.filter { $0.cards.count > 0 }
        self.inOrder = inOrder
    }

    /// There are cards of both sections.
    var isMixed: Bool { decks.count > 1 }

    mutating func draw() -> Card? {
        guard !decks.isEmpty else { return nil }
        // By fours, two and two: never more than four of the same in a row, and no way to guess.
        if coming.isEmpty {
            let hand = decks.indices.flatMap { [$0, $0] }
            coming = inOrder ? decks.indices.reversed() : hand.shuffled()
        }
        let index = coming.removeLast()
        return decks[index].cards.draw().map { Card(text: $0, mode: decks[index].mode) }
    }
}
