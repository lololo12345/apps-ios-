import SwiftUI

// Words that change where they stand: «Le toca a Sara» → «Le toca a Dani», the rule of the next card, the title of a button.

extension View {
    /// A phrase that changes while everything around it stays. The old one leaves first, up and out, and only then does the new
    /// one rise into its place. Melting one into the other (`contentTransition(.opacity)`) leaves the two of them readable one on
    /// top of the other and, painted with a gradient, cuts the old one to the width of the new.
    ///
    /// `value` is what it says: when it changes, the phrase does.
    func phrase(_ value: some Hashable) -> some View {
        PhraseChange(value: value, words: self)
    }
}

/// A view that holds the words, and not a modifier over them: what a modifier is given always says the latest, also in the copy that is
/// leaving. The old phrase turned into the new one on its way out, cut to its width («Las cart»).
private struct PhraseChange<Value: Hashable, Words: View>: View {
    let value: Value
    let words: Words
    @Environment(\.calmMotion) private var calmMotion
    @Environment(\.motionSpeed) private var speed

    var body: some View {
        // A stack of its own: what is put on the phrase from outside (an identifier, a frame) stays put as the words change.
        ZStack {
            words
                .id(value)
                .transition(LaunchOptions.holdsStill ? .identity : .phrase(calm: calmMotion, speed: speed))
        }
    }
}

extension AnyTransition {
    /// See `View.phrase(_:)`. Its pace is its own: whatever moves around it, it is read as soon as possible.
    @MainActor
    static func phrase(calm: Bool, speed: MotionSpeed) -> AnyTransition {
        let leaving = speed.adjust(.easeOut(duration: 0.1))
        let arriving = speed.adjust(.smooth(duration: 0.28).delay(0.07))
        guard !calm else {
            return .asymmetric(insertion: .opacity.animation(arriving), removal: .opacity.animation(leaving))
        }
        return .asymmetric(insertion: .pose(y: 9).combined(with: .opacity).animation(arriving),
                           removal: .pose(y: -6).combined(with: .opacity).animation(leaving))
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

/// Keeps the room of the longest text that may go here, never seen: whatever is said, what is around it stays where it is. On a
/// small iPhone, or with big text, it keeps only what is left of the screen, and nothing is pushed out of it.
struct RoomFor<Longest: View, Content: View>: View {
    var centered: Bool
    let longest: Longest
    let content: Content

    init(centered: Bool = false, @ViewBuilder longest: () -> Longest, @ViewBuilder content: () -> Content) {
        self.centered = centered
        self.longest = longest()
        self.content = content()
    }

    var body: some View {
        RoomLayout(centered: centered) {
            longest.hidden()
            // Always one view for the layout, and always as wide, though there may be nothing to say: whatever goes away does so
            // from its place.
            ZStack(alignment: centered ? .center : .top) { content }
                .frame(maxWidth: .infinity)
        }
        // It is offered all that the rest leaves free, before the gaps above and below share it out.
        .layoutPriority(1)
    }
}

private struct RoomLayout: Layout {
    let centered: Bool

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)) }
        guard let longest = sizes.first, let content = sizes.last else { return .zero }
        return CGSize(width: max(longest.width, content.width),
                      height: max(content.height, min(longest.height, proposal.height ?? .infinity)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for view in subviews {
            view.place(at: CGPoint(x: bounds.midX, y: centered ? bounds.midY : bounds.minY), anchor: centered ? .center : .top,
                       proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
    }
}
