import SwiftUI
import UIKit

/// «En la frente»: the phone goes on the player's forehead, screen to the table. The others give clues;
/// tilting down means «got it», tilting up means «pass». One minute per player.
struct ForeheadGameView: View {
    let mode: PartyMode

    @Environment(PartySession.self) private var session
    @Environment(\.calmMotion) private var reduceMotion
    @Environment(\.largeCards) private var largeCards
    @Environment(\.motionSpeed) private var motionSpeed

    private enum Phase: Equatable {
        case ready
        case countdown(Int)
        case playing
        case done
    }

    @State private var deck = CardDeck()
    @State private var word = ""
    @State private var phase: Phase = .ready
    @State private var answers: [ForeheadAnswer] = []
    /// Brief full-card colour after each answer; new answers wait until it fades.
    @State private var flash: Forehead.Tilt?
    @State private var start = Date.now
    /// The whole seconds on the clock: it changes once per second, and only the clock reads it.
    @State private var secondsLeft = SecondsLeft()
    @State private var clockTask: Task<Void, Never>?
    @State private var sensor = TiltSensor()
    /// Every iPhone has one; it is known a moment after the game opens.
    @State private var hasSensor = true

    private var colors: [Color] { GameKind.forehead.gradient(for: mode) }
    private var lexicon: Lexicon { session.lexicon }
    /// Ajustes → Tiempo de las rondas.
    private var total: Double { session.roundLength.seconds }
    private var player: String { session.currentPlayer?.name ?? "quien tenga el turno" }
    private var correctCount: Int { answers.filter(\.correct).count }

    var body: some View {
        GameScaffold(game: .forehead, mode: mode, locked: phase != .ready && phase != .done) {
            VStack(spacing: 18) {
                Spacer(minLength: 4)
                switch phase {
                case .ready:
                    readyCard
                        .transition(.deal(reduceMotion: reduceMotion))
                case .countdown, .playing:
                    // The same card all along: it counts 3, 2, 1 on its way to the forehead, the word takes the place of
                    // the number, and the card moves down to make room for the clock.
                    if phase == .playing {
                        clock
                            .transition(.pop(calm: reduceMotion))
                    }
                    playingCard
                        .transition(.deal(reduceMotion: reduceMotion))
                case .done:
                    ForeheadSummary(player: player, answers: answers, seconds: session.roundLength.rawValue, lexicon: lexicon, colors: colors)
                        .transition(.deal(reduceMotion: reduceMotion))
                }
                Spacer(minLength: 4)
            }
        } controls: {
            controls
        }
        .onAppear {
            guard word.isEmpty else { return }
            deck = session.deck(for: .forehead, mode: mode)
            word = deck.draw() ?? ""
            sensor.onTilt = { tilt in answer(tilt) }
            Haptics.prepare()
        }
        .task {
            // Once the game has finished opening.
            guard (try? await Task.sleep(for: .milliseconds(700))) != nil else { return }
            let answer = await sensor.wakeUp()
            withAnimation(.smooth) { hasSensor = answer }
        }
        .onDisappear { stop() }
    }

    // MARK: - Cards

