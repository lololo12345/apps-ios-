import SwiftUI

/// «Jurado secreto»: the question is read out loud, then the phone goes round and everyone votes in secret.
/// The results show how many votes each player got, never who voted for whom.
struct JuryGameView: View {
    let mode: PartyMode

    @Environment(PartySession.self) private var session
    @Environment(\.calmMotion) private var reduceMotion

    private enum Phase: Equatable {
        case question
        /// The phone goes to the k-th voter; nothing is shown yet.
        case handover(Int)
        /// The k-th voter picks in secret.
        case voting(Int)
        case results
    }

    @State private var deck = GameDeck()
    @State private var card = GameDeck.Card()
    @State private var phase: Phase = .question
    @State private var tally = JuryTally()
    @State private var firstSeat = 0
    @State private var barsShown = false
    @State private var dealt = 0
    /// A row of the results (name, then its bar) with the space between rows; grows with the text size.
    @ScaledMetric(relativeTo: .subheadline) private var rowHeight: CGFloat = 42

    private var colors: [Color] { GameKind.jury.gradient(for: mode) }
    private var question: String { card.text }
    /// In Mezcla, a card of Hot brings its own colours.
    private var cardColors: [Color] { GameKind.jury.gradient(for: card.mode ?? mode) }
    private var lexicon: Lexicon { session.lexicon }
    private var players: [Player] { session.players }

    var body: some View {
        GameScaffold(game: .jury, mode: mode, locked: phase != .question && phase != .results) {
            VStack(spacing: 18) {
                Spacer(minLength: 6)
                Group {
                    switch phase {
                    case .question:
                        PromptCardView(text: lexicon.adapt(question), colors: cardColors, eyebrow: "Leedla en voz alta", symbol: GameKind.jury.symbol)
                    case .handover(let step):
                        handoverCard(step: step)
                    case .voting(let step):
                        votingCard(step: step)
                    case .results:
                        resultsCard
                    }
                }
                .hotSeal(card.mode, in: mode)
                .id("\(dealt)-\(phase)")
                .transition(.deal(reduceMotion: reduceMotion))
                Spacer(minLength: 6)
            }
        } controls: {
            controls
        }
        .onAppear {
            guard question.isEmpty else { return }
            deck = session.questions(for: .jury, mode: mode)
            newRound(dealing: false)
            Haptics.prepare()
        }
    }

    // MARK: - Cards

    private func voter(_ step: Int) -> Player? {
        guard !players.isEmpty else { return nil }
        return players[(firstSeat + step) % players.count]
    }

