import SwiftUI

/// «Confesiones anónimas»: one question, everyone writes an answer in secret, then the answers are read out
/// shuffled and the table guesses who wrote each one.
struct ConfessionsGameView: View {
    let mode: PartyMode

    @Environment(PartySession.self) private var session
    @Environment(\.calmMotion) private var reduceMotion
    @Environment(\.largeCards) private var largeCards

    private enum Phase: Equatable {
        case prompt
        /// The phone goes to the k-th writer.
        case handover(Int)
        case writing(Int)
        /// Reading the i-th confession; the table guesses.
        case reading(Int)
        case revealed(Int, Confession.Verdict)
    }

    @State private var deck = GameDeck()
    @State private var card = GameDeck.Card()
    @State private var phase: Phase = .prompt
    /// What the writer is typing, in an object of its own: a key press redraws the field, its counter and «Enviar»,
    /// not the whole game.
    @State private var draft = ConfessionDraft()
    @State private var written: [Confession] = []
    @State private var shuffled: [Confession] = []
    @State private var firstSeat = 0
    @State private var dealt = 0
    @State private var generator = SeededGenerator(seed: LaunchOptions.isUITesting ? 21 : UInt64.random(in: 0...UInt64.max))
    @FocusState private var typing: Bool

    private var colors: [Color] { GameKind.confessions.gradient(for: mode) }
    private var prompt: String { card.text }
    /// In Mezcla, a card of Hot brings its own colours.
    private var cardColors: [Color] { GameKind.confessions.gradient(for: card.mode ?? mode) }
    private var lexicon: Lexicon { session.lexicon }
    private var players: [Player] { session.players }

    var body: some View {
        GameScaffold(game: .confessions, mode: mode, locked: phase != .prompt) {
            VStack(spacing: 0) {
                Spacer(minLength: 8)
                Group {
                    switch phase {
                    case .prompt:
                        PromptCardView(text: lexicon.adapt(prompt), colors: cardColors, eyebrow: "Todos contestáis en secreto", symbol: GameKind.confessions.symbol)
                    case .handover(let step):
                        handoverCard(step: step)
                    case .writing(let step):
                        writingCard(step: step)
                    case .reading(let index), .revealed(let index, _):
                        // One and the same: as two cases, the card would go away for another one like it.
                        confessionCard(index: index, verdict: verdict)
                    }
                }
                .hotSeal(card.mode, in: mode)
                .id(cardID)
                .transition(.deal(reduceMotion: reduceMotion))
                Spacer(minLength: 8)
            }
        } controls: {
            controls
        }
        .onAppear {
            guard prompt.isEmpty else { return }
            deck = session.questions(for: .confessions, mode: mode)
            newRound(dealing: false)
            Haptics.prepare()
        }
    }

    /// Whether the table was right, once the author is known.
    private var verdict: Confession.Verdict? {
        if case .revealed(_, let verdict) = phase { verdict } else { nil }
    }

    /// Revealing the author keeps the same card on screen (the verdict pops in); every other step deals a new one.
    private var cardID: String {
        switch phase {
        case .reading(let index), .revealed(let index, _): "\(dealt)-read-\(index)"
        default: "\(dealt)-\(phase)"
        }
    }

    // MARK: - Cards

    private func writer(_ step: Int) -> Player? {
        guard !players.isEmpty else { return nil }
        return players[(firstSeat + step) % players.count]
    }

