import Foundation

/// Where an icon is at one instant of its gesture, compared with how it rests. Distances are fractions of the icon's
/// own size, so the same gesture looks the same on a small settings row and on a big badge.
struct IconPose: Equatable, Sendable {
    /// Turn in the plane, in degrees.
    var angle = 0.0
    /// Turn around the vertical axis, in degrees, like a card being flipped.
    var flip = 0.0
    var x = 0.0
    var y = 0.0
    var scaleX = 1.0
    var scaleY = 1.0
    /// How far the top leans to the right while the foot stays in place.
    var lean = 0.0

    static let rest = IconPose()
}

/// What an icon does when it moves: each one acts out what it is. The hand waves from the wrist, the eye blinks, the
/// roulette winds up and spins to a stop, the heart beats twice, the envelope rings like a letter that has just come.
/// They follow the rules that make a drawing feel alive: a little wind-up first, a stretch on the way, a bit too far
/// at the end and back to rest. Every gesture starts and ends exactly at rest, so an icon is never left crooked.
///
/// Only numbers here (tested without a screen); `IconMotion.swift` turns them into a transform.
enum IconGesture: String, CaseIterable, Sendable {
    /// Crouches, jumps and lands. For anything without a gesture of its own.
    case hop
    /// A hand waving from the wrist.
    case wave
    /// Swells from its foot like a speech bubble.
    case pop
    /// Two beats, like a heart.
    case heartbeat
    /// Up, down and back to its place.
    case climb
    /// Turned over like a card.
    case flip
    /// An electric shock.
    case zap
    /// Winds up, spins twice and brakes, like a roulette.
    case spin
    /// One full turn, clockwise.
    case turn
    /// One full turn the other way: undo, start again.
    case turnBack
    /// From one side to the other: this or that.
    case sway
    /// Blinks twice.
    case blink
    /// Dances from foot to foot.
    case dance
    /// Leans out to look, holds still and hides again.
    case peek
    /// Tilts to think… and gets it.
    case think
    /// Climbs like the mercury and trembles at the top.
    case rise
    /// Comes down like a rubber stamp.
    case stamp
    /// Pokes upwards twice.
    case tap
    /// Hops while it rings, like a letter that has just arrived.
    case letter
    /// Held up high, and shown to both sides.
    case lift
    /// Rings like an alarm clock.
    case ring
    /// A small push forward.
    case nudge
    /// Shoots up.
    case soar
    /// Dives down.
    case dive
    /// Rocks like a leaf in the air.
    case drift
    /// Tips over like a glass and comes back.
    case tip
    /// Licks upwards and sways, like a flame with a breath of air.
    case flare
    /// Burns for a good while: it sways and stretches, never twice the same way.
    case flicker
    /// A lit bomb: it ticks faster and faster, trembles… and holds.
    case fuse
    /// Shrinks, turns and shines.
    case twinkle
    /// The people of a group jump one after another: the one in front, and those behind right after (`followersLag`).
    case crowd

    /// How much later those behind start, in fractions of the whole gesture.
    static let followersLag = 0.24

    /// Seconds from rest to rest.
    var duration: Double { score.duration }

    /// The point that stays put while it turns, stretches or leans, in fractions of the icon (0, 0 is the top left).
    var anchor: (x: Double, y: Double) { score.anchor }

    /// Where the icon is at `progress`, from 0 (about to start) to 1 (finished).
    func pose(at progress: Double) -> IconPose {
        guard progress > 0, progress < 1 else { return .rest }
        let score = score
        var pose = IconPose()
        pose.angle = score.angle.value(at: progress, rest: 0)
        pose.flip = score.flip.value(at: progress, rest: 0)
        pose.x = score.x.value(at: progress, rest: 0)
        pose.y = score.y.value(at: progress, rest: 0)
        let scale = score.scale.value(at: progress, rest: 1)
        pose.scaleX = scale * score.scaleX.value(at: progress, rest: 1)
        pose.scaleY = scale * score.scaleY.value(at: progress, rest: 1)
        pose.lean = score.lean.value(at: progress, rest: 0)
        return pose
    }

