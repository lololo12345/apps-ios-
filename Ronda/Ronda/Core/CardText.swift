import Foundation

/// Fills `{1}` and `{2}` in card texts with distinct random players.
enum CardText {
    static func requiredPlayers(_ template: String) -> Int {
        template.contains("{2}") ? 2 : (template.contains("{1}") ? 1 : 0)
    }

    /// `first` is preferred for `{1}` (usually the player whose turn it is).
    static func fill(
        _ template: String,
        players: [Player],
        first: Player? = nil,
        using generator: inout some RandomNumberGenerator
    ) -> (text: String, involved: [Player]) {
        let needed = requiredPlayers(template)
        guard needed > 0, !players.isEmpty else { return (template, []) }
        var pool = players.shuffled(using: &generator)
        var chosen: [Player] = []
        if let first, let index = pool.firstIndex(of: first) {
            chosen.append(pool.remove(at: index))
        }
        while chosen.count < needed, !pool.isEmpty {
            chosen.append(pool.removeFirst())
        }
        var text = template
        for (offset, player) in chosen.enumerated() {
            text = text.replacingOccurrences(of: "{\(offset + 1)}", with: player.name)
        }
        return (text, chosen)
    }
}

/// A dare may say itself what passing costs («…(o bebe 5).», «…, o bebe 4.»). That is then the price on the badge, on the «Pasa» button and in the
/// scoreboard, and the card is left with the dare alone: said in both places, it was said twice, and with two different numbers.
struct PricedCard: Equatable, Sendable {
    let text: String
    /// As written: Ajustes → Castigos scales it later, like any other. Nil when the card says nothing, and it costs what its game always does.
    let price: Int?
}

extension PricedCard {
    /// Only the very end of the card: «si se ríe, bebe 2» is part of the dare.
    private static let tail = #",?\s*\(?\bo (bebe|suma) \d{1,2}( sorbos?| puntos?)?\)?\.?\s*$"#

    init(_ card: String) {
        guard let tail = card.range(of: Self.tail, options: .regularExpression), tail.lowerBound > card.startIndex,
              let price = Int(card[tail].filter(\.isNumber)), price > 0 else {
            self.init(text: card, price: nil)
            return
        }
        let dare = String(card[..<tail.lowerBound])
        // The full stop was after the price; «¿…? (o bebe 3).» needs no other.
        let unfinished = card[tail].contains(".") && !dare.hasSuffix("?") && !dare.hasSuffix("!") && !dare.hasSuffix(".")
        self.init(text: unfinished ? dare + "." : dare, price: price)
    }
}

extension String {
    /// One sentence each, with its full stop: the rules of a game on their sheet.
    var sentences: [String] {
        let parts = components(separatedBy: ". ")
        return parts.enumerated().map { $0.offset < parts.count - 1 ? $0.element + "." : $0.element }
    }

    /// Each number with the word before it: «…y esa persona bebe 1.» never leaves the 1 alone on the last line.
    var tied: String {
        contains(where: \.isNumber) ? replacingOccurrences(of: #" (?=\d)"#, with: "\u{A0}", options: .regularExpression) : self
    }
}

/// Words that change in alcohol-free mode, so every screen stays consistent.
struct Lexicon: Sendable {
    let soberMode: Bool
    /// Ajustes → Castigos: every amount shown goes through it.
    var level: PenaltyLevel = .normal

    /// The amount that is really played for a written penalty.
    func amount(_ count: Int) -> Int { level.apply(count) }

    func sips(_ count: Int) -> String {
        let count = amount(count)
        return soberMode
            ? (count == 1 ? "1 punto" : "\(count) puntos")
            : (count == 1 ? "1 sorbo" : "\(count) sorbos")
    }

    /// "bebe 2 sorbos" / "suma 2 puntos"
    func drink(_ count: Int) -> String {
        soberMode ? "suma \(sips(count))" : "bebe \(sips(count))"
    }

    /// Rewrites built-in card text for alcohol-free mode ("bebe 2" → "suma 2 puntos").
    /// Also scales the amounts written in the text to the penalty level.
    func adapt(_ text: String) -> String {
        var result = text
        // Fast path: most texts contain none of the words that change (every key has one of these fragments).
        if soberMode, Self.soberHints.contains(where: { text.contains($0) }) {
            for (from, to) in Self.soberReplacements {
                result = result.replacingOccurrences(of: from, with: to)
            }
            // Short labels that end in the verb («La minoría bebe»).
            if result.hasSuffix(" bebe") { result = String(result.dropLast(4)) + "suma" }
            // «Reparte 3 sorbos» already says the unit: «Reparte 3 puntos», not «Reparte puntos: 3 puntos».
            if result.contains("Reparte puntos: ") {
                result = result.replacingOccurrences(of: #"Reparte puntos: (\d+ puntos?)"#, with: "Reparte $1", options: .regularExpression)
            }
        }
        return level.scaleAmounts(in: result)
    }

    private static let soberHints = ["eb", "sorbo", "Reparte", "toca"]

    private static let soberReplacements: [(String, String)] = [
        ("nadie bebe.", "nadie suma."), ("ha bebido", "ha sumado"), ("te bebes el bote", "te apuntas el bote"),
        ("sorbos", "puntos"), ("sorbo", "punto"), ("Bebe toda la mesa", "Suma 1 punto toda la mesa"),
        ("beberá contigo", "sumará contigo"), ("bebe también", "suma también"), ("cada vez que bebas", "cada vez que sumes"),
        ("o bebe ", "o suma "), ("Bebe ", "Suma "), ("bebe ", "suma "), ("bebe.", "suma un punto."),
        ("Te tocan 2. Salud.", "Te tocan 2 puntos."), ("te toca 5 de golpe", "te tocan 5 puntos de golpe"),
        ("Bebes ", "Sumas "), ("bebes ", "sumas "), ("Reparte ", "Reparte puntos: "),
        ("bebéis ", "sumáis "), ("bebed ", "sumad "), ("beben ", "suman "), ("o beber ", "o sumar "),
        ("o beba ", "o sume "), ("cuando bebas", "cuando sumes"), ("que beba contigo", "que sume contigo"),
        ("a quien beba por ti", "a quien sume por ti"), ("te toque beber", "te toque sumar"), ("compañero de bebida", "compañero de puntos"),
        ("de los dos beba", "de los dos sume"), ("para no beber", "para no sumar"),
    ]

    var unitTitle: String { soberMode ? "Puntos" : "Sorbos" }
    var drinkVerb: String { soberMode ? "Suma" : "Bebe" }
    var drinkSymbol: String { soberMode ? "star.fill" : "wineglass.fill" }
}

extension Array where Element == String {
    /// «Ana, Leo y Sara», always in Spanish, whatever language the iPhone is in.
    var spanishList: String { formatted(.list(type: .and).locale(Locale(identifier: "es_ES"))) }
}