    private func handoverCard(step: Int) -> some View {
        VStack(spacing: 16) {
            Eyebrow("Confesión \(step + 1) de \(players.count)", colors: cardColors)
            Image(systemName: "envelope.fill")
                .font(.system(size: 50, weight: .bold))
                .gradientText(cardColors)
                .iconArrival(.letter, trigger: step)
                .accessibilityHidden(true)
            WholeWords("Pasa el móvil a \(writer(step)?.name ?? "alguien")")
                .font(.system(.title, design: .rounded, weight: .bold))
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.6)
            Text("Que nadie lea lo que escribe.")
                .font(.callout)
                .foregroundStyle(.quiet)
                .fixedSize(horizontal: false, vertical: true)
        }
        .atLeast(240)
        .neonCard(cardColors, padding: 24)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("confess.handover")
    }

    private func writingCard(step: Int) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Eyebrow("Escribe \(writer(step)?.name ?? "")", colors: cardColors, alignment: .leading)
            Text(lexicon.adapt(prompt))
                .font(.system(.title3, design: .rounded, weight: .bold))
                .fixedSize(horizontal: false, vertical: true)
            ConfessionEntry(draft: draft, tint: colors.first ?? Neon.rose, typing: $typing) { send(step: step) }
        }
        .multilineTextAlignment(.leading)
        .frame(maxWidth: .infinity, alignment: .leading)
        .neonCard(cardColors, padding: 22)
        // The keyboard comes up once the card has landed: two big movements at once get in each other's way.
        .task {
            if !LaunchOptions.holdsStill { try? await Task.sleep(for: .milliseconds(350)) }
            guard !Task.isCancelled else { return }
            typing = true
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("confess.writing")
    }

    private func confessionCard(index: Int, verdict: Confession.Verdict?) -> some View {
        let confession = shuffled.indices.contains(index) ? shuffled[index] : nil
        let author = players.first { $0.id == confession?.author }?.name ?? "alguien"
        return VStack(spacing: 14) {
            Eyebrow("Confesión \(index + 1) de \(shuffled.count)", colors: cardColors)
            Text(lexicon.adapt(prompt))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.quiet)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            WholeWords("«\(confession?.text ?? "")»")
                .font(.system(largeCards ? .largeTitle : .title, design: .rounded, weight: .bold))
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.5)
                .accessibilityIdentifier("confess.text")
            if let verdict {
                VStack(spacing: 6) {
                    Text(verdict == .caught ? "¡Pillado! Era de \(author)" : "¡Fallo! Era de \(author)")
                        .font(.title3.weight(.black))
                        .gradientText(cardColors)
                    Text(verdict == .caught ? "\(author) \(lexicon.drink(Confession.penalty))." : "\(author) reparte \(lexicon.sips(Confession.penalty)) a quien quiera.")
                        .font(.headline)
                        .multilineTextAlignment(.center)
                }
                // Whole on any iPhone: with little room, it is the confession above that gets smaller.
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .glassPane((cardColors.first ?? Neon.rose).opacity(0.18), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                // Someone guessed the author: confetti.
                .overlay {
                    if verdict == .caught { ConfettiBurst(colors: cardColors) }
                }
                .transition(.pop(calm: reduceMotion))
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("confess.verdict")
            }
        }
        .atLeast(240)
        .neonCard(cardColors, padding: 22)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("confess.card")
    }

    // MARK: - Controls

    @ViewBuilder
    private var controls: some View {
        let tint = colors.first ?? Neon.rose
        switch phase {
        case .prompt:
            VStack(spacing: 10) {
                BigButton(title: "Empezar a escribir", symbol: "pencil", tint: tint, identifier: "confess.start") {
                    Haptics.tap(.medium)
                    withAnimation(.dealing) { phase = .handover(0) }
                }
                BigButton(title: "Otra pregunta", symbol: "shuffle", tint: tint, prominent: false, identifier: "confess.skip") {
                    Haptics.select()
                    withAnimation(.dealing) {
                        card = deck.draw() ?? card
                        dealt += 1
                    }
                }
            }
        case .handover(let step):
            BigButton(title: "Soy \(writer(step)?.name ?? ""): escribir", symbol: "pencil.line", tint: tint, identifier: "confess.open") {
                Haptics.tap(.medium)
                draft.text = ""
                withAnimation(.dealing) { phase = .writing(step) }
            }
        case .writing(let step):
            ButtonRow {
                BigButton(title: lexicon.soberMode ? "Paso: +\(lexicon.amount(Confession.penalty))" : "Paso: bebo \(lexicon.amount(Confession.penalty))", tint: tint, prominent: false, identifier: "confess.pass") {
                    session.give(Confession.penalty, to: writer(step))
                    advance(after: step)
                }
                SendConfessionButton(draft: draft, tint: tint) {
                    send(step: step)
                }
            }
        case .reading(let index):
            VStack(spacing: 12) {
                Text("¿De quién es?")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.quiet)
                PlayerPick(players: players, single: true, accent: tint) { guess in
                    BigButton(title: "Revelar", symbol: "eye.fill", tint: tint, waits: true, identifier: "confess.reveal") {
                        reveal(index, guess: guess.wrappedValue.first)
                    }
                    .disabled(guess.wrappedValue.isEmpty)
                }
            }
        case .revealed(let index, _):
            let last = index + 1 >= shuffled.count
            BigButton(title: last ? "Otra pregunta" : "Siguiente confesión", symbol: "arrow.right", tint: tint, identifier: "confess.next") {
                if last {
                    newRound(passingTurn: true)
                } else {
                    withAnimation(.dealing) { phase = .reading(index + 1) }
                }
            }
        }
    }

    // MARK: - Round

    /// All in one change: the confession that leaves stays as it was instead of flashing the next question.
    private func newRound(dealing: Bool = true, passingTurn: Bool = false) {
        withAnimation(dealing ? .dealing : nil) {
            if passingTurn { session.nextTurn() }
            written = []
            shuffled = []
            firstSeat = players.firstIndex { $0.id == session.currentPlayer?.id } ?? 0
            card = deck.draw() ?? card
            // The game's first round writes on the card that is already on screen: a new one would be built twice as it opens.
            if dealing { dealt += 1 }
            phase = .prompt
        }
    }

    private func send(step: Int) {
        guard case .writing(let current) = phase, current == step,
              let text = Confession.clean(draft.text), let author = writer(step) else { return }
        written.append(Confession(author: author.id, text: text))
        Haptics.success()
        advance(after: step)
    }

    /// The answer goes away with its card, still written: the field is wiped when the next writer opens theirs.
    private func advance(after step: Int) {
        typing = false
        if step + 1 < players.count {
            withAnimation(.dealing) { phase = .handover(step + 1) }
        } else if written.isEmpty {
            // Everybody passed: next question.
            newRound(passingTurn: true)
        } else {
            withAnimation(.dealing) {
                shuffled = Confession.shuffled(written, using: &generator)
                phase = .reading(0)
            }
        }
    }

    private func reveal(_ index: Int, guess pick: UUID?) {
        guard shuffled.indices.contains(index), let pick else { return }
        let confession = shuffled[index]
        let verdict = Confession.verdict(guess: pick, author: confession.author)
        if verdict == .caught {
            session.give(Confession.penalty, to: [confession.author])
            Haptics.boom()
        } else {
            Haptics.success()
        }
        withAnimation(.spring(duration: 0.45, bounce: 0.25)) { phase = .revealed(index, verdict) }
    }
}

