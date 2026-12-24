import SwiftUI

struct CircleGameView: View {
    let mode: PartyMode

    @Environment(PartySession.self) private var session
    @Environment(\.calmMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var game: CircleGame?
    @State private var drawn: (card: SpanishCard, rule: CircleGame.Rule, drawer: Player?, finalKing: Bool)?
    @State private var autoNote: String?

    private var colors: [Color] { GameKind.circle.gradient(for: mode) }

    init(mode: PartyMode) {
        self.mode = mode
        var generator = SystemRandomNumberGenerator()
        _game = State(initialValue: CircleGame(hot: mode == .hot, using: &generator))
    }

    var body: some View {
        GameScaffold(game: .circle, mode: mode, locked: drawn != nil && game?.isFinished == false) {
            VStack(spacing: 16) {
                Spacer(minLength: 0)
                Text(turnText)
                    .font(.title3.weight(.bold))
                    .gradientText(colors)
                    .phrase(turnText)
                    .accessibilityIdentifier("circle.player")
                if let game {
                    HStack(spacing: 14) {
                        Label {
                            Rolling(game.cardsLeft == 1 ? "1 carta" : "\(game.cardsLeft) cartas", value: Double(game.cardsLeft))
                        } icon: {
                            Image(systemName: "rectangle.stack.fill")
                                .accessibilityHidden(true)
                        }
                        let kings = "\(game.kingsDrawn)/4"
                        Label {
                            // With very large letters the crown says the rest: with the word too, they shrank next to the cards that are left.
                            Rolling(typeSize.isAccessibilitySize ? kings : "Reyes: \(kings)", value: Double(game.kingsDrawn))
                                .accessibilityLabel("Reyes: \(kings)")
                        } icon: {
                            // Another king: the crown is held up.
                            Image(systemName: "crown.fill")
                                .iconMotion(.lift, trigger: game.kingsDrawn)
                                .accessibilityHidden(true)
                        }
                        .foregroundStyle(game.kingsDrawn >= 3 ? Neon.crimson.ink : Neon.quiet)
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.quiet)
                    .accessibilityIdentifier("circle.status")
                }

                // The deck waits face down: the first card turns over in its place, like all the ones after it.
                ZStack {
                    if let drawn {
                        SpanishCardView(card: drawn.card, size: 130)
                            .id(drawn.card.id)
                            .transition(.flip(reduceMotion: reduceMotion))
                    } else {
                        CardBackView(colors: colors, size: 130)
                            .transition(.flip(reduceMotion: reduceMotion))
                    }
                }
                .frame(height: 130 * 1.45)
                // One pane for all the rules: it grows or shrinks to fit the new one, always downwards. The deck, the turn and the
                // count stay where they are on the table.
                RoomFor {
                    ruleText(drawer: " ", title: " ", detail: Self.longestRule(hot: mode == .hot), note: " ")
                        .padding(18)
                } content: {
                    ruleText(drawer: drawn?.drawer?.name, title: drawn?.rule.title ?? "Las cartas, en círculo",
                             detail: drawn.map { session.lexicon.adapt($0.rule.detail) } ?? "Por turnos, sacad una y cumplid su norma.",
                             note: autoNote)
                        .phrase(drawn?.card.id)
                        .neonCard(colors, padding: 18)
                        .accessibilityIdentifier("circle.rule")
                }
                Spacer(minLength: 0)
            }
        } controls: {
            VStack(spacing: 10) {
                if game?.isFinished == true {
                    BigButton(title: "Nueva ronda", symbol: "arrow.counterclockwise", tint: colors.first ?? Neon.cyan, identifier: "circle.restart") {
                        restart()
                    }
                } else {
                    BigButton(title: "Sacar carta", symbol: "hand.draw.fill", tint: colors.first ?? Neon.cyan, identifier: "circle.draw") {
                        draw()
                    }
                }
            }
        }
        .onAppear { Haptics.prepare() }
    }

    private var turnText: String {
        game?.isFinished == true ? "¡Ronda terminada!" : "Le toca a \(session.currentPlayer?.name ?? "—")"
    }

    /// Whose card it is, its rule and what has gone straight to the scoreboard.
    private func ruleText(drawer: String?, title: String, detail: String, note: String?) -> some View {
        VStack(spacing: 8) {
            if let drawer { Eyebrow("Carta de \(drawer)") }
            Text(title)
                .font(.title2.weight(.black))
                .gradientText(drawn?.finalKing == true ? [Neon.crimson, Neon.orange] : colors)
            Text(detail.tied)
                .font(.body)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            // «Apuntado en el marcador…»
            if let note {
                Text(note)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Neon.amber.ink)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
    }

    private static func longestRule(hot: Bool) -> String {
        (hot ? CircleGame.hotRules : CircleGame.normalRules).values.map(\.detail).max { $0.count < $1.count } ?? ""
    }

    private func restart() {
        var generator = SystemRandomNumberGenerator()
        withAnimation(.smooth(duration: 0.4)) {
            game = CircleGame(hot: mode == .hot, using: &generator)
            drawn = nil
            autoNote = nil
        }
        Haptics.select()
    }

    private func draw() {
        guard var current = game, let result = current.draw() else { return }
        let drawer = session.currentPlayer
        let rule = result.rule
        var notes: [String] = []
        if rule.drawerSips > 0, let drawer {
            session.give(rule.drawerSips, to: drawer)
            notes.append("\(drawer.name): +\(session.lexicon.amount(rule.drawerSips))")
        }
        if rule.everyoneSips > 0 {
            session.everyone(rule.everyoneSips)
            notes.append("Todos: +\(session.lexicon.amount(rule.everyoneSips))")
        }
        // In the normal deck, 4 and 5 send a sip to the neighbours automatically.
        if mode == .normal, let drawer, result.card.rank == 4 || result.card.rank == 5 {
            let target = result.card.rank == 4 ? session.player(leftOf: drawer) : session.player(rightOf: drawer)
            if let target {
                session.give(1, to: target)
                notes.append("\(target.name): +\(session.lexicon.amount(1))")
            }
        }
        result.isFinalKing ? Haptics.boom() : Haptics.tap(.medium)
        withAnimation(.spring(duration: 0.6, bounce: 0.24)) {
            autoNote = notes.isEmpty ? nil : "Apuntado en el marcador · " + notes.joined(separator: " · ")
            game = current
            drawn = (result.card, rule, drawer, result.isFinalKing)
            session.nextTurn()
        }
    }
}