    private func handoverCard(step: Int) -> some View {
        VStack(spacing: 16) {
            Eyebrow("Voto \(step + 1) de \(players.count)", colors: cardColors)
            Image(systemName: "lock.fill")
                .font(.system(size: 50, weight: .bold))
                .gradientText(cardColors)
                // Each new voter: the lock rattles.
                .iconArrival(.ring, trigger: step)
                .accessibilityHidden(true)
            WholeWords("Pasa el móvil a \(voter(step)?.name ?? "alguien")")
                .font(.system(.title, design: .rounded, weight: .bold))
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.6)
            Text("Su voto es secreto: que nadie mire.")
                .font(.callout)
                .foregroundStyle(.quiet)
                .fixedSize(horizontal: false, vertical: true)
        }
        .atLeast(240)
        .neonCard(cardColors, padding: 24)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("jury.handover")
    }

    private func votingCard(step: Int) -> some View {
        VStack(spacing: 14) {
            Eyebrow("Vota \(voter(step)?.name ?? "")", colors: cardColors)
            WholeWords(lexicon.adapt(question))
                .font(.system(.title2, design: .rounded, weight: .bold))
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.6)
            Text("Toca a quien elijas. Nadie sabrá que has sido tú.")
                .font(.footnote)
                .foregroundStyle(.quiet)
                .fixedSize(horizontal: false, vertical: true)
        }
        .atLeast(180)
        .neonCard(cardColors, padding: 22)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("jury.ballot")
    }

    private var resultsCard: some View {
        let verdict = tally.verdict
        let names = players.filter { verdict.contains($0.id) }.map(\.name)
        let maxVotes = max(1, players.map { tally.count(for: $0.id) }.max() ?? 1)
        let order = tally.ranking(of: players.map(\.id))
        return VStack(spacing: 14) {
            Text(lexicon.adapt(question))
                .font(.headline)
                .multilineTextAlignment(.center)
                .foregroundStyle(.quiet)
            WholeWords(names.count == 1 ? "¡\(names[0])!" : "¡Empate!")
                .font(.system(.largeTitle, design: .rounded, weight: .black))
                .gradientText(cardColors)
            Text(verdictDetail(names))
                .font(.callout.weight(.semibold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            // Big groups scroll inside the card instead of pushing the button off screen.
            ScrollView {
                VStack(spacing: 8) {
                    ForEach(Array(order.enumerated()), id: \.element) { index, id in
                        if let player = players.first(where: { $0.id == id }) {
                            bar(for: player, votes: tally.count(for: id), maxVotes: maxVotes, winner: verdict.contains(id), index: index)
                        }
                    }
                }
                .padding(.vertical, 2)
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollIndicators(players.count > 6 ? .visible : .hidden)
            .frame(maxHeight: CGFloat(min(players.count, 6)) * rowHeight)
        }
        .frame(maxWidth: .infinity)
        .neonCard(cardColors, padding: 22)
        // One clear winner of the vote: confetti.
        .overlay {
            if names.count == 1 { ConfettiBurst(colors: cardColors) }
        }
        .onAppear { barsShown = true }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("jury.results")
    }

    /// One row of the results.
    private func bar(for player: Player, votes: Int, maxVotes: Int, winner: Bool, index: Int) -> some View {
        let fraction = Double(votes) / Double(maxVotes)
        // The name has the whole row, with its bar under it: long names («Maximiliano José») are never cut.
        return VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(player.name)
                    .font(.subheadline.weight(winner ? .heavy : .semibold))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Image(systemName: "crown.fill")
                    .font(.caption)
                    .foregroundStyle(Neon.amber.ink)
                    .opacity(winner ? 1 : 0)
                Spacer(minLength: 8)
                Text("\(votes)")
                    .font(.headline.monospacedDigit())
            }
            FillBar(fraction: barsShown ? fraction : 0,
                    fill: winner ? AnyShapeStyle(LinearGradient(colors: cardColors, startPoint: .leading, endPoint: .trailing))
                                 : AnyShapeStyle(Color.primary.opacity(0.38)),
                    height: 8)
                // One after another, once the card has landed.
                .motion(reduceMotion ? nil : .spring(duration: 0.6, bounce: 0.2).delay((LaunchOptions.holdsStill ? 0 : 0.3) + Double(index) * 0.06),
                        value: barsShown)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(player.name), \(votes) \(votes == 1 ? "voto" : "votos")")
    }

    private func verdictDetail(_ names: [String]) -> String {
        guard !names.isEmpty else { return "Nadie ha recibido votos." }
        let penalty = JuryTally.penalty
        if names.count == 1 {
            return "\(names[0]) \(lexicon.drink(penalty))."
        }
        let list = names.spanishList
        return lexicon.soberMode ? "\(list) suman \(lexicon.sips(penalty))." : "\(list) beben \(lexicon.sips(penalty))."
    }

    // MARK: - Controls

    @ViewBuilder
    private var controls: some View {
        let tint = colors.first ?? Neon.violet
        switch phase {
        case .question:
            VStack(spacing: 10) {
                BigButton(title: "Empezar la votación", symbol: "checklist", tint: tint, identifier: "jury.start") {
                    Haptics.tap(.medium)
                    withAnimation(.dealing) { phase = .handover(0) }
                }
                BigButton(title: "Otra pregunta", symbol: "shuffle", tint: tint, prominent: false, identifier: "jury.skip") {
                    Haptics.select()
                    withAnimation(.dealing) {
                        card = deck.draw() ?? card
                        dealt += 1
                    }
                }
            }
        case .handover(let step):
            BigButton(title: "Soy \(voter(step)?.name ?? ""): votar", symbol: "lock.open.fill", tint: tint, identifier: "jury.open") {
                Haptics.tap(.medium)
                withAnimation(.dealing) { phase = .voting(step) }
            }
        case .voting(let step):
            VStack(spacing: 12) {
                PlayerPick(players: players.filter { $0.id != voter(step)?.id }, single: true, accent: tint) { pick in
                    BigButton(title: "Votar en secreto", symbol: "checkmark.seal.fill", tint: tint, waits: true, identifier: "jury.cast") {
                        cast(step: step, choice: pick.wrappedValue.first)
                    }
                    .disabled(pick.wrappedValue.isEmpty)
                }
            }
        case .results:
            BigButton(title: "Siguiente pregunta", symbol: "arrow.right", tint: tint, identifier: "jury.next") {
                newRound(passingTurn: true)
            }
        }
    }

    // MARK: - Round

    /// All in one change: the results that leave keep their question and votes instead of flashing the next one.
    private func newRound(dealing: Bool = true, passingTurn: Bool = false) {
        withAnimation(dealing ? .dealing : nil) {
            if passingTurn { session.nextTurn() }
            tally = JuryTally()
            barsShown = false
            firstSeat = players.firstIndex { $0.id == session.currentPlayer?.id } ?? 0
            card = deck.draw() ?? card
            // The game's first round writes on the card that is already on screen: a new one would be built twice as it opens.
            if dealing { dealt += 1 }
            phase = .question
        }
    }

    private func cast(step: Int, choice: UUID?) {
        guard let choice else { return }
        tally.vote(for: choice)
        Haptics.success()
        if step + 1 < players.count {
            withAnimation(.dealing) { phase = .handover(step + 1) }
        } else {
            session.give(JuryTally.penalty, to: tally.verdict)
            Haptics.boom()
            withAnimation(.dealing) { phase = .results }
        }
    }
}