    // MARK: - The one that suits a symbol

    /// The gesture that acts out an SF Symbol, whatever screen it is on: a button, a setting or a game.
    static func fitting(_ symbol: String) -> IconGesture {
        rules.first { rule in rule.names.contains { symbol.hasPrefix($0) } }?.gesture ?? .hop
    }

    /// In order: the first name the symbol starts with wins, so the most precise ones go first.
    private static let rules: [(names: [String], gesture: IconGesture)] = [
        (["flame.circle"], .fuse),
        (["flame"], .flare),
        (["person.3", "person.2"], .crowd),
        (["person.fill.questionmark"], .peek),
        (["person.badge.shield", "checklist", "checkmark"], .stamp),
        (["hand.point.up", "hand.tap"], .tap),
        (["hand.raised", "hand.draw"], .wave),
        (["figure", "music.note"], .dance),
        (["eye"], .blink),
        (["heart"], .heartbeat),
        (["bolt", "burst"], .zap),
        (["trophy", "crown"], .lift),
        (["questionmark", "exclamationmark", "bubble", "info", "rectangle.stack", "party.popper", "square.grid", "textformat", "arrow.up.left", "battery"], .pop),
        (["brain"], .think),
        (["thermometer"], .rise),
        (["envelope"], .letter),
        (["timer", "bell", "iphone", "square.and.pencil", "pencil", "megaphone", "lock"], .ring),
        (["leaf", "moon", "flag"], .drift),
        (["wineglass", "drop", "cup.and.saucer", "mug"], .tip),
        (["star", "sparkle", "wand"], .twinkle),
        (["suit"], .flip),
        (["circle.dashed"], .spin),
        (["arrow.up.arrow.down"], .climb),
        (["arrow.left.arrow.right", "shuffle", "theatermasks"], .sway),
        (["arrow.counterclockwise", "arrow.uturn.left", "arrow.uturn.backward"], .turnBack),
        (["gear", "sun", "arrow.clockwise", "arrow.uturn", "arrow.triangle", "plus", "scope"], .turn),
        (["arrow.right", "chevron.right", "play", "paperplane"], .nudge),
        (["arrow.up"], .soar),
        (["arrow.down"], .dive),
    ]

    // MARK: - Scores

    private var score: Score { Self.scores[self] ?? Score(duration: 0.6) }

    /// Written once: the gestures are read on every frame while an icon moves.
    private static let scores: [IconGesture: Score] = Dictionary(uniqueKeysWithValues: allCases.map { ($0, $0.write()) })

