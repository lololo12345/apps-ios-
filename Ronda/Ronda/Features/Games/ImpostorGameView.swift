import SwiftUI

/// «El Impostor»: the phone goes round the table, everyone sees the secret word except the impostor, who only gets
/// the category. One word each, then the table points at who they think it is.
struct ImpostorGameView: View {
    let mode: PartyMode

    @Environment(PartySession.self) private var session
    @Environment(\.calmMotion) private var reduceMotion
    @Environment(\.largeCards) private var largeCards

    private enum Phase: Equatable {
        /// The phone is with the k-th player of this round's dealing order.
        case deal(Int)
        case clues
        case vote
        /// The table caught the impostor: last chance to name the word.
        case caught
        case result(ImpostorRound.Outcome)
    }

    /// UI tests always deal the same roles and show them, so the screenshots are stable.
    private static let revealForTests = LaunchOptions.isUITesting && ProcessInfo.processInfo.arguments.contains("-revealAnswers")

    @State private var deck = CardDeck()
    @State private var round: ImpostorRound?
    @State private var phase: Phase = .deal(0)
    /// First player to see their role this round (index in table order).
    @State private var firstSeat = 0
    @State private var hasPeeked = ImpostorGameView.revealForTests
    /// Who the table accused, stored once the vote is in: picking a player only redraws the picker (PlayerPick).
    @State private var accused: UUID?
    @State private var dealt = 0
    @State private var generator = SeededGenerator(seed: LaunchOptions.isUITesting ? 7 : UInt64.random(in: 0...UInt64.max))

    private var colors: [Color] { GameKind.impostor.gradient(for: mode) }
    private var lexicon: Lexicon { session.lexicon }
    private var players: [Player] { session.players }

    /// From the moment someone has seen their role until the round is settled.
    private var atStake: Bool {
        switch phase {
        case .deal(0): hasPeeked
        case .result: false
        default: true
        }
    }

    var body: some View {
        GameScaffold(game: .impostor, mode: mode, locked: atStake) {
            VStack(spacing: 18) {
                Spacer(minLength: 8)
                Group {
                    switch phase {
                    case .deal(let step):
                        roleCard(step: step)
                    case .clues:
                        infoCard(eyebrow: "Ronda de pistas", title: "Empieza \(name(round?.starter))",
                                 detail: "Por turnos hacia la izquierda, cada uno dice UNA palabra sobre la palabra secreta. Ni muy obvia (el impostor la pillaría) ni muy rara (pareceríais el impostor). Dad dos vueltas.",
                                 symbol: "bubble.left.and.bubble.right.fill")
                    case .vote:
                        infoCard(eyebrow: "¿Quién es?", title: "A la de 3, señalad al impostor",
                                 detail: "Todos a la vez. Marca abajo a quien haya recibido más dedos.",
                                 symbol: "hand.point.up.left.fill")
                    case .caught:
                        infoCard(eyebrow: "¡Pillado!", title: "\(name(round?.impostor)) era el impostor",
                                 detail: "Última oportunidad: que diga en voz alta cuál cree que es la palabra secreta.",
                                 symbol: "theatermasks.fill")
                    case .result(let outcome):
                        resultCard(outcome)
                    }
                }
                .id("\(dealt)-\(phase)")
                .transition(.deal(reduceMotion: reduceMotion))
                Spacer(minLength: 8)
            }
        } controls: {
            controls
        }
        .onAppear {
            guard round == nil else { return }
            deck = session.deck(for: .impostor, mode: mode)
            newRound(dealing: false)
            Haptics.prepare()
        }
    }

    // MARK: - Cards

    private func seat(for step: Int) -> Int {
        players.isEmpty ? 0 : (firstSeat + step) % players.count
    }

    private func name(_ index: Int?) -> String {
        guard let index, players.indices.contains(index) else { return "alguien" }
        return players[index].name
    }

