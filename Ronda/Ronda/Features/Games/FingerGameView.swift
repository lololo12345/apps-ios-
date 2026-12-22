import SwiftUI

/// «El Dedo»: everyone keeps a finger on the screen; after a couple of still seconds the phone picks one finger
/// (who has to do what the card says) or splits the fingers into two teams.
struct FingerGameView: View {
    let mode: PartyMode

    @Environment(PartySession.self) private var session
    @Environment(\.calmMotion) private var calmMotion

    private enum Result: Equatable {
        case one(Int)
        case teams(Set<Int>)
    }

    @State private var deck = CardDeck()
    @State private var task = ""
    @State private var pickMode: FingerPick.Mode = .one
    /// Where the fingers are. Only the circles read it, so a finger sliding a little redraws them and nothing else.
    @State private var board = FingerBoard()
    /// Which fingers are down: the rest of the screen only changes when a finger comes or goes.
    @State private var fingerIDs: Set<Int> = []
    /// Fingers as they were when the phone chose, so the result stays on screen after everyone lets go.
    @State private var frozen: [Int: CGPoint] = [:]
    @State private var result: Result?
    @State private var stillSince = Date.now
    @State private var countdown: Task<Void, Never>?
    @State private var surfaceSize: CGSize = .zero
    /// How far down the board the result goes, chosen with it: over nobody who has to be seen.
    @State private var resultSpot: CGFloat = 0
    /// A line of the result, which grows with the iPhone's text size.
    @ScaledMetric(relativeTo: .headline) private var line: CGFloat = 22
    @State private var generator = SeededGenerator(seed: LaunchOptions.isUITesting ? 5 : UInt64.random(in: 0...UInt64.max))

    private var colors: [Color] { GameKind.finger.gradient(for: mode) }
    private var lexicon: Lexicon { session.lexicon }
    private static let palette: [Color] = [Neon.cyan, Neon.magenta, Neon.lime, Neon.amber, Neon.violet, Neon.orange, Neon.rose]
    private static let teamColors: [Color] = [Neon.cyan, Neon.magenta]

    var body: some View {
        // Always: everybody's hands are on the screen.
        GameScaffold(game: .finger, mode: mode, locked: true) {
            VStack(spacing: 14) {
                modePicker
                    .padding(.top, 16)
                surface
            }
            .padding(.bottom, 8)
        } controls: {
            controls
        }
        .onAppear {
            guard task.isEmpty else { return }
            deck = CardDeck(PromptDecks.prompts(for: .finger, mode: mode, intensity: session.intensity),
                            key: DeckKey.of("finger", mode: mode.rawValue, intensity: session.intensity.rawValue))
            task = deck.draw() ?? ""
            Haptics.prepare()
        }
        .onDisappear { countdown?.cancel() }
    }

    // MARK: - Pieces

    private var modePicker: some View {
        GlassSegmented(options: FingerPick.Mode.allCases, selection: $pickMode, compact: true,
                       title: \.title, symbol: { $0.symbol }, colors: { _ in colors },
                       identifier: { "finger.mode.\($0.rawValue)" })
            // Fixed once the fingers have been picked.
            .allowsHitTesting(result == nil)
    }