/// What the writer of a confession is typing.
@MainActor @Observable
final class ConfessionDraft: SaidTwice {
    var text = "" { didSet { said(\.text) } }
}

/// The secret answer's field and its counter. Only these read the text as it is typed.
private struct ConfessionEntry: View {
    @Bindable var draft: ConfessionDraft
    let tint: Color
    var typing: FocusState<Bool>.Binding
    let onSend: () -> Void
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // One line: with the keyboard up there is no room for more of them. With very large letters, so few words that they stay large.
        let promise = typeSize.isAccessibilitySize ? "En secreto" : "Nadie sabrá que es tuya… si no te pillan."
        TextField("Tu respuesta, en secreto…", text: $draft.text, axis: .vertical)
            .lineLimit(2...4)
            .font(.title3)
            .padding(14)
            .glassPane(tint.opacity(0.12), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .focused(typing)
            .submitLabel(.send)
            .onSubmit(onSend)
            .onChange(of: draft.text) { _, text in
                // A return key in the vertical field sends the answer instead of adding a line.
                if text.contains("\n") {
                    draft.text = text.replacingOccurrences(of: "\n", with: "")
                    onSend()
                } else if text.count > Confession.maxLength {
                    draft.text = String(text.prefix(Confession.maxLength))
                }
            }
            .accessibilityIdentifier("confess.field")
        Text("\(draft.text.count)/\(Confession.maxLength) · \(promise)")
            .font(.caption)
            .foregroundStyle(.quiet)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.5)
            // Smaller to go on one line, never for want of height: under a question of two lines, with the keyboard of a small iPhone up, it could
            // not be read.
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// «Enviar», on once there is something to send: the only part of the controls that follows the typing.
private struct SendConfessionButton: View {
    let draft: ConfessionDraft
    let tint: Color
    let action: () -> Void

    var body: some View {
        BigButton(title: "Enviar", symbol: "paperplane.fill", tint: tint, waits: true, identifier: "confess.send", action: action)
            .disabled(Confession.clean(draft.text) == nil)
    }
}
