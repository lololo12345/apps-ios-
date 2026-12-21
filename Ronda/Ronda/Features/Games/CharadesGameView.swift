import SwiftUI
import UIKit

/// «Mímica»: the actor peeks at a word and acts it out in silence for a minute.
struct CharadesGameView: View {
    let mode: PartyMode

    @Environment(PartySession.self) private var session
    @Environment(\.calmMotion) private var reduceMotion
    @Environment(\.largeCards) private var largeCards

    private enum Phase: Equatable {
        case ready
        case acting
        case guessed
        case timeUp
    }

    @State private var deck = CardDeck()
    @State private var word = ""
    /// Counts the words dealt: each one is a new card.
    @State private var dealt = 0
    @State private var phase: Phase = .ready
    /// UI tests show the word so the screenshots have something to look at.
    private static let revealForTests = LaunchOptions.isUITesting && ProcessInfo.processInfo.arguments.contains("-revealAnswers")
    @State private var start = Date.now
    /// The whole seconds on the clock: it changes once per second, and only the clock reads it.
    @State private var secondsLeft = SecondsLeft()
    @State private var clockTask: Task<Void, Never>?
    /// «Rendirse» rather than the clock running out.
    @State private var gaveUp = false

    private var colors: [Color] { GameKind.charades.gradient(for: mode) }
    private var penalty: Int { PromptDecks.penalty(for: .charades, mode: mode) }
    private var lexicon: Lexicon { session.lexicon }
    /// Ajustes → Tiempo de las rondas.
    private var total: Double { session.roundLength.seconds }
    private var actor: String { session.currentPlayer?.name ?? "quien tenga el turno" }

    var body: some View {
        GameScaffold(game: .charades, mode: mode) {
            VStack(spacing: 22) {
                Spacer(minLength: 4)
                switch phase {
                case .ready, .acting:
                    // The same card all along: when the round starts it moves down to make room for the clock.
                    let acting = phase == .acting
                    if acting {
                        CharadesClock(seconds: secondsLeft, start: start, total: total, colors: colors, reduceMotion: reduceMotion)
                            .transition(.pop(calm: reduceMotion))
                    }
                    wordCard(eyebrow: acting ? "\(actor) actúa" : "Le toca a \(actor)",
                             hint: acting ? "Mantén pulsado si se te olvida" : "Solo \(actor) mira: mantén pulsada la carta")
                        .id(dealt)
                        .transition(.deal(reduceMotion: reduceMotion))
                case .guessed:
                    result(title: "¡Acertado!", detail: "\(actor) reparte \(lexicon.sips(penalty)) a quien quiera.", symbol: "party.popper.fill",
                           celebrate: true)
                case .timeUp:
                    result(title: gaveUp ? "¡Te rindes!" : "¡Tiempo!", detail: "\(actor) \(lexicon.drink(penalty)). La palabra era «\(word)».",
                           symbol: gaveUp ? "flag.fill" : "timer")
                }
                Spacer(minLength: 4)
            }
            .motion(.spring(duration: 0.4, bounce: 0.2), value: phase)
        } controls: {
            controls
        }
        .onAppear {
            guard word.isEmpty else { return }
            deck = CardDeck(PromptDecks.prompts(for: .charades, mode: mode, intensity: session.intensity), key: DeckKey.of("charades", mode: mode.rawValue, intensity: session.intensity.rawValue))
            word = deck.draw() ?? ""
            Haptics.prepare()
        }
        .onDisappear { clockTask?.cancel() }
    }