    private var readyCard: some View {
        VStack(spacing: 16) {
            Eyebrow("Le toca a \(player)", colors: colors)
            Image(systemName: "brain.head.profile.fill")
                .font(.system(size: 54, weight: .bold))
                .gradientText(colors)
                // It tilts to think… and gets it.
                .idleIconMotion(.think, rest: 2.4)
                .accessibilityHidden(true)
            Text("Ponte el móvil en la frente")
                .font(.system(.title, design: .rounded, weight: .bold))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 8) {
                rule("rectangle.portrait.and.arrow.forward", "Pantalla hacia los demás: ellos te dan pistas.")
                rule("arrow.down.circle.fill", "Inclina hacia abajo si la aciertas.")
                rule("arrow.up.circle.fill", "Inclina hacia arriba para pasar.")
                // The amount is written as it is in the rules: `rule` scales it to Ajustes → Castigos once.
                let seconds = session.roundLength.rawValue
                let marks = Forehead.marks(seconds: seconds)
                rule("timer", lexicon.soberMode ? "\(seconds) segundos. Con \(marks.star) aciertos repartes 3 puntos; con menos de \(marks.safe), sumas 2."
                                                : "\(seconds) segundos. Con \(marks.star) aciertos repartes 3; con menos de \(marks.safe), bebes 2.")
            }
        }
        // The longest text of all the games: with letters bigger than these it only gets smaller, the whole card with it.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .frame(maxWidth: .infinity)
        .neonCard(colors, padding: 24)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("forehead.ready")
    }

    private func rule(_ symbol: String, _ text: String) -> some View {
        // Icons in a fixed column, so every line of text starts at the same place.
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol)
                .foregroundStyle((colors.first ?? Neon.amber).ink)
                .frame(width: 22)
                .accessibilityHidden(true)
            Text(lexicon.adapt(text))
                .font(.subheadline)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    /// 3, 2, 1 while the phone goes up; then the word, huge, for the table to read. The whole card lights up green or
    /// orange after each answer.
    private var playingCard: some View {
        let flashColor: Color? = switch flash {
        case .correct?: Neon.lime
        case .pass?: Neon.orange
        case nil: nil
        }
        return ZStack {
            if case .countdown(let value) = phase {
                VStack(spacing: 10) {
                    Rolling(value)
                        .font(.system(size: 120, weight: .black, design: .rounded))
                        .monospacedDigit()
                        .gradientText(colors)
                        .countdownBeat(value)
                    Text("¡A la frente!")
                        .font(.title2.weight(.bold))
                }
                .transition(.swap(calm: reduceMotion))
            } else {
                ZStack {
                    Text(word)
                        .font(.system(size: largeCards ? 64 : 54, weight: .black, design: .rounded))
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.4)
                        .lineLimit(3)
                        // The next word takes the place of the last one while neither shows.
                        .id(word)
                        .transition(.identity)
                }
                // Gone before the verdict can be read over it, and back once that has left.
                .animation(motionSpeed.adjust(flash == nil ? .easeOut(duration: 0.14).delay(0.07) : .easeOut(duration: 0.1))) {
                    $0.opacity(flash == nil ? 1 : 0)
                }
                .accessibilityIdentifier("forehead.word")
                .transition(.swap(calm: reduceMotion))
            }
            if let flash {
                Label(flash == .correct ? "¡Sí!" : "Paso", systemImage: flash == .correct ? "checkmark.circle.fill" : "arrow.uturn.right.circle.fill")
                    .font(.system(size: 48, weight: .black, design: .rounded))
                    .foregroundStyle(.black.opacity(0.85))
                    // Once the word is gone.
                    .transition(.swap(calm: reduceMotion))
            }
        }
        .atLeast(300)
        .background {
            if let flashColor {
                RoundedRectangle(cornerRadius: Metrics.radius, style: .continuous)
                    .fill(flashColor)
                    // Over the card's own margin: the colour fills it up to the rim.
                    .padding(-24)
                    .transition(.opacity)
            }
        }
        .neonCard(colors, padding: 24)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("forehead.card")
    }

    private var clock: some View {
        HStack(spacing: 12) {
            ForeheadTimer(seconds: secondsLeft, start: start, total: total, tint: colors.first ?? Neon.amber)
            Label {
                Rolling(correctCount)
            } icon: {
                Image(systemName: "checkmark.circle.fill")
            }
            .font(.title2.weight(.black))
            .foregroundStyle(Neon.lime.ink)
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .glassPane(Neon.lime.opacity(0.18), in: .capsule)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(correctCount == 1 ? "1 acierto" : "\(correctCount) aciertos")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("forehead.clock")
    }

    // MARK: - Controls

    @ViewBuilder
    private var controls: some View {
        let tint = colors.first ?? Neon.amber
        switch phase {
        case .ready:
            VStack(spacing: 10) {
                BigButton(title: "¡Empezar!", symbol: "play.fill", tint: tint, identifier: "forehead.start") {
                    begin()
                }
                if !hasSensor {
                    Text("Este móvil no tiene sensor de movimiento: usad los botones.")
                        .font(.footnote)
                        .foregroundStyle(.quiet)
                        .fixedSize(horizontal: false, vertical: true)
                        .transition(.opacity)
                }
            }
        case .countdown:
            Color.clear.frame(height: 52)
        case .playing:
            ButtonRow {
                BigButton(title: "Pasar", symbol: "arrow.uturn.right", tint: Neon.orange, prominent: false, identifier: "forehead.pass", cooldown: 0.2) {
                    answer(.pass)
                }
                BigButton(title: "¡Acertada!", symbol: "checkmark", tint: Neon.lime, identifier: "forehead.correct", cooldown: 0.2) {
                    answer(.correct)
                }
            }
        case .done:
            BigButton(title: "Siguiente jugador", symbol: "arrow.right", tint: tint, identifier: "forehead.next") {
                // All in one change: the summary that leaves keeps its player and its answers.
                withAnimation(.dealing) {
                    session.nextTurn()
                    answers = []
                    word = deck.draw() ?? word
                    phase = .ready
                }
            }
        }
    }

    // MARK: - Round

    private func begin() {
        Haptics.tap(.heavy)
        answers = []
        clockTask?.cancel()
        clockTask = Task {
            // 3, 2, 1 while the player lifts the phone to their forehead.
            for value in stride(from: 3, through: 1, by: -1) {
                withAnimation(.dealing) { phase = .countdown(value) }
                Haptics.tap(.medium)
                try? await Task.sleep(for: .milliseconds(LaunchOptions.holdsStill ? 300 : 900))
                if Task.isCancelled { return }
            }
            start = .now
            secondsLeft.value = Forehead.remaining(elapsed: 0, total: total)
            Haptics.success()
            UIApplication.shared.isIdleTimerDisabled = true
            sensor.start()
            withAnimation(.dealing) { phase = .playing }
            // Wakes up on each whole second left, so the round ends exactly when the clock shows 0.
            while !Task.isCancelled {
                let elapsed = Date.now.timeIntervalSince(start)
                let left = total - elapsed
                if left <= 0.02 { break }
                let shown = Forehead.remaining(elapsed: elapsed, total: total)
                if shown != secondsLeft.value {
                    secondsLeft.value = shown
                    if Forehead.isHurry(elapsed: elapsed, total: total) { Haptics.tick(intensity: 0.8) }
                }
                try? await Task.sleep(for: .seconds(max(0.05, left - Double(shown - 1))))
            }
            guard !Task.isCancelled else { return }
            finish()
        }
    }

    private func answer(_ tilt: Forehead.Tilt) {
        guard phase == .playing, flash == nil else { return }
        if tilt == .correct { Haptics.success() } else { Haptics.warning() }
        withAnimation(.snappy(duration: 0.2)) {
            answers.append(ForeheadAnswer(word: word, correct: tilt == .correct))
            flash = tilt
        }
        Task {
            try? await Task.sleep(for: .milliseconds(550))
            // If the clock ran out meanwhile, the next word is dealt for the next player instead (no card wasted).
            if phase == .playing { word = deck.draw() ?? word }
            withAnimation(.snappy(duration: 0.2)) { flash = nil }
        }
    }

    private func finish() {
        stop()
        guard phase == .playing else { return }
        // Back to Ajustes → Pantalla siempre encendida.
        UIApplication.shared.isIdleTimerDisabled = session.keepAwake
        Haptics.boom()
        switch Forehead.verdict(correct: correctCount, seconds: session.roundLength.rawValue) {
        case .flop(let drink): session.give(drink, to: session.currentPlayer)
        case .star, .fine: break
        }
        withAnimation(.dealing) { phase = .done }
    }

    /// Also runs when the game closes: the screen lock is then left to GameScaffold, which turns it back on.
    private func stop() {
        clockTask?.cancel()
        sensor.stop()
    }
}

