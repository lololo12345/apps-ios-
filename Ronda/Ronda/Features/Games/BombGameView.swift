import SwiftUI
import UIKit

/// Hot potato with categories: the phone ticks faster and faster and explodes at a random moment.
struct BombGameView: View {
    let mode: PartyMode

    @Environment(PartySession.self) private var session
    @Environment(\.calmMotion) private var reduceMotion

    private enum Phase: Equatable {
        case ready
        case burning
        case exploded

        var drawing: BombDrawing.Phase {
            switch self {
            case .ready: .ready
            case .burning: .burning
            case .exploded: .exploded
            }
        }
    }

    @State private var categories = CardDeck()
    @State private var category = ""
    @State private var phase: Phase = .ready
    /// Ticks and heat live in their own observable object, read only by the bomb drawing: the fuse ticking up to
    /// ten times a second redraws the bomb, not the category card, the texts and the buttons around it.
    @State private var fuse = FuseState()
    @State private var fuseTask: Task<Void, Never>?
    /// Two big buttons, one over the other.
    @ScaledMetric(relativeTo: .headline) private var buttonsHeight: CGFloat = 110
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var shakes: CGFloat = 0
    @State private var flash = false

    /// It may need more height than there is, as in `GameScaffold`: a small iPhone, or big letters.
    private var tight: Bool { session.shortWindow || typeSize >= .xxLarge }
    private var colors: [Color] { GameKind.bomb.gradient(for: mode) }
    private var penalty: Int { PromptDecks.penalty(for: .bomb, mode: mode) }

    var body: some View {
        GameScaffold(game: .bomb, mode: mode, locked: phase == .burning) {
            VStack(spacing: 22) {
                Spacer(minLength: 0)
                VStack(spacing: 8) {
                    Eyebrow("Categoría", colors: colors)
                    WholeWords(category)
                        .font(.system(size: 30, weight: .bold, design: .rounded))
                        .multilineTextAlignment(.center)
                        .minimumScaleFactor(0.6)
                        // Where there is little room the bomb gives way, and from there on everything shrinks together (see `FitsBetween`): alone,
                        // over the names of the whole table, what matters most ended in «…».
                        .fixedSize(horizontal: false, vertical: tight)
                        .id(category)
                        .transition(.swap(calm: reduceMotion))
                        .accessibilityIdentifier("bomb.category")
                }
                .frame(maxWidth: .infinity)
                .neonCard(colors)
                .layoutPriority(2)

                // The air around it is the first to go where there is little height (on a small iPhone, with the names below), and then its size:
                // it is always the same drawing, shown as small as its room.
                BombDrawing(fuse: fuse, phase: phase.drawing, reduceMotion: reduceMotion)
                    .frame(minHeight: tight ? 90 : 150, maxHeight: 230)
                    .visualEffect { bomb, room in bomb.scaleEffect(min(1, room.size.height / 150)) }
                    .layoutPriority(0.5)

                RoomFor {
                    status(Self.howTo)
                } content: {
                    status(statusText)
                        .phrase(statusText)
                }
                Spacer(minLength: 0)
            }
        } controls: {
            controls
        }
        .modifier(ShakeEffect(shakes: shakes, amplitude: reduceMotion ? 0 : 14))
        .overlay {
            // Explosion flash.
            Color.white
                .opacity(flash ? 0.55 : 0)
                .ignoresSafeArea()
                .allowsHitTesting(false)
        }
        .onAppear {
            guard category.isEmpty else { return }
            categories = session.deck(for: .bomb, mode: mode)
            category = categories.draw() ?? ""
            Haptics.prepare()
        }
        .onDisappear { fuseTask?.cancel() }
    }

    private func status(_ text: String) -> some View {
        Text(text)
            .font(.headline)
            .foregroundStyle(.quiet)
            .multilineTextAlignment(.center)
    }

    private static let howTo = "Encended la mecha y pasad el móvil diciendo una palabra cada uno."

    private var statusText: String {
        switch phase {
        case .ready: Self.howTo
        case .burning: "¡Rápido! Di una palabra y pásala."
        case .exploded: "¡BOOM! Quien tenga el móvil en la mano, pierde."
        }
    }

