import SwiftUI

struct RouletteGameView: View {
    let mode: PartyMode

    @Environment(PartySession.self) private var session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.calmMotion) private var calmMotion

    @State private var rotation: Double = 0
    @State private var spinning = false
    @State private var result: (segment: Roulette.Segment, player: Player?)?
    @State private var resolveTask: Task<Void, Never>?
    @State private var tickTask: Task<Void, Never>?
    /// Each slice that passes flicks the pointer. Kept in its own object, read only by the pointer: the flicks
    /// redraw a small arrow, not the wheel and the cards around it.
    @State private var pointer = PointerFlicks()

    private var wheel: Roulette { Roulette(segments: mode == .hot ? CardBank.rouletteHot : CardBank.rouletteNormal) }
    private var colors: [Color] { GameKind.roulette.gradient(for: mode) }
    private let spinDuration: Double = 3.2

    var body: some View {
        GameScaffold(game: .roulette, mode: mode, locked: spinning) {
            VStack(spacing: 18) {
                Spacer(minLength: 0)
                Text("Gira \(session.currentPlayer?.name ?? "")")
                    .font(.title3.weight(.bold))
                    .gradientText(colors)
                    .contentTransition(.opacity)

                ZStack(alignment: .top) {
                    WheelView(titles: wheel.segments.map { session.lexicon.adapt($0.title) }, palette: palette)
                        .equatable()
                        .rotationEffect(.degrees(rotation))
                        .frame(width: 300, height: 300)
                        // A still lens of Liquid Glass on the hub: the colours of the wheel swirl under it as it spins.
                        .overlay {
                            Image(systemName: "sparkles")
                                .font(.system(size: 24, weight: .bold))
                                .foregroundStyle(.white)
                                .frame(width: 74, height: 74)
                                .glassPane((colors.first ?? Neon.violet).opacity(0.3), in: .circle)
                                .overlay {
                                    Circle().strokeBorder(LinearGradient(colors: [.white.opacity(0.75), .white.opacity(0.1)], startPoint: .top, endPoint: .bottom),
                                                          lineWidth: 1.2)
                                }
                                .accessibilityHidden(true)
                        }
                        // Static glow behind the wheel (a background never affects layout, and unlike a
                        // shadow on the rotating wheel it is not recomputed on every frame of the spin).
                        .background {
                            Circle()
                                .fill(RadialGradient(colors: [(colors.first ?? .clear).opacity(0.45), .clear], center: .center, startRadius: 120, endRadius: 190))
                                .frame(width: 380, height: 380)
                                .allowsHitTesting(false)
                        }
                    WheelPointer(pointer: pointer)
                        .offset(y: -14)
                        .accessibilityHidden(true)
                }
                .accessibilityElement()
                .accessibilityLabel("Ruleta")

                if let result, !spinning {
                    VStack(spacing: 6) {
                        if let player = result.player {
                            Text("Le ha salido a \(player.name)".uppercased())
                                .font(.footnote.weight(.heavy))
                                .tracking(1.2)
                                .foregroundStyle(.secondary)
                        }
                        Text(session.lexicon.adapt(result.segment.title))
                            .font(.title2.weight(.black))
                            .gradientText(colors)
                        Text(session.lexicon.adapt(result.segment.detail))
                            .font(.callout)
                            .multilineTextAlignment(.center)
                    }
                    .frame(maxWidth: .infinity)
                    .neonCard(colors, padding: 16)
                    .transition(.pop(calm: calmMotion))
                    .accessibilityIdentifier("roulette.result")
                }
                Spacer(minLength: 0)
            }
            .motion(.spring(duration: 0.4, bounce: 0.3), value: spinning)
        } controls: {
            BigButton(title: spinning ? "Girando…" : "¡Girar!", symbol: "arrow.clockwise", tint: colors.first ?? Neon.violet, identifier: "roulette.spin") {
                spin()
            }
            .disabled(spinning)
        }
        .onAppear { Haptics.prepare() }
        .onDisappear {
            resolveTask?.cancel()
            tickTask?.cancel()
        }
    }

    private var palette: [Color] {
        mode == .hot
            ? [Neon.crimson, Neon.magenta, Neon.rose, Neon.orange, Neon.violet]
            : [Neon.violet, Neon.cyan, Neon.magenta, Neon.lime, Neon.orange]
    }

    private func spin() {
        var generator = SystemRandomNumberGenerator()
        let index = wheel.pick(using: &generator)
        let jitter = Double.random(in: -1...1, using: &generator)
        let target = wheel.rotation(landingOn: index, from: rotation, extraTurns: reduceMotion ? 1 : 5, jitter: jitter)
        let spinner = session.currentPlayer
        spinning = true
        result = nil
        Haptics.tap(.heavy)
        let start = rotation
        // The ticks and the result follow this exact timing, so Ajustes → Animaciones leaves it alone. These two points
        // make the curve 1 − (1 − t)³, the one the ticks are worked out from: the pointer flicks when a slice passes.
        // It also starts at a speed the eye can follow; any faster and the slices would seem to turn backwards.
        withTimedAnimation(.timingCurve(1.0 / 3, 1, 2.0 / 3, 1, duration: spinDuration)) {
            rotation = target
        }
        startTicks(from: start, to: target)
        resolveTask?.cancel()
        resolveTask = Task {
            try? await Task.sleep(for: .seconds(spinDuration))
            guard !Task.isCancelled else { return }
            let segment = wheel.segments[index]
            apply(segment, spinner: spinner)
            Haptics.success()
            // All in one change: the prize comes out as the next name takes the turn and the button wakes up.
            withAnimation(.spring(duration: 0.4, bounce: 0.3)) {
                result = (segment, spinner)
                spinning = false
                session.nextTurn()
            }
        }
    }

    /// A tick (and a flick of the pointer) each time a slice passes the pointer: fast at first, slower and slower as the
    /// wheel brakes. Each one waits for its own moment of the spin, so a late one never delays the rest.
    private func startTicks(from start: Double, to end: Double) {
        tickTask?.cancel()
        let haptics = Haptics.enabled
        let flicks = !calmMotion && !LaunchOptions.holdsStill
        guard haptics || flicks, !reduceMotion else { return }
        let crossings = wheel.crossings(from: start, to: end)
        let begin = ContinuousClock.now
        tickTask = Task {
            for moment in crossings {
                try? await Task.sleep(until: begin + .seconds(moment * spinDuration), tolerance: .zero, clock: .continuous)
                if Task.isCancelled { return }
                if haptics { Haptics.tick(intensity: 0.5) }
                if flicks { pointer.count += 1 }
            }
        }
    }

    private func apply(_ segment: Roulette.Segment, spinner: Player?) {
        if segment.spinnerSips > 0 { session.give(segment.spinnerSips, to: spinner) }
        if segment.everyoneSips > 0 { session.everyone(segment.everyoneSips) }
        guard mode == .normal, let spinner else { return }
        if segment.title == "Izquierda" { session.give(1, to: session.player(leftOf: spinner)) }
        if segment.title == "Derecha" { session.give(1, to: session.player(rightOf: spinner)) }
    }
}

