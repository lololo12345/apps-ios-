import SwiftUI
import UIKit

/// A view that keeps its fingers to itself: when they slide or spread, no gesture of the screen around it may take them away
/// (the pinch that closes a game, for one).
class GreedyTouchView: UIView {
    override func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool { false }
}

/// A surface that reports every finger on it (SwiftUI gestures only follow one), for «El Dedo».
struct MultiTouchSurface: UIViewRepresentable {
    /// Called on every change with the current fingers and where they are, in the surface's coordinates.
    var onChange: ([Int: CGPoint]) -> Void

    func makeUIView(context: Context) -> TouchView {
        let view = TouchView()
        view.isMultipleTouchEnabled = true
        view.backgroundColor = .clear
        view.onChange = onChange
        return view
    }

    func updateUIView(_ view: TouchView, context: Context) {
        view.onChange = onChange
    }

    final class TouchView: GreedyTouchView {
        var onChange: (([Int: CGPoint]) -> Void)?
        private var ids: [ObjectIdentifier: Int] = [:]
        private var points: [Int: CGPoint] = [:]
        private var nextID = 0

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            for touch in touches {
                nextID += 1
                ids[ObjectIdentifier(touch)] = nextID
                points[nextID] = touch.location(in: self)
            }
            onChange?(points)
        }

        override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
            for touch in touches {
                if let id = ids[ObjectIdentifier(touch)] { points[id] = touch.location(in: self) }
            }
            onChange?(points)
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) { lift(touches) }
        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) { lift(touches) }

        private func lift(_ touches: Set<UITouch>) {
            for touch in touches {
                if let id = ids.removeValue(forKey: ObjectIdentifier(touch)) { points[id] = nil }
            }
            onChange?(points)
        }
    }
}

/// Calls `onTouchDown` the moment each finger lands, for every finger at once (tap races in «Duelos»).
/// A SwiftUI tap fires when the finger lifts and follows a single touch.
struct TouchDownSurface: UIViewRepresentable {
    var onTouchDown: () -> Void

    func makeUIView(context: Context) -> TouchView {
        let view = TouchView()
        view.isMultipleTouchEnabled = true
        view.backgroundColor = .clear
        view.onTouchDown = onTouchDown
        return view
    }

    func updateUIView(_ view: TouchView, context: Context) {
        view.onTouchDown = onTouchDown
    }

    final class TouchView: GreedyTouchView {
        var onTouchDown: (() -> Void)?

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            for _ in touches { onTouchDown?() }
        }
    }
}
