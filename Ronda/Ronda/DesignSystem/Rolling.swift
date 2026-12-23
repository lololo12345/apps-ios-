import SwiftUI

// Numbers that change where they stand: a clock, a score, a countdown.

/// Each digit that changes rolls away and the next one rolls in behind it, downwards when the number goes down; the others keep still.
///
/// The system has its own (`contentTransition(.numericText())`), but it draws the number again on every frame, on the main thread: in En la
/// frente, the little clock alone took more time than everything else on the screen. Here each digit is drawn once, and from then on it only
/// moves and fades.
struct Rolling: View {
    private let text: String
    private let value: Double
    private let whole: Bool
    private let pace: Double
    @State private var course = RollCourse()
    @Environment(\.calmMotion) private var calmMotion
    @Environment(\.motionSpeed) private var speed
    @Environment(\.minimumScaleFactor) private var least

    /// - Parameters:
    ///   - text: what it says. It may have some words («37 cartas»): they stay still as the number changes.
    ///   - value: the number in it, only to know which way it goes.
    ///   - whole: all of it rolls at once. Lighter, for one of many in a list.
    ///   - pace: how much quicker than usual, for a number that changes many times a second.
    init(_ text: String, value: Double, whole: Bool = false, pace: Double = 1) {
        self.text = text
        self.value = value
        self.whole = whole
        self.pace = pace
    }

    init(_ number: Int, whole: Bool = false, pace: Double = 1) {
        self.init("\(number)", value: Double(number), whole: whole, pace: pace)
    }

    /// It is one line, that can't go on under itself: where there is no room it may always shrink down to this.
    private static let smallest: CGFloat = 0.5

    var body: some View {
        let up = course.isUp(goingTo: value)
        let still = LaunchOptions.holdsStill
        let least = min(least, Self.smallest)
        RollLine(least: least) {
            ForEach(whole ? [RollPiece(text: text, isDigit: true)] : RollPiece.pieces(of: text)) { piece in
                Text(verbatim: piece.text)
                    // Words on two lines would leave the digits hanging in between («Reye0/4s:»).
                    .lineLimit(1)
                    .minimumScaleFactor(least)
                    .layoutValue(key: RollLine.IsDigit.self, value: piece.isDigit)
                    .transition(still ? .identity : AnyTransition(Roll(isDigit: piece.isDigit, calm: calmMotion, speed: speed, pace: pace)))
            }
        }
        .environment(\.rollsUp, up)
        // A digit more, or one less: the rest make room.
        .animation(still ? nil : speed.adjust(.smooth(duration: 0.28 / pace)), value: text)
        // VoiceOver reads the number, not its digits.
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(text)
        .accessibilityAddTraits(.isStaticText)
    }
}

/// A piece of what `Rolling` says: a digit, or the words between two numbers. It is known by what it says and by its place: another digit
/// in the same place is another piece, and one leaves as the other comes in.
struct RollPiece: Identifiable, Equatable {
    struct ID: Hashable {
        let text: String
        let place: Int
    }

    var text: String
    var isDigit: Bool
    /// Counted from the end of each number: the units are still the units when the tens come in.
    var place = 0

    var id: ID { ID(text: text, place: place) }

    static func pieces(of text: String) -> [RollPiece] {
        var pieces: [RollPiece] = []
        for glyph in text {
            let isDigit = glyph.isASCII && glyph.isNumber
            if !isDigit, let last = pieces.last, !last.isDigit {
                pieces[pieces.count - 1].text.append(glyph)
            } else {
                pieces.append(RollPiece(text: String(glyph), isDigit: isDigit))
            }
        }
        var number = 0, place = 0
        for index in pieces.indices.reversed() {
            if pieces[index].isDigit {
                pieces[index].place = number * 100 + place
                place += 1
            } else {
                pieces[index].place = -1 - number
                pieces[index].text = keepingItsSpaces(pieces[index].text)
                number += 1
                place = 0
            }
        }
        return pieces
    }

    /// The spaces at either end: a text by itself may leave them out.
    private static func keepingItsSpaces(_ words: String) -> String {
        var words = words
        if words.first == " " { words.replaceSubrange(...words.startIndex, with: "\u{A0}") }
        if words.last == " " { words.replaceSubrange(words.index(before: words.endIndex)..., with: "\u{A0}") }
        return words
    }
}

/// Which way the number is going. Nothing on the screen follows it: it is only looked at as the number changes.
@MainActor
private final class RollCourse {
    private var last: Double?
    private var up = true

    func isUp(goingTo value: Double) -> Bool {
        if let last, last != value { up = value > last }
        last = value
        return up
    }
}

extension EnvironmentValues {
    /// The number here is growing. In the environment, so that the digit on its way out hears about it too: undoing a point, it goes down with
    /// the one that comes in, and not the way the last one went.
    @Entry fileprivate var rollsUp = true
}

