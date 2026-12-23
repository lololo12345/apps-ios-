import SwiftUI
import UIKit

/// The first time that a screen opens, iOS has to get to know everything there is in it, and that is most of what a finger waits for: from the second
/// time on it takes half as long, or less. So whatever opens from the home has its rehearsal: once, while nobody touches anything, it is made as if it
/// were about to open, in no window at all, and it goes as it came. What iOS has learnt stays.
///
/// Nothing in it finds out. A screen in no window never appears, and dealing a card, starting a clock or listening to the phone's movement all wait
/// for that (see `Workbench.whatNobodySees`).
@MainActor
enum Rehearsal {
    /// Something to rehearse: small enough for nobody to miss the time it takes.
    @MainActor
    struct Piece {
        let name: String
        fileprivate let work: @MainActor (PartySession, TipJar) -> Void

        init(_ name: String, @ViewBuilder _ view: @escaping () -> some View) {
            self.name = name
            work = { session, tips in Rehearsal.make(view(), session: session, tips: tips) }
        }

        /// Something that a screen does the first time, and that cannot be seen by making it.
        init(errand name: String, _ work: @escaping @MainActor () -> Void) {
            self.name = name
            self.work = { _, _ in work() }
        }
    }

    /// Those already rehearsed since the app opened.
    private static var done: Set<String> = []

    /// Everything that opens from the home, what is most likely to be needed soon first.
    /// - Parameters:
    ///   - games: those of the home, in the order of its tiles.
    ///   - warnsOfHot: the first tap on Hot will bring its warning.
    static func pieces(games: [ActiveGame], warnsOfHot: Bool = true) -> [Piece] {
        // The very first thing takes the longest, whatever it is: what nearly every game has goes ahead of them all, in small pieces.
        let basics = [
            Piece("botón") { BigButton(title: "Siguiente", symbol: "arrow.right", tint: Neon.violet) {} },
            // Every letter, in lines that have to be broken somewhere: iOS reads its dictionary to know where a word can be split.
            Piece("carta") {
                PromptCardView(text: "¿Quién de aquí añoraría más a un pingüino? Wenceslao, que hizo mil kilómetros bajo una exhaustiva lluvia con su cachorro.",
                               colors: [Neon.violet, Neon.cyan], eyebrow: "Carta", symbol: "sparkles")
            },
            Piece("barra") { GameScaffold(game: .neverHave, mode: .normal) { Color.clear } controls: { EmptyView() } },
            Piece(errand: "cartas propias") { _ = CustomCard.texts(for: .neverHave, mode: .normal, in: CardStore.container.mainContext) },
        ]
        let hot = warnsOfHot ? [Piece("aviso de Hot") { HotConsentCard {} }] : []
        let rules = [Piece("reglas") { RulesSheet(game: .neverHave, colors: [Neon.cyan, Neon.violet], lexicon: Lexicon(soberMode: false)) }]
        let plays = games.map { game in Piece("juego \(game.kind.rawValue)") { GameRouter(game: game) } }
        let players = [
            Piece("lista") { List { Text("Lista") } },
            Piece("jugadores: nombre") { PlayerEntry() },
            Piece("jugadores: lista") { PlayersView() },
            Piece("jugadores") { HomeSheet(sheet: .players) {} },
        ]
        // The whole sheet comes last: by then most of it is known.
        let settings = [
            Piece("ajustes: aspecto") { AppearanceSettings() },
            Piece("ajustes: juego") { GameSettings() },
            Piece("ajustes: sorbos") { PenaltySettings() },
            Piece("ajustes: tiempos") { TimeSettings() },
            Piece("ajustes: pantalla") { ScreenSettings() },
            Piece("ajustes: contenido") { ContentSettings() },
            Piece("ajustes: hot") { HotSettings() },
            Piece("ajustes: ayuda") { HelpSettings() },
            Piece("ajustes: restablecer") { ResetSettings() },
            Piece("ajustes: propinas") { TipJarSection() },
            Piece("ajustes: responsabilidad") { ResponsibilitySettings() },
            Piece("ajustes") { HomeSheet(sheet: .settings) {} },
        ]
        let score = [Piece("marcador") { HomeSheet(sheet: .scoreboard) {} }]
        let beyondSettings = [Piece("juegos visibles") { GameVisibilityView(rows: 2) }] + CustomCardsView.pieces
        return [basics, Array(plays.prefix(1)), hot, players, rules, Array(plays.dropFirst().prefix(5)), settings, score, Array(plays.dropFirst(6)),
                beyondSettings].flatMap { $0 }
    }

    /// One after another, whenever `isGoodMoment` says so, until the task is cancelled: something opens, and the rest will have to wait.
    static func run(_ pieces: [Piece], session: PartySession, tips: TipJar, isGoodMoment: () -> Bool) async {
        for piece in pieces where !done.contains(piece.name) {
            // Between one and the next, whatever is moving moves on, and a finger that has just landed is heard.
            repeat {
                guard (try? await Task.sleep(for: .milliseconds(60))) != nil else { return }
            } while !isGoodMoment()
            done.insert(piece.name)
            rehearse(piece, session: session, tips: tips)
        }
    }

    static func rehearse(_ piece: Piece, session: PartySession, tips: TipJar) { piece.work(session, tips) }

    private static func make(_ view: some View, session: PartySession, tips: TipJar) {
        let host = UIHostingController(rootView: view.displaySettings(session).environment(session).environment(tips)
            .modelContainer(CardStore.container))
        // As dark and as big as it is going to be: the night, the rims and the plates it paints are kept, and will be the right ones.
        let window = UIApplication.shared.frontWindow
        host.overrideUserInterfaceStyle = window?.traitCollection.userInterfaceStyle ?? .unspecified
        // To say how much room it takes, it has to put itself together.
        _ = host.sizeThatFits(in: window?.bounds.size ?? CGSize(width: 402, height: 874))
    }
}