    /// The big touch area. Circles follow the fingers; a ring around each one fills while they stay still.
    private var surface: some View {
        let empty = result == nil ? fingerIDs.isEmpty : frozen.isEmpty
        return ZStack {
            RoundedRectangle(cornerRadius: Metrics.radius, style: .continuous)
                .fill(.clear)
                .neonCard(colors, padding: 0, glow: 0.18)
            // The invitation melts away under the first finger. Animated here alone: the circles never lag behind.
            ZStack {
                if empty {
                    VStack(spacing: 12) {
                        Image(systemName: "hand.point.up.fill")
                            .font(.system(size: 56, weight: .bold))
                            .gradientText(colors)
                            .idleIconMotion(.tap, rest: 1.2)
                        Text("Poned todos un dedo aquí")
                            .font(.system(.title2, design: .rounded, weight: .bold))
                        Text("Y no os mováis…")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    .transition(.opacity)
                }
            }
            .motion(.smooth(duration: 0.2), value: empty)
            .allowsHitTesting(false)
            FingerMarks(board: board, frozen: result == nil ? nil : frozen) { id in
                fingerMark(id: id)
            }
            .allowsHitTesting(false)
            MultiTouchSurface { points in
                touched(points)
            }
            .accessibilityLabel("Zona para poner los dedos")
            .accessibilityIdentifier("finger.surface")
        }
        .background {
            GeometryReader { proxy in
                Color.clear.onAppear { surfaceSize = proxy.size }
                    .onChange(of: proxy.size) { _, size in surfaceSize = size }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        // On the board, which stays as it is. Pushing its edge up, whoever had their finger down there ended up behind the result,
        // star and all.
        .overlay {
            ResultPlace(spot: resultSpot) {
                if let result {
                    resultBanner(result)
                        .transition(.pop(calm: calmMotion))
                }
            }
            // Fingers land on the board through it: the next round starts with them.
            .allowsHitTesting(false)
        }
    }

    private func color(for id: Int) -> Color {
        if case .teams(let first) = result {
            return first.contains(id) ? Self.teamColors[0] : Self.teamColors[1]
        }
        return Self.palette[(id - 1) % Self.palette.count]
    }

    private func fingerMark(id: Int) -> some View {
        let tint = color(for: id)
        let chosen: Bool? = if case .one(let winner) = result { winner == id } else { nil }
        let scale: CGFloat = switch chosen {
        case true?: 1.6
        case false?: 0.6
        case nil: 1
        }
        return ZStack {
            // Soft light under the finger: a radial gradient, no blur.
            Circle()
                .fill(RadialGradient(colors: [tint.opacity(0.55), tint.opacity(0)], center: .center, startRadius: 20, endRadius: 80))
                .frame(width: 160, height: 160)
            Circle()
                .fill(tint.opacity(0.9))
                .frame(width: 78, height: 78)
            // Fills by itself while nobody moves; a finger coming or going starts it over (new id).
            if fingerIDs.count >= FingerPick.minimumFingers || result != nil {
                TimedRing(start: stillSince, end: stillSince.addingTimeInterval(FingerPick.settle), draining: false,
                          lineWidth: 5, colors: [.white])
                    .id(stillSince)
                    .frame(width: 100, height: 100)
                    .opacity(result == nil ? 1 : 0)
            }
            if chosen == true {
                Image(systemName: "star.fill")
                    .font(.system(size: 30, weight: .black))
                    .foregroundStyle(.black.opacity(0.8))
                    .iconArrival(.fitting("star.fill"))
            }
        }
        .scaleEffect(scale)
        .opacity(chosen == false ? 0.35 : 1)
        .motion(.spring(duration: 0.45, bounce: 0.35), value: result)
        .modifier(FingerLanding())
    }

    private func resultBanner(_ result: Result) -> some View {
        let title: String
        let detail: String
        switch result {
        case .one:
            title = "¡Ese dedo!"
            detail = lexicon.adapt(task)
        case .teams(let first):
            title = "Dos equipos"
            detail = "Azul: \(first.count) · Rosa: \(frozen.count - first.count). ¡A jugar!"
        }
        return VStack(spacing: 6) {
            Text(title)
                .font(.system(.title2, design: .rounded, weight: .black))
                .gradientText(colors)
            Text(detail)
                .font(.headline)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .neonCard(colors, radius: 22, padding: 16, glow: 0.12, solid: true)
        .overlay {
            if case .one = result { ConfettiBurst(colors: colors, count: 28) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("finger.result")
    }

    @ViewBuilder
    private var controls: some View {
        let tint = colors.first ?? Neon.lime
        if result != nil {
            BigButton(title: "Otra vez", symbol: "arrow.clockwise", tint: tint, identifier: "finger.again") {
                reset()
            }
        } else if LaunchOptions.isUITesting {
            // UI tests cannot put several fingers down: they simulate four.
            BigButton(title: "Simular dedos", symbol: "hand.point.up.fill", tint: tint, prominent: false, identifier: "finger.simulate") {
                let size = surfaceSize == .zero ? CGSize(width: 340, height: 420) : surfaceSize
                touched([1: CGPoint(x: size.width * 0.28, y: size.height * 0.3), 2: CGPoint(x: size.width * 0.72, y: size.height * 0.34),
                         3: CGPoint(x: size.width * 0.32, y: size.height * 0.7), 4: CGPoint(x: size.width * 0.7, y: size.height * 0.72)])
            }
        } else {
            let ready = fingerIDs.count >= FingerPick.minimumFingers
            Text(ready ? "Quietos…" : "Hacen falta al menos 2 dedos.")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .phrase(ready)
                .frame(height: 52)
        }
    }

    // MARK: - Logic

    private func touched(_ points: [Int: CGPoint]) {
        guard result == nil else { return }
        board.points = points
        let ids = Set(points.keys)
        guard ids != fingerIDs else { return }
        // A finger came or went: the suspense starts over.
        if ids.count > fingerIDs.count { Haptics.tick(intensity: 0.5) }
        fingerIDs = ids
        stillSince = .now
        countdown?.cancel()
        guard ids.count >= FingerPick.minimumFingers else { return }
        countdown = Task {
            try? await Task.sleep(for: .seconds(FingerPick.settle))
            guard !Task.isCancelled, fingerIDs == ids else { return }
            choose()
        }
    }

    private func choose() {
        frozen = board.points
        let ids = frozen.keys.sorted()
        switch pickMode {
        case .one:
            guard let winner = FingerPick.chooseOne(ids, using: &generator) else { return }
            // The others fade away: only the one chosen has to be seen.
            makeRoom(for: 5 * line, over: [winner], radius: 66)
            Haptics.boom()
            withAnimation(.spring(duration: 0.45, bounce: 0.3)) { result = .one(winner) }
        case .teams:
            let teams = FingerPick.teams(ids, using: &generator)
            makeRoom(for: 4 * line, over: ids, radius: 42)
            Haptics.success()
            withAnimation(.spring(duration: 0.45, bounce: 0.3)) { result = .teams(Set(teams.first)) }
        }
    }

    /// Chooses where a result about `height` tall goes, away from the circles of `ids`.
    private func makeRoom(for height: CGFloat, over ids: [Int], radius: CGFloat) {
        let marks = ids.compactMap { frozen[$0] }.map { FingerPick.Mark(y: $0.y, radius: radius) }
        resultSpot = FingerPick.clearSpot(on: surfaceSize.height, for: height, marks: marks)
    }

    private func reset() {
        Haptics.select()
        countdown?.cancel()
        // All in one change: the result that leaves keeps its challenge instead of flashing the next one.
        withAnimation(.dealing) {
            task = deck.draw() ?? task
            frozen = [:]
            // Fingers still on the glass carry on: the next round starts as soon as they move or someone else joins.
            fingerIDs = []
            board.points = [:]
            result = nil
        }
    }
}

/// Where the result of a round goes: its middle `spot` points down the board, and always inside it.
private struct ResultPlace: Layout {
    let spot: CGFloat
    var margin: CGFloat = 12

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        proposal.replacingUnspecifiedDimensions()
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let width = max(0, bounds.width - margin * 2)
        for result in subviews {
            let height = result.sizeThatFits(ProposedViewSize(width: width, height: nil)).height
            let top = min(max(spot - height / 2, margin), max(margin, bounds.height - margin - height))
            result.place(at: CGPoint(x: bounds.midX, y: bounds.minY + top), anchor: .top, proposal: ProposedViewSize(width: width, height: height))
        }
    }
}

/// The circle springs open under the finger that has just landed. Its own animation: the circle's place is never
/// animated, so it follows the finger to the millimetre.
private struct FingerLanding: ViewModifier {
    @Environment(\.calmMotion) private var calmMotion
    @State private var landed = false

    func body(content: Content) -> some View {
        content
            .scaleEffect(landed || calmMotion || LaunchOptions.holdsStill ? 1 : 0.35)
            .motion(.spring(duration: 0.38, bounce: 0.45), value: landed)
            .onAppear { landed = true }
    }
}

/// Finger positions for «El Dedo», kept apart from the view's state so moving fingers only redraw the circles.
@MainActor @Observable
final class FingerBoard {
    var points: [Int: CGPoint] = [:]
}

/// The circles under the fingers (live) or as they were when the phone chose (frozen).
private struct FingerMarks<Mark: View>: View {
    let board: FingerBoard
    let frozen: [Int: CGPoint]?
    @ViewBuilder let mark: (Int) -> Mark

    var body: some View {
        let shown = frozen ?? board.points
        ZStack {
            ForEach(shown.keys.sorted(), id: \.self) { id in
                if let point = shown[id] {
                    mark(id).position(point)
                }
            }
        }
    }
}
