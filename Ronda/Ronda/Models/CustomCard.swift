import Foundation
import SwiftData

/// A prompt written by the group (inside jokes, local references…), mixed into the built-in deck.
@Model
final class CustomCard {
    var id: UUID = UUID()
    var gameRaw: String = GameKind.neverHave.rawValue
    var modeRaw: String = PartyMode.normal.rawValue
    var text: String = ""
    var createdAt: Date = Date.now

    init(game: GameKind, mode: PartyMode, text: String) {
        self.id = UUID()
        self.gameRaw = game.rawValue
        self.modeRaw = mode.rawValue
        self.text = text
        self.createdAt = .now
    }

    var game: GameKind { GameKind(rawValue: gameRaw) ?? .neverHave }
    var mode: PartyMode { PartyMode(rawValue: modeRaw) ?? .normal }

    /// The group's cards for one game and section, oldest first. Read when needed instead of watched with @Query:
    /// a game never redraws because a card changed somewhere else, and only these cards are loaded.
    static func texts(for game: GameKind, mode: PartyMode, in context: ModelContext) -> [String] {
        let gameRaw = game.rawValue
        let modeRaw = mode.rawValue
        let descriptor = FetchDescriptor<CustomCard>(predicate: #Predicate<CustomCard> { $0.gameRaw == gameRaw && $0.modeRaw == modeRaw },
                                                     sortBy: [SortDescriptor(\.createdAt)])
        return ((try? context.fetch(descriptor)) ?? []).map(\.text)
    }

    /// Adds a pasted list. The list in Mis cartas shows the newest first, so the first card gets the latest time:
    /// the cards keep the order they had in the text.
    static func insert(_ texts: [String], game: GameKind, mode: PartyMode, into context: ModelContext) {
        let now = Date.now
        for (offset, text) in texts.enumerated() {
            let card = CustomCard(game: game, mode: mode, text: text)
            card.createdAt = now.addingTimeInterval(-Double(offset) / 1000)
            context.insert(card)
        }
    }
}

enum CustomCardRules {
    static let maxLength = 160

    /// Normalises a custom card: trims, collapses whitespace, adds the game's prefix where it helps.
    static func normalize(_ raw: String, for game: GameKind) -> String? {
        let text = raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard text.count >= 3 else { return nil }
        let limited = String(text.prefix(maxLength))
        switch game {
        case .neverHave:
            // A statement, never a question: «¿Yo nunca he ido a Ibiza?» → «Yo nunca he ido a Ibiza».
            let body = limited.hasPrefix("¿") || limited.hasSuffix("?")
                ? limited.trimmingCharacters(in: CharacterSet(charactersIn: "¿? "))
                : limited
            guard body.count >= 3 else { return nil }
            let plain = foldedStart(body)
            if plain.hasPrefix("yo nunca") { return uppercasedFirst(body) }
            // «Nunca he ido…» already says it: only «Yo» is missing (never «Yo nunca nunca…»).
            if plain.hasPrefix("nunca ") { return "Yo " + lowercasedFirst(body) }
            return "Yo nunca " + lowercasedFirst(body)
        case .mostLikely:
            let body = limited.trimmingCharacters(in: CharacterSet(charactersIn: "¿? "))
            let plain = foldedStart(body)
            if plain.hasPrefix("quien") {
                // Always a full Spanish question, «¿Quién…?», however it was typed («quien», «QUIEN», no marks).
                return "¿Quién" + body.dropFirst(5) + "?"
            }
            // «Es más probable que…» already has the start of the question: only «¿Quién» is missing.
            for start in ["es mas probable que ", "mas probable que "] where plain.hasPrefix(start) {
                return "¿Quién es más probable que " + body.dropFirst(start.count) + "?"
            }
            return "¿Quién es más probable que " + lowercasedFirst(body) + "?"
        case .truthOrDrink:
            return question(limited)
        default:
            return uppercasedFirst(limited)
        }
    }

    // MARK: - Many cards at once

    /// What a pasted text gives: the new cards, ready for the game, and how many were already there.
    struct Batch: Equatable, Sendable {
        var cards: [String] = []
        /// Already in the game, or twice in the text.
        var repeated = 0
    }

