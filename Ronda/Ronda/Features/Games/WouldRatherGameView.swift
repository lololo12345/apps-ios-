import SwiftUI

/// «¿Qué prefieres?»: a dilemma, a countdown, everyone votes with a hand at once and the minority drinks.
struct WouldRatherGameView: View {
    let mode: PartyMode

    @Environment(PartySession.self) private var session
    @Environment(\.calmMotion) private var reduceMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.largeCards) private var largeCards

    private enum Phase: Equatable {
        case question
        case countdown(Int)
        case pick
    }

    @State private var deck = GameDeck()
    @State private var dilemma: Dilemma?
    /// The section it comes from: in Mezcla, either.
    @State private var cardMode: PartyMode?
    @State private var phase: Phase = .question
    @State private var dealt = 0
    @State private var countdownTask: Task<Void, Never>?

    private var colors: [Color] { GameKind.wouldRather.gradient(for: mode) }
    private var cardColors: [Color] { GameKind.wouldRather.gradient(for: cardMode ?? mode) }
    private var penalty: Int { PromptDecks.penalty(for: .wouldRather, mode: mode) }
    private var lexicon: Lexicon { session.lexicon }

    var body: some View {
        GameScaffold(game: .wouldRather, mode: mode) {
            VStack(spacing: 14) {
                Spacer(minLength: 4)
                // Each of the two in a stack that stays, which is the one that asks for room: what comes in and goes away keeps for itself how much
                // it matters (`layoutPriority`), and with little height the sign below chose before the options.
                ZStack {
                    if let dilemma {
                        VStack(spacing: 10) {
                            option(lexicon.adapt(dilemma.first), letter: "A", hand: "hand.point.up.fill", tint: cardColors[0], knot: .bottom)
                                .hotSeal(cardMode, in: mode)
                            Text("o")
                                .font(.system(.title2, design: .rounded, weight: .black))
                                .gradientText(cardColors)
                                .frame(width: 46, height: 46)
                                .glassPane(in: .circle)
                                .padding(.vertical, -26)
                                .zIndex(1)
                            option(lexicon.adapt(dilemma.second), letter: "B", hand: "hand.point.down.fill", tint: cardColors[1], knot: .top)
                        }
                        .id(dealt)
                        .transition(.deal(reduceMotion: reduceMotion))
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("rather.card")
                    }
                }
                // They take what they need of all that the rest can spare.
                .layoutPriority(2)
                ZStack {
                    if case .countdown(let value) = phase {
                        Rolling(value)
                            .font(.system(size: 80, weight: .black, design: .rounded))
                            .monospacedDigit()
                            .gradientText(colors)
                            .countdownBeat(value)
                            .transition(.swap(calm: reduceMotion))
                    } else if phase == .pick {
                        Label("¡Votad ya! Arriba A, abajo B", systemImage: "hand.raised.fill")
                            .font(.headline)
                            .lineLimit(1)
                            .minimumScaleFactor(0.7)
                            .padding(.horizontal, 14).padding(.vertical, 8)
                            .glassPane(colors[0].opacity(0.25), in: .capsule)
                            .transition(.swap(calm: reduceMotion))
                    } else {
                        SipBadge(count: penalty, lexicon: lexicon, prefix: typeSize.isAccessibilitySize ? "Minoría:" : lexicon.soberMode ? "La minoría suma" : "La minoría bebe")
                            .transition(.swap(calm: reduceMotion))
                    }
                }
                // Room for the numbers of the countdown. While they vote there are names below, and on a small iPhone it is the first
                // to give some up.
                .frame(minHeight: 44, maxHeight: 90)
                .layoutPriority(1)
                Spacer(minLength: 4)
            }
        } controls: {
            controls
        }
        .onAppear {
            guard dilemma == nil else { return }
            deck = session.questions(for: .wouldRather, mode: mode)
            draw()
            Haptics.prepare()
        }
        .onDisappear { countdownTask?.cancel() }
    }

    private func option(_ text: String, letter: String, hand: String, tint: Color, knot: VerticalEdge) -> some View {
        GivesWay(from: 154, to: 56, air: 18, tightest: 8, knot: knot) {
            HStack(spacing: 14) {
                let name = Text(letter).font(.system(.title2, design: .rounded, weight: .black))
                // Without room for both, the letter alone.
                ViewThatFits(in: .vertical) {
                    VStack(spacing: 4) {
                        name
                        Image(systemName: hand).font(.caption.weight(.bold)).accessibilityHidden(true)
                    }
                    name
                }
                .foregroundStyle(tint.isBright ? Neon.ink : .white)
                .frame(width: 52)
                .frame(minHeight: 40, idealHeight: 64, maxHeight: 64)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(tint.gradient))
                WholeWords(text)
                    .font(.system(largeCards ? .title : .title3, design: .rounded, weight: .bold))
                    .multilineTextAlignment(.leading)
                    .minimumScaleFactor(0.5)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .padding(.horizontal, 18)
        }
        .neonCard([tint, tint.opacity(0.5)], padding: 0)
    }

    @ViewBuilder
    private var controls: some View {
        switch phase {
        case .question, .countdown:
            VStack(spacing: 10) {
                BigButton(title: "3, 2, 1… ¡Votad!", symbol: "hand.raised.fill", tint: colors[0], waits: true, identifier: "rather.vote") {
                    startCountdown()
                }
                .disabled(phase != .question)
                BigButton(title: "Otro dilema", symbol: "shuffle", tint: colors[0], prominent: false, identifier: "rather.skip") {
                    Haptics.select()
                    next()
                }
                .disabled(phase != .question)
            }
        case .pick:
            VStack(spacing: 12) {
                // «Empate: siguiente», says the button while nobody is picked.
                Text("¿Quién ha quedado en minoría?")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.quiet)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                PickAndContinue(players: session.players, accent: colors[0], title: { $0.isEmpty ? "Empate: siguiente" : "Siguiente" },
                                identifier: "rather.next") { losers in
                    session.give(penalty, to: losers)
                    next()
                }
            }
        }
    }

    private func draw() {
        var raw = deck.draw()
        // A malformed card is skipped rather than shown half-empty.
        var guardCount = 0
        while let candidate = raw, Dilemma(candidate.text) == nil, guardCount < 5 {
            raw = deck.draw()
            guardCount += 1
        }
        dilemma = raw.flatMap { Dilemma($0.text) }
        cardMode = raw?.mode
        dealt += 1
    }

    private func next() {
        withAnimation(.dealing) {
            phase = .question
            draw()
        }
    }

    private func startCountdown() {
        countdownTask?.cancel()
        countdownTask = Task {
            for value in stride(from: 3, through: 1, by: -1) {
                withAnimation(.spring(duration: 0.3)) { phase = .countdown(value) }
                Haptics.tap(.medium)
                try? await Task.sleep(for: .milliseconds(750))
                if Task.isCancelled { return }
            }
            Haptics.success()
            withAnimation(.spring(duration: 0.4, bounce: 0.15)) { phase = .pick }
        }
    }
}

