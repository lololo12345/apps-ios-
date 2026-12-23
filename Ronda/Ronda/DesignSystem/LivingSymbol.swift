import SwiftUI
import UIKit

/// A symbol moved by the system: for the icons that lie inside panes of glass drawn together (`GlassGroup`: the tiles of the home, the bar of a
/// game) or on one of the system's own glass buttons.
///
/// In there SwiftUI puts together in the main thread every frame of whatever moves, and with it all the rest of the screen: a game that opened
/// left the icons frozen half-way, and the arrow of the button just tapped, or the icon that greets each turn, made the card being dealt wait for
/// whatever else there was to do. Here each gesture is written down beforehand, instant by instant, and handed over once: from then on nothing
/// the app does can stop it. Anywhere else SwiftUI has a thread of its own for them, and a plain `Image` with its `iconMotion` will do.
struct LivingSymbol: UIViewRepresentable {
    let symbol: String
    /// Of its letters, in points.
    let size: CGFloat
    var weight = UIImage.SymbolWeight.semibold
    var ink = Neon.mark
    /// A dark copy of itself one point lower, to stand out from a bright badge.
    var shadow = false
    let gesture: IconGesture
    /// One more each time it has to play.
    let plays: Int
    @Environment(\.displayScale) private var scale
    @Environment(\.calmMotion) private var calmMotion
    @Environment(\.motionSpeed) private var speed

    func makeUIView(context: Context) -> LivingSymbolView { LivingSymbolView(frame: .zero) }

    func updateUIView(_ icon: LivingSymbolView, context: Context) {
        icon.wear(SymbolSketch(symbol: symbol, size: size, weight: weight, ink: ink.resolve(in: context.environment), shadow: shadow, scale: max(1, scale)),
                  inTwo: gesture == .crowd)
        icon.count(plays, gesture: calmMotion || LaunchOptions.holdsStill ? nil : gesture, speed: speed.symbolSpeed)
    }

    /// As much room as the symbol takes, like any other.
    func sizeThatFits(_ proposal: ProposedViewSize, uiView: LivingSymbolView, context: Context) -> CGSize? { uiView.figure }
}

final class LivingSymbolView: UIView {
    /// The symbol or, of a group of people, those behind and then the one in front, who is the first to jump.
    private var parts: [(layer: CALayer, lag: Double)] = []
    private var worn: [SymbolSketch] = []
    /// The room of the symbol, without what sticks out of it.
    private(set) var figure = CGSize.zero
    private var plays: Int?
    /// The gesture in hand: when it set off and how long it takes, and where it goes from and to, counting whole gestures.
    private var way = (start: -Double.infinity, duration: 1.0, from: 0.0, to: 1.0)

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func wear(_ whole: SymbolSketch, inTwo: Bool) {
        let sketches = inTwo ? [whole.only(.behind), whole.only(.front)] : [whole]
        guard sketches != worn else { return }
        worn = sketches
        still {
            parts.forEach { $0.layer.removeFromSuperlayer() }
            parts = sketches.compactMap { sketch in
                guard let drawing = sketch.drawing else { return nil }
                figure = drawing.figure
                let part = CALayer()
                part.contents = drawing.picture
                part.contentsScale = sketch.scale
                part.bounds = CGRect(origin: .zero, size: drawing.canvas)
                layer.addSublayer(part)
                return (part, sketch.part == .behind ? IconGesture.followersLag : 0)
            }
        }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let scale = worn.first?.scale ?? 1
        still {
            for part in parts {
                // In the middle, but always on whole pixels: between two of them it would blur.
                let canvas = part.layer.bounds.size
                let corner = CGPoint(x: ((bounds.midX - canvas.width / 2) * scale).rounded() / scale, y: ((bounds.midY - canvas.height / 2) * scale).rounded() / scale)
                part.layer.position = CGPoint(x: corner.x + canvas.width / 2, y: corner.y + canvas.height / 2)
            }
        }
    }

    /// Plays once more if there is one play more than the last time. With no gesture it only takes note.
    func count(_ plays: Int, gesture: IconGesture?, speed: Double = 1) {
        defer { self.plays = plays }
        guard let known = self.plays, known != plays, let gesture else { return }
        play(gesture, speed: speed)
    }

    private func play(_ gesture: IconGesture, speed: Double) {
        let now = CACurrentMediaTime()
        // Playing again before the last one ends goes on from where the icon is, without a jump.
        let share = (now - way.start) / way.duration
        let place = share < 1 ? way.from + (way.to - way.from) * share : 0
        let from = place - place.rounded(.down)
        way = (now, gesture.duration / speed, from, from > 0 ? 2 : 1)
        for part in parts {
            let script = gesture.script(from: from, to: way.to, of: figure, lag: part.lag)
            script.speed = Float(speed)
            part.layer.add(script, forKey: "gesture")
        }
    }

