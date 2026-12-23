import SwiftUI
import UIKit

struct DuelsGameView: View {
    @Environment(PartySession.self) private var session
    @Environment(\.calmMotion) private var calmMotion

    /// Chosen fighters in tap order, in an observable box: a tap redraws the chips and the button, not the duel list.
    @State private var picks = DuelPicks()
    @State private var kind: Duel.Kind = .reflex
    @State private var fighters: (top: Player, bottom: Player)?
    @State private var lastResult: String?

    private let colors = GameKind.duels.gradient(for: .normal)
    private var penalty: Int { PromptDecks.penalty(for: .duels, mode: .normal) }

    var body: some View {
        GameScaffold(game: .duels, mode: .normal) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text("Elige dos jugadores")
                        .font(.headline)
                    PlayerPicker(players: session.players, selection: picks.selection, accent: colors.first ?? Neon.magenta)

                    Text("Elige el duelo")
                        .font(.headline)
                    // The three cards' glass in one pass; spacing below the gap, so they stay apart.
                    GlassGroup(spacing: 8) {
                        VStack(alignment: .leading, spacing: 18) {
                            ForEach(Duel.Kind.allCases) { item in
                                Button {
                                    withAnimation(.snappy(duration: 0.22)) { kind = item }
                                    Haptics.select()
                                } label: {
                                    HStack(spacing: 14) {
                                        Image(systemName: item.symbol)
                                            .font(.title2)
                                            .iconMotion(.fitting(item.symbol), whenever: kind == item)
                                            .frame(width: 36)
                                            .gradientText(colors)
                                            .accessibilityHidden(true)
                                        VStack(alignment: .leading, spacing: 3) {
                                            Text(item.title).font(.headline).foregroundStyle(.primary)
                                            Text(item.instructions).font(.caption).foregroundStyle(.quiet)
                                        }
                                        .multilineTextAlignment(.leading)
                                        Spacer()
                                        PickMark(isOn: kind == item, tint: (colors.first ?? .white).ink)
                                    }
                                    // Grey until it is chosen; both looks are painted, and choosing one only fades them.
                                    .modifier(TwoToneCard(colors: [Neon.hairline, Neon.hairline], otherColors: colors, showsOther: kind == item,
                                                          radius: 18, padding: 14))
                                }
                                .buttonStyle(GlassKeyStyle())
                                .accessibilityAddTraits(kind == item ? .isSelected : [])
                                .accessibilityIdentifier("duel.kind.\(item.rawValue)")
                            }
                        }
                    }

                    if let lastResult {
                        Label {
                            Text(lastResult)
                        } icon: {
                            // Held up as the arena leaves and the result comes into view.
                            Image(systemName: "trophy.fill")
                                .iconArrival(.lift, trigger: fighters == nil ? 1 : 0)
                                .accessibilityHidden(true)
                        }
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Neon.amber.ink)
                        .id(lastResult)
                        .transition(.pop(calm: calmMotion))
                    }
                }
                .multilineTextAlignment(.leading)
                .padding(.horizontal, Metrics.gutter)
                .padding(.top, 20)
                .padding(.bottom, 12)
                .motion(.smooth, value: lastResult)
            }
            .scrollIndicators(.hidden)
            // With many players the list goes on behind the button and fades there, instead of ending in a straight cut through
            // the last card.
            .safeAreaBar(edge: .bottom, spacing: 0) {
                DuelStartButton(picks: picks, tint: colors.first ?? Neon.magenta) { startDuel() }
                    .padding(.horizontal, Metrics.gutter)
                    .padding(.top, 8)
                    .padding(.bottom, 12)
            }
            // As wide as the screen, or the light around the cards would be cut at the sides.
            .padding(.horizontal, -Metrics.gutter)
        } controls: {
            EmptyView()
        }
        .fullScreenCover(isPresented: Binding(get: { fighters != nil }, set: { if !$0 { fighters = nil } })) {
            if let fighters {
                DuelArena(kind: kind, top: fighters.top, bottom: fighters.bottom, onResult: { result in
                    finish(result, top: fighters.top, bottom: fighters.bottom)
                }, keepAwake: session.keepAwake)
                // A root of its own: it gets the display settings (Animaciones, Efectos ligeros…) again.
                .displaySettings(session)
            }
        }
    }

    private func startDuel() {
        let chosen = picks.ids.compactMap { id in session.players.first { $0.id == id } }
        guard chosen.count == 2 else { return }
        Haptics.tap(.heavy)
        fighters = (chosen[0], chosen[1])
    }

    private func finish(_ result: Duel.Result, top: Player, bottom: Player) {
        switch result {
        case .winner(let side):
            let loser = side == .top ? bottom : top
            let winner = side == .top ? top : bottom
            session.give(penalty, to: loser)
            lastResult = "Ganó \(winner.name). \(loser.name) \(session.lexicon.drink(penalty))."
        case .tie:
            session.give(1, to: [top.id, bottom.id])
            lastResult = "Empate: \(top.name) y \(bottom.name) \(session.lexicon.soberMode ? "suman" : "beben") \(session.lexicon.sips(1))."
        }
    }
}