    /// The word hides under a frosted cover until the actor presses and holds.
    private func wordCard(eyebrow: String, hint: String) -> some View {
        // The press lives in PressToPeek: a finger resting on the card only redraws the card.
        PressToPeek(alwaysShown: Self.revealForTests, onPress: { Haptics.select() }) { peeking in
            wordCardFace(eyebrow: eyebrow, hint: hint, peeking: peeking)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("charades.card")
        .accessibilityHint("Mantén pulsado para ver la palabra")
    }

    private func wordCardFace(eyebrow: String, hint: String, peeking: Bool) -> some View {
        VStack(spacing: 14) {
            // The same card before and during the round: its lines melt into the new ones.
            Text(eyebrow.uppercased())
                .contentTransition(.opacity)
                .font(.footnote.weight(.heavy))
                .tracking(1.2)
                .gradientText(colors)
            ZStack {
                Text(word)
                    .font(.system(size: largeCards ? 50 : 40, weight: .black, design: .rounded))
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.5)
                    .opacity(peeking ? 1 : 0)
                    .accessibilityIdentifier("charades.word")
                if !peeking {
                    Label("Palabra oculta", systemImage: "eye.slash.fill")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.secondary)
                        .transition(.opacity)
                }
            }
            .frame(maxWidth: .infinity, minHeight: 110)
            Text(hint)
                .contentTransition(.opacity)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity, minHeight: 220)
        .neonCard(colors, padding: 24)
    }

    private func result(title: String, detail: String, symbol: String, celebrate: Bool = false) -> some View {
        VStack(spacing: 14) {
            Image(systemName: symbol)
                .font(.system(size: 60, weight: .bold))
                .gradientText(colors)
                .iconArrival(.fitting(symbol))
            Text(title)
                .font(.system(.largeTitle, design: .rounded, weight: .black))
            Text(detail)
                .font(.title3.weight(.semibold))
                .multilineTextAlignment(.center)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, minHeight: 260)
        .neonCard(colors, padding: 26)
        .overlay {
            if celebrate { ConfettiBurst(colors: colors) }
        }
        .transition(.pop(calm: reduceMotion))
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("charades.result")
    }

    @ViewBuilder
    private var controls: some View {
        switch phase {
        case .ready:
            VStack(spacing: 10) {
                BigButton(title: "¡Empezar! \(session.roundLength.rawValue) segundos", symbol: "play.fill", tint: colors[0], identifier: "charades.start") {
                    begin()
                }
                BigButton(title: "Otra palabra", symbol: "shuffle", tint: colors[0], prominent: false, identifier: "charades.skip") {
                    Haptics.select()
                    withAnimation(.spring(duration: 0.42, bounce: 0.16)) { dealWord() }
                }
            }
        case .acting:
            ButtonRow {
                BigButton(title: "Rendirse", tint: Neon.amber, prominent: false, identifier: "charades.giveUp") {
                    finish(guessed: false, gaveUp: true)
                }
                BigButton(title: "¡Acertado!", symbol: "checkmark", tint: colors[0], identifier: "charades.guessed") {
                    finish(guessed: true)
                }
            }
        case .guessed, .timeUp:
            BigButton(title: "Siguiente actor", symbol: "arrow.right", tint: colors[0], identifier: "charades.next") {
                // All in one change: the result that leaves keeps its actor and its word instead of flashing the next.
                withAnimation {
                    session.nextTurn()
                    dealWord()
                    phase = .ready
                }
            }
        }
    }

    private func dealWord() {
        word = deck.draw() ?? word
        dealt += 1
    }

    private func begin() {
        start = .now
        secondsLeft.value = Charades.remaining(elapsed: 0, total: total)
        // The phone never locks in the middle of a round, even with Pantalla siempre encendida off.
        UIApplication.shared.isIdleTimerDisabled = true
        Haptics.tap(.heavy)
        withAnimation { phase = .acting }
        clockTask?.cancel()
        clockTask = Task {
            // Wakes up on each whole second left, so the number changes exactly when the ring crosses it
            // and the round ends when the clock shows 0.
            while !Task.isCancelled {
                let elapsed = Date.now.timeIntervalSince(start)
                let left = total - elapsed
                if left <= 0.02 { break }
                let shown = Charades.remaining(elapsed: elapsed, total: total)
                if shown != secondsLeft.value {
                    secondsLeft.value = shown
                    if Charades.isHurry(elapsed: elapsed, total: total) { Haptics.tick(intensity: 0.8) }
                }
                try? await Task.sleep(for: .seconds(max(0.05, left - Double(shown - 1))))
            }
            guard !Task.isCancelled else { return }
            finish(guessed: false)
        }
    }

    private func finish(guessed: Bool, gaveUp: Bool = false) {
        clockTask?.cancel()
        guard phase == .acting else { return }
        self.gaveUp = gaveUp
        UIApplication.shared.isIdleTimerDisabled = session.keepAwake
        if guessed {
            Haptics.success()
        } else {
            Haptics.boom()
            session.give(penalty, to: session.currentPlayer)
        }
        withAnimation { phase = guessed ? .guessed : .timeUp }
    }
}

/// The round's clock: the ring empties by itself and the number changes once per second. A view of its own, so each
/// second redraws only the clock, not the card and buttons around it.
private struct CharadesClock: View {
    let seconds: SecondsLeft
    let start: Date
    let total: Double
    let colors: [Color]
    let reduceMotion: Bool

    var body: some View {
        let secondsLeft = seconds.value
        let hurry = secondsLeft <= 10
        ZStack {
            Circle().stroke(Neon.hairline, lineWidth: 12)
            TimedRing(start: start, end: start.addingTimeInterval(total), lineWidth: 12,
                      style: AngularGradient(colors: hurry ? [Neon.crimson, Neon.orange, Neon.crimson] : colors + [colors[0]], center: .center))
                .id(start)
            Text("\(secondsLeft)")
                .font(.system(size: 52, weight: .black, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(hurry ? Neon.crimson : .primary)
                .contentTransition(.numericText(countsDown: true))
                .scaleEffect(hurry && !reduceMotion ? 1.08 : 1)
                .motion(.snappy(duration: 0.3), value: secondsLeft)
        }
        .frame(width: 150, height: 150)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(secondsLeft == 1 ? "1 segundo" : "\(secondsLeft) segundos")
        .accessibilityIdentifier("charades.clock")
    }
}
