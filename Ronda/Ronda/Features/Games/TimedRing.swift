import SwiftUI
import UIKit

/// A ring that moves by itself from `start` to `end`: the system is told once where it starts and where it ends, and goes the whole way on
/// its own while the app rests. Moved by SwiftUI, the app had to paint the ring again on every frame, for as long as the clock ran.
/// `draining` rings empty like a countdown; the others fill up. Give it a new `.id` for each round, so it starts from the time actually
/// left. Real time: Ajustes → Animaciones never speeds it up.
struct TimedRing: UIViewRepresentable {
    let start: Date
    let end: Date
    var draining = true
    let lineWidth: CGFloat
    /// Round the ring from its top, or just one for the whole of it. When they change, the new ones melt in.
    let colors: [Color]
    @Environment(\.scenePhase) private var scenePhase

    func makeUIView(context: Context) -> TimedRingView {
        TimedRingView(start: start, end: end, draining: draining, lineWidth: lineWidth, manyColors: colors.count > 1)
    }

    func updateUIView(_ ring: TimedRingView, context: Context) {
        ring.wear(colors.map { $0.resolve(in: context.environment).cgColor })
        ring.isAwake = scenePhase == .active
    }
}

final class TimedRingView: UIView {
    private let start: Date
    private let end: Date
    private let draining: Bool
    /// The ring itself, or the shape of what shows of `paint`.
    private let line = CAShapeLayer()
    /// Several colours, all the way round.
    private let paint: CAGradientLayer?
    private var worn: [CGColor] = []
    /// The system forgets what was moving while the app was away: back on the screen, the ring goes on from the time left.
    var isAwake = false {
        didSet { if isAwake && !oldValue { run() } }
    }

    init(start: Date, end: Date, draining: Bool, lineWidth: CGFloat, manyColors: Bool) {
        self.start = start
        self.end = end
        self.draining = draining
        paint = manyColors ? CAGradientLayer() : nil
        super.init(frame: .zero)
        isUserInteractionEnabled = false
        line.fillColor = nil
        line.lineWidth = lineWidth
        line.lineCap = .round
        if let paint {
            paint.type = .conic
            paint.startPoint = CGPoint(x: 0.5, y: 0.5)
            paint.endPoint = CGPoint(x: 0.5, y: 0)
            line.strokeColor = UIColor.black.cgColor
            paint.mask = line
            layer.addSublayer(paint)
        } else {
            layer.addSublayer(line)
        }
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    /// How much of the ring there is at a given moment, from 0 to 1.
    static func share(at date: Date, start: Date, end: Date, draining: Bool) -> Double {
        let span = end.timeIntervalSince(start)
        let gone = span > 0 ? min(1, max(0, date.timeIntervalSince(start) / span)) : 1
        return draining ? 1 - gone : gone
    }

    func wear(_ colors: [CGColor]) {
        guard colors != worn, let first = colors.first else { return }
        let before = worn
        worn = colors
        still {
            if let paint { paint.colors = colors } else { line.strokeColor = first }
        }
        guard !before.isEmpty, !LaunchOptions.holdsStill else { return }
        let melt = CABasicAnimation(keyPath: paint == nil ? "strokeColor" : "colors")
        melt.fromValue = paint == nil ? before[0] : before
        melt.duration = 0.3
        (paint ?? line).add(melt, forKey: "melt")
    }

    override func didMoveToWindow() {
        super.didMoveToWindow()
        run()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // The line runs along the edge: half of it lies outside.
        let reach = line.lineWidth / 2
        let whole = bounds.insetBy(dx: -reach, dy: -reach)
        still {
            paint?.frame = whole
            line.frame = paint?.bounds ?? whole
            line.contentsScale = traitCollection.displayScale
            line.path = UIBezierPath(arcCenter: CGPoint(x: whole.width / 2, y: whole.height / 2), radius: min(bounds.width, bounds.height) / 2,
                                     startAngle: -.pi / 2, endAngle: .pi * 1.5, clockwise: true).cgPath
        }
    }

    private func run() {
        guard window != nil else { return }
        let now = Date.now
        let from = Self.share(at: now, start: start, end: end, draining: draining)
        // In the screenshots of the tests it stands still: they wait for whatever moves by itself to be over.
        let to = LaunchOptions.holdsStill ? from : Self.share(at: end, start: start, end: end, draining: draining)
        still { line.strokeEnd = to }
        let left = end.timeIntervalSince(now)
        guard from != to, left > 0 else { return }
        let way = CABasicAnimation(keyPath: "strokeEnd")
        way.fromValue = from
        way.toValue = to
        way.duration = left
        way.timingFunction = CAMediaTimingFunction(name: .linear)
        // A quick one, at the full rate of the screen. A slow one does not even move a pixel on each frame.
        if left < 10 { way.preferredFrameRateRange = CAFrameRateRange(minimum: 80, maximum: 120, preferred: 120) }
        // It is still there when the app comes back, until it is set right.
        way.isRemovedOnCompletion = false
        line.add(way, forKey: "way")
    }

    /// Changes something at once: these layers would melt it in by themselves.
    private func still(_ change: () -> Void) {
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        change()
        CATransaction.commit()
    }
}

/// The whole seconds left on a round's clock (Mímica, En la frente). Only the clock reads it: the number changing
/// once per second redraws the clock alone, never the game screen around it.
@MainActor
@Observable
final class SecondsLeft: SaidTwice {
    var value = 60 { didSet { said(\.value) } }
}
