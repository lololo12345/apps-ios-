import SwiftData
import SwiftUI

/// Card-based games: Yo nunca, ¿Quién es más probable?, Verdad o trago and Retos.
struct PromptGameView: View {
    let kind: GameKind
    let mode: PartyMode

    @Environment(PartySession.self) private var session
    @Environment(\.calmMotion) private var reduceMotion
    /// The group's cards are read once, when the game opens: nothing here watches the store.
    @Environment(\.modelContext) private var context
    @Environment(\.dynamicTypeSize) private var typeSize

    @State private var deck = GameDeck()
    @State private var card: (text: String, involved: [Player], price: Int?, mode: PartyMode)?
    @State private var pointingPhase: PointingPhase = .question
    @State private var countdownTask: Task<Void, Never>?
    @State private var loaded = false
    /// Increments on every new card after the first, so even a repeated text animates as a fresh card.
    @State private var dealt = 0

    private enum PointingPhase: Equatable {
        case question
        case countdown(Int)
        case pick
    }

    private var colors: [Color] { kind.gradient(for: mode) }
    /// The section of the card on the table: in Mezcla, one of either. The game stays as it is; it is the card that brings its own colours.
    private var cardMode: PartyMode { card?.mode ?? mode }
    /// What this card costs: what it says itself («o bebe 5»), or what they all do.
    private var penalty: Int { card?.price ?? PromptDecks.penalty(for: kind, mode: cardMode) }
    /// The price goes from one card to the next: in Retos always, and between a question of Fiesta and one of Hot.
    private var priceMoves: Bool { kind == .dares || kind == .truthOrDrink && deck.isMixed }
    private var lexicon: Lexicon { session.lexicon }

    var body: some View {
        GameScaffold(game: kind, mode: mode) {
            VStack(spacing: 18) {
                Spacer(minLength: 8)
                ZStack {
                    if loaded && card == nil {
                        ContentUnavailableView("Sin cartas", systemImage: "rectangle.stack", description: Text("No hay cartas para este juego."))
                    } else {
                        DeckStack(colors: colors)
                        // The first card is on the table from the start, blank until the deck is shuffled: dealing it only
                        // writes on it, instead of building a second card just as the zoom starts.
                        PromptCardView(text: card.map { lexicon.adapt($0.text) } ?? " ", colors: kind.gradient(for: cardMode),
                                       eyebrow: card.map { eyebrow(for: $0.involved) } ?? " ", symbol: kind.symbol)
                            .hotSeal(cardMode, in: mode)
                            .id(dealt)
                            .transition(.deal(reduceMotion: reduceMotion))
                            // Always over the deck: whatever leaves goes to the back otherwise, and the card would slip under it
                            // for an instant, its words going out, just as it starts to move.
                            .zIndex(1)
                    }
                }
                if case .countdown(let value) = pointingPhase {
                    Rolling(value)
                        .font(.system(size: 96, weight: .black, design: .rounded))
                        .monospacedDigit()
                        .gradientText(colors)
                        .countdownBeat(value)
                        .transition(.swap(calm: reduceMotion))
                        .accessibilityLabel("Cuenta atrás \(value)")
                } else {
                    // A price that goes from one card to the next rolls like the pot of Mayor o menor.
                    SipBadge(count: penalty, lexicon: lexicon, prefix: badgePrefix, rolls: priceMoves)
                        .transition(.swap(calm: reduceMotion))
                }
                Spacer(minLength: 8)
            }
        } controls: {
            controls
        }
        .onAppear {
            guard !loaded else { return }
            setUp()
        }
        .onDisappear { countdownTask?.cancel() }
    }

    // MARK: - Labels

    private func eyebrow(for involved: [Player]) -> String {
        switch kind {
        case .neverHave: cardMode == .hot ? "Yo nunca · Hot" : "Yo nunca"
        // Every card already starts with «¿Quién es más probable…?»: the eyebrow says how to answer instead.
        case .mostLikely: cardMode == .hot ? "Señalad · Hot" : "A la de 3, señalad"
        case .truthOrDrink: "Le toca a \(session.currentPlayer?.name ?? "alguien")"
        case .dares: involved.isEmpty ? "Reto para \(session.currentPlayer?.name ?? "alguien")" : "Reto"
        default: kind.title
        }
    }

