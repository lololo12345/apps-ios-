import SwiftUI

/// How icons move. The gestures themselves are in `Core/IconGesture.swift` (only numbers); here they become a single
/// transform on the icon, so nothing around it is measured, laid out or drawn again while it plays and the screen keeps
/// its full 120 Hz. All of them stay still with calm motion (Reduce Motion, Animaciones → Sin) and in UI tests, where a
/// screenshot must never catch an icon half-way; those that play by themselves, also with Efectos ligeros and the battery
/// saver (`idleMotion`). «Rápidas» plays them faster.

extension GameKind {
    /// Each game's icon acts out what it is: the hand waves, the roulette spins, the eye blinks, the heart beats…
    var iconMotion: IconGesture { IconGesture.fitting(symbol) }

    /// Seconds of rest between two plays where icons move by themselves (the welcome pages): different for
    /// neighbouring games, so they take turns instead of moving all at once. The home screen has its conductor.
    var idleRest: Double {
        let index = GameKind.allCases.firstIndex(of: self) ?? 0
        return 5 + Double(index * 5 % 9) * 0.75
    }
}

extension IconGesture {
    /// Flames burn for as long as they are on screen (`flameFlicker`). The bomb's is shut in a circle: that one ticks instead.
    static func isFlame(_ symbol: String) -> Bool { symbol.hasPrefix("flame") && !symbol.hasPrefix("flame.circle") }
}

extension MotionSpeed {
    /// How fast symbol effects play and how short the pauses are: «Rápidas» like every other animation.
    var symbolSpeed: Double { self == .fast ? MotionSpeed.fastFactor : 1 }
}

extension View {
    /// Plays `gesture` once every time `trigger` changes: a tap, a new value, a setting switched on.
    func iconMotion<Trigger: Equatable>(_ gesture: IconGesture, trigger: Trigger) -> some View {
        modifier(IconMotionOnChange(gesture: gesture, trigger: trigger))
    }

    /// Plays `gesture` each time `isOn` becomes true: the option just chosen moves, the one left behind stays still.
    func iconMotion(_ gesture: IconGesture, whenever isOn: Bool) -> some View {
        modifier(IconMotionWhenOn(gesture: gesture, isOn: isOn))
    }

    /// Plays `gesture` once when the icon arrives (as its card settles), and again every time `trigger` changes: the
    /// lock of each new voter, the party popper of a result.
    func iconArrival(_ gesture: IconGesture, trigger: Int = 0, delay: Double = 0.34) -> some View {
        modifier(IconArrival(gesture: gesture, trigger: trigger, delay: delay))
    }

    /// Plays `gesture` by itself, now and then, while the icon is on screen: the first time after `delay` seconds, then
    /// resting about `rest` seconds between plays (never exactly the same, so it doesn't feel like a machine).
    func idleIconMotion(_ gesture: IconGesture, rest: Double, delay: Double = 0.6, active: Bool = true) -> some View {
        modifier(IdleIconMotion(gesture: gesture, rest: rest, delay: delay, active: active))
    }

    /// A flame burns while it's on screen: it sways and licks upwards for a few seconds, calms down for about `rest` more, and
    /// so on. Any other symbol is left as it is, with nothing attached.
    ///
    /// A gesture like the rest, never one of the system's symbol effects: repeated, they draw the symbol again on every frame, on
    /// the main thread (in the simulator, two thirds of all it did on the home screen).
    @ViewBuilder
    func flameFlicker(_ symbol: String?, rest: Double = 0.4) -> some View {
        if let symbol, IconGesture.isFlame(symbol) {
            idleIconMotion(.flicker, rest: rest, delay: 0.3)
        } else {
            self
        }
    }
}

/// Which people of a group a copy of its icon draws. They jump one after another, so the icon is drawn twice, with some of them in
/// each copy (`IconMotionOnChange`). Any other icon is always drawn whole.
enum IconPart {
    case whole, front, behind
}

extension EnvironmentValues {
    @Entry var iconPart = IconPart.whole
}

extension View {
    /// The colour of an icon that may be a group of people: like `foregroundStyle`, but it leaves out those the other copy draws.
    /// It goes before the gesture.
    func iconInk(_ style: some ShapeStyle) -> some View {
        modifier(IconInk(style: AnyShapeStyle(style)))
    }

    /// The same for an icon with the colour of the text around it.
    func iconInk() -> some View {
        modifier(IconInk(style: nil))
    }
}

private struct IconInk: ViewModifier {
    let style: AnyShapeStyle?
    @Environment(\.iconPart) private var part

    func body(content: Content) -> some View {
        // In a group, the first level of the symbol is whoever is in front, and the second one, the rest.
        let ink = style ?? AnyShapeStyle(Color.primary)
        switch part {
        case .whole:
            if let style { content.foregroundStyle(style) } else { content }
        case .front:
            content.symbolRenderingMode(.palette).foregroundStyle(ink, Color.clear)
        case .behind:
            content.symbolRenderingMode(.palette).foregroundStyle(Color.clear, ink)
        }
    }
}

