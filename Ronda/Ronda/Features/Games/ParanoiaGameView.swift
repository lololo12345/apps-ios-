import SwiftUI

/// «Paranoia»: whoever has the phone reads a question in secret and only says a name out loud.
/// The named player can stay in the dark or drink to hear the question.
struct ParanoiaGameView: View {
    let mode: PartyMode

    @Environment(PartySession.self) private var session
    @Environment(\.calmMotion) private var reduceMotion

    private enum Phase: Equatable {
        /// The phone goes to the reader; the question stays hidden.
        case handover
        /// Only the reader looks.
        case secret
        /// The reader has said a name: who was it, and do they want to know?
        case named
        /// The question, read out loud.
        case revealed
    }

    @State private var deck = GameDeck()
    @State private var card = GameDeck.Card()
    @State private var phase: Phase = .handover
    @State private var dealt = 0

    private var colors: [Color] { GameKind.paranoia.gradient(for: mode) }
    private var question: String { card.text }
    /// In Mezcla, a card of Hot brings its own colours.
    private var cardColors: [Color] { GameKind.paranoia.gradient(for: card.mode ?? mode) }
    private var penalty: Int { PromptDecks.penalty(for: .paranoia, mode: mode) }
    private var lexicon: Lexicon { session.lexicon }
    private var reader: String { session.currentPlayer?.name ?? "quien tenga el móvil" }

    var body: some View {
        GameScaffold(game: .paranoia, mode: mode, locked: phase == .secret || phase == .named) {
            VStack(spacing: 18) {
                Spacer(minLength: 8)
                ZStack {
                    switch phase {
                    case .handover:
                        hiddenCard(title: "Pasa el móvil a \(reader)", detail: "Que nadie más mire la pantalla.", symbol: "iphone.gen3.radiowaves.left.and.right")
                    case .secret:
                        PromptCardView(text: lexicon.adapt(question), colors: cardColors, eyebrow: "Solo para \(reader)", symbol: "eye.fill")
                    case .named:
                        hiddenCard(title: "¿Quieres saber la pregunta?", detail: lexicon.soberMode ? "Suma \(lexicon.sips(penalty)) y se lee en voz alta." : "Bebe \(lexicon.sips(penalty)) y se lee en voz alta.", symbol: "questionmark.circle.fill")
                    case .revealed:
                        PromptCardView(text: lexicon.adapt(question), colors: cardColors, eyebrow: "La pregunta era…", symbol: GameKind.paranoia.symbol)
                    }
                }
                .hotSeal(card.mode, in: mode)
                .id("\(dealt)-\(phase)")
                .transition(.deal(reduceMotion: reduceMotion))
                Spacer(minLength: 8)
            }
        } controls: {
            controls
        }
        .onAppear {
            guard question.isEmpty else { return }
            deck = session.questions(for: .paranoia, mode: mode)
            card = deck.draw() ?? card
            Haptics.prepare()
        }
    }

    private func hiddenCard(title: String, detail: String, symbol: String) -> some View {
        VStack(spacing: 16) {
            Image(systemName: symbol)
                .font(.system(size: 54, weight: .bold))
                .gradientText(cardColors)
                .idleIconMotion(.fitting(symbol), rest: 1.8)
                .accessibilityHidden(true)
            WholeWords(title)
                .font(.system(.title, design: .rounded, weight: .bold))
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.6)
            Text(detail)
                .font(.callout)
                .foregroundStyle(.quiet)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, minHeight: 220, maxHeight: 340)
        .neonCard(cardColors, padding: 26)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("paranoia.card")
    }

    @ViewBuilder
    private var controls: some View {
        switch phase {
        case .handover:
            BigButton(title: "Soy \(reader): ver la pregunta", symbol: "eye.fill", tint: colors[0], identifier: "paranoia.read") {
                Haptics.tap(.medium)
                withAnimation(.dealing) { phase = .secret }
            }
        case .secret:
            VStack(spacing: 10) {
                Text("Di en voz alta un nombre de la mesa. Solo el nombre.")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.quiet)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                BigButton(title: "Ya he dicho un nombre", symbol: "megaphone.fill", tint: colors[0], identifier: "paranoia.said") {
                    Haptics.tap(.medium)
                    withAnimation(.dealing) { phase = .named }
                }
            }
        case .named:
            VStack(spacing: 12) {
                Text("¿A quién ha nombrado?")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.quiet)
                PlayerPick(players: session.players, single: true, accent: colors[0]) { named in
                    ButtonRow {
                        BigButton(title: "Que siga en secreto", tint: colors[0], prominent: false, identifier: "paranoia.keep") {
                            Haptics.select()
                            next()
                        }
                        BigButton(title: lexicon.soberMode ? "Saberla: +\(lexicon.amount(penalty))" : "Saberla: bebe \(lexicon.amount(penalty))", symbol: "eye.fill", tint: colors[0], waits: true, identifier: "paranoia.reveal") {
                            session.give(penalty, to: named.wrappedValue)
                            Haptics.success()
                            withAnimation(.dealing) { phase = .revealed }
                        }
                        .disabled(named.wrappedValue.isEmpty)
                    }
                }
            }
        case .revealed:
            BigButton(title: "Siguiente: pasa el móvil", symbol: "arrow.right", tint: colors[0], identifier: "paranoia.next") {
                next()
            }
        }
    }

    private func next() {
        // All in one change: the card that leaves keeps its own question instead of flashing the next one.
        withAnimation(.dealing) {
            session.nextTurn()
            card = deck.draw() ?? card
            dealt += 1
            phase = .handover
        }
    }
}