/// The pieces of a number one after another, on the same line. Without room for all of them they shrink alike, as far as `least` says
/// (`minimumScaleFactor`), and from there on it is the words that give way: a digit is never cut.
private struct RollLine: Layout {
    let least: CGFloat

    struct IsDigit: LayoutValueKey {
        static let defaultValue = false
    }

    private struct Piece {
        let proposal: ProposedViewSize
        let size: CGSize
        let baseline: CGFloat

        init(_ view: LayoutSubview, width: CGFloat? = nil) {
            proposal = ProposedViewSize(width: width, height: nil)
            let dimensions = view.dimensions(in: proposal)
            size = CGSize(width: dimensions.width, height: dimensions.height)
            baseline = dimensions[.firstTextBaseline]
        }
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let pieces = pieces(subviews, within: proposal.width)
        let above = pieces.map(\.baseline).max() ?? 0
        let below = pieces.map { $0.size.height - $0.baseline }.max() ?? 0
        return CGSize(width: width(of: pieces), height: above + below)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let pieces = pieces(subviews, within: proposal.width)
        let above = pieces.map(\.baseline).max() ?? 0
        var left = bounds.minX
        for (view, piece) in zip(subviews, pieces) {
            view.place(at: CGPoint(x: left, y: bounds.minY + above - piece.baseline), anchor: .topLeading, proposal: piece.proposal)
            left += piece.size.width
        }
    }

    private func pieces(_ subviews: Subviews, within width: CGFloat?) -> [Piece] {
        let whole = subviews.map { Piece($0) }
        let needed = self.width(of: whole)
        guard let width, needed > width + 0.5 else { return whole }
        // A hair more than the least: at exactly that size it might not fit, for want of a fraction of a point.
        let scale = max(width / needed, min(1, least * 1.03))
        let digits = self.width(of: zip(subviews, whole).filter { $0.0[IsDigit.self] }.map(\.1))
        let room = needed > digits ? max(0, width - digits * scale) / (needed - digits) : 0
        return zip(subviews, whole).map { view, piece in
            Piece(view, width: piece.size.width * (view[IsDigit.self] ? scale : room))
        }
    }

    private func width(of pieces: [Piece]) -> CGFloat { pieces.reduce(0) { $0 + $1.size.width } }
}

/// The old digit is on its way first and fades at once; the new one comes behind it and settles with a little life. The words between two
/// numbers do as any other phrase (see `View.phrase(_:)`).
private struct Roll: Transition {
    let isDigit: Bool
    let calm: Bool
    let speed: MotionSpeed
    let pace: Double

    static var properties: TransitionProperties { TransitionProperties(hasMotion: false) }

    func body(content: Content, phase: TransitionPhase) -> some View {
        let leaves = phase == .didDisappear
        let fading = leaves ? Animation.easeOut(duration: (isDigit ? 0.13 : 0.1) / pace)
            : isDigit ? .easeOut(duration: 0.2 / pace) : .smooth(duration: 0.28 / pace).delay(0.07 / pace)
        let moving = leaves ? Animation.easeOut(duration: (isDigit ? 0.2 : 0.1) / pace)
            : isDigit ? .spring(duration: 0.38 / pace, bounce: 0.24) : .smooth(duration: 0.28 / pace).delay(0.07 / pace)
        content
            .asMeasured()
            .paced(speed.adjust(fading)) { $0.opacity(phase.isIdentity ? 1 : 0) }
            .paced(speed.adjust(moving)) { $0.modifier(RollPose(way: calm ? 0 : phase.value, isDigit: isDigit)) }
    }
}

private struct RollPose: ViewModifier {
    /// −1 on its way in, 1 on its way out, 0 in its place.
    let way: Double
    let isDigit: Bool
    @Environment(\.rollsUp) private var up

    func body(content: Content) -> some View {
        content.modifier(RollEffect(turn: isDigit ? (up ? way : -way) : 0, rise: isDigit ? 0 : way < 0 ? 9 : -6 * way).ignoredByLayout())
    }
}

/// A digit on the drum: in its place, as it is; a turn away, further up or down and smaller. The words only go up, so many points.
struct RollEffect: GeometryEffect {
    var turn: CGFloat
    var rise: CGFloat = 0

    nonisolated var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(turn, rise) }
        set {
            turn = newValue.first
            rise = newValue.second
        }
    }

    nonisolated func effectValue(size: CGSize) -> ProjectionTransform {
        guard turn != 0 else { return ProjectionTransform(CGAffineTransform(translationX: 0, y: rise)) }
        // More than half its own height; the huge ones of a countdown, not so far.
        let way = min(size.height * 0.55, 18 + size.height * 0.16)
        let scale = 1 - 0.35 * min(1, abs(turn))
        return ProjectionTransform(
            CGAffineTransform(translationX: -size.width / 2, y: -size.height / 2)
                .concatenating(CGAffineTransform(scaleX: scale, y: scale))
                .concatenating(CGAffineTransform(translationX: size.width / 2, y: size.height / 2 - turn * way)))
    }
}