@MainActor
@Observable
final class PointerFlicks {
    var count = 0
}

/// The arrow over the wheel: each slice that passes knocks its tip aside and it springs back, like a real peg.
private struct WheelPointer: View {
    let pointer: PointerFlicks

    var body: some View {
        arrow
            .foregroundStyle(.white)
            // A dark copy below instead of a blurred shadow.
            .background {
                arrow
                    .foregroundStyle(.black.opacity(0.35))
                    .offset(y: 2)
            }
            .keyframeAnimator(initialValue: 0.0, trigger: pointer.count) { content, angle in
                content.rotationEffect(.degrees(angle), anchor: .top)
            } keyframes: { _ in
                // The wheel turns clockwise, so a passing slice pushes the tip to the right.
                KeyframeTrack {
                    CubicKeyframe(-14, duration: 0.04)
                    CubicKeyframe(5, duration: 0.1)
                    CubicKeyframe(0, duration: 0.12)
                }
            }
    }

    private var arrow: some View {
        Image(systemName: "arrowtriangle.down.fill")
            .font(.system(size: 30))
    }
}

/// Static wheel drawing. Segment i spans [i, i+1) × slice, clockwise from the top.
private struct WheelView: View, Equatable {
    let titles: [String]
    let palette: [Color]

    nonisolated static func == (lhs: WheelView, rhs: WheelView) -> Bool {
        lhs.titles == rhs.titles && lhs.palette == rhs.palette
    }

    var body: some View {
        GeometryReader { proxy in
            let size = min(proxy.size.width, proxy.size.height)
            let radius = size / 2
            let slice = 360.0 / Double(titles.count)
            ZStack {
                ForEach(Array(titles.enumerated()), id: \.offset) { index, title in
                    WedgeShape(start: .degrees(Double(index) * slice - 90), end: .degrees(Double(index + 1) * slice - 90))
                        .fill(palette[index % palette.count].gradient)
                        .overlay {
                            WedgeShape(start: .degrees(Double(index) * slice - 90), end: .degrees(Double(index + 1) * slice - 90))
                                .stroke(Neon.ink, lineWidth: 2)
                        }
                    // Radial label confined to the outer part of its slice so neighbours never overlap.
                    Text(title)
                        .font(.system(size: 13, weight: .heavy, design: .rounded))
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .foregroundStyle(Neon.ink)
                        .frame(width: radius * 0.56, alignment: .trailing)
                        .offset(x: radius * 0.6)
                        .rotationEffect(.degrees((Double(index) + 0.5) * slice - 90))
                }
                Circle()
                    .fill(Neon.ink)
                    .frame(width: size * 0.18, height: size * 0.18)
                    .overlay { Circle().strokeBorder(.white.opacity(0.8), lineWidth: 3) }
            }
            .frame(width: size, height: size)
            .drawingGroup()
        }
    }
}

private struct WedgeShape: Shape {
    let start: Angle
    let end: Angle

    func path(in rect: CGRect) -> Path {
        let center = CGPoint(x: rect.midX, y: rect.midY)
        var path = Path()
        path.move(to: center)
        path.addArc(center: center, radius: min(rect.width, rect.height) / 2, startAngle: start, endAngle: end, clockwise: false)
        path.closeSubpath()
        return path
    }
}
