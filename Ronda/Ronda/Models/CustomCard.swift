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

    /// Whether a text has grown the way it does with a list that is pasted: several lines in one go. A sentence that is dictated comes in one go too,
    /// after the lines already there.
    static func looksPasted(_ new: String, over old: String) -> Bool {
        guard new.utf8.count > old.utf8.count + 40 else { return false }
        func lines(in text: String) -> Int { text.count(where: \.isNewline) }
        return lines(in: new) > lines(in: old)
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
        /// «Yo nunca he…» or «¿Quién es más probable que…?» over a list with only the rest of each card.
        var opening: (text: String, game: GameKind)?
        /// The cards of the line before, if it was a row of a table (its header, when a «|---|---|» follows).
        var tableRow: Range<Int>?
        for line in raw.components(separatedBy: .newlines) {
            var line = line
            var listed = isListItem(line)
            // A markdown table, «| 1 | ¿Cuál…? |»: the card is its longest cell.
            let isTable = line.first(where: { !$0.isWhitespace }) == "|"
            if isTable {
                let cells = line.split(separator: "|").map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
                if cells.allSatisfy({ cell in cell.allSatisfy { $0 == "-" || $0 == ":" } }) {
                    if let header = tableRow { items.removeSubrange(header) }
                    tableRow = nil
                    continue
                }
                line = cells.max { $0.count < $1.count } ?? ""
                listed = true
            }
            let first = items.count
            var parts = [line]
            for separator in separators {
                parts = parts.flatMap { separator.mayMatch($0) ? split($0, at: separator.expression) : [$0] }
            }
            for part in parts {
                var text = cleaned(part)
                if let stem = stem(text) {
                    opening = stem
                    continue
                }
                // «Aquí tienes 80 preguntas:», «PICANTES:»… are titles, not cards.
                guard text.count >= 3, !(text.hasSuffix(":") && !text.contains("?")) else { continue }
                // Under «Yo nunca he…», «ido a Ibiza» is «Yo nunca he ido a Ibiza». Exclamations are chatter.
                if let opening, !looksLike(text, opening.game), !text.hasPrefix("¡"), !text.hasSuffix("!") {
                    text = opening.text + " " + text
                }
                items.append((text, listed))
            }
            tableRow = isTable ? first..<items.count : nil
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
        let start = line.drop(while: \.isWhitespace)
        // «1.», «#3», «Pregunta 4:», «a)»
        if numberMark(in: start) != nil { return true }
        let rest = start.drop { $0.isWhitespace || $0 == "*" || $0 == "#" || $0 == "_" }
        guard let first = rest.first else { return false }
        return isBullet(first) || numberMark(in: rest) != nil
    }

    /// A regular expression compiled once (an NSRegularExpression is immutable and can be shared between threads),
    /// and only tried on text that has the character it needs: most lines don't.
    private struct Pattern: @unchecked Sendable {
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

    // Where one line holds more than one card.
    /// «… 2. Yo nunca…», «… 3) ¿Quién…»: a numbered list written on a single line.
    private static let numberedRun = Pattern(#"(?<=\S)\s+\(?\d{1,4}[.)]\s+(?=[¿¡"“«\p{Lu}])"#) { $0.properties.numericType == .decimal }
    /// «¿Cuál…? ¿Con quién…?»
    private static let questionRun = Pattern(#"(?<=\?)\s*(?=¿)"#) { $0 == "¿" }
    private static let neverHaveRun = Pattern(#"(?<=[.!?…;])\s+(?=(?i:yo\s+nunca\b)|Nunca\s)"#) { ".!?…;".unicodeScalars.contains($0) }
    private static let mostLikelyRun = Pattern(#"(?<=[.!?…;])\s+(?=(?i:qui[eé]n\s|es\s+m[aá]s\s+probable))"#) { ".!?…;".unicodeScalars.contains($0) }
    /// Questions typed without «¿»: «Cuál es tu miedo? Con quién te liarías?»
    private static let truthRun = Pattern(#"(?<=\?)\s+(?=\p{Lu})"#) { $0 == "?" }

    private static func separators(for game: GameKind) -> [Pattern] {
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
        var text = withoutEmphasis(raw)
        var previous: String
        repeat {
            previous = text
            // «1.», «2)», «(3)», «4 -», «5/», «#6», «Pregunta 7:», «a)». Before the edges, which would take the «#».
            let start = text.drop(while: \.isWhitespace)
            if let number = numberMark(in: start) {
                text = String(start.dropFirst(number))
            }
            text = text.trimmingCharacters(in: listEdges)
            // Checklists: «- [ ] Yo nunca…», «- [x] …».
            if text.first == "[", let box = ["[ ]", "[x]", "[X]", "[]"].first(where: text.hasPrefix) {
                text.removeFirst(box.count)
            }
            // Emoji and symbols used as bullets («🔥 Yo nunca…»). Cards may start with «¿», «¡», «{1}» or a quote.
            while let first = text.first, isBullet(first) {
                text.removeFirst()
            }
        } while text != previous
        text = text.trimmingCharacters(in: quoteEdges)
        return text.trimmingCharacters(in: commaEdges)
    }

    /// Markdown emphasis anywhere in a card: «**Yo nunca** he…», «*Yo nunca* he…», «`…`». A lone asterisk
    /// («p*ta») stays.
    private static func withoutEmphasis(_ raw: String) -> String {
        guard raw.utf8.contains(where: { $0 == UInt8(ascii: "*") || $0 == UInt8(ascii: "_") || $0 == UInt8(ascii: "`") }) else {
            return raw
        }
        var text = raw.replacingOccurrences(of: "**", with: "").replacingOccurrences(of: "__", with: "")
        text.removeAll { $0 == "`" }
        guard emphasis.mayMatch(text) else { return text }
        let whole = NSRange(location: 0, length: (text as NSString).length)
        return emphasis.expression.stringByReplacingMatches(in: text, range: whole, withTemplate: "$1")
    }

    private static let emphasis = Pattern(#"(?<![\p{L}\p{N}*])\*(?=[^\s*])([^*]+?)(?<=[^\s*])\*(?![\p{L}\p{N}*])"#) { $0 == "*" }

    /// A line with only the start of the cards under it: «Yo nunca he…», «¿Quién es más probable que…?»,
    /// «Yo nunca:». Gives that start, and its game.
    private static func stem(_ text: String) -> (text: String, game: GameKind)? {
        var body = Substring(text)
        while let last = body.last, last == "?" || last == " " { body.removeLast() }
        guard body.hasSuffix("...") || body.hasSuffix("…") || body.hasSuffix(":") else { return nil }
        let opening = body.trimmingCharacters(in: stemEdges)
        guard opening.count <= 32, let game = stems[fold(opening)] else { return nil }
        return (opening, game)
    }

    private static let stems: [String: GameKind] = [
        "yo nunca": .neverHave, "yo nunca he": .neverHave, "yo nunca me he": .neverHave, "yo nunca nunca": .neverHave,
        "yo nunca jamas": .neverHave, "nunca he": .neverHave,
        "quien": .mostLikely, "quien es mas probable": .mostLikely, "quien es mas probable que": .mostLikely,
        "quien es el mas probable que": .mostLikely, "quien seria mas probable que": .mostLikely,
        "es mas probable que": .mostLikely, "quien de nosotros": .mostLikely, "quien de aqui": .mostLikely,
        "quien de la mesa": .mostLikely,
    ]

    private static let stemEdges = CharacterSet(charactersIn: ".…:¿?¡ ")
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

    /// How many characters a list number takes at the start: «1.», «2)», «(3)», «4 -», «5/», «1000:», «#6»,
    /// «Nº 7», «Pregunta 8:», «Reto 9», «a)». Checked by hand: a regular expression per line made a long list slow
    /// to preview while typing.
    private static func numberMark(in text: Substring) -> Int? {
        guard let first = text.first, first.isASCII else { return nil }
        var index = text.startIndex
        var length = 0
        func step() {
            index = text.index(after: index)
            length += 1
        }
        func skipSpaces() {
            while index < text.endIndex, text[index] == " " { step() }
        }
        // «a)», «B)»: a letter for a number.
        if first.isLetter {
            let second = text.index(after: index)
            if second < text.endIndex, text[second] == ")" {
                let third = text.index(after: second)
                return third < text.endIndex && text[third].isWhitespace ? 2 : nil
            }
        }
        // A word before the number: then the number needs no mark after it («#1 Yo nunca…», «Reto 2 Baila…»).
        var labelled = false
        if first == "#" {
            step()
            labelled = true
        } else if "pPrRcCfFoOnN".contains(first), let label = numberLabels.first(where: { text.starts(withLabel: $0) }) {
            for _ in 0..<label.count { step() }
            labelled = true
            skipSpaces()
        } else if first == "(" {
            step()
        }
        var digits = 0
        while index < text.endIndex, text[index].isASCII, text[index].isNumber, digits < 4 {
            step()
            digits += 1
        }
        guard digits > 0 else { return nil }
        let number = length
        let afterNumber = index
        skipSpaces()
        if index < text.endIndex, ".)-:º/ª".contains(text[index]) { return length + 1 }
        guard labelled, afterNumber == text.endIndex || text[afterNumber].isWhitespace else { return nil }
        return number
    }

    /// Words put before a list number («Pregunta 3: …»). Not «Prueba» or «Número»: cards start with them
    /// («Prueba 3 chupitos…»).
    private static let numberLabels = ["pregunta", "reto", "carta", "frase", "opción", "opcion", "nº", "n.º", "n°"]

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

private extension Substring {
    /// Starts with the label (in any case), followed by a space or a digit: «Pregunta 3», «nº4».
    func starts(withLabel label: String) -> Bool {
        var index = startIndex
        for letter in label {
            guard index < endIndex, self[index] == letter || self[index].lowercased() == String(letter) else { return false }
            index = self.index(after: index)
        }
        return index < endIndex && (self[index] == " " || self[index].isNumber)
    }
}
