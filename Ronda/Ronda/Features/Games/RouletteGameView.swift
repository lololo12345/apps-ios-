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
    /// Goes up by a whole turn with every spin, which leaves the pointer as it was: `PointerAnimation` moves it meanwhile.
    @State private var pointer: Double = 0

    private var wheel: Roulette { Roulette(segments: mode == .hot ? CardBank.rouletteHot : CardBank.rouletteNormal) }
    private var colors: [Color] { GameKind.roulette.gradient(for: mode) }
    private let spinDuration: Double = 3.2

    var body: some View {
        GameScaffold(game: .roulette, mode: mode, locked: spinning) {
            VStack(spacing: 18) {
                Spacer(minLength: 0)
                Text(turnText)
                    .font(.title3.weight(.bold))
                    .gradientText(colors)
                    .phrase(turnText)

                ZStack(alignment: .top) {
                    WheelView(titles: wheel.segments.map { session.lexicon.adapt($0.title) }, palette: palette)
                        .equatable()
                        .rotationEffect(.degrees(rotation))
                        // As big as this, or as what a small iPhone with big text leaves for it.
                        .frame(maxWidth: 300, maxHeight: 300)
                        .aspectRatio(1, contentMode: .fit)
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
                            SoftLight(colors: [(colors.first ?? .clear).opacity(0.45)], core: 0.64)
                                .padding(-40)
                        }
                    WheelPointer()
                        .rotationEffect(.degrees(pointer), anchor: .top)
                        .offset(y: -14)
                        .accessibilityHidden(true)
                }
                .accessibilityElement()
                .accessibilityLabel("Ruleta")
                // After the prize and before the gaps above and below, which would otherwise take their share of its place.
                .layoutPriority(0.5)

                // The room of the prize is there from the start: the wheel spins and brakes without moving from its place.
                RoomFor {
                    prizeText(player: " ", title: " ", detail: wheel.segments.map(\.detail).max { $0.count < $1.count } ?? "")
                        .padding(16)
                } content: {
                    if let result, !spinning {
                        prizeText(player: result.player?.name, title: session.lexicon.adapt(result.segment.title),
                                  detail: session.lexicon.adapt(result.segment.detail))
                            .neonCard(colors, padding: 16)
                            .transition(.pop(calm: calmMotion))
                            .accessibilityIdentifier("roulette.result")
                    } else if !spinning {
                        // Before the first spin of the night.
                        prizeText(player: nil, title: "¿Qué te tocará?", detail: "Girad por turnos y cumplid lo que salga.")
                            .neonCard(colors, padding: 16)
                            .transition(.pop(calm: calmMotion))
                    }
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

    private var turnText: String { "Gira \(session.currentPlayer?.name ?? "")" }

    private func prizeText(player: String?, title: String, detail: String) -> some View {
        VStack(spacing: 6) {
            if let player { Eyebrow("Le ha salido a \(player)") }
            Text(title)
                .font(.title2.weight(.black))
                .gradientText(colors)
            Text(detail)
                .font(.callout)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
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
        if !reduceMotion {
            let crossings = wheel.crossings(from: start, to: target).map { $0 * spinDuration }
            // The whole spin of the pointer is one animation too, set off at the same time as the wheel: it never falls out of
            // step with it, and nothing has to wake up sixty times a second to flick it.
            if !calmMotion, !LaunchOptions.holdsStill {
                withTimedAnimation(Animation(PointerAnimation(swing: PointerSwing(moments: crossings)))) { pointer += 360 }
            }
            startTicks(crossings)
        }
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

    /// A tick in the hand as the slices go past: fast at first, slower and slower as the wheel brakes. Each one waits for its
    /// own moment of the spin, so a late one never delays the rest.
    private func startTicks(_ crossings: [Double]) {
        tickTask?.cancel()
        guard Haptics.enabled else { return }
        let begin = ContinuousClock.now
        tickTask = Task {
            for moment in Roulette.felt(crossings, apart: 0.045) {
                try? await Task.sleep(until: begin + .seconds(moment), tolerance: .zero, clock: .continuous)
                if Task.isCancelled { return }
                Haptics.tick(intensity: 0.5)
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

/// Moves the pointer through a whole spin. It is asked for a full turn (which looks the same at both ends) and answers with
/// where the slices going past leave it at each moment.
private struct PointerAnimation: CustomAnimation {
    let swing: PointerSwing

    func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        guard time < swing.end else { return nil }
        // The wheel turns clockwise, so a slice pushes the tip to the right: the pointer turns the other way.
        return value.scaled(by: -swing.angle(at: time) / 360)
    }
}

/// The arrow over the wheel: each slice that passes knocks its tip aside and it springs back, like a real peg.
private struct WheelPointer: View {
    var body: some View {
        arrow
            .foregroundStyle(.white)
            // A dark copy below instead of a blurred shadow.
            .background {
                arrow
                    .foregroundStyle(.black.opacity(0.35))
                    .offset(y: 2)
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