    private var badgePrefix: String {
        switch kind {
        case .neverHave: lexicon.soberMode ? "Quien sí, suma" : "Quien sí, bebe"
        case .mostLikely: lexicon.soberMode ? "El más señalado suma" : "El más señalado bebe"
        // A price that rolls goes all on one line: with the biggest letters, only this much fits.
        case _ where priceMoves && typeSize.isAccessibilitySize: "Si pasas:"
        case .truthOrDrink, .dares: lexicon.soberMode ? "Si pasas, sumas" : "Si pasas, bebes"
        default: ""
        }
    }

    // MARK: - Controls

    @ViewBuilder
    private var controls: some View {
        switch kind {
        case .neverHave:
            VStack(spacing: 12) {
                Text(lexicon.soberMode ? "¿Quién suma punto?" : "¿Quién ha bebido?")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.quiet)
                PickAndContinue(players: session.players, accent: colors.first ?? Neon.violet, identifier: "prompt.next") { picked in
                    session.give(penalty, to: picked)
                    next(advanceTurn: false)
                }
            }
        case .mostLikely:
            if pointingPhase == .pick {
                VStack(spacing: 12) {
                    Text("¿A quién habéis señalado más? (si hay empate, marca a todos)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.quiet)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                    PickAndContinue(players: session.players, accent: colors.first ?? Neon.violet, requiresPick: true,
                                    identifier: "prompt.next") { picked in
                        session.give(penalty, to: picked)
                        next(advanceTurn: false)
                    }
                }
            } else {
                BigButton(title: "3, 2, 1… ¡Señalad!", symbol: "hand.point.up.left.fill", tint: colors.first ?? Neon.violet, waits: true, identifier: "prompt.point") {
                    startCountdown()
                }
                .disabled(pointingPhase != .question)
            }
        case .truthOrDrink, .dares:
            let target = card?.involved.first ?? session.currentPlayer
            ButtonRow {
                BigButton(title: lexicon.soberMode ? "Pasa: +\(lexicon.amount(penalty))" : "Pasa: bebe \(lexicon.amount(penalty))", tint: Neon.amber, prominent: false, identifier: "prompt.pass") {
                    session.give(penalty, to: target)
                    Haptics.tap(.medium)
                    next(advanceTurn: true)
                }
                BigButton(title: kind == .dares ? "¡Reto cumplido!" : "Ha contestado", symbol: "checkmark", tint: colors.first ?? Neon.violet, identifier: "prompt.done") {
                    Haptics.success()
                    next(advanceTurn: true)
                }
            }
        default:
            EmptyView()
        }
    }

    // MARK: - Flow

    private func setUp() {
        deck = session.questions(for: kind, mode: mode) { CustomCard.texts(for: kind, mode: $0, in: context) }
        // The first card is there as the game opens, with its price: nothing rolls up to it in the middle of the zoom.
        var atOnce = Transaction()
        atOnce.disablesAnimations = true
        withTransaction(atOnce) {
            draw()
            loaded = true
        }
        Haptics.prepare()
    }

    private func draw() {
        guard let dealtCard = deck.draw() else {
            card = nil
            return
        }
        let template = dealtCard.text
        // Only where passing has a price: in the others, all that the card says is part of it.
        let priced = kind == .dares || kind == .truthOrDrink ? PricedCard(template) : PricedCard(text: template, price: nil)
        var generator = SystemRandomNumberGenerator()
        let filled = CardText.fill(priced.text, players: session.players, first: session.currentPlayer, using: &generator)
        card = (filled.text, filled.involved, priced.price, dealtCard.mode ?? mode)
        if loaded { dealt += 1 }
    }

    private func next(advanceTurn: Bool) {
        // All in one change: the card that leaves stays as it was, and the buttons go with it.
        withAnimation(.dealing) {
            pointingPhase = .question
            if advanceTurn { session.nextTurn() }
            draw()
        }
    }

    private func startCountdown() {
        countdownTask?.cancel()
        countdownTask = Task {
            for value in stride(from: 3, through: 1, by: -1) {
                withAnimation(.spring(duration: 0.3)) { pointingPhase = .countdown(value) }
                Haptics.tap(.medium)
                try? await Task.sleep(for: .milliseconds(800))
                if Task.isCancelled { return }
            }
            Haptics.success()
            withAnimation(.spring(duration: 0.4, bounce: 0.15)) { pointingPhase = .pick }
        }
    }
}
