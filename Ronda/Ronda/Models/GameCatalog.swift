import SwiftUI

/// The two sections of the home screen.
enum PartyMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case normal
    case hot

    var id: String { rawValue }
    var title: String { self == .normal ? "Normal" : "Hot" }
    var symbol: String { self == .normal ? "party.popper.fill" : "flame.fill" }
}

/// Content intensity inside the Normal section.
enum Intensity: String, CaseIterable, Identifiable, Codable, Sendable {
    case soft
    case party
    /// The questions of Fiesta with those of Hot among them. Only for a group that has said yes to Hot (see `PartySession.mixes`).
    case mix

    var id: String { rawValue }

    var title: String {
        switch self {
        case .soft: "Suave"
        case .party: "Fiesta"
        case .mix: "Mezcla"
        }
    }

    var symbol: String {
        switch self {
        case .soft: "leaf.fill"
        case .party: "music.note"
        case .mix: "shuffle"
        }
    }
}

enum GameKind: String, CaseIterable, Identifiable, Codable, Sendable {
    case neverHave
    case mostLikely
    case truthOrDrink
    case dares
    case bomb
    case higherLower
    case circle
    case duels
    case roulette
    case wouldRather
    case paranoia
    case charades
    case impostor
    case forehead
    case thermometer
    case jury
    case finger
    case confessions

    var id: String { rawValue }

    var title: String {
        switch self {
        case .neverHave: "Yo nunca"
        case .mostLikely: "¿Quién es más probable?"
        case .truthOrDrink: "Verdad o trago"
        case .dares: "Retos"
        case .bomb: "La Bomba"
        case .higherLower: "Mayor o menor"
        case .circle: "El Círculo"
        case .duels: "Duelos"
        case .roulette: "La Ruleta"
        case .wouldRather: "¿Qué prefieres?"
        case .paranoia: "Paranoia"
        case .charades: "Mímica"
        case .impostor: "El Impostor"
        case .forehead: "En la frente"
        case .thermometer: "Termómetro"
        case .jury: "Jurado secreto"
        case .finger: "El Dedo"
        case .confessions: "Confesiones"
        }
    }

    /// The name in a game's top bar, between the close and help buttons: short enough to never be cut.
    var barTitle: String {
        switch self {
        case .mostLikely: "Más probable"
        default: title
        }
    }

    var tagline: String {
        switch self {
        case .neverHave: "Bebe quien sí lo haya hecho"
        case .mostLikely: "A la de 3, todos señaláis"
        case .truthOrDrink: "Contesta o bebe"
        case .dares: "Retos atrevidos entre dos"
        case .bomb: "Pásala antes de que explote"
        case .higherLower: "Adivina con la baraja española"
        case .circle: "Cada carta, una norma"
        case .duels: "Cara a cara en la pantalla"
        case .roulette: "Gira y que decida la suerte"
        case .wouldRather: "La minoría bebe"
        case .paranoia: "Una pregunta secreta y un nombre"
        case .charades: "Represéntalo sin abrir la boca"
        case .impostor: "Todos saben la palabra menos uno"
        case .forehead: "Adivina lo que llevas en la frente"
        case .thermometer: "Una pista y una aguja"
        case .jury: "Votáis en secreto, bebe el elegido"
        case .finger: "Todos un dedo: el móvil decide"
        case .confessions: "Escribe en secreto y adivinad de quién es"
        }
    }

    var symbol: String {
        switch self {
        case .neverHave: "hand.raised.fill"
        case .mostLikely: "person.3.fill"
        case .truthOrDrink: "questionmark.bubble.fill"
        case .dares: "heart.circle.fill"
        case .bomb: "flame.circle.fill"
        case .higherLower: "arrow.up.arrow.down.circle.fill"
        case .circle: "suit.club.fill"
        case .duels: "bolt.horizontal.circle.fill"
        case .roulette: "circle.dashed.inset.filled"
        case .wouldRather: "arrow.left.arrow.right.circle.fill"
        case .paranoia: "eye.trianglebadge.exclamationmark.fill"
        case .charades: "figure.wave"
        case .impostor: "person.fill.questionmark"
        case .forehead: "brain.head.profile.fill"
        case .thermometer: "thermometer.medium"
        case .jury: "checklist"
        case .finger: "hand.point.up.fill"
        case .confessions: "envelope.open.fill"
        }
    }

