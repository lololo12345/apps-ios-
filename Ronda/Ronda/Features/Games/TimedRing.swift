import SwiftUI

/// A ring that moves by itself from `start` to `end`: one linear animation, so the screen around it is not
/// recalculated 120 times per second (a `TimelineView` re-runs everything inside it on every frame).
/// `draining` rings empty like a countdown; the others fill up. Give it a new `.id` for each round, so it starts
/// from the time actually left.
struct TimedRing<Style: ShapeStyle>: View {
    let start: Date
    let end: Date
    var draining = true
    let lineWidth: CGFloat
    let style: Style

    /// 0 at `start`, 1 at `end`.
    @State private var progress: Double

    init(start: Date, end: Date, draining: Bool = true, lineWidth: CGFloat, style: Style) {
        self.start = start
        self.end = end
        self.draining = draining
        self.lineWidth = lineWidth
        self.style = style
        _progress = State(initialValue: Self.progress(at: .now, start: start, end: end))
    }

    var body: some View {
        Circle()
            .trim(from: 0, to: draining ? 1 - progress : progress)
            .stroke(style, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            .rotationEffect(.degrees(-90))
            .onAppear {
                let left = end.timeIntervalSinceNow
                guard left > 0 else {
                    progress = 1
                    return
                }
                // Real time: Ajustes → Animaciones never speeds the countdown up.
                withTimedAnimation(.linear(duration: left)) { progress = 1 }
            }
    }

    private static func progress(at date: Date, start: Date, end: Date) -> Double {
        let span = end.timeIntervalSince(start)
        guard span > 0 else { return 1 }
        return min(1, max(0, date.timeIntervalSince(start) / span))
    }
}

/// The whole seconds left on a round's clock (Mímica, En la frente). Only the clock reads it: the number changing
/// once per second redraws the clock alone, never the game screen around it.
@MainActor
@Observable
final class SecondsLeft {
    var value = 60
}