    @ViewBuilder
    private var controls: some View {
        switch phase {
        case .ready:
            VStack(spacing: 10) {
                BigButton(title: "Encender la mecha", symbol: "flame.fill", tint: Neon.orange, identifier: "bomb.start") {
                    light()
                }
                BigButton(title: "Otra categoría", symbol: "shuffle", tint: Neon.orange, prominent: false, identifier: "bomb.skip") {
                    withAnimation(.dealing) { category = categories.draw() ?? category }
                    Haptics.select()
                }
            }
        case .burning:
            Text("No toques nada: solo pásala 🔥")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.quiet)
                // As tall as the two buttons it takes the place of: the bomb must not move as its fuse is lit.
                .frame(maxWidth: .infinity, minHeight: buttonsHeight)
        case .exploded:
            VStack(spacing: 12) {
                Text("¿Quién la tenía?")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.quiet)
                PlayerPick(players: session.players, single: true, accent: Neon.orange) { holder in
                    BigButton(title: holder.wrappedValue.isEmpty ? "Elige a quien perdió" : session.lexicon.drink(penalty).capitalizedFirst, symbol: "arrow.right", tint: Neon.orange, waits: true, identifier: "bomb.next") {
                        session.give(penalty, to: holder.wrappedValue)
                        withAnimation(.dealing) {
                            phase = .ready
                            fuse.heat = 0
                            category = categories.draw() ?? category
                        }
                    }
                    .disabled(holder.wrappedValue.isEmpty)
                }
            }
        }
    }

    private func light() {
        var generator = SystemRandomNumberGenerator()
        // The tests with pictures know when it goes off.
        let timing = LaunchOptions.holdsStill ? BombFuse(duration: 2) : BombFuse(using: &generator, range: session.fuseLength.range)
        withAnimation(.smooth(duration: 0.3)) { phase = .burning }
        fuse.ticks = 0
        Haptics.tap(.heavy)
        // The phone never locks while the bomb is ticking, even with Pantalla siempre encendida off.
        UIApplication.shared.isIdleTimerDisabled = true
        fuseTask?.cancel()
        fuseTask = Task {
            let start = Date.now
            while !Task.isCancelled {
                let elapsed = Date.now.timeIntervalSince(start)
                if timing.hasExploded(elapsed: elapsed) { break }
                fuse.ticks += 1
                fuse.heat = min(1, elapsed / timing.duration)
                if fuse.heat > 0.7 { Haptics.tap(.heavy) } else { Haptics.tick(intensity: min(1, 0.4 + fuse.heat)) }
                try? await Task.sleep(for: .seconds(timing.tickInterval(elapsed: elapsed)))
            }
            guard !Task.isCancelled else { return }
            UIApplication.shared.isIdleTimerDisabled = session.keepAwake
            Haptics.boom()
            // The blast bounces and shakes by itself (`BombDrawing`, `ShakeEffect`); the texts and the names move as in the
            // other games.
            withAnimation(.dealing) {
                phase = .exploded
                fuse.heat = 1
            }
            guard !reduceMotion else { return }
            withAnimation(.linear(duration: 0.55)) { shakes += 1 }
            flash = true
            try? await Task.sleep(for: .milliseconds(40))
            withAnimation(.easeOut(duration: 0.6)) { flash = false }
        }
    }
}

@MainActor
@Observable
final class FuseState: SaidTwice {
    var ticks = 0 { didSet { said(\.ticks) } }
    var heat: Double = 0 { didSet { said(\.heat) } }
}

/// The bomb itself: glows hotter and shakes with every tick of the fuse.
private struct BombDrawing: View {
    enum Phase: Equatable { case ready, burning, exploded }

    let fuse: FuseState
    let phase: Phase
    let reduceMotion: Bool

    var body: some View {
        let heat = fuse.heat
        let ticks = fuse.ticks
        let exploded = phase == .exploded
        ZStack {
            if exploded && !reduceMotion && !LaunchOptions.holdsStill {
                ShockWave()
            }
            // Two drawings, each made once. The bomb is gone in the very frame in which the blast bursts out of its place; for the next
            // round the blast shrinks away and another bomb is set down.
            ZStack {
                // One font size for both: the blast grows with a transform (a font size can't animate, it jumps), and
                // drawn at the big size and scaled down, the emoji stays sharp.
                Text(exploded ? "💥" : "💣")
                    .font(.system(size: 150))
                    .accessibilityLabel(exploded ? "La bomba ha explotado" : "Bomba")
                    .id(exploded)
                    .transition(change)
            }
            .scaleEffect(exploded ? 1 : (phase == .burning && ticks.isMultiple(of: 2) && !reduceMotion ? 0.9 : 0.8))
            .rotationEffect(.degrees(phase == .burning && !reduceMotion ? (ticks.isMultiple(of: 2) ? -4 : 4) : 0))
            .motion(.spring(duration: 0.18, bounce: 0.5), value: ticks)
            .motion(.spring(duration: 0.4, bounce: 0.4), value: phase)
        }
        // A faint light that is always there and a strong one over it, both drawn once: the heat only turns the second one up.
        // Colours that grow little by little would paint the light again on every frame, all the way to the bang. Behind, so it
        // can reach past the bomb's own space: cut there, it would look like a disc.
        .background {
            ZStack {
                SoftLight(colors: [Neon.orange.opacity(0.2), Neon.crimson.opacity(0)])
                SoftLight(colors: [Neon.orange.opacity(0.75), Neon.crimson.opacity(0.25)])
                    .opacity(heat)
            }
            .frame(width: 300, height: 300)
            .scaleEffect(0.9 + heat * 0.3)
            .motion(.easeInOut(duration: 0.4), value: heat)
        }
    }

    private var change: AnyTransition {
        let resting = AnyTransition.pop(calm: reduceMotion)
        guard phase == .exploded else { return .asymmetric(insertion: resting, removal: .identity) }
        return .asymmetric(insertion: reduceMotion ? .identity : .pose(scale: 0.7), removal: resting)
    }
}

/// Two rings of light that burst out of the bomb and fade as they grow: transforms and an opacity on plain strokes, once.
private struct ShockWave: View {
    @State private var burst = false

    var body: some View {
        ZStack {
            ring(Neon.amber, width: 10, size: 3.4, delay: 0)
            ring(Neon.crimson, width: 6, size: 2.6, delay: 0.09)
        }
        .onAppear { burst = true }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func ring(_ color: Color, width: CGFloat, size: CGFloat, delay: Double) -> some View {
        Circle()
            .strokeBorder(color, lineWidth: width)
            .frame(width: 150, height: 150)
            .scaleEffect(burst ? size : 0.4)
            .opacity(burst ? 0 : 0.9)
            .motion(.easeOut(duration: 0.7).delay(delay), value: burst)
    }
}

extension String {
    /// "bebe 2 sorbos" → "Bebe 2 sorbos"
    var capitalizedFirst: String {
        guard let first else { return self }
        return first.uppercased() + dropFirst()
    }
}