/// As tall as what it holds, with `air` above and below, and never less than `from`. Where that much is not to be had (a small iPhone,
/// big text, a lot of names below) it comes down little by little, as far as `to`: first the air goes, and only then does the text shrink.
private struct GivesWay: Layout {
    let from: CGFloat
    let to: CGFloat
    let air: CGFloat
    let tightest: CGFloat
    /// The edge with the «o» that joins the two options: it lies over this much of it.
    let knot: VerticalEdge
    private static let covered: CGFloat = 15

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let content = subviews.first else { return .zero }
        let natural = content.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        let tallest = max(natural.height + air * 2, from)
        return CGSize(width: proposal.width ?? natural.width, height: min(tallest, max(to, proposal.height ?? tallest)))
    }

    /// In the middle, or as far from it as it takes for the «o» not to touch it.
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard let content = subviews.first else { return }
        let room = ProposedViewSize(width: bounds.width, height: bounds.height - tightest - Self.covered)
        let half = content.sizeThatFits(room).height / 2
        let y = knot == .bottom ? min(bounds.midY, bounds.maxY - Self.covered - half) : max(bounds.midY, bounds.minY + Self.covered + half)
        content.place(at: CGPoint(x: bounds.midX, y: y), anchor: .center, proposal: room)
    }
}