/// The icon at one instant of its gesture. `progress` goes from n to n + 1 in each play, at a steady pace: the
/// gesture has its own timing inside. Resting, it changes nothing.
private struct IconGestureEffect: GeometryEffect {
    var progress: Double
    let gesture: IconGesture
    /// It starts this much later (see `IconGesture.followersLag`).
    var lag = 0.0

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    nonisolated func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(gesture.transform(at: progress - progress.rounded(.down) - lag, of: size))
    }
}

extension IconGesture {
    /// How an icon of this size is drawn at one instant of the gesture, from 0 (about to start) to 1 (finished), measured from its top
    /// left corner.
    func transform(at progress: Double, of size: CGSize) -> CGAffineTransform {
        let pose = pose(at: progress)
        guard pose != .rest else { return .identity }
        let side = min(size.width, size.height)
        let foot = CGPoint(x: size.width * CGFloat(anchor.x), y: size.height * CGFloat(anchor.y))
        let place = CGPoint(x: foot.x + CGFloat(pose.x) * side, y: foot.y + CGFloat(pose.y) * side)
        let width = CGFloat(pose.scaleX * cos(pose.flip * .pi / 180))
        // In this order: the foot goes to the origin; the icon stretches and flips, leans, turns, and goes to its place.
        return CGAffineTransform(translationX: -foot.x, y: -foot.y)
            .concatenating(CGAffineTransform(scaleX: width, y: CGFloat(pose.scaleY)))
            .concatenating(CGAffineTransform(a: 1, b: 0, c: CGFloat(-pose.lean), d: 1, tx: 0, ty: 0))
            .concatenating(CGAffineTransform(rotationAngle: CGFloat(pose.angle * .pi / 180)))
            .concatenating(CGAffineTransform(translationX: place.x, y: place.y))
    }
}

private struct IconMotionOnChange<Trigger: Equatable>: ViewModifier {
    let gesture: IconGesture
    let trigger: Trigger
    @Environment(\.calmMotion) private var calmMotion
    @Environment(\.iconPart) private var part
    /// Plays so far. Playing again before the last one ends goes on from where the icon is, without a jump.
    @State private var plays = 0.0

    func body(content: Content) -> some View {
        let still = calmMotion || LaunchOptions.holdsStill
        if gesture == .crowd {
            crowd(content)
                .onChange(of: trigger) { if !still { play() } }
        } else if still {
            content
        } else {
            moved(content)
                .onChange(of: trigger) { play() }
        }
    }

    /// Two copies of the icon, one over the other, each with some of the people and with its own jump. The system can move the
    /// layers of a symbol by itself, but it draws the symbol again on every frame, and the main thread waits for it: half a
    /// second each time the home came back.
    @ViewBuilder
    private func crowd(_ content: Content) -> some View {
        switch part {
        case .whole:
            moved(content.environment(\.iconPart, .front))
                .background {
                    moved(content.environment(\.iconPart, .behind), lag: IconGesture.followersLag)
                        .accessibilityHidden(true)
                }
        // Inside one of the copies of another gesture of the same icon: it is already one part or the other.
        case .front:
            moved(content)
        case .behind:
            moved(content, lag: IconGesture.followersLag)
        }
    }

    private func moved(_ icon: some View, lag: Double = 0) -> some View {
        icon.modifier(IconGestureEffect(progress: plays, gesture: gesture, lag: lag).ignoredByLayout())
    }

    private func play() {
        withAnimation(.linear(duration: gesture.duration)) { plays += 1 }
    }
}

private struct IconMotionWhenOn: ViewModifier {
    let gesture: IconGesture
    let isOn: Bool
    @State private var plays = 0

    func body(content: Content) -> some View {
        content
            .iconMotion(gesture, trigger: plays)
            .onChange(of: isOn) { if isOn { plays += 1 } }
    }
}

private struct IconArrival: ViewModifier {
    let gesture: IconGesture
    let trigger: Int
    let delay: Double
    @Environment(\.calmMotion) private var calmMotion
    @Environment(\.motionSpeed) private var speed
    @State private var plays = 0

    func body(content: Content) -> some View {
        content
            .iconMotion(gesture, trigger: plays)
            .task(id: trigger) {
                guard !calmMotion, !LaunchOptions.holdsStill,
                      (try? await Task.sleep(for: .seconds(delay / speed.symbolSpeed))) != nil else { return }
                plays += 1
            }
    }
}

private struct IdleIconMotion: ViewModifier {
    let gesture: IconGesture
    let rest: Double
    let delay: Double
    let active: Bool
    @State private var plays = 0

    func body(content: Content) -> some View {
        content
            .iconMotion(gesture, trigger: plays)
            .modifier(IdleClock(gesture: gesture, rest: rest, delay: delay, active: active, plays: $plays))
    }
}

/// Says when an icon that moves by itself has to play (see `idleIconMotion`).
struct IdleClock: ViewModifier {
    let gesture: IconGesture
    let rest: Double
    var delay = 0.6
    var active = true
    /// One more each time.
    @Binding var plays: Int
    @MovesByItself private var idleMotion
    @Environment(\.motionSpeed) private var speed

    func body(content: Content) -> some View {
        let playing = active && idleMotion
        content
            .task(id: playing) {
                guard playing else { return }
                var pause = delay
                while (try? await Task.sleep(for: .seconds(pause / speed.symbolSpeed))) != nil {
                    plays += 1
                    pause = gesture.duration + rest * .random(in: 0.8...1.2)
                }
            }
    }
}
