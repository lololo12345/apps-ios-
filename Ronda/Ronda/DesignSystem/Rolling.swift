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

    var body: some View {
        let up = course.isUp(goingTo: value)
        let still = LaunchOptions.holdsStill
        let digit: AnyTransition = still ? .identity : .roll(calm: calmMotion, speed: speed, pace: pace)
        let words: AnyTransition = still ? .identity : .phrase(calm: calmMotion, speed: speed)
        RollLine(least: least) {
            ForEach(whole ? [RollPiece(text: text, isDigit: true)] : RollPiece.pieces(of: text)) { piece in
                Text(verbatim: piece.text)
                    .layoutValue(key: RollLine.IsDigit.self, value: piece.isDigit)
                    .transition(piece.isDigit ? digit : words)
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

private extension AnyTransition {
    /// The old one is on its way first and fades at once; the new one comes behind it and settles with a little life.
    @MainActor
    static func roll(calm: Bool, speed: MotionSpeed, pace: Double) -> AnyTransition {
        let leaving = speed.adjust(.easeOut(duration: 0.2 / pace)), fadingOut = speed.adjust(.easeOut(duration: 0.13 / pace))
        let arriving = speed.adjust(.spring(duration: 0.38 / pace, bounce: 0.24)), fadingIn = speed.adjust(.easeOut(duration: 0.2 / pace))
        guard !calm else {
            return .asymmetric(insertion: .opacity.animation(fadingIn), removal: .opacity.animation(fadingOut))
        }
        let place = RollPose(turn: 0)
        return .asymmetric(
            insertion: .modifier(active: RollPose(turn: -1), identity: place).animation(arriving).combined(with: .opacity.animation(fadingIn)),
            removal: .modifier(active: RollPose(turn: 1), identity: place).animation(leaving).combined(with: .opacity.animation(fadingOut)))
    }
}

private struct RollPose: ViewModifier {
    /// −1 on its way in, 1 on its way out, 0 in its place.
    let turn: CGFloat
    @Environment(\.rollsUp) private var up

    func body(content: Content) -> some View {
        content.modifier(RollEffect(turn: up ? turn : -turn).ignoredByLayout())
    }
}

/// A digit on the drum: in its place, as it is; a turn away, further up or down and smaller.
struct RollEffect: GeometryEffect {
    var turn: CGFloat

    nonisolated var animatableData: CGFloat {
        get { turn }
        set { turn = newValue }
    }

    nonisolated func effectValue(size: CGSize) -> ProjectionTransform {
        guard turn != 0 else { return ProjectionTransform() }
        // More than half its own height; the huge ones of a countdown, not so far.
        let way = min(size.height * 0.55, 18 + size.height * 0.16)
        let scale = 1 - 0.35 * min(1, abs(turn))
        return ProjectionTransform(
            CGAffineTransform(translationX: -size.width / 2, y: -size.height / 2)
                .concatenating(CGAffineTransform(scaleX: scale, y: scale))
                .concatenating(CGAffineTransform(translationX: size.width / 2, y: size.height / 2 - turn * way)))
    }
}
