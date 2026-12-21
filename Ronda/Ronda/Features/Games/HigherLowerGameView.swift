import SwiftUI

struct HigherLowerGameView: View {
    @Environment(PartySession.self) private var session
    @Environment(\.calmMotion) private var reduceMotion

    /// Built up front so the first frame (during the zoom-in) already shows a card.
    @State private var game: HigherLowerGame?
    @State private var message: (text: String, good: Bool)?

    init() {
        var generator = SystemRandomNumberGenerator()
        _game = State(initialValue: HigherLowerGame(using: &generator))
    }

    private let colors = GameKind.higherLower.gradient(for: .normal)

    var body: some View {
        GameScaffold(game: .higherLower, mode: .normal) {
            VStack(spacing: 18) {
                Spacer(minLength: 0)
                Text("Le toca a \(session.currentPlayer?.name ?? "—")")
                    .font(.title3.weight(.bold))
                    .gradientText(colors)
                    .contentTransition(.opacity)
                    .accessibilityIdentifier("hl.player")

                if let game {
                    ZStack {
                        SpanishCardView(card: game.current, size: 160)
                            .id(game.current.id)
                            .transition(.flip(reduceMotion: reduceMotion))
                    }
                    .frame(height: 160 * 1.45)

                    HStack(spacing: 10) {
                        SipBadge(count: max(1, game.pot), lexicon: session.lexicon, prefix: session.lexicon.soberMode ? "Si fallas, sumas" : "Si fallas, bebes")
                        if game.streak > 0 {
                            // A streak is on fire: the flame flickers.
                            Label {
                                Text(game.streak == 1 ? "1 acierto" : "\(game.streak) aciertos seguidos")
                                    .contentTransition(.numericText(value: Double(game.streak)))
                            } icon: {
                                Image(systemName: "flame.fill")
                                    .iconMotion(.flare, trigger: game.streak)
                                    .flameFlicker("flame.fill")
                            }
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Neon.amber.ink)
                            .transition(.pop(calm: reduceMotion))
                        }
                    }
                    .accessibilityIdentifier("hl.pot")
                }

                if let message {
                    Text(message.text)
                        .font(.headline)
                        .foregroundStyle(message.good ? Neon.lime.ink : Neon.orange.ink)
                        .multilineTextAlignment(.center)
                        .id(message.text)
                        .transition(.pop(calm: reduceMotion))
                }
                Spacer(minLength: 0)
            }
            .motion(.spring(duration: 0.6, bounce: 0.24), value: game?.current)
            .motion(.spring(duration: 0.4, bounce: 0.25), value: message?.text)
        } controls: {
            VStack(spacing: 10) {
                ButtonRow {
                    BigButton(title: "Menor", symbol: "arrow.down", tint: Neon.cyan, identifier: "hl.lower") { guess(.lower) }
                    BigButton(title: "Mayor", symbol: "arrow.up", tint: Neon.amber, identifier: "hl.higher") { guess(.higher) }
                }
                if game?.canStand == true {
                    BigButton(title: "Plantarse y pasar el bote", symbol: "hand.raised.fill", tint: Neon.lime, prominent: false, identifier: "hl.stand") {
                        stand()
                    }
                    .transition(.pop(calm: reduceMotion))
                }
                Text("Orden: As · 2–7 · Sota · Caballo · Rey. Si sale igual, cuenta como fallo.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
            .motion(.smooth, value: game?.canStand)
        }
        .onAppear { Haptics.prepare() }
    }

    private func guess(_ guess: HigherLowerGame.Guess) {
        guard var current = game else { return }
        var generator = SystemRandomNumberGenerator()
        let player = session.currentPlayer
        let result = current.guess(guess, using: &generator)
        let name = player?.name ?? "Alguien"
        if case .hit = result.outcome { Haptics.success() } else { Haptics.warning() }
        // All in one change: the card turns over as the pot, the message and the turn move with it.
        withAnimation(.spring(duration: 0.6, bounce: 0.24)) {
            game = current
            switch result.outcome {
            case .hit(let pot):
                message = ("¡Acierto! \(result.card.fullName). El bote sube a \(session.lexicon.sips(pot)).", true)
            case .miss(let drinks):
                session.give(drinks, to: player)
                message = ("Fallo: \(result.card.fullName). \(name) \(session.lexicon.drink(drinks)).", false)
                session.nextTurn()
            case .tie(let drinks):
                session.give(drinks, to: player)
                message = ("¡Empate! \(result.card.fullName). \(name) \(session.lexicon.drink(drinks)).", false)
                session.nextTurn()
            }
        }
    }

    private func stand() {
        guard var current = game else { return }
        let name = session.currentPlayer?.name ?? "Alguien"
        current.stand()
        Haptics.tap(.medium)
        withAnimation(.spring(duration: 0.4, bounce: 0.25)) {
            game = current
            session.nextTurn()
            message = ("\(name) se planta. El bote de \(session.lexicon.sips(max(1, current.pot))) pasa a \(session.currentPlayer?.name ?? "el siguiente").", true)
        }
    }
}