    var minimumPlayers: Int {
        switch self {
        case .mostLikely, .paranoia, .charades, .wouldRather, .impostor, .jury, .confessions: 3
        case .dares, .duels: 2
        default: 2
        }
    }

    var howToPlay: String {
        switch self {
        case .neverHave: "Sale una frase «Yo nunca…». Quien SÍ lo haya hecho bebe. Marca en la app quién ha bebido para llevar la cuenta y pasa a la siguiente."
        case .mostLikely: "Lee la pregunta en voz alta. A la de 3, todos señaláis a la vez a alguien. Quien reciba más dedos bebe 2. Si hay empate, beben todos los empatados."
        case .truthOrDrink: "Le toca a quien sale en pantalla: o contesta la pregunta con sinceridad, o bebe y pasa."
        case .dares: "La app elige a dos jugadores y un reto. Se puede rechazar siempre: quien no quiera hacerlo bebe lo que pone debajo y no pasa nada."
        case .bomb: "Sale una categoría. Pulsad «Encender» y pasad el móvil diciendo cada uno una palabra. La bomba explota en un momento al azar: quien la tenga, bebe."
        case .higherLower: "Adivina si la siguiente carta será mayor o menor. Cada acierto suma 1 al bote; si fallas o hay empate, te bebes el bote entero. Con 3 aciertos puedes plantarte y pasarle el bote al siguiente."
        case .circle: "Por turnos, sacad una carta de la baraja española. Cada número tiene una norma. Quien saque el cuarto Rey se lleva el castigo final."
        case .duels: "Elegid dos jugadores. Cada uno en su mitad de la pantalla, cara a cara. Quien pierda el minijuego, bebe 2."
        case .roulette: "Gira la ruleta en tu turno y haz lo que salga."
        case .wouldRather: "Sale un dilema con dos opciones. A la de 3, todos votáis a la vez: mano arriba para la de arriba, mano abajo para la de abajo. Quienes queden en minoría beben 1. Si hay empate, nadie bebe."
        case .paranoia: "Quien tenga el móvil lee la pregunta en secreto y dice en voz alta un nombre de la mesa, nada más. La persona nombrada puede quedarse con la duda o beber 2 para que la pregunta se lea en voz alta."
        case .charades: "Quien tenga el turno mira la palabra a escondidas y la representa sin hablar ni hacer sonidos. Si alguien la adivina en 60 segundos, el actor reparte 2. Si no, el actor bebe 2."
        case .impostor: "Pasad el móvil: todos ven la palabra secreta menos uno, el impostor, que solo sabe la categoría. Por turnos, cada uno dice UNA palabra relacionada sin ponérselo fácil al impostor. Después, a la de 3, señalad a quien creáis que es. Si le pilláis y no adivina la palabra, bebe 3; si la adivina, bebéis 1 todos los demás. Si acusáis a un inocente, el impostor se escapa: bebéis 2 todos los demás."
        case .forehead: "Ponte el móvil en la frente con la pantalla hacia los demás. Te dan pistas sin decir la palabra. Si aciertas, inclina el móvil hacia abajo; para pasar, hacia arriba (o toca los botones). Tienes 60 segundos: con 6 aciertos o más repartes 3; con menos de 3, bebes 2."
        case .jury: "Leed la pregunta en voz alta. El móvil pasa de mano en mano y cada uno vota en secreto a alguien de la mesa (no vale votarse). Al final salen los votos, nunca quién votó a quién: el más votado bebe 2 (con empate, todos los empatados)."
        case .finger: "Todos ponéis un dedo en la pantalla a la vez (hasta 5 en un iPhone). Quietos unos segundos y el móvil elige: a uno, que tendrá que cumplir lo que salga, o dos equipos. Si alguien levanta el dedo antes, vuelve a empezar la cuenta."
        case .confessions: "Sale una pregunta y cada uno escribe su respuesta en secreto. Después se leen mezcladas y la mesa intenta adivinar de quién es cada una. Si aciertan, el autor bebe 2; si no, el autor reparte 2."
        case .thermometer: "Sale una escala con dos extremos y un punto secreto que solo ve quien tiene el turno. Esa persona dice en voz alta algo que, para ella, está justo ahí. Entre todos, moved la aguja. En el centro exacto reparte 4; muy cerca, 2; si os vais lejísimos, bebe toda la mesa."
        }
    }