/// The two fighters in tap order; picking a third replaces the oldest pick.
@MainActor @Observable final class DuelPicks: SaidTwice {
    var ids: [UUID] = [] { didSet { said(\.ids) } }

    /// Picker binding that never holds more than two players.
    var selection: Binding<Set<UUID>> {
        Binding { Set(self.ids) } set: { newValue in
            var ids = self.ids.filter { newValue.contains($0) }
            for id in newValue where !ids.contains(id) { ids.append(id) }
            while ids.count > 2 { ids.removeFirst() }
            self.ids = ids
        }
    }
}

/// The round mark at the end of an option: an empty circle, or a tick in the colour of the game. Two layers that fade and
/// grow: one symbol replaced by another is drawn again on every frame, and takes longer than the choice itself.
private struct PickMark: View {
    let isOn: Bool
    let tint: Color

    var body: some View {
        ZStack {
            Image(systemName: "circle")
                .foregroundStyle(.quiet)
                .opacity(isOn ? 0 : 1)
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(tint)
                .scaleEffect(isOn ? 1 : 0.5)
                .opacity(isOn ? 1 : 0)
        }
        .accessibilityHidden(true)
    }
}

/// Start button that alone follows the picks, so choosing fighters leaves the rest of the screen alone.
private struct DuelStartButton: View {
    let picks: DuelPicks
    let tint: Color
    let action: () -> Void

    var body: some View {
        BigButton(title: "¡A luchar!", symbol: "bolt.fill", tint: tint, waits: true, identifier: "duel.start", action: action)
            .disabled(picks.ids.count != 2)
    }
}

/// Face-to-face arena: the top half is rotated so each player reads their side.
struct DuelArena: View {
    let kind: Duel.Kind
    let top: Player
    let bottom: Player
    let onResult: (Duel.Result) -> Void
    var keepAwake = true

    @Environment(\.dismiss) private var dismiss
    @Environment(\.calmMotion) private var calmMotion

    private enum Phase: Equatable {
        case countdown(Int)
        case waiting
        case live
        case finished(Duel.Result)
    }

    @State private var phase: Phase = .countdown(3)
    /// Tap counts live in their own observable object: a tap redraws only that player's number, not the arena.
    @State private var taps = TapCounts()
    @State private var rounds: [Duel.ColorRound] = []
    @State private var roundIndex = 0
    @State private var task: Task<Void, Never>?
    /// When the tap race ends; the countdown under each score is drawn from it (no state ticking every 100 ms).
    @State private var tapsEnd = Date.now
    /// «3,3»: one decimal, with the Spanish comma.
    private static let tenths = FloatingPointFormatStyle<Double>.number.precision(.fractionLength(1)).locale(Locale(identifier: "es_ES"))