    /// Changes something at once: these layers would melt it in by themselves.
    private func still(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }

    /// What it is doing now, for the tests.
    var isMoving: Bool { parts.contains { $0.layer.animationKeys()?.isEmpty == false } }
}

extension IconGesture {
    /// The gesture written down for the system to play it on its own: where an icon of this size is at each instant.
    /// - Parameters:
    ///   - from: where it starts, counting whole gestures, like `to`: from 0 to 1, it plays once.
    ///   - lag: how much later it starts (see `followersLag`).
    @MainActor
    func script(from: Double = 0, to: Double = 1, of size: CGSize, lag: Double = 0) -> CAKeyframeAnimation {
        // Turned over like a card it has no width for an instant, and there is no way from one side to the other but a jump.
        let jumps = self == .flip
        let steps = max(2, Int((duration * (jumps ? 240 : 120)).rounded()))
        let script = CAKeyframeAnimation(keyPath: "transform")
        script.values = (0...steps).map { step in
            let progress = from + (to - from) * Double(step) / Double(steps)
            // Layers are measured from their middle.
            let drawn = CGAffineTransform(translationX: size.width / 2, y: size.height / 2)
                .concatenating(transform(at: progress - progress.rounded(.down) - lag, of: size))
                .concatenating(CGAffineTransform(translationX: -size.width / 2, y: -size.height / 2))
            return NSValue(caTransform3D: CATransform3DMakeAffineTransform(drawn))
        }
        script.calculationMode = jumps ? .discrete : .linear
        script.duration = duration
        script.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        return script
    }
}

/// A symbol moved by the system that goes with some words: as big as them, and on their line.
struct LivingIcon: View {
    let symbol: String
    let ink: Color
    let weight: UIImage.SymbolWeight
    let gesture: IconGesture
    let plays: Int
    @ScaledMetric private var letters: CGFloat
    @Environment(\.displayScale) private var scale

    /// - Parameters:
    ///   - size: that of the words, in points: a headline's, if nobody says otherwise. The font around it has to be the same one.
    ///   - style: what they grow with, when the iPhone's text does.
    init(symbol: String, ink: Color = Neon.mark, size: CGFloat = 17, weight: UIImage.SymbolWeight = .semibold, growsWith style: Font.TextStyle = .headline,
         gesture: IconGesture, plays: Int) {
        self.symbol = symbol
        self.ink = ink
        self.weight = weight
        self.gesture = gesture
        self.plays = plays
        _letters = ScaledMetric(wrappedValue: size, relativeTo: style)
    }

    var body: some View {
        let room = SymbolSketch(symbol: symbol, size: letters, weight: weight, scale: max(1, scale)).room
        // SwiftUI's own, out of sight, takes the room and finds its place among the words. The other one goes where it would be drawn, line on
        // line, but only as many whole pixels up or down as it takes: between two of them it would blur.
        Image(systemName: symbol)
            .hidden()
            .alignmentGuide(.seat) { [scale = max(1, scale)] own in
                let middle = own.height / 2
                return middle + ((own[.firstTextBaseline] - room.line + room.figure.height / 2 - middle) * scale).rounded() / scale
            }
            .overlay(alignment: Alignment(horizontal: .center, vertical: .seat)) {
                LivingSymbol(symbol: symbol, size: letters, weight: weight, ink: ink, gesture: gesture, plays: plays)
            }
    }
}

extension VerticalAlignment {
    private enum Seat: AlignmentID {
        static func defaultValue(in context: ViewDimensions) -> CGFloat { context.height / 2 }
    }

    /// Where the middle of an icon goes on whatever keeps its place.
    fileprivate static let seat = VerticalAlignment(Seat.self)
}

/// A flame that goes with some words (see `LivingIcon`) and burns for as long as it is on the screen.
struct LivingFlame: View {
    var symbol = "flame.fill"
    let ink: Color
    var size: CGFloat = 17
    var weight = UIImage.SymbolWeight.semibold
    var growsWith = Font.TextStyle.headline
    var rest = 0.4

    var body: some View {
        Burning(rest: rest) { plays in
            LivingIcon(symbol: symbol, ink: ink, size: size, weight: weight, growsWith: growsWith, gesture: .flicker, plays: plays)
        }
    }
}

