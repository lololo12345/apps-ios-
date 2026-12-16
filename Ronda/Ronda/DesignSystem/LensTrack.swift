import SwiftUI
import UIKit

/// The space where a lens track measures its options and follows the finger.
private let lensTrackSpace = "lensTrack"

/// A row of options under one glass lens that moves like the iOS 26 switches. Tap an option and the lens glides to
/// it. Slide sideways, and the lens lifts, follows the finger (with a little resistance past the ends) and settles
/// on the nearest option when you let go. Up-and-down drags are left to the scroll view around it (`SidewaysPan`).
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
    /// Where the finger is while it slides the lens sideways; nil otherwise.
    @State private var slideX: CGFloat?
    @Environment(\.calmMotion) private var calmMotion
    @Environment(\.isEnabled) private var isEnabled

    /// - Parameters:
    ///   - select: called when the finger lets go on another option; the control stores it, with its animation.
    ///   - segment: an option; `highlighted` is the one under the lens (it follows the finger while sliding).
    ///   - lens: the glass under the highlighted option; `lifted` while it's dragged.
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

    var body: some View {
        let chosen = options.firstIndex(of: selection) ?? 0
        let sliding = slideX != nil
        let current = slideX.map { nearest(to: $0) } ?? chosen
        let lifted = sliding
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
                    // Dragged, the glass swells a little, as if it came off the track.
                    .scaleEffect(lifted && !calmMotion ? CGSize(width: 1.05, height: 1.14) : CGSize(width: 1, height: 1))
                    .offset(x: rect.minX, y: rect.minY)
                    .motion(.snappy(duration: 0.22), value: lifted)
                    // Close behind the finger while sliding; a little bounce when it settles.
                    .motion(sliding ? Animation.interactiveSpring(response: 0.2, dampingFraction: 0.86) : settle, value: rect)
                    .allowsHitTesting(false)
            }
        }
        .contentShape(.rect)
        // Taps and sideways drags only: neither keeps the screen from scrolling when a drag starts here.
        .onTapGesture { location in
            guard isEnabled else { return }
            choose(options[nearest(to: location.x)])
        }
        .gesture(SidewaysPan.Representable(enabled: isEnabled) { x in
            slideX = x
        } ended: { x in
            slideX = nil
            // Each option already ticked under the finger.
            if let x { choose(options[nearest(to: x)], haptic: false) }
        })
        .onChange(of: current) {
            if slideX != nil { Haptics.select() }
        }
        // Outermost, so the options and the gesture both find it above them: the same origin for the frames and
        // the finger.
        .coordinateSpace(.named(lensTrackSpace))
    }

    private func choose(_ option: Value, haptic: Bool = true) {
        guard option != selection else { return }
        if haptic { Haptics.select() }
        select(option)
    }

    /// Under the chosen option, or under the finger while sliding (the size of the option it's over).
    private func lensRect(chosen: Int) -> CGRect? {
        guard let slideX else { return frames[chosen] }
        guard let target = frames[nearest(to: slideX)], let first = frames[0],
              let last = frames[options.count - 1] else { return frames[chosen] }
        let x = Self.rubberBand(slideX, from: first.midX, to: last.midX)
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

/// The sideways drag of a lens track, in UIKit. It only starts when the finger moves more sideways than up or down,
/// and the scroll view around it waits for it to give up first: an up-and-down drag fails it at once and scrolls as
/// always. (A SwiftUI DragGesture there would keep the screen from scrolling whenever a drag started on a picker.)
private final class SidewaysPan: UIPanGestureRecognizer, UIGestureRecognizerDelegate {
    func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        let moved = translation(in: view)
        return abs(moved.x) > abs(moved.y)
    }

    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer,
                           shouldBeRequiredToFailBy otherGestureRecognizer: UIGestureRecognizer) -> Bool {
        // Only the scroll view's own pan: its other recognizers (delayed touches, zoom) carry on as always.
        otherGestureRecognizer is UIPanGestureRecognizer && otherGestureRecognizer.view is UIScrollView
    }

    struct Representable: UIGestureRecognizerRepresentable {
        let enabled: Bool
        /// The finger's x in the track, on every move.
        let moved: @MainActor (CGFloat) -> Void
        /// Where the finger let go, or nil if the drag was cancelled.
        let ended: @MainActor (CGFloat?) -> Void

        func makeUIGestureRecognizer(context: Context) -> SidewaysPan {
            let pan = SidewaysPan()
            pan.delegate = pan
            pan.isEnabled = enabled
            return pan
        }

        func updateUIGestureRecognizer(_ recognizer: SidewaysPan, context: Context) {
            recognizer.isEnabled = enabled
        }

        func handleUIGestureRecognizerAction(_ recognizer: SidewaysPan, context: Context) {
            let x = context.converter.localLocation.x
            switch recognizer.state {
            case .began, .changed: moved(x)
            case .ended: ended(x)
            default: ended(nil)
            }
        }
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
