import Testing
import UIKit
@testable import Ronda

/// A busy iPhone hears late of what a finger does, and several things at once: whatever it was too busy for has to count all the same.
///
/// Nothing here asks a recogniser for its state: with no view to belong to, it is iOS that decides what it says.
@MainActor
@Suite("Dedos")
struct FingerTests {
    /// A finger said to be wherever the test wants.
    private final class PretendFinger: UITouch {
        var place = CGPoint.zero
        override func location(in view: UIView?) -> CGPoint { place }
    }

    private let here = CGPoint(x: 280, y: 400)

    /// The landing and the lifting of a slide on a picker, and nothing in between: it chooses where it lifts, and not where it landed.
    @Test func aSlideHeardOfAllAtOnceCountsWhereItLifts() {
        func tapped(liftingAt place: CGPoint) -> CGPoint {
            let tap = SteadyTap(), finger = PretendFinger(), event = UIEvent()
            finger.place = here
            tap.touchesBegan([finger], with: event)
            finger.place = place
            tap.touchesEnded([finger], with: event)
            return tap.location(in: nil)
        }
        #expect(tapped(liftingAt: here) == here)
        #expect(tapped(liftingAt: CGPoint(x: 284, y: 405)) == CGPoint(x: 284, y: 405))
        #expect(tapped(liftingAt: CGPoint(x: 90, y: 408)) == CGPoint(x: 90, y: 408))
        // Up or down, it was the list that it meant to move: it chooses nothing.
        #expect(tapped(liftingAt: CGPoint(x: 290, y: 520)) == here)
    }

    /// A tile goes to where the finger that carried it was lifted, and not only to where it was last heard of.
    @Test func theLastStretchOfACarriedTileCounts() async {
        let hold = SteadyHold(), finger = PretendFinger(), event = UIEvent()
        var isUp = false, places: [CGPoint] = []
        hold.canStart = { true }
        hold.started = { isUp = true }
        hold.moved = { [unowned hold] in places.append(hold.location(in: nil)) }
        finger.place = here
        hold.touchesBegan([finger], with: event)
        for _ in 0..<500 where !isUp { try? await Task.sleep(for: .milliseconds(10)) }
        #expect(isUp)
        let on = CGPoint(x: 260, y: 380), end = CGPoint(x: 100, y: 220)
        finger.place = on
        hold.touchesMoved([finger], with: event)
        finger.place = end
        hold.touchesEnded([finger], with: event)
        #expect(places == [on, end])
    }
}