    /// A long text with many cards — one per line, a numbered or bulleted list, several questions one after
    /// another — split into cards for the game, in order and without repeats.
    static func batch(from raw: String, for game: GameKind, existing: [String] = []) -> Batch {
        batch(from: raw, for: game, known: keys(of: existing))
    }

    /// The cards already in a game, the way `batch` compares them. Worked out once per game, not on every keystroke.
    static func keys(of existing: [String]) -> Set<String> {
        Set(existing.map(fold))
    }

    static func batch(from raw: String, for game: GameKind, known: Set<String>) -> Batch {
        var batch = Batch()
        var seen = known
        for piece in pieces(of: raw, for: game) {
            guard let card = normalize(piece, for: game) else { continue }
            if seen.insert(fold(card)).inserted {
                batch.cards.append(card)
            } else {
                batch.repeated += 1
            }
        }
        return batch
    }

    /// «Añadidas 78 cartas. 2 repetidas se han quitado.»
    static func summary(of batch: Batch) -> String {
        if batch.cards.isEmpty {
            return batch.repeated == 1 ? "Esa carta ya la tenías en este juego."
                : "Ya tenías esas \(batch.repeated) cartas en este juego."
        }
        var text = batch.cards.count == 1 ? "Añadida 1 carta." : "Añadidas \(batch.cards.count) cartas."
        if batch.repeated > 0 {
            text += batch.repeated == 1 ? " 1 repetida se ha quitado." : " \(batch.repeated) repetidas se han quitado."
        }
        return text
    }

    /// The game a pasted list was written for, when 7 of every 10 pieces say so: «Yo nunca…», «¿Quién es más
    /// probable…?» or plain questions. Retos can't be told apart from the rest.
    static func guessGame(for raw: String) -> GameKind? {
        let pieces = pieces(of: raw, for: .dares)
        guard pieces.count >= 3 else { return nil }
        // Each start folded once for the three games.
        let starts = pieces.map(start(of:))
        return [GameKind.neverHave, .mostLikely, .truthOrDrink].first { game in
            zip(pieces, starts).count(where: { looksLike($0, start: $1, game) }) * 10 >= pieces.count * 7
        }
    }

    /// The pieces of a pasted text, cleaned but not yet normalised.
    static func pieces(of raw: String, for game: GameKind) -> [String] {
        let separators = separators(for: game)
        var items: [(text: String, listed: Bool)] = []
        for line in raw.components(separatedBy: .newlines) {
            let listed = isListItem(line)
            var parts = [line]
            for separator in separators {
                parts = parts.flatMap { separator.mayMatch($0) ? split($0, at: separator.expression) : [$0] }
            }
            for part in parts {
                let text = cleaned(part)
                // «Aquí tienes 80 preguntas:», «PICANTES:»… are titles, not cards.
                if text.count >= 3, !(text.hasSuffix(":") && !text.contains("?")) {
                    items.append((text, listed))
                }
            }
        }
        // A list copied from a chat comes with some chatter around it («Aquí tienes 80 preguntas.», «Nivel 1»,
        // «¡Que os divirtáis!»). In a numbered or bulleted list, that's every line without a number or a bullet;
        // otherwise, when most lines clearly belong to the game, the lines before and after them that don't.
        guard items.count >= 3 else { return items.map(\.text) }
        if items.count(where: \.listed) * 5 >= items.count * 3 {
            return items.filter(\.listed).map(\.text)
        }
        // Verdad o trago mixes questions and orders: there half the lines are enough.
        let matching = items.count(where: { looksLike($0.text, game) })
        guard game != .dares, matching * (game == .truthOrDrink ? 2 : 5) >= items.count * (game == .truthOrDrink ? 1 : 3) else {
            return items.map(\.text)
        }
        func isChatter(_ text: String) -> Bool {
            guard !looksLike(text, game) else { return false }
            // Verdad o trago also takes orders («Cuenta tu peor cita»): there only exclamations are chatter.
            return game != .truthOrDrink || text.hasPrefix("¡") || text.hasSuffix("!")
        }
        while let first = items.first, isChatter(first.text) { items.removeFirst() }
        while let last = items.last, isChatter(last.text) { items.removeLast() }
        return items.map(\.text)
    }

