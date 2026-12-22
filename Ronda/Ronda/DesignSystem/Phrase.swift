import SwiftUI

// Words that change where they stand: «Le toca a Sara» → «Le toca a Dani», the rule of the next card, the title of a button.

extension View {
    /// A phrase that changes while everything around it stays. The old one leaves first, up and out, and only then does the new
    /// one rise into its place. Melting one into the other (`contentTransition(.opacity)`) leaves the two of them readable one on
    /// top of the other and, painted with a gradient, cuts the old one to the width of the new.
    ///
    /// `value` is what it says: when it changes, the phrase does.
    func phrase(_ value: some Hashable) -> some View {
        modifier(PhraseChange(value: value))
    }
}

private struct PhraseChange<Value: Hashable>: ViewModifier {
    let value: Value
    @Environment(\.calmMotion) private var calmMotion
    @Environment(\.motionSpeed) private var speed

    func body(content: Content) -> some View {
        // A stack of its own: what is put on the phrase from outside (an identifier, a frame) stays put as the words change.
        ZStack {
            content
                .id(value)
                .transition(LaunchOptions.holdsStill ? .identity : .phrase(calm: calmMotion, speed: speed))
        }
    }
}

extension AnyTransition {
    /// See `View.phrase(_:)`. Its pace is its own: whatever moves around it, it is read as soon as possible.
    static func phrase(calm: Bool, speed: MotionSpeed) -> AnyTransition {
        let leaving = speed.adjust(.easeOut(duration: 0.1))
        let arriving = speed.adjust(.smooth(duration: 0.28).delay(0.07))
        guard !calm else {
            return .asymmetric(insertion: .opacity.animation(arriving), removal: .opacity.animation(leaving))
        }
        return .asymmetric(insertion: .offset(y: 9).combined(with: .opacity).animation(arriving),
                           removal: .offset(y: -6).combined(with: .opacity).animation(leaving))
    }

    /// Something that joins the end of a centred row («1 acierto», beside the pot). The row moves over to make room for it, and it
    /// comes along at the same distance: waiting in its place, the others would still be on top of it.
    @MainActor
    static func alongside(spacing: CGFloat, calm: Bool) -> AnyTransition {
        guard !calm else { return .opacity }
        return .modifier(active: AlongsideShift(away: 1, spacing: spacing).ignoredByLayout(),
                         identity: AlongsideShift(away: 0, spacing: spacing).ignoredByLayout())
            .combined(with: .opacity.animation(.easeOut(duration: 0.16)))
    }
}

private struct AlongsideShift: GeometryEffect {
    /// 1: as far off as the row still has to move. 0: in its place.
    var away: CGFloat
    let spacing: CGFloat

    nonisolated var animatableData: CGFloat {
        get { away }
        set { away = newValue }
    }

    nonisolated func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: away * (size.width + spacing) / 2, y: 0))
    }
}

/// Keeps the room of the longest text that may go here, never seen: whatever is said, what is around it stays where it is.
struct RoomFor<Longest: View, Content: View>: View {
    var alignment: Alignment
    let longest: Longest
    let content: Content

    init(alignment: Alignment = .top, @ViewBuilder longest: () -> Longest, @ViewBuilder content: () -> Content) {
        self.alignment = alignment
        self.longest = longest()
        self.content = content()
    }

    var body: some View {
        ZStack(alignment: alignment) {
            longest.hidden()
            content
        }
    }
}
