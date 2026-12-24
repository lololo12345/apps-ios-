import SwiftUI

/// «Termómetro»: a scale between two ends and a secret point only the clue giver sees. They say something that
/// sits right there; the table moves the needle together.
struct ThermometerGameView: View {
    let mode: PartyMode

    @Environment(PartySession.self) private var session
    @Environment(\.calmMotion) private var reduceMotion

    private enum Phase: Equatable {
        case handover
        case target
        case guess
        case reveal(Thermometer.Score)
    }

    @State private var deck = CardDeck()
    @State private var spectrum: Spectrum?
    @State private var target = 50
    /// Where the needle is. In an object of its own: dragging it redraws the needle, not this whole screen.
    @State private var needle = ThermoNeedle()
    @State private var phase: Phase = .handover
    @State private var dealt = 0
    @State private var generator = SeededGenerator(seed: LaunchOptions.isUITesting ? 11 : UInt64.random(in: 0...UInt64.max))

    private var colors: [Color] { GameKind.thermometer.gradient(for: mode) }
    private var lexicon: Lexicon { session.lexicon }
    private var giver: String { session.currentPlayer?.name ?? "quien tenga el turno" }

    var body: some View {
        GameScaffold(game: .thermometer, mode: mode, locked: phase == .target || phase == .guess) {
            VStack(spacing: 18) {
                Spacer(minLength: 4)
                Group {
                    switch phase {
                    case .handover:
                        handoverCard
                    case .target, .guess, .reveal:
                        dialCard
                    }
                }
                .id("\(dealt)-\(phase == .handover)")
                .transition(.deal(reduceMotion: reduceMotion))
                Spacer(minLength: 4)
            }
        } controls: {
            controls
        }
        .onAppear {
            guard spectrum == nil else { return }
            deck = session.deck(for: .thermometer, mode: mode)
            newRound(dealing: false)
            Haptics.prepare()
        }
    }

    // MARK: - Cards

