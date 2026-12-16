import SwiftUI

/// The space where a lens track measures its options and follows the finger.
private let lensTrackSpace = "lensTrack"

/// A row of options under one glass lens that moves like the iOS 26 switches. Tap an option and the lens glides to
/// it. Press and slide, and the lens lifts, follows the finger (with a little resistance past the ends) and settles
/// on the nearest option when you let go. Up-and-down drags are left to the scroll view around it.
///
/// It only handles the geometry and the touches: each control paints its own options and lens.
struct LensTrack<Value: Hashable, Segment: View, Lens: View>: View {
    private let options: [Value]
    private let selection: Value
    private let spacing: CGFloat
    private let select: @MainActor (Value) -> Void
    private let label: (Value) -> String
    private let identifier: (Value) -> String
    private let segment: (Value, Bool) -> Segment
    private let lens: (Value, Bool) -> Lens

    /// Where each option is, measured in the track.
    @State private var frames: [Int: CGRect] = [:]
    /// The finger on the track, while it's there.
    @GestureState private var touch: Touch? = nil
    @Environment(\.calmMotion) private var calmMotion
    @Environment(\.isEnabled) private var isEnabled

    /// - Parameters:
    ///   - select: called when the finger lets go on another option; the control stores it, with its animation.
    ///   - segment: an option; `highlighted` is the one under the lens (it follows the finger while sliding).
    ///   - lens: the glass under the highlighted option; `lifted` while it's pressed or dragged.
    init(options: [Value], selection: Value, spacing: CGFloat = 4,
         select: @escaping @MainActor (Value) -> Void,
         label: @escaping (Value) -> String,
         identifier: @escaping (Value) -> String,
         @ViewBuilder segment: @escaping (_ option: Value, _ highlighted: Bool) -> Segment,
         @ViewBuilder lens: @escaping (_ option: Value, _ lifted: Bool) -> Lens) {
        self.options = options
        self.selection = selection
        self.spacing = spacing
        self.select = select
        self.label = label
        self.identifier = identifier
        self.segment = segment
        self.lens = lens
    }

    private struct Touch: Equatable {
        var start: CGPoint
        var location: CGPoint
        /// Moved sideways: the lens follows the finger.
        var sliding = false
        /// Moved up or down: that's the scroll view's.
        var scrolling = false
    }

    var body: some View {
        let chosen = options.firstIndex(of: selection) ?? 0
        let sliding = touch?.sliding == true
        let current = sliding ? nearest(to: touch?.location.x ?? 0) : chosen
        let lifted = isLifted(chosen: chosen)
        let settle: Animation = calmMotion ? .smooth(duration: 0.2) : .bouncy(duration: 0.4, extraBounce: 0.1)
        HStack(spacing: spacing) {
            ForEach(Array(options.enumerated()), id: \.offset) { index, option in
                segment(option, index == current)
                    .onGeometryChange(for: CGRect.self) { proxy in
                        proxy.frame(in: .named(lensTrackSpace))
                    } action: { frame in
                        frames[index] = frame
                    }
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(label(option))
                    .accessibilityAddTraits(option == selection ? [.isButton, .isSelected] : [.isButton])
                    .accessibilityIdentifier(identifier(option))
                    .accessibilityAction { choose(option) }
            }
        }
        .background(alignment: .topLeading) {
            if let rect = lensRect(chosen: chosen) {
                lens(options[current], lifted)
                    .frame(width: rect.width, height: rect.height)
                    // Pressed, the glass swells a little, as if it came off the track.
                    .scaleEffect(lifted && !calmMotion ? CGSize(width: 1.05, height: 1.14) : CGSize(width: 1, height: 1))
                    .offset(x: rect.minX, y: rect.minY)
                    .motion(.snappy(duration: 0.22), value: lifted)
                    // Close behind the finger while sliding; a little bounce when it settles.
                    .motion(sliding ? Animation.interactiveSpring(response: 0.2, dampingFraction: 0.86) : settle, value: rect)
                    .allowsHitTesting(false)
            }
        }
        .contentShape(.rect)
        // Simultaneous, so a drag that starts here can still scroll the screen.
        .simultaneousGesture(gesture, including: isEnabled ? .all : .subviews)
        .onChange(of: current) {
            if touch?.sliding == true { Haptics.select() }
        }
        // Outermost, so the options and the gesture both find it above them: the same origin for the frames and
        // the finger.
        .coordinateSpace(.named(lensTrackSpace))
    }

