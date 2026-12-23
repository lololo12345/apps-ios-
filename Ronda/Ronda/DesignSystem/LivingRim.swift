import SwiftUI
import UIKit

/// A band of neon light that slowly runs round the edge of a card. It goes round twice for each card and fades away: while the table talks
/// the phone has nothing left to draw, so it stays cool and quick all night.
///
/// The system is told once and moves it on its own, like the ring of a clock (`TimedRing`). Moved by SwiftUI, the app had to put the screen
/// together again on every frame, for twenty seconds after each card.
struct LivingRim: View {
    let colors: [Color]
    @MovesByItself private var moving

    var body: some View {
        TurningLight(colors: colors, moves: moving)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

private struct TurningLight: UIViewRepresentable {
    let colors: [Color]
    let moves: Bool
    @Environment(\.scenePhase) private var scenePhase

    func makeUIView(context: Context) -> TurningLightView { TurningLightView(lineWidth: 2) }

    func updateUIView(_ rim: TurningLightView, context: Context) {
        rim.wear(colors.map { $0.resolve(in: context.environment).cgColor })
        rim.turns = moves
        rim.isAway = scenePhase == .background
    }
}

final class TurningLightView: UIView {
    /// How long it takes to go round, how many times it does, and how long it takes to fade away, in seconds.
    static let lap = 10.0, laps = 2.0, fade = 1.2
    /// Where the light is at rest: over the top of the card, a little to the right.
    private static let start = Double.pi / 6

    /// The light goes round behind the shape of the edge, and only what lies under it shows.
    private let light = CAGradientLayer()
    private let edge = CAShapeLayer()
    private var worn: [CGColor] = []
    /// It goes round, or stays where it is.
    var turns = false {
        didSet { if turns != oldValue { run() } }
    }
    /// The system forgets what was moving while the app was away: back on the screen, the light sets off again. Behind the Control Centre or
    /// a call the card is still in sight, and its light goes on as if nothing had happened.
    var isAway = false {
        didSet { if oldValue && !isAway { run() } }
    }

    init(lineWidth: CGFloat) {
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        light.type = .conic
        light.startPoint = CGPoint(x: 0.5, y: 0.5)
        light.endPoint = CGPoint(x: 1, y: 0.5)
        light.setAffineTransform(CGAffineTransform(rotationAngle: Self.start))
        edge.fillColor = nil
        edge.strokeColor = UIColor.black.cgColor
        edge.lineWidth = lineWidth
        layer.addSublayer(light)
        layer.mask = edge
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// The colours of the game at both ends of the light and white in the middle; the rest of the way round there is nothing.
    func wear(_ colors: [CGColor]) {
        guard colors != worn, let first = colors.first, let last = colors.last else { return }
        worn = colors
        still {
            light.colors = [first.fading(0), first.fading(0), first.fading(0.7), UIColor.white.cgColor.fading(0.55),
                            last.fading(0.7), last.fading(0), last.fading(0)]
        }
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        run()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // As big as it takes for its corners never to show, whichever way it is turned.
        let side = (bounds.width * bounds.width + bounds.height * bounds.height).squareRoot()
        still {
            light.bounds = CGRect(x: 0, y: 0, width: side, height: side)
            light.position = CGPoint(x: bounds.midX, y: bounds.midY)
            edge.frame = bounds
            edge.contentsScale = traitCollection.displayScale
            // The line runs inside the edge of the card.
            edge.path = RoundedRectangle(cornerRadius: Metrics.radius, style: .continuous).inset(by: edge.lineWidth / 2).path(in: bounds).cgPath
        }
    }

    private func run() {
        light.removeAllAnimations()
        guard turns, window != nil, !LaunchOptions.holdsStill else { return still { light.opacity = 1 } }
        let turn = CABasicAnimation(keyPath: "transform.rotation.z")
        turn.fromValue = Self.start
        turn.toValue = Self.start + 2 * Double.pi
        turn.duration = Self.lap
        // Once it can't be seen any more, it stops turning.
        turn.repeatDuration = Self.lap * Self.laps + Self.fade
        turn.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        light.add(turn, forKey: "turn")
        still { light.opacity = 0 }
        let leaving = CABasicAnimation(keyPath: "opacity")
        leaving.fromValue = 1
        leaving.toValue = 0
        leaving.beginTime = light.convertTime(CACurrentMediaTime(), from: nil) + Self.lap * Self.laps
        leaving.duration = Self.fade
        leaving.timingFunction = CAMediaTimingFunction(name: .easeOut)
        // It shines until it is time to leave.
        leaving.fillMode = .backwards
        light.add(leaving, forKey: "leaving")
    }

    /// Changes something at once: these layers would melt it in by themselves.
    private func still(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }

    /// What it is doing now, for the tests.
    var isMoving: Bool { light.animationKeys()?.isEmpty == false }
    var glow: Float { light.opacity }
}

private extension CGColor {
    /// The same colour, more or less see-through. Down to nothing it is still this colour: from plain «clear», which is black, a light would
    /// have a dark fringe.
    func fading(_ share: CGFloat) -> CGColor { copy(alpha: alpha * share) ?? self }
}