    /// Every game, in the order the app comes with. Both sections follow it (each one with its own games), so a game
    /// moved in one section keeps its place in the other.
    static let standardOrder: [GameKind] = [.neverHave, .mostLikely, .truthOrDrink, .dares, .impostor, .jury, .confessions,
                                            .forehead, .thermometer, .finger, .wouldRather, .paranoia, .charades, .bomb,
                                            .higherLower, .circle, .duels, .roulette]

    /// The section a game can be played in.
    func belongs(to mode: PartyMode) -> Bool {
        switch mode {
        case .normal: self != .dares
        case .hot: self != .higherLower && self != .duels
        }
    }

    /// The games of questions: in Mezcla they have cards of both sections. Retos, which only has them in Hot, comes too.
    var mixes: Bool {
        [.neverHave, .mostLikely, .truthOrDrink, .dares, .wouldRather, .paranoia, .jury, .confessions].contains(self)
    }

    /// Which games belong to each section, in the order the app comes with.
    static func games(for mode: PartyMode) -> [GameKind] {
        standardOrder.filter { $0.belongs(to: mode) }
    }

    var supportsCustomCards: Bool {
        [.neverHave, .mostLikely, .truthOrDrink, .dares].contains(self)
    }

    func gradient(for mode: PartyMode) -> [Color] {
        if mode == .hot {
            switch self {
            case .neverHave: return [Neon.rose, Neon.crimson]
            case .mostLikely: return [Neon.magenta, Neon.rose]
            case .truthOrDrink: return [Neon.crimson, Neon.orange]
            case .dares: return [Neon.rose, Neon.violet]
            case .bomb: return [Neon.orange, Neon.crimson]
            case .roulette: return [Neon.magenta, Neon.crimson]
            case .wouldRather: return [Neon.crimson, Neon.magenta]
            case .paranoia: return [Neon.violet, Neon.rose]
            case .charades: return [Neon.orange, Neon.rose]
            case .impostor: return [Neon.crimson, Neon.violet]
            case .forehead: return [Neon.amber, Neon.rose]
            case .thermometer: return [Neon.violet, Neon.crimson]
            case .jury: return [Neon.magenta, Neon.orange]
            case .finger: return [Neon.rose, Neon.orange]
            case .confessions: return [Neon.crimson, Neon.rose]
            default: return [Neon.crimson, Neon.violet]
            }
        }
        switch self {
        case .neverHave: return [Neon.cyan, Neon.violet]
        case .mostLikely: return [Neon.lime, Neon.cyan]
        case .truthOrDrink: return [Neon.violet, Neon.magenta]
        case .dares: return [Neon.rose, Neon.violet]
        case .bomb: return [Neon.orange, Neon.crimson]
        case .higherLower: return [Neon.amber, Neon.orange]
        case .circle: return [Neon.cyan, Neon.lime]
        case .duels: return [Neon.magenta, Neon.orange]
        case .roulette: return [Neon.violet, Neon.cyan]
        case .wouldRather: return [Neon.cyan, Neon.magenta]
        case .paranoia: return [Neon.magenta, Neon.violet]
        case .charades: return [Neon.amber, Neon.magenta]
        case .impostor: return [Neon.lime, Neon.violet]
        case .forehead: return [Neon.amber, Neon.cyan]
        case .thermometer: return [Neon.cyan, Neon.orange]
        case .jury: return [Neon.violet, Neon.amber]
        case .finger: return [Neon.lime, Neon.magenta]
        case .confessions: return [Neon.rose, Neon.cyan]
        }
    }
}