    /// The player's role hides under a cover until they press and hold. The press lives in PressToPeek: a finger
    /// resting on the card only redraws the card.
    private func roleCard(step: Int) -> some View {
        PressToPeek(alwaysShown: Self.revealForTests, onPress: {
            if !hasPeeked { hasPeeked = true }
            Haptics.select()
        }) { peeking in
            roleCardFace(step: step, peeking: peeking)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("impostor.card")
        .accessibilityHint("Mantén pulsado para ver tu papel")
    }

    private func roleCardFace(step: Int, peeking: Bool) -> some View {
        let seat = seat(for: step)
        let isImpostor = round?.isImpostor(seat) ?? false
        return VStack(spacing: 14) {
            Eyebrow("Jugador \(step + 1) de \(players.count)", colors: colors)
            WholeWords("Pasa el móvil a \(name(seat))")
                .font(.system(.title2, design: .rounded, weight: .bold))
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.6)
            ZStack {
                if peeking {
                    VStack(spacing: 8) {
                        if isImpostor {
                            Image(systemName: "theatermasks.fill")
                                .font(.system(size: 40, weight: .bold))
                                .foregroundStyle(Neon.crimson)
                                .accessibilityHidden(true)
                            Text("Eres el impostor")
                                .font(.system(size: 32, weight: .black, design: .rounded))
                            Text("Categoría: \(round?.category ?? "")")
                                .font(.headline)
                                .foregroundStyle(.quiet)
                                .fixedSize(horizontal: false, vertical: true)
                            Text("Escucha, disimula y adivina la palabra.")
                                .font(.footnote)
                                .foregroundStyle(.quiet)
                                .fixedSize(horizontal: false, vertical: true)
                        } else {
                            Text("La palabra es")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.quiet)
                            WholeWords(round?.word ?? "", fits: 8)
                                .font(.system(size: largeCards ? 46 : 38, weight: .black, design: .rounded))
                                .multilineTextAlignment(.center)
                                .minimumScaleFactor(0.5)
                            Text("Categoría: \(round?.category ?? "")")
                                .font(.headline)
                                .foregroundStyle(.quiet)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    .transition(.pose(scale: 0.96, fades: true))
                    .accessibilityIdentifier("impostor.role")
                } else {
                    VStack(spacing: 10) {
                        Image(systemName: "hand.tap.fill")
                            .font(.system(size: 34, weight: .bold))
                            .gradientText(colors)
                            .idleIconMotion(.tap, rest: 1.2)
                            .accessibilityHidden(true)
                        Text("Mantén pulsado para ver tu papel")
                            .font(.headline)
                            .foregroundStyle(.quiet)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .transition(.opacity)
                }
            }
            .atLeast(170)
            Text("Que nadie más mire la pantalla.")
                .font(.footnote)
                .foregroundStyle(.quiet)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .neonCard(colors, padding: 24)
    }

    private func infoCard(eyebrow: String, title: String, detail: String, symbol: String) -> some View {
        VStack(spacing: 14) {
            Eyebrow(eyebrow, colors: colors)
            Image(systemName: symbol)
                .font(.system(size: 50, weight: .bold))
                .gradientText(colors)
                .iconArrival(.fitting(symbol))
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
        .atLeast(240)
        .neonCard(colors, padding: 24)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("impostor.info")
    }

    private func resultCard(_ outcome: ImpostorRound.Outcome) -> some View {
        let impostor = name(round?.impostor)
        let title: String
        let detail: String
        let symbol: String
        switch outcome {
        case .caught:
            title = "¡Cazado!"
            detail = "\(impostor) no ha adivinado la palabra: \(lexicon.drink(ImpostorRound.impostorPenalty))."
            symbol = "checkmark.seal.fill"
        case .caughtButGuessed:
            title = "¡Qué crack!"
            detail = "Os ha pillado, pero \(impostor) ha adivinado la palabra. Todos los demás \(others(ImpostorRound.tablePenalty))."
            symbol = "crown.fill"
        case .escaped:
            title = "¡Se ha escapado!"
            detail = "Habéis acusado a \(accusedName), que era inocente. El impostor era \(impostor): todos los demás \(others(ImpostorRound.escapePenalty))."
            symbol = "figure.run"
        }
        return VStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 56, weight: .bold))
                .gradientText(colors)
                .iconArrival(.fitting(symbol))
                .accessibilityHidden(true)
            Text(title)
                .font(.system(.largeTitle, design: .rounded, weight: .black))
                .fixedSize(horizontal: false, vertical: true)
            Text(detail)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.quiet)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Text("La palabra era «\(round?.word ?? "")»")
                .font(.headline)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .glassPane((colors.first ?? Neon.violet).opacity(0.2), in: .capsule)
        }
        .atLeast(260)
        .neonCard(colors, padding: 24)
        // The table caught the impostor: confetti.
        .overlay {
            if outcome != .escaped { ConfettiBurst(colors: colors) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("impostor.result")
    }

    private var accusedName: String {
        players.first { $0.id == accused }?.name ?? "alguien"
    }

    /// «beben 2» / «suman 2 puntos»
    private func others(_ count: Int) -> String {
        lexicon.soberMode ? "suman \(lexicon.sips(count))" : "beben \(lexicon.sips(count))"
    }

    // MARK: - Controls

    @ViewBuilder
    private var controls: some View {
        let tint = colors.first ?? Neon.violet
        switch phase {
        case .deal(let step):
            let last = step + 1 >= players.count
            BigButton(title: last ? "Todos lo han visto" : "Visto. Pasa a \(name(seat(for: step + 1)))",
                      symbol: last ? "checkmark" : "arrow.right", tint: tint, waits: true, identifier: "impostor.seen") {
                Haptics.tap(.medium)
                withAnimation(.dealing) {
                    hasPeeked = Self.revealForTests
                    phase = last ? .clues : .deal(step + 1)
                }
            }
            .disabled(!hasPeeked)
        case .clues:
            BigButton(title: "¡A votar!", symbol: "hand.point.up.left.fill", tint: tint, identifier: "impostor.vote") {
                Haptics.tap(.medium)
                withAnimation(.dealing) { phase = .vote }
            }
        case .vote:
            VStack(spacing: 12) {
                PlayerPick(players: players, single: true, accent: tint) { pick in
                    BigButton(title: "Acusar", symbol: "exclamationmark.bubble.fill", tint: tint, waits: true, identifier: "impostor.accuse") {
                        accuse(pick.wrappedValue.first)
                    }
                    .disabled(pick.wrappedValue.isEmpty)
                }
            }
        case .caught:
            ButtonRow {
                BigButton(title: "No la sabe", tint: tint, prominent: false, identifier: "impostor.missed") {
                    finish(ImpostorRound.outcome(accusedImpostor: true, impostorGuessedWord: false))
                }
                BigButton(title: "¡La ha dicho!", symbol: "sparkles", tint: tint, identifier: "impostor.guessed") {
                    finish(ImpostorRound.outcome(accusedImpostor: true, impostorGuessedWord: true))
                }
            }
        case .result:
            BigButton(title: "Otra ronda", symbol: "arrow.clockwise", tint: tint, identifier: "impostor.next") {
                newRound(passingTurn: true)
            }
        }
    }

    // MARK: - Rules

    /// All in one change: the card that leaves keeps its own word instead of flashing the next round's.
    private func newRound(dealing: Bool = true, passingTurn: Bool = false) {
        withAnimation(dealing ? .dealing : nil) {
            if passingTurn { session.nextTurn() }
            accused = nil
            hasPeeked = Self.revealForTests
            firstSeat = players.firstIndex { $0.id == session.currentPlayer?.id } ?? 0
            var tries = 0
            repeat {
                round = deck.draw().flatMap { ImpostorRound(card: $0, playerCount: players.count, using: &generator) }
                tries += 1
            } while round == nil && tries < 3
            // The game's first round writes on the card that is already on screen: a new one would be built twice as it opens.
            if dealing { dealt += 1 }
            phase = .deal(0)
        }
    }

    private func accuse(_ choice: UUID?) {
        guard let round, let choice, let seat = players.firstIndex(where: { $0.id == choice }) else { return }
        accused = choice
        if round.isImpostor(seat) {
            Haptics.success()
            withAnimation(.dealing) { phase = .caught }
        } else {
            finish(.escaped)
        }
    }

    private func finish(_ outcome: ImpostorRound.Outcome) {
        // Two buttons pressed at once (or one still fading out) score the round only once.
        if case .result = phase { return }
        guard let round, players.indices.contains(round.impostor) else { return }
        let impostor = players[round.impostor]
        let everyoneElse = players.filter { $0.id != impostor.id }.map(\.id)
        switch outcome {
        case .caught:
            session.give(ImpostorRound.impostorPenalty, to: impostor)
            Haptics.success()
        case .caughtButGuessed:
            session.give(ImpostorRound.tablePenalty, to: everyoneElse)
            Haptics.boom()
        case .escaped:
            session.give(ImpostorRound.escapePenalty, to: everyoneElse)
            Haptics.boom()
        }
        withAnimation(.dealing) { phase = .result(outcome) }
    }
}
