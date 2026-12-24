import SwiftUI

struct HigherLowerGameView: View {
    @Environment(PartySession.self) private var session
    @Environment(\.calmMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Built up front so the first frame (during the zoom-in) already shows a card.
    @State private var game: HigherLowerGame?
    @State private var message: (text: String, good: Bool)?

    init() {
        var generator = SystemRandomNumberGenerator()
        _game = State(initialValue: HigherLowerGame(using: &generator))
    }

    private let colors = GameKind.higherLower.gradient(for: .normal)

    /// With very large letters it says the same in fewer words: next to the streak, it was cut.
    private var stake: String {
        if typeSize.isAccessibilitySize { return "Si fallas:" }
        return session.lexicon.soberMode ? "Si fallas, sumas" : "Si fallas, bebes"
    }

    var body: some View {
        GameScaffold(game: .higherLower, mode: .normal, locked: (game?.pot ?? 0) > 0) {
            VStack(spacing: 18) {
                Spacer(minLength: 0)
                Text(turnText)
                    .font(.title3.weight(.bold))
                    .gradientText(colors)
                    .phrase(turnText)
                    .accessibilityIdentifier("hl.player")

                if let game {
                    ZStack {
                        SpanishCardView(card: game.current, size: 160)
                            .id(game.current.id)
                            .transition(.flip(reduceMotion: reduceMotion))
                    }
                    .frame(height: 160 * 1.45)

                    HStack(spacing: 10) {
                        SipBadge(count: max(1, game.pot), lexicon: session.lexicon, prefix: stake, rolls: true)
                        if game.streak > 0 {
                            // A streak is on fire: the flame flickers.
                            let streak = game.streak == 1 ? "1 acierto" : "\(game.streak) seguidos"
                            Label {
                                Rolling(typeSize.isAccessibilitySize ? "\(game.streak)" : streak, value: Double(game.streak))
                            } icon: {
                                LivingFlame(ink: Neon.amber.ink, size: 15, weight: .bold, growsWith: .subheadline)
                                    .iconMotion(.flare, trigger: game.streak)
                            }
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(Neon.amber.ink)
                            .accessibilityLabel(streak)
                            .transition(.alongside(spacing: 10, calm: reduceMotion))
                        }
                    }
                    // One line whatever the pot and the streak: a second one would push the card up.
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .accessibilityIdentifier("hl.pot")
                }

                // One line or two, and none before the first card: there is always room for two, so the card never moves.
                RoomFor {
                    messageText("¡Acierto! Caballo de Espadas. El bote sube a 10 sorbos.", good: true)
                } content: {
                    messageText(message?.text ?? "", good: message?.good ?? true)
                        .phrase(message?.text)
                }
                Spacer(minLength: 0)
            }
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
                    .foregroundStyle(.quiet)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity)
            }
        }
        .onAppear { Haptics.prepare() }
    }

    private var turnText: String { "Le toca a \(session.currentPlayer?.name ?? "—")" }

    private func messageText(_ text: String, good: Bool) -> some View {
        Text(text)
            .font(.headline)
            .foregroundStyle(good ? Neon.lime.ink : Neon.orange.ink)
            .multilineTextAlignment(.center)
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