    private var gesture: some Gesture {
        DragGesture(minimumDistance: 0, coordinateSpace: .named(lensTrackSpace))
            .updating($touch) { value, state, _ in
                var touch = state ?? Touch(start: value.startLocation, location: value.location)
                touch.location = value.location
                if !touch.sliding, !touch.scrolling {
                    let dx = abs(value.translation.width)
                    let dy = abs(value.translation.height)
                    if max(dx, dy) > 8 {
                        if dx > dy { touch.sliding = true } else { touch.scrolling = true }
                    }
                }
                state = touch
            }
            .onEnded { value in
                let dx = abs(value.translation.width)
                let dy = abs(value.translation.height)
                if max(dx, dy) <= 8 {
                    choose(options[nearest(to: value.startLocation.x)])
                } else if dx > dy {
                    // Each option already ticked under the finger.
                    choose(options[nearest(to: value.location.x)], haptic: false)
                }
            }
    }

    private func choose(_ option: Value, haptic: Bool = true) {
        guard option != selection else { return }
        if haptic { Haptics.select() }
        select(option)
    }

    private func isLifted(chosen: Int) -> Bool {
        guard let touch, !touch.scrolling else { return false }
        return touch.sliding || frames[chosen]?.contains(touch.start) == true
    }

    /// Under the chosen option, or under the finger while sliding (the size of the option it's over).
    private func lensRect(chosen: Int) -> CGRect? {
        guard let touch, touch.sliding else { return frames[chosen] }
        guard let target = frames[nearest(to: touch.location.x)], let first = frames[0],
              let last = frames[options.count - 1] else { return frames[chosen] }
        let x = Self.rubberBand(touch.location.x, from: first.midX, to: last.midX)
        return CGRect(x: x - target.width / 2, y: target.minY, width: target.width, height: target.height)
    }

    private func nearest(to x: CGFloat) -> Int {
        var best = 0
        var distance = CGFloat.infinity
        for (index, frame) in frames where index < options.count && abs(frame.midX - x) < distance {
            best = index
            distance = abs(frame.midX - x)
        }
        return best
    }

    /// Past the first or last option the lens keeps following, ever more slowly, never more than 14 pt.
    private static func rubberBand(_ x: CGFloat, from lower: CGFloat, to upper: CGFloat) -> CGFloat {
        func eased(_ distance: CGFloat) -> CGFloat {
            let limit: CGFloat = 14
            return limit * distance * 0.5 / (limit + distance * 0.5)
        }
        if x < lower { return lower - eased(lower - x) }
        if x > upper { return upper + eased(x - upper) }
        return x
    }
}

/// The lens of the tile pickers (Apariencia, Icono de la app): tinted glass with a neon rim.
struct TileLens: View {
    var lifted = false

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
        shape
            .fill(LinearGradient(colors: [Neon.magenta.opacity(lifted ? 0.1 : 0.16), Neon.violet.opacity(0.08)],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .glassEffect(.regular.tint(Neon.violet.opacity(lifted ? 0.14 : 0.22)), in: shape)
            .overlay {
                shape.strokeBorder(LinearGradient(colors: [Neon.magenta.opacity(0.7), .white.opacity(lifted ? 0.5 : 0.2), Neon.cyan.opacity(0.5)],
                                                  startPoint: .topLeading, endPoint: .bottomTrailing),
                                   lineWidth: lifted ? 1.5 : 1)
            }
    }
}
