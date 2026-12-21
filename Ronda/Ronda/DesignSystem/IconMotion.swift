import SwiftUI

/// How an icon moves. Every one is an SF Symbol effect: the system's symbol renderer plays it on the icon's own
/// layers, so nothing around the icon is measured or drawn again and the screen keeps its full 120 Hz. All of them
/// stay still with calm motion (Reduce Motion, Efectos ligeros, ahorro de batería, Animaciones → Sin) and in UI tests,
/// where a screenshot must never catch an icon half-way; «Rápidas» plays them faster.
enum IconMotion: Sendable {
    /// Hops, layer by layer where the symbol has layers (the three people of «¿Quién es más probable?» one after another).
    case bounce
    /// Shakes from side to side, like a hand waving.
    case wiggle
    /// Turns round, like the roulette.
    case rotate
    /// Fades and comes back, like an eye blinking.
    case pulse
    /// Swells and settles, slowly, like breathing. Only when it plays by itself: played once, it hops instead.
    case breathe

    /// Flames get a flicker of their own instead (`flameFlicker`).
    static func isFlame(_ symbol: String) -> Bool { symbol.hasPrefix("flame") }
}

extension GameKind {
    /// Each game's icon has a gesture of its own: the hand waves, the roulette turns, the eye blinks, the head thinks…
    var iconMotion: IconMotion {
        switch self {
        case .neverHave, .charades, .duels, .circle, .finger: .wiggle
        case .roulette: .rotate
        case .paranoia, .thermometer: .pulse
        case .dares, .forehead: .breathe
        case .mostLikely, .truthOrDrink, .bomb, .higherLower, .wouldRather, .impostor, .jury, .confessions: .bounce
        }
    }

    /// Seconds of rest between two plays where icons move by themselves (the welcome pages): different for
    /// neighbouring games, so they take turns instead of moving all at once. The home screen has its conductor.
    var idleRest: Double {
        let index = GameKind.allCases.firstIndex(of: self) ?? 0
        return 5 + Double(index * 5 % 9) * 0.75
    }
}

extension EnvironmentValues {
    /// True while something covers the screen (a game over the home screen): the icons under it stop moving, so the
    /// phone never animates what nobody can see. They start again, in a wave, when the screen shows up again.
    @Entry var iconsResting = false
}

extension MotionSpeed {
    /// How fast symbol effects play: «Rápidas» like every other animation.
    var symbolSpeed: Double { self == .fast ? MotionSpeed.fastFactor : 1 }
}

extension View {
    /// Plays `motion` once every time `trigger` changes: a tap, a new value, a setting switched on.
    func iconMotion<Trigger: Equatable>(_ motion: IconMotion, trigger: Trigger) -> some View {
        modifier(IconMotionOnChange(motion: motion, trigger: trigger))
    }

    /// Plays `motion` by itself, now and then, while the icon is on screen, resting `rest` seconds between plays.
    func idleIconMotion(_ motion: IconMotion, rest: Double, active: Bool = true) -> some View {
        modifier(IdleIconMotion(motion: motion, rest: rest, active: active))
    }

    /// A flame flickers, for as long as it's on screen, like a real one. Any other symbol is left as it is.
    func flameFlicker(_ symbol: String?) -> some View {
        modifier(FlameFlicker(isFlame: symbol.map(IconMotion.isFlame) ?? false))
    }
}

private struct IconMotionOnChange<Trigger: Equatable>: ViewModifier {
    let motion: IconMotion
    let trigger: Trigger
    @Environment(\.calmMotion) private var calmMotion
    @Environment(\.motionSpeed) private var speed

    func body(content: Content) -> some View {
        if calmMotion || LaunchOptions.isUITesting {
            content
        } else {
            let options = SymbolEffectOptions.speed(speed.symbolSpeed)
            switch motion {
            case .bounce, .breathe: content.symbolEffect(.bounce.byLayer, options: options, value: trigger)
            case .wiggle: content.symbolEffect(.wiggle.byLayer, options: options, value: trigger)
            case .rotate: content.symbolEffect(.rotate.wholeSymbol, options: options, value: trigger)
            case .pulse: content.symbolEffect(.pulse.byLayer, options: options, value: trigger)
            }
        }
    }
}

private struct IdleIconMotion: ViewModifier {
    let motion: IconMotion
    let rest: Double
    let active: Bool
    @Environment(\.calmMotion) private var calmMotion
    @Environment(\.motionSpeed) private var speed
    @Environment(\.iconsResting) private var resting

    func body(content: Content) -> some View {
        let playing = active && !resting && !calmMotion && !LaunchOptions.isUITesting
        // The rest is part of the effect: the renderer waits on its own, with no timer in the app.
        let options = SymbolEffectOptions.repeat(.periodic(delay: rest)).speed(speed.symbolSpeed)
        switch motion {
        case .bounce: content.symbolEffect(.bounce.byLayer, options: options, isActive: playing)
        case .wiggle: content.symbolEffect(.wiggle.byLayer, options: options, isActive: playing)
        case .rotate: content.symbolEffect(.rotate.wholeSymbol, options: options, isActive: playing)
        case .pulse: content.symbolEffect(.pulse.byLayer, options: options, isActive: playing)
        case .breathe: content.symbolEffect(.breathe.byLayer, options: options, isActive: playing)
        }
    }
}

/// The flame breathes layer by layer, the inner tongue out of step with the outer one: it flickers like a real
/// flame, without ever drawing the icon again.
private struct FlameFlicker: ViewModifier {
    let isFlame: Bool
    @Environment(\.calmMotion) private var calmMotion
    @Environment(\.motionSpeed) private var speed
    @Environment(\.iconsResting) private var resting

    func body(content: Content) -> some View {
        if isFlame {
            content.symbolEffect(.breathe.pulse.byLayer, options: .repeat(.continuous).speed(1.3 * speed.symbolSpeed),
                                 isActive: !resting && !calmMotion && !LaunchOptions.isUITesting)
        } else {
            content
        }
    }
}
