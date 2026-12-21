import SwiftUI

struct CircleGameView: View {
    let mode: PartyMode

    @Environment(PartySession.self) private var session
    @Environment(\.calmMotion) private var reduceMotion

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
        GameScaffold(game: .circle, mode: mode) {
            VStack(spacing: 16) {
                Spacer(minLength: 0)
                Text(game?.isFinished == true ? "¡Ronda terminada!" : "Le toca a \(session.currentPlayer?.name ?? "—")")
                    .font(.title3.weight(.bold))
                    .gradientText(colors)
                    .contentTransition(.opacity)
                    .accessibilityIdentifier("circle.player")
                if let game {
                    HStack(spacing: 14) {
                        Label(game.cardsLeft == 1 ? "1 carta" : "\(game.cardsLeft) cartas", systemImage: "rectangle.stack.fill")
                            .contentTransition(.numericText(countsDown: true))
                        Label {
                            Text("Reyes: \(game.kingsDrawn)/4")
                        } icon: {
                            // Another king: the crown is held up.
                            Image(systemName: "crown.fill")
                                .iconMotion(.lift, trigger: game.kingsDrawn)
                        }
                        .foregroundStyle(game.kingsDrawn >= 3 ? Neon.crimson : .secondary)
                        .contentTransition(.numericText())
                    }
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .accessibilityIdentifier("circle.status")
                }

                if let drawn {
                    ZStack {
                        SpanishCardView(card: drawn.card, size: 130)
                            .id(drawn.card.id)
                            .transition(.flip(reduceMotion: reduceMotion))
                    }
                    .frame(height: 130 * 1.45)
                    // One pane for every card: the new rule melts into it and the pane grows or shrinks to fit.
                    VStack(spacing: 8) {
                        if let drawer = drawn.drawer {
                            Text("Carta de \(drawer.name)".uppercased())
                                .font(.footnote.weight(.heavy))
                                .tracking(1.2)
                                .foregroundStyle(.secondary)
                        }
                        Text(drawn.rule.title)
                            .font(.title2.weight(.black))
                            .gradientText(drawn.finalKing ? [Neon.crimson, Neon.orange] : colors)
                        Text(session.lexicon.adapt(drawn.rule.detail))
                            .font(.body)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                        // «Apuntado en el marcador…»
                        if let autoNote {
                            Text(autoNote)
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(Neon.amber.ink)
                        }
                    }
                    .contentTransition(.opacity)
                    .frame(maxWidth: .infinity)
                    .neonCard(colors, padding: 18)
                    .transition(.pop(calm: reduceMotion))
                    .accessibilityIdentifier("circle.rule")
                } else {
                    VStack(spacing: 10) {
                        Image(systemName: "suit.club.fill")
                            .font(.system(size: 64))
                            .gradientText(colors)
                            // The club turns over now and then, like the cards about to come out.
                            .idleIconMotion(.flip, rest: 2.6)
                        Text("Las cartas están en círculo. Por turnos, sacad una y cumplid su norma.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.vertical, 40)
                }
                Spacer(minLength: 0)
            }
            .motion(.spring(duration: 0.6, bounce: 0.24), value: drawn?.card)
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