/// Who is playing, as far as the cards go.
enum Audience: String, CaseIterable, Sendable {
    /// Every card.
    case adults
    /// Adults without alcohol: all but those in which something is really drunk.
    case sober
    /// Somebody has said «soy menor»: only Normal and only Suave, without the few cards there that speak of drinking.
    case minors
}

/// Built-in prompt decks per game, mode and intensity.
enum PromptDecks {
    static func prompts(for game: GameKind, mode: PartyMode, intensity: Intensity, audience: Audience) -> [String] {
        switch audience {
        case .adults:
            return cards(of: game, mode: mode, intensity: intensity)
        case .sober:
            return cards(of: game, mode: mode, intensity: intensity).filter { !withDrinks.contains(DeckMemory.number($0)) }
        case .minors:
            guard GameKind.games(for: .normal).contains(game) else { return [] }
            return cards(of: game, mode: .normal, intensity: .soft).filter { !notForMinors.contains(DeckMemory.number($0)) }
        }
    }

    /// The dozen with the most letters (of a dilemma, its longer side counts): the ones that say whether everything fits. Where a word goes in huge
    /// letters, those with the longest word.
    static func longest(of cards: [String], byWord: Bool = false) -> [String] {
        func letters(_ card: String) -> Int { card.split { $0 == "|" || byWord && $0 == " " }.map(\.count).max() ?? 0 }
        return Array(cards.sorted { letters($0) > letters($1) }.prefix(12))
    }

    private static let withDrinks = Set(CardBank.needsDrinks.map(DeckMemory.number))
    private static let notForMinors = withDrinks.union(CardBank.adultsOnly.map(DeckMemory.number))

    private static func cards(of game: GameKind, mode: PartyMode, intensity: Intensity) -> [String] {
        switch (game, mode) {
        case (.neverHave, .hot): CardBank.neverHot
        case (.neverHave, _): intensity == .soft ? CardBank.neverSoft : CardBank.neverSoft + CardBank.neverParty
        case (.mostLikely, .hot): CardBank.mostLikelyHot
        case (.mostLikely, _): intensity == .soft ? CardBank.mostLikelySoft : CardBank.mostLikelySoft + CardBank.mostLikelyParty
        case (.truthOrDrink, .hot): CardBank.truthHot
        case (.truthOrDrink, _): intensity == .soft ? CardBank.truthSoft : CardBank.truthSoft + CardBank.truthParty
        case (.dares, _): CardBank.daresHot
        case (.bomb, .hot): CardBank.bombHot
        case (.bomb, _): CardBank.bombNormal
        case (.wouldRather, .hot): CardBank.wouldRatherHot
        case (.wouldRather, _): CardBank.wouldRatherNormal
        case (.paranoia, .hot): CardBank.paranoiaHot
        case (.paranoia, _): CardBank.paranoiaNormal
        case (.charades, .hot): CardBank.charadesHot
        case (.charades, _): CardBank.charadesNormal
        case (.impostor, .hot): CardBank.impostorHot
        case (.impostor, _): CardBank.impostorNormal
        case (.forehead, .hot): CardBank.foreheadHot
        case (.forehead, _): CardBank.foreheadNormal
        case (.thermometer, .hot): CardBank.spectrumHot
        case (.thermometer, _): CardBank.spectrumNormal
        case (.jury, .hot): CardBank.juryHot
        case (.jury, _): CardBank.juryNormal
        case (.finger, .hot): CardBank.fingerHot
        case (.finger, _): CardBank.fingerNormal
        case (.confessions, .hot): CardBank.confessionsHot
        case (.confessions, _): CardBank.confessionsNormal
        default: []
        }
    }

    /// Sips for refusing or losing on each card type.
    static func penalty(for game: GameKind, mode: PartyMode) -> Int {
        switch game {
        case .neverHave: 1
        case .mostLikely: 2
        case .truthOrDrink: mode == .hot ? 3 : 2
        case .dares: 3
        case .bomb: 2
        case .duels: 2
        case .wouldRather: 1
        case .paranoia, .charades: 2
        case .impostor: ImpostorRound.impostorPenalty
        case .forehead: 2
        case .thermometer: 1
        case .jury: JuryTally.penalty
        case .finger: 2
        case .confessions: Confession.penalty
        default: 1
        }
    }
}