    var body: some View {
        ZStack {
            Neon.ink.ignoresSafeArea()
            VStack(spacing: 0) {
                half(.top, player: top)
                    .rotationEffect(.degrees(180))
                Rectangle()
                    .fill(LinearGradient(colors: [Neon.magenta, Neon.orange], startPoint: .leading, endPoint: .trailing))
                    .frame(height: 3)
                half(.bottom, player: bottom)
            }
            .ignoresSafeArea()

            if case .finished = phase {
                ButtonRow {
                    // In white: under it there may be any of the colours of the result.
                    BigButton(title: "Volver", symbol: "arrow.uturn.left", tint: .white, prominent: false, identifier: "duel.back") {
                        dismiss()
                    }
                    BigButton(title: "Revancha", symbol: "arrow.counterclockwise", tint: Neon.magenta, identifier: "duel.rematch") {
                        rematch()
                    }
                }
                // Between the two players there is no room for more.
                .dynamicTypeSize(...DynamicTypeSize.accessibility1)
                .padding(.horizontal, 32)
                // On the very line between the two players: the middle of the screen, not that of what the clock and the home bar leave.
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .ignoresSafeArea()
                .transition(.pop(calm: calmMotion))
            }
        }
        .statusBarHidden()
        // Fingers land all over it, up to the edges: the time and the home bar ask twice.
        .defersSystemGestures(on: .all)
        // The duel arena is always dark: two players face each other over full-screen colour flashes.
        .environment(\.colorScheme, .dark)
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = keepAwake
            begin()
        }
        .onDisappear { task?.cancel() }
    }

    // MARK: - Halves

    private func half(_ side: Duel.Side, player: Player) -> some View {
        ZStack {
            background(for: side)
            VStack(spacing: 10) {
                Text(player.name)
                    .font(.title2.weight(.black))
                content(for: side)
            }
            .foregroundStyle(.white)
            .padding()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // Counts the instant a finger lands (not when it lifts), and both players can hammer their halves at the
        // same time: every finger on every half counts.
        .overlay { TouchDownSurface { tapped(side) } }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { tapped(side) }
        .accessibilityIdentifier("duel.half.\(side == .top ? "top" : "bottom")")
    }

    private func background(for side: Duel.Side) -> some View {
        let color: Color = switch phase {
        case .live where kind == .reflex: Neon.lime.opacity(0.85)
        case .finished(.winner(let winner)): winner == side ? Neon.lime.opacity(0.35) : Neon.crimson.opacity(0.35)
        case .finished(.tie): Neon.amber.opacity(0.3)
        default: Neon.surface
        }
        // Each player owns a colour: magenta on top, orange below, glowing from the middle line (the top half is
        // turned upside down, so «top» is the middle of the screen for both halves).
        let own = side == .top ? Neon.magenta : Neon.orange
        return ZStack {
            color
            RadialGradient(colors: [own.opacity(0.42), own.opacity(0.12), .clear],
                           center: .top, startRadius: 0, endRadius: 420)
        }
        // The signal to touch lights up in a single frame: the first to see it wins.
        .motion(kind == .reflex && phase == .live ? nil : .easeOut(duration: 0.12), value: phase)
    }

    @ViewBuilder
    private func content(for side: Duel.Side) -> some View {
        switch phase {
        case .countdown(let value):
            Rolling(value)
                .font(.system(size: 80, weight: .black, design: .rounded))
                .monospacedDigit()
                .countdownBeat(value)
                // The first of the colours lands in its place right away: nothing may be left there.
                .transition(.asymmetric(insertion: .swap(calm: calmMotion), removal: kind == .colors ? .identity : .swap(calm: calmMotion)))
        case .waiting:
            Text("Espera al verde…")
                .font(.title3.weight(.semibold))
                // Gone in the very frame in which «¡TOCA!» lights up, or they would be read one over the other.
                .transition(.asymmetric(insertion: .swap(calm: calmMotion), removal: .identity))
        case .live:
            switch kind {
            case .reflex:
                Text("¡TOCA!").font(.system(size: 56, weight: .black, design: .rounded)).foregroundStyle(Neon.ink)
                    .transition(.asymmetric(insertion: .identity, removal: .swap(calm: calmMotion)))
            case .taps:
                VStack(spacing: 4) {
                    TapCountText(taps: taps, side: side)
                    TimelineView(.periodic(from: .now, by: 0.1)) { context in
                        // «3,3 s»: a decimal comma, as in Spanish.
                        Text("\(max(0, tapsEnd.timeIntervalSince(context.date)).formatted(Self.tenths)) s")
                            .font(.headline.monospacedDigit())
                            .foregroundStyle(.quiet)
                    }
                }
                .transition(.swap(calm: calmMotion))
            case .colors:
                if rounds.indices.contains(roundIndex) {
                    let round = rounds[roundIndex]
                    Text(Duel.ColorRound.palette[round.word])
                        .font(.system(size: 52, weight: .black, design: .rounded))
                        .foregroundStyle(inkColor(round.ink))
                        .id(roundIndex)
                        // Each word lands with a little spring; the last one is gone at once, so they never mix.
                        .transition(calmMotion ? .identity : .asymmetric(insertion: .pose(scale: 0.7), removal: .identity))
                }
            }
        case .finished(let result):
            Text(resultText(result, side: side))
                .font(.system(size: 34, weight: .black, design: .rounded))
                .multilineTextAlignment(.center)
                .transition(.swap(calm: calmMotion))
                // Confetti on the winner's half.
                .overlay {
                    if result == .winner(side) { ConfettiBurst(colors: [Neon.lime, Neon.amber, Neon.cyan]) }
                }
        }
    }

    private func inkColor(_ index: Int) -> Color {
        [Color.red, Color.blue, Color.green, Color.yellow][index]
    }

    private func resultText(_ result: Duel.Result, side: Duel.Side) -> String {
        switch result {
        case .tie: "Empate"
        case .winner(let winner): winner == side ? "¡Ganas! 🏆" : "Pierdes 🍻"
        }
    }

    // MARK: - Flow

    private func rematch() {
        task?.cancel()
        taps.reset()
        roundIndex = 0
        withAnimation(.smooth(duration: 0.25)) { phase = .countdown(3) }
        begin()
    }

    private func begin() {
        Haptics.prepare()
        var generator = SystemRandomNumberGenerator()
        rounds = Duel.colorRounds(using: &generator)
        task = Task {
            for value in stride(from: 3, through: 1, by: -1) {
                withAnimation(.snappy(duration: 0.25)) { phase = .countdown(value) }
                Haptics.tap(.medium)
                try? await Task.sleep(for: .milliseconds(700))
                if Task.isCancelled { return }
            }
            switch kind {
            case .reflex:
                withAnimation(.snappy(duration: 0.25)) { phase = .waiting }
                try? await Task.sleep(for: .seconds(Double.random(in: 1.5...4.5)))
                if Task.isCancelled || phase != .waiting { return }
                // At once, never animated: the first to see it wins.
                phase = .live
                Haptics.tap(.heavy)
            case .taps:
                tapsEnd = Date.now.addingTimeInterval(Duel.tapDuration)
                withAnimation(.snappy(duration: 0.2)) { phase = .live }
                try? await Task.sleep(for: .seconds(Duel.tapDuration))
                if Task.isCancelled { return }
                finish(Duel.resolveTaps(top: taps.top, bottom: taps.bottom))
            case .colors:
                // The first one lands with the same little spring as the rest.
                withAnimation(.spring(duration: 0.24, bounce: 0.4)) { phase = .live }
                for index in rounds.indices {
                    withAnimation(.spring(duration: 0.24, bounce: 0.4)) { roundIndex = index }
                    try? await Task.sleep(for: .milliseconds(1100))
                    if Task.isCancelled || phase != .live { return }
                }
                // Nobody tapped on a match: both drink.
                finish(.tie)
            }
        }
    }

    private func tapped(_ side: Duel.Side) {
        switch phase {
        case .waiting where kind == .reflex:
            finish(Duel.resolveReflex(tap: side, beforeGo: true))
        case .live:
            switch kind {
            case .reflex:
                finish(Duel.resolveReflex(tap: side, beforeGo: false))
            case .taps:
                if side == .top { taps.top += 1 } else { taps.bottom += 1 }
                Haptics.tap()
            case .colors:
                guard rounds.indices.contains(roundIndex) else { return }
                finish(Duel.resolveColorTap(side: side, round: rounds[roundIndex]))
            }
        default:
            break
        }
    }

    private func finish(_ result: Duel.Result) {
        guard !isFinished else { return }
        task?.cancel()
        Haptics.boom()
        withAnimation(.spring(duration: 0.35)) { phase = .finished(result) }
        onResult(result)
    }

    private var isFinished: Bool {
        if case .finished = phase { return true }
        return false
    }
}

@MainActor
@Observable
final class TapCounts: SaidTwice {
    var top = 0 { didSet { said(\.top) } }
    var bottom = 0 { didSet { said(\.bottom) } }

    func reset() {
        top = 0
        bottom = 0
    }
}

/// One player's tap count in the race.
private struct TapCountText: View {
    let taps: TapCounts
    let side: Duel.Side

    var body: some View {
        // Ten or more a second: each one is in its place before the next.
        Rolling(side == .top ? taps.top : taps.bottom, pace: 2.6)
            .font(.system(size: 72, weight: .black, design: .rounded).monospacedDigit())
    }
}