    /// A line that starts with a number or a bullet («1.», «2)», «-», «•», «🔥»), markdown aside.
    private static func isListItem(_ line: String) -> Bool {
        let start = line.trimmingCharacters(in: markdownEdges)
        guard let first = start.first else { return false }
        return isBullet(first) || numberMark(in: start) != nil
    }

    /// Where one line holds more than one card. Compiled once (an NSRegularExpression is immutable and can be
    /// shared between threads), and only tried on text that has the character it needs: most lines don't.
    private struct Separator: @unchecked Sendable {
        let expression: NSRegularExpression
        let needs: @Sendable (Unicode.Scalar) -> Bool

        init(_ pattern: String, needs: @escaping @Sendable (Unicode.Scalar) -> Bool) {
            expression = try! NSRegularExpression(pattern: pattern)
            self.needs = needs
        }

        func mayMatch(_ text: String) -> Bool {
            text.unicodeScalars.contains(where: needs)
        }
    }

    /// «… 2. Yo nunca…», «… 3) ¿Quién…»: a numbered list written on a single line.
    private static let numberedRun = Separator(#"(?<=\S)\s+\(?\d{1,4}[.)]\s+(?=[¿¡"“«\p{Lu}])"#) { $0.properties.numericType == .decimal }
    /// «¿Cuál…? ¿Con quién…?»
    private static let questionRun = Separator(#"(?<=\?)\s*(?=¿)"#) { $0 == "¿" }
    private static let neverHaveRun = Separator(#"(?<=[.!?…;])\s+(?=(?i:yo\s+nunca\b)|Nunca\s)"#) { ".!?…;".unicodeScalars.contains($0) }
    private static let mostLikelyRun = Separator(#"(?<=[.!?…;])\s+(?=(?i:qui[eé]n\s|es\s+m[aá]s\s+probable))"#) { ".!?…;".unicodeScalars.contains($0) }
    /// Questions typed without «¿»: «Cuál es tu miedo? Con quién te liarías?»
    private static let truthRun = Separator(#"(?<=\?)\s+(?=\p{Lu})"#) { $0 == "?" }

    private static func separators(for game: GameKind) -> [Separator] {
        switch game {
        case .neverHave: [numberedRun, questionRun, neverHaveRun]
        case .mostLikely: [numberedRun, questionRun, mostLikelyRun]
        case .truthOrDrink: [numberedRun, questionRun, truthRun]
        default: [numberedRun, questionRun]
        }
    }

    private static func split(_ text: String, at separator: NSRegularExpression) -> [String] {
        let whole = text as NSString
        var parts: [String] = []
        var start = 0
        for match in separator.matches(in: text, range: NSRange(location: 0, length: whole.length)) {
            parts.append(whole.substring(with: NSRange(location: start, length: match.range.location - start)))
            start = match.range.location + match.range.length
        }
        parts.append(whole.substring(from: start))
        return parts
    }

    /// Without what lists and chats put around a card: bullets, numbers, emoji in front, markdown, quotes.
    private static func cleaned(_ raw: String) -> String {
        var text = raw
        var previous: String
        repeat {
            previous = text
            text = text.trimmingCharacters(in: listEdges)
            // Emoji and symbols used as bullets («🔥 Yo nunca…»). Cards may start with «¿», «¡», «{1}» or a quote.
            while let first = text.first, isBullet(first) {
                text.removeFirst()
            }
            // «1.», «2)», «(3)», «4 -», «5:»
            if let number = numberMark(in: text) {
                text.removeFirst(number)
                text = text.trimmingCharacters(in: .whitespaces)
            }
        } while text != previous
        text = text.trimmingCharacters(in: quoteEdges)
        return text.trimmingCharacters(in: commaEdges)
    }

    private static let markdownEdges = CharacterSet(charactersIn: "*#_").union(.whitespaces)
    private static let listEdges = CharacterSet(charactersIn: "*#_>•·▪◦‣●○■□-–—+|").union(.whitespaces)
    private static let quoteEdges = CharacterSet(charactersIn: "\"“”«»").union(.whitespaces)
    private static let commaEdges = CharacterSet(charactersIn: ",;").union(.whitespaces)
    private static let openingMarks = CharacterSet(charactersIn: "¿¡ ")
    private static let questionMarks = CharacterSet(charactersIn: "¿?. ")

    /// Emoji and symbols put in front of a card, keycaps included («1️⃣»). A card may start with «¿», «¡», «{1}», «(» or a quote.
    private static func isBullet(_ character: Character) -> Bool {
        if character.unicodeScalars.contains("\u{20E3}") { return true }
        return !(character.isLetter || character.isNumber || "¿¡{\"“«(".contains(character))
    }

    /// Whether a piece reads like a card of the game.
    private static func looksLike(_ piece: String, _ game: GameKind) -> Bool {
        switch game {
        case .neverHave, .mostLikely: looksLike(piece, start: start(of: piece), game)
        case .truthOrDrink: isQuestion(piece)
        default: true
        }
    }

    /// The same, with the start of the piece already folded (`start(of:)`).
    private static func looksLike(_ piece: String, start plain: String, _ game: GameKind) -> Bool {
        switch game {
        case .neverHave: plain.hasPrefix("yo nunca") || plain.hasPrefix("nunca ")
        case .mostLikely: plain.hasPrefix("quien") || plain.hasPrefix("es mas probable") || plain.hasPrefix("mas probable")
        case .truthOrDrink: isQuestion(piece)
        default: true
        }
    }

    /// How a piece starts, without «¿», «¡» or spaces, and without capitals or accents.
    private static func start(of piece: String) -> String {
        foldedStart(piece.trimmingCharacters(in: openingMarks))
    }

    /// The same card already written (ignoring capitals and accents): adding it twice would only repeat it.
    static func isDuplicate(_ text: String, of existing: [String]) -> Bool {
        let key = fold(text)
        return existing.contains { fold($0) == key }
    }

    /// Words that open a question in Spanish, without accents.
    private static let questionWords = ["que ", "cual ", "cuales ", "quien ", "quienes ", "como ", "cuando ", "donde ",
                                        "cuanto", "cuanta", "por que ", "a quien ", "con quien ", "de quien ",
                                        "para que ", "a que ", "en que ", "de que "]

    /// Verdad o trago: a question gets both marks («cuál es tu miedo» → «¿Cuál es tu miedo?»); anything else
    /// («Cuenta tu peor cita») only a capital letter.
    private static func question(_ text: String) -> String {
        let body = text.trimmingCharacters(in: CharacterSet(charactersIn: "¿?. "))
        guard isQuestion(text), !body.isEmpty else { return uppercasedFirst(text) }
        return "¿" + uppercasedFirst(body) + "?"
    }

    private static func isQuestion(_ text: String) -> Bool {
        if text.hasSuffix("?") || text.hasPrefix("¿") { return true }
        // Folded once, not once per word: this runs for every line of a pasted list.
        let plain = foldedStart(text.trimmingCharacters(in: questionMarks))
        return questionWords.contains { plain.hasPrefix($0) }
    }

    /// How many characters a list number takes at the start: «1.», «2)», «(3)», «4 -», «1000:». Checked by hand:
    /// a regular expression per line made a long list slow to preview while typing.
    private static func numberMark(in text: String) -> Int? {
        var index = text.startIndex
        var length = 0
        func step() {
            index = text.index(after: index)
            length += 1
        }
        if index < text.endIndex, text[index] == "(" { step() }
        var digits = 0
        while index < text.endIndex, text[index].isASCII, text[index].isNumber, digits < 4 {
            step()
            digits += 1
        }
        guard digits > 0 else { return nil }
        while index < text.endIndex, text[index] == " " { step() }
        guard index < text.endIndex, ".)-:º".contains(text[index]) else { return nil }
        step()
        return length
    }

    private static let spanish = Locale(identifier: "es")

    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: spanish)
    }

    /// The first characters folded: enough for every start that is compared («es mas probable que »), and much
    /// quicker than folding a whole card.
    private static func foldedStart(_ text: String) -> String {
        fold(String(text.prefix(32)))
    }

    private static func lowercasedFirst(_ text: String) -> String {
        guard let first = text.first else { return text }
        return first.lowercased() + text.dropFirst()
    }

    /// «cántale algo a {2}» → «Cántale algo a {2}». Starts that are not letters («¿», «{1}») stay as they are.
    private static func uppercasedFirst(_ text: String) -> String {
        guard let first = text.first, first.isLetter else { return text }
        return first.uppercased() + text.dropFirst()
    }
}