    private var handoverCard: some View {
        VStack(spacing: 16) {
            Image(systemName: "thermometer.medium")
                .font(.system(size: 54, weight: .bold))
                .gradientText(colors)
                .idleIconMotion(.rise, rest: 1.6)
                .accessibilityHidden(true)
            WholeWords("Pasa el móvil a \(giver)")
                .font(.system(.title, design: .rounded, weight: .bold))
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.6)
            Text("Va a ver dónde está el punto secreto. Que nadie más mire.")
                .font(.callout)
                .foregroundStyle(.quiet)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            if let spectrum {
                scaleLabels(spectrum)
            }
        }
        .atLeast(260)
        .neonCard(colors, padding: 24)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("thermo.handover")
    }

    private var dialCard: some View {
        VStack(spacing: 14) {
            Eyebrow(eyebrow, colors: colors)
            ThermoDial(colors: dialColors, target: showsTarget ? target : nil, needle: needle,
                       showsNeedle: phase != .target, interactive: phase == .guess)
                .frame(maxWidth: 340)
            if let spectrum {
                scaleLabels(spectrum)
            }
            // Always the room of the longest one: the dial stays under the finger from the clue to the result.
            RoomFor(centered: true) {
                instructionText(Self.clueInstruction)
            } content: {
                instructionText(instruction)
                    .phrase(instruction)
                    .accessibilityIdentifier("thermo.instruction")
            }
        }
        .frame(maxWidth: .infinity)
        .neonCard(colors, padding: 20)
        // Right in the middle: confetti.
        .overlay {
            if phase == .reveal(.bullseye) { ConfettiBurst(colors: dialColors) }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("thermo.card")
    }

    /// The dial always runs cold → hot: blue on the left, red on the right.
    private var dialColors: [Color] { mode == .hot ? [Neon.violet, Neon.magenta, Neon.crimson] : [Neon.cyan, Neon.amber, Neon.crimson] }

    private var showsTarget: Bool {
        switch phase {
        case .target, .reveal: true
        default: false
        }
    }

    private var eyebrow: String {
        switch phase {
        case .target: "Solo \(giver)"
        case .guess: "Pista de \(giver)"
        case .reveal(let score): title(for: score)
        case .handover: ""
        }
    }

    private static let clueInstruction = "Di en voz alta algo que, para ti, esté justo en la zona blanca. Luego pulsa el botón para esconderla."

    private func instructionText(_ text: String) -> some View {
        Text(text)
            .font(.callout.weight(.semibold))
            .foregroundStyle(.quiet)
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
    }

    private var instruction: String {
        switch phase {
        case .target: Self.clueInstruction
        case .guess: "Entre todos, arrastrad la aguja hasta donde creáis que está el punto."
        case .reveal(let score): detail(for: score)
        case .handover: ""
        }
    }

    private func title(for score: Thermometer.Score) -> String {
        switch score {
        case .bullseye: "¡En el centro!"
        case .close: "¡Muy cerca!"
        case .near: "Por poco"
        case .far: "¡Lejísimos!"
        }
    }

    private func detail(for score: Thermometer.Score) -> String {
        switch score {
        case .bullseye, .close: "\(giver) reparte \(lexicon.sips(Thermometer.reward(for: score))) a quien quiera."
        case .near: lexicon.soberMode ? "Ni para ti ni para mí: nadie suma." : "Ni para ti ni para mí: nadie bebe."
        case .far: "Toda la mesa \(lexicon.drink(1))."
        }
    }

    private func scaleLabels(_ spectrum: Spectrum) -> some View {
        HStack(alignment: .top, spacing: 12) {
            label(spectrum.left, systemImage: "arrow.left", color: dialColors.first ?? Neon.cyan, alignment: .leading)
            label(spectrum.right, systemImage: "arrow.right", color: dialColors.last ?? Neon.crimson, alignment: .trailing)
        }
        // Both ends as tall as the longer one, even when only one of them needs two lines.
        .fixedSize(horizontal: false, vertical: true)
        // Half a card wide: any bigger and the long words are split in two, and the dial above has to shrink for them.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("thermo.scale")
    }

    private func label(_ text: String, systemImage: String, color: Color, alignment: HorizontalAlignment) -> some View {
        VStack(alignment: alignment, spacing: 4) {
            Image(systemName: systemImage)
                .font(.caption.weight(.black))
                .foregroundStyle(color.ink)
                .accessibilityHidden(true)
            WholeWords(text, fits: 7)
                .font(.headline)
                .multilineTextAlignment(alignment == .leading ? .leading : .trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment == .leading ? .topLeading : .topTrailing)
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .glassPane(color.opacity(0.16), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
    }

    // MARK: - Controls

    @ViewBuilder
    private var controls: some View {
        let tint = colors.first ?? Neon.cyan
        switch phase {
        case .handover:
            VStack(spacing: 10) {
                BigButton(title: "Soy \(giver): ver el punto", symbol: "eye.fill", tint: tint, identifier: "thermo.peek") {
                    Haptics.tap(.medium)
                    withAnimation(.dealing) { phase = .target }
                }
                BigButton(title: "Otra escala", symbol: "shuffle", tint: tint, prominent: false, identifier: "thermo.skip") {
                    Haptics.select()
                    withAnimation(.dealing) {
                        drawSpectrum()
                        dealt += 1
                    }
                }
            }
        case .target:
            BigButton(title: "Ya he dado la pista", symbol: "eye.slash.fill", tint: tint, identifier: "thermo.clue") {
                Haptics.tap(.medium)
                needle.rest(at: 50)
                withAnimation(.dealing) { phase = .guess }
            }
        case .guess:
            BigButton(title: "¡Aquí!", symbol: "scope", tint: tint, identifier: "thermo.lock") {
                lock()
            }
        case .reveal:
            BigButton(title: "Siguiente: pasa el móvil", symbol: "arrow.right", tint: tint, identifier: "thermo.next") {
                newRound(passingTurn: true)
            }
        }
    }

    // MARK: - Round

    private func drawSpectrum() {
        var tries = 0
        repeat {
            spectrum = deck.draw().flatMap(Spectrum.init)
            tries += 1
        } while spectrum == nil && tries < 3
    }

    /// All in one change: the dial that leaves keeps its scale and its point instead of flashing the next ones. The
    /// needle goes back to the middle once the next clue has been given.
    private func newRound(dealing: Bool = true, passingTurn: Bool = false) {
        withAnimation(dealing ? .dealing : nil) {
            if passingTurn { session.nextTurn() }
            drawSpectrum()
            target = Thermometer.target(using: &generator)
            // The game's first round writes on the card that is already on screen: a new one would be built twice as it opens.
            if dealing { dealt += 1 }
            phase = .handover
        }
    }

    private func lock() {
        let score = Thermometer.score(target: target, guess: Int(needle.value.rounded()))
        switch score {
        case .bullseye, .close: Haptics.success()
        case .near: Haptics.warning()
        case .far:
            Haptics.boom()
            session.everyone(1)
        }
        withAnimation(.spring(duration: 0.5, bounce: 0.2)) { phase = .reveal(score) }
    }
}

/// The needle's place on the scale, 0 to 100. An object of its own, read only by the needle and the dial: a drag
/// moves the needle 120 times a second without recalculating the game screen around it.
@MainActor
@Observable
final class ThermoNeedle: SaidTwice {
    /// Where the finger landed: the needle swings over to it.
    private(set) var landing = 50.0 { didSet { said(\.landing) } }
    /// How far the finger has slid since: the needle goes along at once, glued to it, even while it is still on its way.
    private(set) var slide = 0.0 { didSet { said(\.slide) } }
    /// The last step of 5 that vibrated. Not observed: crossing a step ticks the phone without redrawing anything.
    @ObservationIgnored var lastTick = 10

    var value: Double { landing + slide }

    func rest(at place: Double) {
        landing = place
        slide = 0
    }

    func follow(_ place: Double, landed: Bool, calm: Bool) {
        guard landed else { return slide = place - landing }
        withAnimation(calm ? nil : .snappy(duration: 0.24)) { rest(at: place) }
    }
}

/// Half dial from one end of the scale to the other. Shows the target bands, the needle, or both.
/// Only the needle moves while dragging (a rotation), so it follows the finger at the display's full rate.
struct ThermoDial: View {
    let colors: [Color]
    var target: Int?
    let needle: ThermoNeedle
    var showsNeedle: Bool
    var interactive: Bool
    @Environment(\.calmMotion) private var calmMotion

    private let track: CGFloat = 34

    var body: some View {
        GeometryReader { proxy in
            let width = proxy.size.width
            let radius = width / 2
            ZStack {
                DialArc.shape(0, 100, track: track)
                    .stroke(AngularGradient(colors: colors, center: .center, startAngle: .degrees(180), endAngle: .degrees(360)),
                            style: StrokeStyle(lineWidth: track, lineCap: .butt))
                    .opacity(target == nil ? 1 : 0.55)
                if let target { TargetBands(target: target, track: track) }
                if showsNeedle {
                    NeedleHand(needle: needle, length: radius - 22)
                        .transition(.opacity)
                }
                Circle()
                    .fill(Neon.mark)
                    .frame(width: 24, height: 24)
                    .overlay { Circle().fill(colors.last ?? Neon.crimson).padding(6) }
            }
            .frame(width: width, height: width)
            // Only the upper half takes up room. Nothing is cut: the lower half of the hub rests between the two labels.
            .frame(height: radius, alignment: .top)
            // The dial and a little around it: a finger resting on the text below must not send the needle to one end.
            .contentShape(Rectangle().inset(by: -14))
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { aim(at: $0.location, radius: radius, landed: $0.translation == .zero) }
                    .onEnded { value in
                        // It is there already, unless the iPhone was too busy to hear of the last stretch until the finger was lifted.
                        let place = Thermometer.position(dx: value.location.x - radius, dy: value.location.y - radius)
                        if abs(place - needle.value) > 0.5 { aim(at: value.location, radius: radius, landed: true) }
                    },
                including: interactive ? .all : .subviews
            )
        }
        .aspectRatio(2, contentMode: .fit)
        // It is all in the card that would let itself be squeezed: with big letters and two long ends there was no dial left, and nobody
        // could see the point. Short of room, the whole card gets smaller.
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement()
        .accessibilityLabel("Termómetro")
        .modifier(DialValue(needle: needle, showsNeedle: showsNeedle, target: target))
        .accessibilityAdjustableAction { direction in
            guard interactive else { return }
            switch direction {
            case .increment: needle.follow(min(100, needle.value + 5), landed: true, calm: calmMotion)
            case .decrement: needle.follow(max(0, needle.value - 5), landed: true, calm: calmMotion)
            @unknown default: break
            }
        }
        .accessibilityIdentifier("thermo.dial")
    }

    private func aim(at finger: CGPoint, radius: CGFloat, landed: Bool) {
        guard interactive else { return }
        needle.follow(Thermometer.position(dx: finger.x - radius, dy: finger.y - radius), landed: landed, calm: calmMotion)
        let tick = Int(needle.value / 5)
        if tick != needle.lastTick {
            needle.lastTick = tick
            Haptics.tick(intensity: 0.4)
        }
    }
}

private enum DialArc {
    /// The upper half of a circle, from `from` to `to` on the 0–100 scale (0 = left end).
    static func shape(_ from: Double, _ to: Double, track: CGFloat) -> some Shape {
        Circle()
            .inset(by: track / 2)
            .trim(from: 0.5 + max(0, from) / 200, to: 0.5 + min(100, to) / 200)
    }
}

/// The secret zone: three white bands that open like a fan from the point as they show up, for the clue giver and for
/// the table when the guess is in.
private struct TargetBands: View {
    let target: Int
    let track: CGFloat
    @Environment(\.calmMotion) private var calmMotion
    @State private var open = false

    var body: some View {
        ZStack {
            band(Thermometer.near, opacity: 0.35)
            band(Thermometer.close, opacity: 0.6)
            band(Thermometer.bullseye, opacity: 1)
        }
        .motion(.spring(duration: 0.6, bounce: 0.2).delay(0.12), value: open)
        .onAppear { open = true }
    }

    private func band(_ halfWidth: Int, opacity: Double) -> some View {
        let reach = open || calmMotion || LaunchOptions.holdsStill ? Double(halfWidth) : 0
        return DialArc.shape(Double(target) - reach, Double(target) + reach, track: track)
            // White in both appearances: the clue giver is told to aim for «la zona blanca».
            .stroke(Color.white.opacity(opacity), style: StrokeStyle(lineWidth: track, lineCap: .butt))
    }
}

/// The needle alone: the only view that reads its place, so following the finger redraws nothing else.
private struct NeedleHand: View {
    let needle: ThermoNeedle
    let length: CGFloat

    var body: some View {
        NeedleShape()
            .fill(Neon.mark)
            // An edge in the opposite colour instead of a shadow, which would be blurred again at every turn: the needle stands
            // out on the white zone too.
            .background { NeedleShape().stroke(Neon.canvas.opacity(0.45), lineWidth: 3) }
            .frame(width: 9, height: length)
            .offset(y: -length / 2)
            // One turn for each, or the finger would stop the swing halfway.
            .rotationEffect(.degrees(-90 + 1.8 * needle.landing))
            .rotationEffect(.degrees(1.8 * needle.slide))
    }
}

/// A clock hand: wide at the foot, fine at the tip, and both ends round.
private struct NeedleShape: Shape {
    func path(in rect: CGRect) -> Path {
        let foot = rect.width / 2
        let tip = rect.width / 5
        var path = Path()
        path.addArc(center: CGPoint(x: rect.midX, y: rect.minY + tip), radius: tip, startAngle: .degrees(180), endAngle: .degrees(360), clockwise: false)
        path.addArc(center: CGPoint(x: rect.midX, y: rect.maxY - foot), radius: foot, startAngle: .degrees(0), endAngle: .degrees(180), clockwise: false)
        path.closeSubpath()
        return path
    }
}

/// What VoiceOver reads for the dial. A modifier of its own, so the needle's moves update this value without
/// recalculating the dial.
private struct DialValue: ViewModifier {
    let needle: ThermoNeedle
    let showsNeedle: Bool
    let target: Int?

    func body(content: Content) -> some View {
        content.accessibilityValue(showsNeedle ? "Aguja en \(Int(needle.value.rounded())) de 100" : "Punto secreto en \(target ?? 0) de 100")
    }
}