    private func write() -> Score {
        switch self {
        case .hop:
            Score(duration: 0.64, anchor: (0.5, 1),
                  y: [.to(0, at: 0.16), .up(-0.32, at: 0.42), .down(0, at: 0.66), .up(-0.06, at: 0.79), .down(0, at: 0.91)],
                  scaleX: [.to(1.10, at: 0.16), .to(0.93, at: 0.30), .to(0.98, at: 0.44), .to(0.97, at: 0.62), .to(1.09, at: 0.70), .to(0.99, at: 0.84)],
                  scaleY: [.to(0.84, at: 0.16), .to(1.11, at: 0.30), .to(1.02, at: 0.44), .to(1.05, at: 0.62), .to(0.88, at: 0.70), .to(1.02, at: 0.84)])
        case .wave:
            Score(duration: 1.05, anchor: (0.5, 0.95),
                  angle: [.to(-13, at: 0.13), .to(19, at: 0.30), .to(-15, at: 0.47), .to(12, at: 0.63), .to(-5, at: 0.80)],
                  scale: [.to(1.07, at: 0.20), .to(1.07, at: 0.60)])
        case .pop:
            Score(duration: 0.70, anchor: (0.35, 0.9),
                  angle: [.to(3, at: 0.15), .to(-7, at: 0.42), .to(2, at: 0.70)],
                  scale: [.to(0.85, at: 0.15), .to(1.20, at: 0.42), .to(0.95, at: 0.64), .to(1.03, at: 0.82)])
        case .heartbeat:
            Score(duration: 1.0,
                  scale: [.up(1.20, at: 0.11), .to(0.97, at: 0.25), .up(1.27, at: 0.38), .to(0.95, at: 0.60), .to(1.02, at: 0.80)])
        case .climb:
            Score(duration: 0.90,
                  y: [.to(-0.24, at: 0.22), .to(0.20, at: 0.50), .to(-0.08, at: 0.74)],
                  scaleY: [.to(1.12, at: 0.11), .to(1, at: 0.22), .to(1.14, at: 0.36), .to(1, at: 0.50), .to(1.05, at: 0.62), .to(1, at: 0.74)])
        case .flip:
            Score(duration: 0.95,
                  flip: [.to(-22, at: 0.15), .to(374, at: 0.74), .to(360, at: 1)],
                  y: [.to(0.03, at: 0.15), .up(-0.18, at: 0.42), .down(0, at: 0.74)],
                  scale: [.to(0.96, at: 0.15), .to(1.10, at: 0.44), .to(1, at: 0.76)])
        case .zap:
            Score(duration: 0.62,
                  angle: [.to(-7, at: 0.10), .to(7, at: 0.20), .to(-6, at: 0.31), .to(5, at: 0.43), .to(-2, at: 0.60)],
                  x: [.to(-0.10, at: 0.10), .to(0.11, at: 0.20), .to(-0.09, at: 0.31), .to(0.07, at: 0.43), .to(-0.03, at: 0.60)],
                  scale: [.up(1.20, at: 0.14), .to(1.12, at: 0.42)])
        case .spin:
            Score(duration: 1.55,
                  angle: [.to(-30, at: 0.14), .brake(728, at: 0.84), .to(720, at: 1)],
                  scale: [.to(0.94, at: 0.14), .to(1.08, at: 0.36), .to(1, at: 0.80)])
        case .turn:
            Score(duration: 0.85, angle: [.to(-16, at: 0.16), .to(369, at: 0.76), .to(360, at: 1)])
        case .turnBack:
            Score(duration: 0.85, angle: [.to(16, at: 0.16), .to(-369, at: 0.76), .to(-360, at: 1)])
        case .sway:
            Score(duration: 0.90,
                  x: [.to(-0.20, at: 0.19), .to(0.20, at: 0.45), .to(-0.09, at: 0.68), .to(0.03, at: 0.85)],
                  scaleX: [.to(1.08, at: 0.10), .to(1, at: 0.19), .to(1.14, at: 0.32), .to(1, at: 0.45), .to(1.06, at: 0.56), .to(1, at: 0.68)])
        case .blink:
            Score(duration: 0.90, anchor: (0.5, 0.55),
                  scaleX: [.to(1.06, at: 0.10), .to(1, at: 0.26), .to(1.06, at: 0.42), .to(1, at: 0.60)],
                  scaleY: [.to(0.10, at: 0.10), .to(1.05, at: 0.26), .to(1, at: 0.32), .to(0.10, at: 0.42), .to(1.06, at: 0.60), .to(1, at: 0.76)])
        case .dance:
            Score(duration: 1.20, anchor: (0.5, 1),
                  angle: [.to(-13, at: 0.16), .to(13, at: 0.38), .to(-10, at: 0.60), .to(7, at: 0.80)],
                  y: [.to(-0.14, at: 0.14), .down(0, at: 0.27), .up(-0.14, at: 0.38), .down(0, at: 0.49), .up(-0.11, at: 0.60),
                      .down(0, at: 0.70), .up(-0.07, at: 0.80), .down(0, at: 0.90)])
        case .peek:
            Score(duration: 1.30, anchor: (0.5, 1),
                  angle: [.to(-3, at: 0.10), .to(12, at: 0.28), .to(12, at: 0.62), .to(-3, at: 0.82)],
                  x: [.to(-0.05, at: 0.10), .to(0.20, at: 0.28), .to(0.20, at: 0.62), .to(-0.03, at: 0.82)],
                  scaleY: [.to(0.93, at: 0.10), .to(1.04, at: 0.28), .to(1.04, at: 0.62), .to(0.95, at: 0.82)])
        case .think:
            Score(duration: 1.30, anchor: (0.5, 0.95),
                  angle: [.to(-10, at: 0.24), .to(-10, at: 0.54), .to(4, at: 0.70)],
                  y: [.to(0, at: 0.54), .up(-0.14, at: 0.70), .down(0, at: 0.86)],
                  scale: [.to(0.97, at: 0.24), .to(0.95, at: 0.54), .to(1.18, at: 0.70), .to(0.97, at: 0.88)])
        case .rise:
            Score(duration: 1.10, anchor: (0.5, 1),
                  x: [.to(0, at: 0.44), .to(0.05, at: 0.50), .to(-0.05, at: 0.57), .to(0.04, at: 0.64), .to(-0.03, at: 0.71), .to(0, at: 0.78)],
                  scaleX: [.to(1.06, at: 0.16), .to(0.96, at: 0.44), .to(0.97, at: 0.74), .to(1.02, at: 0.88)],
                  scaleY: [.to(0.88, at: 0.16), .to(1.20, at: 0.44), .to(1.16, at: 0.74), .to(0.97, at: 0.88)])
        case .stamp:
            Score(duration: 0.72,
                  angle: [.to(-9, at: 0.34), .down(0, at: 0.52)],
                  scale: [.to(1.28, at: 0.34), .down(0.88, at: 0.52), .to(1.05, at: 0.74)])
        case .tap:
            Score(duration: 1.0, anchor: (0.5, 1),
                  y: [.to(0.05, at: 0.12), .up(-0.24, at: 0.28), .to(0.02, at: 0.46), .up(-0.20, at: 0.62), .to(0, at: 0.82)],
                  scaleX: [.to(1.06, at: 0.12), .to(0.96, at: 0.26), .to(1.04, at: 0.46), .to(0.97, at: 0.60), .to(1, at: 0.82)],
                  scaleY: [.to(0.90, at: 0.12), .to(1.08, at: 0.26), .to(0.93, at: 0.46), .to(1.06, at: 0.60), .to(1, at: 0.82)])
        case .letter:
            Score(duration: 0.95,
                  angle: [.to(-11, at: 0.17), .to(11, at: 0.31), .to(-9, at: 0.45), .to(6, at: 0.59), .to(-3, at: 0.76)],
                  y: [.to(-0.20, at: 0.24), .to(-0.17, at: 0.46), .down(0, at: 0.72)],
                  scale: [.to(1.10, at: 0.24), .to(1.08, at: 0.46), .to(0.97, at: 0.76)])
        case .lift:
            Score(duration: 1.15, anchor: (0.5, 1),
                  angle: [.to(0, at: 0.14), .to(-10, at: 0.36), .to(10, at: 0.54), .to(-4, at: 0.70), .to(0, at: 0.84)],
                  y: [.to(0.05, at: 0.12), .to(-0.24, at: 0.34), .to(-0.22, at: 0.62), .down(0, at: 0.82)],
                  scale: [.to(0.93, at: 0.12), .to(1.12, at: 0.34), .to(1.12, at: 0.62), .to(0.94, at: 0.84)])
        case .ring:
            Score(duration: 0.85,
                  angle: [.to(-15, at: 0.10), .to(15, at: 0.23), .to(-13, at: 0.36), .to(11, at: 0.49), .to(-7, at: 0.62), .to(3, at: 0.78)],
                  scale: [.to(1.08, at: 0.12), .to(1.06, at: 0.50)])
        case .nudge:
            Score(duration: 0.60,
                  x: [.to(-0.10, at: 0.20), .up(0.26, at: 0.48), .to(-0.04, at: 0.76)],
                  scaleX: [.to(0.94, at: 0.20), .to(1.10, at: 0.38), .to(1, at: 0.56)])
        case .soar:
            Score(duration: 0.66, anchor: (0.5, 1),
                  y: [.to(0.09, at: 0.18), .up(-0.30, at: 0.46), .to(0.04, at: 0.76)],
                  scaleY: [.to(0.90, at: 0.18), .to(1.12, at: 0.34), .to(1, at: 0.52)])
        case .dive:
            Score(duration: 0.66, anchor: (0.5, 0),
                  y: [.to(-0.09, at: 0.18), .up(0.30, at: 0.46), .to(-0.04, at: 0.76)],
                  scaleY: [.to(0.90, at: 0.18), .to(1.12, at: 0.34), .to(1, at: 0.52)])
        case .drift:
            Score(duration: 1.30, anchor: (0.5, 0.8),
                  angle: [.to(-15, at: 0.22), .to(11, at: 0.48), .to(-6, at: 0.72)],
                  y: [.to(-0.08, at: 0.22), .to(-0.02, at: 0.35), .to(-0.07, at: 0.48), .to(0, at: 0.72)])
        case .tip:
            Score(duration: 1.05, anchor: (0.5, 0.95),
                  angle: [.to(4, at: 0.12), .to(-20, at: 0.38), .to(-17, at: 0.56), .to(6, at: 0.78)],
                  y: [.to(-0.08, at: 0.38), .to(-0.07, at: 0.56), .to(0, at: 0.78)])
        case .flare:
            Score(duration: 1.10, anchor: (0.5, 1),
                  scaleX: [.to(0.95, at: 0.20), .to(1.05, at: 0.40), .to(0.96, at: 0.58), .to(1.02, at: 0.78)],
                  scaleY: [.to(1.14, at: 0.20), .to(0.95, at: 0.40), .to(1.10, at: 0.58), .to(0.98, at: 0.78)],
                  lean: [.to(-0.13, at: 0.18), .to(0.15, at: 0.38), .to(-0.10, at: 0.58), .to(0.05, at: 0.78)])
        case .flicker:
            // Taller when it's thinner, as if it always had the same fire in it, and one big lick half-way.
            Score(duration: 6, anchor: (0.5, 1),
                  scaleX: [.to(0.98, at: 0.05), .to(1.02, at: 0.12), .to(0.97, at: 0.18), .to(1.02, at: 0.25), .to(0.97, at: 0.32),
                           .to(1.02, at: 0.39), .to(0.99, at: 0.46), .to(0.95, at: 0.53), .to(1.05, at: 0.59), .to(0.97, at: 0.65),
                           .to(1.01, at: 0.72), .to(0.98, at: 0.79), .to(1.01, at: 0.86), .to(0.99, at: 0.93)],
                  scaleY: [.to(1.06, at: 0.05), .to(0.97, at: 0.12), .to(1.07, at: 0.18), .to(0.98, at: 0.25), .to(1.08, at: 0.32),
                           .to(0.97, at: 0.39), .to(1.04, at: 0.46), .to(1.16, at: 0.53), .to(0.94, at: 0.59), .to(1.09, at: 0.65),
                           .to(0.98, at: 0.72), .to(1.06, at: 0.79), .to(0.98, at: 0.86), .to(1.04, at: 0.93)],
                  lean: [.to(-0.05, at: 0.06), .to(0.06, at: 0.14), .to(-0.03, at: 0.20), .to(0.05, at: 0.27), .to(-0.07, at: 0.35),
                         .to(0.02, at: 0.42), .to(-0.12, at: 0.52), .to(0.13, at: 0.59), .to(-0.07, at: 0.66), .to(0.05, at: 0.73),
                         .to(-0.03, at: 0.80), .to(0.04, at: 0.87), .to(-0.02, at: 0.94)])
        case .fuse:
            Score(duration: 1.6,
                  angle: [.to(0, at: 0.59), .to(-6, at: 0.63), .to(6, at: 0.68), .to(-6, at: 0.73), .to(5, at: 0.78), .to(-4, at: 0.83), .to(0, at: 0.88)],
                  scale: [.up(1.07, at: 0.08), .to(1, at: 0.17), .up(1.09, at: 0.25), .to(1, at: 0.33), .up(1.11, at: 0.40), .to(1.01, at: 0.47),
                          .up(1.13, at: 0.53), .to(1.04, at: 0.59), .to(1.17, at: 0.72), .to(1.15, at: 0.84), .to(0.97, at: 0.93)])
        case .twinkle:
            Score(duration: 0.95,
                  angle: [.to(-22, at: 0.20), .to(16, at: 0.50), .to(-4, at: 0.76)],
                  scale: [.to(0.76, at: 0.20), .to(1.24, at: 0.48), .to(0.96, at: 0.72)])
        case .crowd:
            // The jump of one of them. It is over early: those behind start later, and have to be back in time too.
            Score(duration: 0.95, anchor: (0.5, 1),
                  y: [.to(0, at: 0.10), .up(-0.30, at: 0.29), .down(0, at: 0.46), .up(-0.05, at: 0.55), .down(0, at: 0.63)],
                  scaleX: [.to(1.05, at: 0.10), .to(0.96, at: 0.20), .to(1, at: 0.31), .to(1, at: 0.43), .to(1.05, at: 0.49), .to(1, at: 0.60)],
                  scaleY: [.to(0.90, at: 0.10), .to(1.07, at: 0.20), .to(1, at: 0.31), .to(1.02, at: 0.43), .to(0.92, at: 0.49), .to(1, at: 0.60)])
        }
    }

