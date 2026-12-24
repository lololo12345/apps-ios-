import SwiftUI

/// How something comes in and how it goes away: from a pose of its own to its place, and from there to another one.
///
/// One effect for the two ways. Put together out of the pieces that iOS gives (`asymmetric`, `combined`, `animation`), everything that might one
/// day leave carried both ways with it all the time, twice the effects and as many animations, though at rest it uses none; and what was told
/// to leave before it had arrived followed the two of them at once. Now it turns round wherever it is.
///
/// Only its drawing moves (`ignoredByLayout()`, see `PageShift`).
///
/// SwiftUI asks for its `body` from a thread of its own while something else moves. Swift closes the app if there is a piece of code tied to the
/// main thread in it that SwiftUI has to run (`SomeLayout { content }`): modifiers only, or `paced`, which runs it itself.
struct Passage: Transition {
    /// One of the two ways.
    @MainActor
    struct Way {
        /// Where it comes from, or where it goes.
        var pose = PoseEffect()
        /// How long it takes. With none, as long as the change that brings it in or takes it away.
        var pace: Animation?
        /// At that end it cannot be seen.
        var fades = true
        /// Fading may take less than moving.
        var fade: Animation?
    }

    let arrival: Way
    let departure: Way

    /// Whoever wants no motion gets a way with none (`calm`): iOS must not put another one in its place.
    static var properties: TransitionProperties { TransitionProperties(hasMotion: false) }

    func body(content: Content, phase: TransitionPhase) -> some View {
        let way = phase == .didDisappear ? departure : arrival
        content
            .asMeasured()
            .paced(way.fade ?? way.pace) { $0.opacity(phase.isIdentity || !way.fades ? 1 : 0) }
            .paced(way.pace) { $0.modifier((phase.isIdentity ? PoseEffect() : way.pose).ignoredByLayout()) }
    }
}

extension View {
    /// The size that something asked for, whatever an effect around it makes of it. An effect gives what it moves a size in whole pixels: iOS rounds
    /// where it starts and where it ends, and in between there may be one less than it needs. A text in two lines has then room for only one, and
    /// stays like that: «¡BOOM! Quien tenga el móvil en…». A frame that says nothing offers again what there was at the start.
    ///
    /// It keeps to itself how much matters what it holds: `layoutPriority` goes outside of it, on a stack that stays when this comes in and goes away.
    nonisolated func asMeasured() -> some View { frame(width: nil, height: nil, alignment: .topLeading) }

    /// An effect with a pace of its own, for something that was going to move anyway. What it is put on keeps the one it had. With none, all alike.
    func paced<V: View>(_ pace: Animation?, @ViewBuilder _ effect: (PlaceholderContentView<Self>) -> V) -> some View {
        // `@Sendable`: SwiftUI asks for the pace again as things move, from a thread of its own.
        transaction({ @Sendable transaction in
            if let pace, !transaction.disablesAnimations { transaction.animation = pace }
        }, body: effect)
    }
}

extension AnyTransition {
    /// From a place of its own to where it belongs, or the other way round.
    @MainActor
    static func pose(x: CGFloat = 0, y: CGFloat = 0, scale: CGFloat = 1, fades: Bool = false) -> AnyTransition {
        let way = Passage.Way(pose: PoseEffect(x: x, y: y, scale: scale), fades: fades)
        return AnyTransition(Passage(arrival: way, departure: way))
    }

    /// Card dealt from a deck: the old card is flicked away to the left as the next one slides in from the right and
    /// settles on the deck, like going through a pile of cards. Flat moves only: the cards are Liquid Glass, which
    /// renders badly turned at an angle (ghost edges) or in 3D, and is drawn off screen again on every frame while it
    /// fades. Both cards stay whole and opaque, and travel far enough apart never to overlap.
    ///
    /// A plain cross-fade when Reduce Motion is on.
    @MainActor
    static func deal(reduceMotion: Bool) -> AnyTransition {
        guard !reduceMotion else { return .opacity }
        // Far enough to be fully off the widest iPhone at either end.
        return AnyTransition(Passage(arrival: .init(pose: PoseEffect(x: 480, y: 14, scale: 0.92), fades: false),
                                     departure: .init(pose: PoseEffect(x: -480, y: -14, scale: 0.92), fades: false)))
    }

    /// The buttons of one moment of a game for those of the next («¡Empezar!» → «Rendirse · ¡Acertado!»): the old ones
    /// are gone at once and the new ones rise into their place. A smaller step than `pop`, since they change on every
    /// card, and see-through only for an instant too.
    @MainActor
    static func controls(calm: Bool) -> AnyTransition {
        guard !calm else { return .opacity }
        return AnyTransition(Passage(arrival: .init(pose: PoseEffect(y: 14, scale: 0.95), fade: .easeOut(duration: 0.16)),
                                     departure: .init(pose: PoseEffect(scale: 0.97), fade: .easeOut(duration: 0.1))))
    }

