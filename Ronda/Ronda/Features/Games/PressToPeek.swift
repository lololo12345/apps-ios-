import SwiftUI

/// Hold to look: `content` gets `true` while a finger is on it. The press lives in this small view, so a finger
/// resting on the card (it always moves a little) only redraws the card, never the whole game around it.
/// A gesture state resets by itself when the touch ends or is cancelled, so nothing can stay uncovered by accident.
struct PressToPeek<Content: View>: View {
    /// UI tests keep the card uncovered so the screenshots have something to show.
    var alwaysShown = false
    /// Called once each time a finger comes down.
    var onPress: () -> Void = {}
    @ViewBuilder let content: (Bool) -> Content

    @GestureState private var pressing = false

    var body: some View {
        content(pressing || alwaysShown)
            .contentShape(Rectangle())
            .animation(.snappy(duration: 0.18), value: pressing)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .updating($pressing) { _, state, _ in
                        if !state { state = true }
                    }
            )
            .onChange(of: pressing) { _, isPressing in
                if isPressing { onPress() }
            }
    }
}
