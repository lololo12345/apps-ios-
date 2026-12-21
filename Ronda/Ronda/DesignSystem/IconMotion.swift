import SwiftUI

/// How icons move. The gestures themselves are in `Core/IconGesture.swift` (only numbers); here they become a single
/// transform on the icon, so nothing around it is measured, laid out or drawn again while it plays and the screen keeps
/// its full 120 Hz. All of them stay still with calm motion (Reduce Motion, Efectos ligeros, ahorro de batería,
/// Animaciones → Sin) and in UI tests, where a screenshot must never catch an icon half-way; «Rápidas» plays them faster.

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
    /// Flames also flicker for as long as they are on screen (`flameFlicker`).
    static func isFlame(_ symbol: String) -> Bool { symbol.hasPrefix("flame") }
}

extension EnvironmentValues {
    /// True while something covers the screen (a game over the home screen): the icons under it stop moving, so the
    /// phone never animates what nobody can see. They start again when the screen shows up again.
    @Entry var iconsResting = false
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

    /// A flame flickers for as long as it's on screen, and now and then a breath of air sways it. Any other symbol is
    /// left as it is, with nothing attached.
    @ViewBuilder
    func flameFlicker(_ symbol: String?) -> some View {
        if let symbol, IconGesture.isFlame(symbol) {
            modifier(FlameFlicker())
        } else {
            self
        }
    }
}

/// The icon at one instant of its gesture. `progress` goes from n to n + 1 in each play, at a steady pace: the
/// gesture has its own timing inside. Resting, it changes nothing.
private struct IconGestureEffect: GeometryEffect {
    var progress: Double
    let gesture: IconGesture

    nonisolated var animatableData: Double {
        get { progress }
        set { progress = newValue }
    }

    nonisolated func effectValue(size: CGSize) -> ProjectionTransform {
        let pose = gesture.pose(at: progress - progress.rounded(.down))
        guard pose != .rest else { return ProjectionTransform() }
        let side = min(size.width, size.height)
        let foot = CGPoint(x: size.width * CGFloat(gesture.anchor.x), y: size.height * CGFloat(gesture.anchor.y))
        let place = CGPoint(x: foot.x + CGFloat(pose.x) * side, y: foot.y + CGFloat(pose.y) * side)
        let width = CGFloat(pose.scaleX * cos(pose.flip * .pi / 180))
        // In this order: the foot goes to the origin; the icon stretches and flips, leans, turns, and goes to its place.
        let transform = CGAffineTransform(translationX: -foot.x, y: -foot.y)
            .concatenating(CGAffineTransform(scaleX: width, y: CGFloat(pose.scaleY)))
            .concatenating(CGAffineTransform(a: 1, b: 0, c: CGFloat(-pose.lean), d: 1, tx: 0, ty: 0))
            .concatenating(CGAffineTransform(rotationAngle: CGFloat(pose.angle * .pi / 180)))
            .concatenating(CGAffineTransform(translationX: place.x, y: place.y))
        return ProjectionTransform(transform)
    }
}

private struct IconMotionOnChange<Trigger: Equatable>: ViewModifier {
    let gesture: IconGesture
    let trigger: Trigger
    @Environment(\.calmMotion) private var calmMotion
    @Environment(\.motionSpeed) private var speed
    /// Plays so far. Playing again before the last one ends goes on from where the icon is, without a jump.
    @State private var plays = 0.0

    func body(content: Content) -> some View {
        if calmMotion || LaunchOptions.isUITesting {
            content
        } else if gesture == .crowd {
            // The people of a group hop one after another: the layers of the symbol, which only the system can move.
            content.symbolEffect(.bounce.byLayer, options: .speed(speed.symbolSpeed), value: trigger)
        } else {
            content
                .modifier(IconGestureEffect(progress: plays, gesture: gesture).ignoredByLayout())
                .onChange(of: trigger) {
                    withAnimation(.linear(duration: gesture.duration)) { plays += 1 }
                }
        }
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
                guard !calmMotion, !LaunchOptions.isUITesting,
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
    @Environment(\.calmMotion) private var calmMotion
    @Environment(\.motionSpeed) private var speed
    @Environment(\.iconsResting) private var resting
    @State private var plays = 0

    func body(content: Content) -> some View {
        let playing = active && !resting && !calmMotion && !LaunchOptions.isUITesting
        content
            .iconMotion(gesture, trigger: plays)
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

/// The flame breathes layer by layer, the inner tongue out of step with the outer one, drawn by the system's symbol
/// renderer; every few seconds it also licks upwards and sways.
private struct FlameFlicker: ViewModifier {
    @Environment(\.calmMotion) private var calmMotion
    @Environment(\.motionSpeed) private var speed
    @Environment(\.iconsResting) private var resting

    func body(content: Content) -> some View {
        content
            .symbolEffect(.breathe.pulse.byLayer, options: .repeat(.continuous).speed(1.3 * speed.symbolSpeed),
                          isActive: !resting && !calmMotion && !LaunchOptions.isUITesting)
            .idleIconMotion(.flare, rest: 3.4, delay: 1.2)
    }
}