    /// A result that lands on the screen (the prize of the roulette, a verdict, a winner): it springs up into place and,
    /// when it goes, just shrinks away. It is see-through only for an instant, whatever the length of the spring: a
    /// pane of glass is drawn off screen again on every frame while it fades.
    @MainActor
    static func pop(calm: Bool) -> AnyTransition {
        guard !calm else { return .opacity }
        return AnyTransition(Passage(arrival: .init(pose: PoseEffect(y: 20, scale: 0.8), fade: .easeOut(duration: 0.14)),
                                     departure: .init(pose: PoseEffect(scale: 0.9), fade: .easeOut(duration: 0.14))))
    }

    /// The same, for something that takes the very place of another («3, 2, 1» over what is at stake, the verdict over the countdown).
    /// The old one is gone first: melting into each other, the number would be read on top of the words.
    @MainActor
    static func swap(calm: Bool) -> AnyTransition {
        AnyTransition(Passage(arrival: .init(pose: calm ? PoseEffect() : PoseEffect(y: 20, scale: 0.8), fade: .easeOut(duration: 0.14).delay(0.07)),
                              departure: .init(pose: calm ? PoseEffect() : PoseEffect(scale: 0.9), fade: .easeOut(duration: 0.1))))
    }

    /// See `View.phrase(_:)`. Its pace is its own: whatever moves around it, it is read as soon as possible.
    @MainActor
    static func phrase(calm: Bool, speed: MotionSpeed) -> AnyTransition {
        AnyTransition(Passage(arrival: .init(pose: PoseEffect(y: calm ? 0 : 9), pace: speed.adjust(.smooth(duration: 0.28).delay(0.07))),
                              departure: .init(pose: PoseEffect(y: calm ? 0 : -6), pace: speed.adjust(.easeOut(duration: 0.1)))))
    }
}

// MARK: - Whole pages, and cards that turn over

extension AnyTransition {
    /// One whole screen for the next (age → welcome → players → home): the new one slides in from the right edge as
    /// the old one leaves by the left, side by side like the pages of the welcome, so the whole way reads as one
    /// swipe forward. Moves only: two screenfuls of glass are never faded, which would draw both off screen again
    /// on every frame.
    @MainActor
    static func screen(calm: Bool) -> AnyTransition {
        calm ? .opacity : AnyTransition(PageTurned(arrival: PageShift(widths: 1), departure: PageShift(widths: -1), pace: nil))
    }

    /// The games of Normal or Hot, as pages side by side in the order of the picker above them (Normal on the left):
    /// switching slides one set out and the other in, following the lens. A move only: fading two screenfuls of glass
    /// tiles at once would draw every one of them off screen again on every frame. Off screen on the widest iPhone.
    /// The pace is the page's own: the lens of the picker bounces as it lands, a whole screen of cards must not.
    /// - Parameter mode: whose place it comes from, or goes to. With none it stays where it is: a page made out of sight knows later on. It has to
    ///   be this same kind of transition from the start, for iOS keeps to the kind that something had when it was made: the warning of Hot, made with
    ///   `.identity` as the finger landed on the picker, was gone at once when accepted, and for an instant there was nothing there.
    @MainActor
    static func modePage(_ mode: PartyMode?, calm: Bool, speed: MotionSpeed) -> AnyTransition {
        let aside = mode.map { PageShift(points: PageShift.offScreen($0)) } ?? PageShift()
        return calm ? .opacity : AnyTransition(PageTurned(arrival: aside, departure: aside, pace: speed.adjust(.page)))
    }

    /// The card on the table turns over, and it is the next one (see `FlipEffect`).
    @MainActor
    static func flip(reduceMotion: Bool) -> AnyTransition {
        reduceMotion ? .opacity : AnyTransition(CardTurned())
    }
}

private struct PageTurned: Transition {
    let arrival: PageShift
    let departure: PageShift
    let pace: Animation?

    static var properties: TransitionProperties { TransitionProperties(hasMotion: false) }

    func body(content: Content, phase: TransitionPhase) -> some View {
        content.paced(pace) {
            $0.modifier((phase.isIdentity ? PageShift() : phase == .didDisappear ? departure : arrival).ignoredByLayout())
        }
    }
}

private struct CardTurned: Transition {
    static var properties: TransitionProperties { TransitionProperties(hasMotion: false) }

    func body(content: Content, phase: TransitionPhase) -> some View {
        // Half a turn behind, in its place, and half a turn further on.
        content.modifier(FlipEffect(angle: phase.value * 180).ignoredByLayout())
    }
}