struct ForeheadAnswer: Identifiable, Equatable, Sendable {
    let id = UUID()
    let word: String
    let correct: Bool
}

/// How the round went: the hits, what they are worth and every answer.
struct ForeheadSummary: View {
    let player: String
    let answers: [ForeheadAnswer]
    let seconds: Int
    let lexicon: Lexicon
    let colors: [Color]

    var body: some View {
        let hits = answers.filter(\.correct).count
        let verdict = Forehead.verdict(correct: hits, seconds: seconds)
        let detail: String = switch verdict {
        case .star(let give): "¡Máquina! \(player) reparte \(lexicon.sips(give))."
        case .fine: lexicon.soberMode ? "Ni bien ni mal: nadie suma." : "Ni bien ni mal: nadie bebe."
        case .flop(let drink): "\(player) \(lexicon.drink(drink))."
        }
        VStack(spacing: 14) {
            Text("\(hits) \(hits == 1 ? "acierto" : "aciertos")")
                .font(.system(.largeTitle, design: .rounded, weight: .black))
            Text(detail)
                .font(.title3.weight(.semibold))
                .foregroundStyle(.quiet)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            // Only a round with more of them than fit on the screen scrolls.
            ScrollsIfNeeded { ForeheadAnswers(answers: answers) }
        }
        .frame(maxWidth: .infinity)
        .neonCard(colors, padding: 22)
        .overlay {
            if case .star = verdict { ConfettiBurst(colors: colors) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("forehead.summary")
    }
}

/// Every answer of the round, right or wrong.
struct ForeheadAnswers: View {
    let answers: [ForeheadAnswer]
    /// Two in a row; one under another once the letters are so big that the words would be cut.
    @ScaledMetric(relativeTo: .footnote) private var narrowest: CGFloat = 130

    var body: some View {
        // Their glass in one pass (a round can bring twenty or more), never melting together.
        GlassGroup(spacing: 4) {
            // Not a lazy grid: like `ViewThatFits`, it makes its cells while the screen is being laid out (see `ScrollsIfNeeded`).
            EvenGrid(columns: .atLeast(narrowest), spacing: 8) {
                ForEach(answers) { answer in
                    Label(answer.word, systemImage: answer.correct ? "checkmark" : "xmark")
                        .font(.footnote.weight(.semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                        .foregroundStyle(answer.correct ? Neon.lime.ink : Neon.quiet)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                        .padding(.horizontal, 6)
                        .glassPane((answer.correct ? Neon.lime : Color.gray).opacity(0.14), in: .capsule)
                }
            }
        }
        .padding(2)
    }
}

/// The ring empties by itself and the number changes once per second. A view of its own, so each second redraws only
/// the clock, not the word card under it.
private struct ForeheadTimer: View {
    let seconds: SecondsLeft
    let start: Date
    let total: Double
    let tint: Color

    var body: some View {
        let secondsLeft = seconds.value
        let hurry = secondsLeft <= 10
        ZStack {
            Circle().stroke(Neon.hairline, lineWidth: 7)
            TimedRing(start: start, end: start.addingTimeInterval(total), lineWidth: 7, colors: [hurry ? Neon.crimson : tint])
                .id(start)
            Rolling(secondsLeft)
                .font(.system(size: 22, weight: .black, design: .rounded))
                .monospacedDigit()
                .foregroundStyle(hurry ? Neon.crimson : .primary)
        }
        .frame(width: 62, height: 62)
    }
}