/// Keeps a flame alight: it sways and licks upwards for a few seconds, calms down for about `rest` more, and so on.
///
/// It is the system that moves it (`LivingSymbol`), wherever it is. Something that never stops has to be cheap, and SwiftUI draws the symbol again for
/// each of its shapes, up to 120 times a second: with nobody touching anything, the one on the picker of Normal and Hot kept the phone awake all night.
struct Burning<Flame: View>: View {
    var rest = 0.4
    @ViewBuilder let flame: (_ plays: Int) -> Flame
    @State private var plays = 0

    var body: some View {
        flame(plays).modifier(IdleClock(gesture: .flicker, rest: rest, delay: 0.3, plays: $plays))
    }
}

/// What the picture of a symbol depends on. Painted once, it is there for all those that wear it.
struct SymbolSketch: Hashable {
    let symbol: String
    let size: CGFloat
    var weight = UIImage.SymbolWeight.bold
    var ink = Color.Resolved(red: 1, green: 1, blue: 1)
    var shadow = false
    var part = IconPart.whole
    let scale: CGFloat

    /// The same with only some of its people.
    func only(_ part: IconPart) -> SymbolSketch {
        var sketch = self
        sketch.part = part
        return sketch
    }

    struct Drawing {
        let picture: CGImage
        /// As big as it was painted: the symbol, right in the middle, and some room all round.
        let canvas: CGSize
        /// The room that the symbol takes, as iOS counts it.
        let figure: CGSize
    }

    /// The room that a symbol takes, and how far down it the line is on which it stands, next to the words.
    struct Room: Equatable {
        var figure = CGSize.zero
        var line: CGFloat = 0
    }

    @MainActor private static var rooms: [SymbolSketch: Room] = [:]

    /// It doesn't need painting for this.
    @MainActor var room: Room {
        if let known = Self.rooms[self] { return known }
        guard let icon = image(.black) else { return Room() }
        // A badge in the corner of a symbol sticks out of it, and iOS leaves it out of its room. From top to bottom SwiftUI counts what is
        // drawn, no more: UIKit would give them all the height of a line of text.
        let rim = icon.alignmentRectInsets
        let room = Room(figure: CGSize(width: icon.size.width - rim.left - rim.right, height: icon.size.height),
                        line: icon.size.height - (icon.baselineOffsetFromBottom ?? 0))
        Self.rooms[self] = room
        return room
    }

    @MainActor private static var drawn: [SymbolSketch: Drawing] = [:]

    @MainActor var drawing: Drawing? {
        if let known = Self.drawn[self] { return known }
        let drawing = draw()
        Self.drawn[self] = drawing
        return drawing
    }

    @MainActor private func draw() -> Drawing? {
        if part != .whole { return people() }
        guard let icon = image(UIColor(cgColor: ink.cgColor)) else { return nil }
        let under = shadow ? image(UIColor.black.withAlphaComponent(0.2)) : nil
        let figure = room.figure, rim = icon.alignmentRectInsets
        let margin = max(rim.left, rim.right, 0).rounded(.up) + 2
        func whole(_ length: CGFloat) -> CGFloat { (length * scale).rounded(.up) / scale }
        let canvas = CGSize(width: whole(figure.width) + 2 * margin, height: whole(figure.height) + 2 * margin)
        let corner = CGPoint(x: whole(margin - rim.left), y: margin)
        let format = UIGraphicsImageRendererFormat()
        format.scale = scale
        format.opaque = false
        format.preferredRange = .standard
        let picture = UIGraphicsImageRenderer(size: canvas, format: format).image { _ in
            under?.draw(at: CGPoint(x: corner.x, y: corner.y + 1))
            icon.draw(at: corner)
        }
        return picture.cgImage.map { Drawing(picture: $0, canvas: canvas, figure: figure) }
    }

    /// Only some of the people of a group (see `IconPart`). SwiftUI paints them: drawn by hand, UIKit gives all of them the colour of the app.
    @MainActor private func people() -> Drawing? {
        let margin: CGFloat = 2
        let group = Image(systemName: symbol).font(.system(size: size, weight: weight == .semibold ? .semibold : .bold))
        let picture = ImageRenderer(content: group.iconInk(Color(ink))
            .background { if shadow { group.iconInk(Color.black.opacity(0.2)).offset(y: 1) } }
            .environment(\.iconPart, part)
            .padding(margin))
        picture.scale = scale
        return picture.cgImage.map {
            Drawing(picture: $0, canvas: CGSize(width: CGFloat($0.width) / scale, height: CGFloat($0.height) / scale), figure: room.figure)
        }
    }

    /// The symbol in one colour.
    private func image(_ ink: UIColor) -> UIImage? {
        UIImage(systemName: symbol, withConfiguration: UIImage.SymbolConfiguration(pointSize: size, weight: weight))?
            .withTintColor(ink, renderingMode: .alwaysOriginal)
    }
}
