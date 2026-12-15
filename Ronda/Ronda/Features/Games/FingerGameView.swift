import SwiftUI

/// «El Dedo»: everyone keeps a finger on the screen; after a couple of still seconds the phone picks one finger
/// (who has to do what the card says) or splits the fingers into two teams.
struct FingerGameView: View {
    let mode: PartyMode

    @Environment(PartySession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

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
    @State private var generator = SeededGenerator(seed: LaunchOptions.isUITesting ? 5 : UInt64.random(in: 0...UInt64.max))

    private var colors: [Color] { GameKind.finger.gradient(for: mode) }
    private var lexicon: Lexicon { session.lexicon }
    private static let palette: [Color] = [Neon.cyan, Neon.magenta, Neon.lime, Neon.amber, Neon.violet, Neon.orange, Neon.rose]
    private static let teamColors: [Color] = [Neon.cyan, Neon.magenta]

    var body: some View {
        GameScaffold(game: .finger, mode: mode) {
            VStack(spacing: 14) {
                modePicker
                    .padding(.top, 10)
                surface
                if let result { resultBanner(result) }
            }
            .padding(.bottom, 8)
            .animation(.spring(duration: 0.4, bounce: 0.2), value: result)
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
        HStack(spacing: 6) {
            ForEach(FingerPick.Mode.allCases) { item in
                let selected = pickMode == item
                Button {
                    guard result == nil else { return }
                    Haptics.select()
                    withAnimation(.snappy(duration: 0.25)) { pickMode = item }
                } label: {
                    Label(item.title, systemImage: item.symbol)
                        .font(.subheadline.weight(.bold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 10)
                        .foregroundStyle(selected ? Color.black : Color.primary)
                        .glassEffect(selected ? .regular.tint(colors.first ?? Neon.lime) : .regular, in: .capsule)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("finger.mode.\(item.rawValue)")
            }
        }
    }

    /// The big touch area. Circles follow the fingers; a ring around each one fills while they stay still.
    private var surface: some View {
        let empty = result == nil ? fingerIDs.isEmpty : frozen.isEmpty
        return ZStack {
            RoundedRectangle(cornerRadius: Metrics.radius, style: .continuous)
                .fill(.clear)
                .neonCard(colors, padding: 0, glow: 0.18)
            if empty {
                VStack(spacing: 12) {
                    Image(systemName: "hand.point.up.fill")
                        .font(.system(size: 56, weight: .bold))
                        .gradientText(colors)
                        .symbolEffect(.pulse, options: .repeating, isActive: !reduceMotion && !LaunchOptions.isUITesting)
                    Text("Poned todos un dedo aquí")
                        .font(.system(.title2, design: .rounded, weight: .bold))
                    Text("Y no os mováis…")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .allowsHitTesting(false)
                .transition(.opacity)
            }
            TimelineView(.animation(paused: result != nil || fingerIDs.count < FingerPick.minimumFingers)) { context in
                let progress = FingerPick.progress(stillFor: context.date.timeIntervalSince(stillSince))
                FingerMarks(board: board, frozen: result == nil ? nil : frozen) { id in
                    fingerMark(id: id, progress: fingerIDs.count >= FingerPick.minimumFingers ? progress : 0)
                }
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
    }

    private func color(for id: Int) -> Color {
        if case .teams(let first) = result {
            return first.contains(id) ? Self.teamColors[0] : Self.teamColors[1]
        }
        return Self.palette[(id - 1) % Self.palette.count]
    }

    private func fingerMark(id: Int, progress: Double) -> some View {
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
            Circle()
                .trim(from: 0, to: progress)
                .stroke(.white, style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .frame(width: 100, height: 100)
                .opacity(result == nil ? 1 : 0)
            if chosen == true {
                Image(systemName: "star.fill")
                    .font(.system(size: 30, weight: .black))
                    .foregroundStyle(.black.opacity(0.8))
            }
        }
        .scaleEffect(scale)
        .opacity(chosen == false ? 0.35 : 1)
        .animation(.spring(duration: 0.45, bounce: 0.35), value: result)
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
        .neonCard(colors, radius: 22, padding: 16, glow: 0.12)
        .transition(.move(edge: .bottom).combined(with: .opacity))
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
            Text(fingerIDs.count < FingerPick.minimumFingers ? "Hacen falta al menos 2 dedos." : "Quietos…")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .frame(height: 52)
                .contentTransition(.opacity)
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
            Haptics.boom()
            withAnimation(.spring(duration: 0.45, bounce: 0.3)) { result = .one(winner) }
        case .teams:
            let teams = FingerPick.teams(ids, using: &generator)
            Haptics.success()
            withAnimation(.spring(duration: 0.45, bounce: 0.3)) { result = .teams(Set(teams.first)) }
        }
    }

    private func reset() {
        Haptics.select()
        countdown?.cancel()
        task = deck.draw() ?? task
        frozen = [:]
        // Fingers still on the glass carry on: the next round starts as soon as they move or someone else joins.
        fingerIDs = []
        board.points = [:]
        withAnimation { result = nil }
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