    /// The tracks of a gesture. One that is empty stays at rest.
    private struct Score: Sendable {
        var duration: Double
        var anchor: (x: Double, y: Double) = (0.5, 0.5)
        var angle: [IconKey] = []
        var flip: [IconKey] = []
        var x: [IconKey] = []
        var y: [IconKey] = []
        var scale: [IconKey] = []
        var scaleX: [IconKey] = []
        var scaleY: [IconKey] = []
        var lean: [IconKey] = []
    }
}

/// One stop of a track: the value it reaches, when, and how it gets there from the one before.
struct IconKey: Sendable {
    enum Curve: Sendable {
        /// Leaves and arrives softly, like a pendulum between its two ends.
        case swing
        /// Leaves fast and arrives slowly: a throw going up.
        case out
        /// Leaves slowly and arrives fast: something falling.
        case fall
        /// Picks up speed in an instant and takes long to stop: a wheel given a push.
        case brake

        func eased(_ t: Double) -> Double {
            switch self {
            case .swing: (1 - cos(t * .pi)) / 2
            case .out: 1 - (1 - t) * (1 - t)
            case .fall: t * t
            case .brake: 1 - pow(1 - t, 5) * (1 + 5 * t)
            }
        }
    }

    var value: Double
    var at: Double
    var curve: Curve

    static func to(_ value: Double, at: Double) -> IconKey { IconKey(value: value, at: at, curve: .swing) }
    static func up(_ value: Double, at: Double) -> IconKey { IconKey(value: value, at: at, curve: .out) }
    static func down(_ value: Double, at: Double) -> IconKey { IconKey(value: value, at: at, curve: .fall) }
    static func brake(_ value: Double, at: Double) -> IconKey { IconKey(value: value, at: at, curve: .brake) }
}

extension Array where Element == IconKey {
    /// The track's value at `progress`. It starts at `rest`, and goes back to it after the last stop unless that one is
    /// at the very end (a whole turn: 360° is rest too).
    func value(at progress: Double, rest: Double) -> Double {
        guard let last else { return rest }
        var from = rest, start = 0.0
        for key in self {
            if progress < key.at {
                return from + (key.value - from) * key.curve.eased((progress - start) / (key.at - start))
            }
            from = key.value
            start = key.at
        }
        guard last.at < 1 else { return last.value }
        return from + (rest - from) * IconKey.Curve.swing.eased((progress - start) / (1 - start))
    }
}
