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
}

enum CustomCardRules {
    static let maxLength = 160

    /// Normalises a custom card: trims, collapses whitespace, adds the game's prefix where it helps.
    static func normalize(_ raw: String, for game: GameKind) -> String? {
        let text = raw.split(whereSeparator: \.isWhitespace).joined(separator: " ")
        guard text.count >= 3 else { return nil }
        let limited = String(text.prefix(maxLength))
        let folded = fold(limited)
        switch game {
        case .neverHave:
            if folded.hasPrefix("yo nunca") { return uppercasedFirst(limited) }
            // «Nunca he ido…» already says it: only «Yo» is missing (never «Yo nunca nunca…»).
            if folded.hasPrefix("nunca ") { return "Yo " + lowercasedFirst(limited) }
            return "Yo nunca " + lowercasedFirst(limited)
        case .mostLikely:
            let body = limited.trimmingCharacters(in: CharacterSet(charactersIn: "¿? "))
            let plain = fold(body)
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
        let isQuestion = text.hasSuffix("?") || text.hasPrefix("¿") || questionWords.contains { fold(body).hasPrefix($0) }
        guard isQuestion, !body.isEmpty else { return uppercasedFirst(text) }
        return "¿" + uppercasedFirst(body) + "?"
    }

    private static func fold(_ text: String) -> String {
        text.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es"))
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
