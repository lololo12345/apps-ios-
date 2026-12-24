import SwiftUI
import UIKit
// What a recogniser of one's own needs: its touches, and a state it can write.
#if canImport(UIKit.UIGestureRecognizerSubclass)
import UIKit.UIGestureRecognizerSubclass
#endif

/// How many fingers there are on the screen and, when there are none, how long it has been. Whatever can wait keeps out of their way (`Rehearsal`,
/// `TileSupply`): a phone that is busy, if only for an instant, feels a finger late.
@MainActor
final class Fingers {
    private(set) var down = 0
    private var lifted = ContinuousClock.now
    /// Who wants to hear of the taps on the window, whatever they fall on: where, and when the finger landed.
    var tapped: [PartyMode: (CGPoint, ContinuousClock.Instant) -> Void] = [:]

    func changed(to count: Int) {
        if count < down { lifted = .now }
        down = count
    }

    func areAway(for time: Duration) -> Bool { down == 0 && ContinuousClock.now - lifted > time }
}

/// Unseen. As long as it is on the screen, it tells `fingers` of everything that touches it, wherever that is.
struct FingerWatch: UIViewRepresentable {
    let fingers: Fingers

    func makeUIView(context: Context) -> Post {
        let post = Post(frame: .zero)
        post.isUserInteractionEnabled = false
        post.listener.heard = { [fingers] in fingers.changed(to: $0) }
        post.listener.tapped = { [fingers] place, landing in fingers.tapped.values.forEach { $0(place, landing) } }
        return post
    }

    func updateUIView(_ post: Post, context: Context) {}

    final class Post: UIView {
        fileprivate let listener = Listener()

        override func didMoveToWindow() {
            super.didMoveToWindow()
            listener.view?.removeGestureRecognizer(listener)
            // Nobody will tell it about those that were on the window it leaves.
            listener.heard(0)
            // Whatever is under the finger hears of everything all the same, and no later.
            listener.cancelsTouchesInView = false
            listener.delaysTouchesEnded = false
            window?.addGestureRecognizer(listener)
        }
    }

    /// Listens and nothing else: it never takes a finger for itself, and nobody can take one from it.
    fileprivate final class Listener: UIGestureRecognizer {
        var heard: (Int) -> Void = { _ in }
        var tapped: (CGPoint, ContinuousClock.Instant) -> Void = { _, _ in }
        /// Of the only finger there is.
        private var landing: (place: CGPoint, time: ContinuousClock.Instant)?

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
            super.touchesBegan(touches, with: event)
            let place = touches.first?.location(in: nil)
            landing = event.allTouches?.count == 1 ? place.map { ($0, .now) } : nil
            count(event)
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
            super.touchesEnded(touches, with: event)
            if let landing, let place = touches.first?.location(in: nil), hypot(place.x - landing.place.x, place.y - landing.place.y) < 10 {
                tapped(landing.place, landing.time)
            }
            landing = nil
            count(event)
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
            super.touchesCancelled(touches, with: event)
            landing = nil
            count(event)
        }

        /// Those that are still there, counted afresh each time: missing one that goes would leave it down for ever.
        private func count(_ event: UIEvent) {
            let down = (event.allTouches ?? []).count { $0.phase != .ended && $0.phase != .cancelled }
            heard(down)
            // Not what it was waiting for: ready for the next one.
            if down == 0 { state = .failed }
        }

        override func canPrevent(_ preventedGestureRecognizer: UIGestureRecognizer) -> Bool { false }
        override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }
    }
}
