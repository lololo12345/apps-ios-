import SwiftUI
import UIKit

/// The space where a lens track measures its options and follows the finger.
private let lensTrackSpace = "lensTrack"

/// A row of options under one glass lens that moves like the iOS 26 switches and tab bar. Tap an option and the
/// lens glides to it. Slide sideways, and the lens lifts off the track as a bubble of clear Liquid Glass, bigger than
/// the track, under an option that grows as if magnified; it follows the finger (with a little resistance past the
/// ends) and drops back, tinted, onto the nearest option when you let go. A tap lifts it too, while it travels.
/// Up-and-down drags are left to the scroll view around it (`SidewaysPan`). With `columns`, the options make a grid
/// and, once a sideways slide has started, the lens follows the finger up and down the rows too.
///
/// It only handles the geometry, the touches and the bubble: each control paints its own options and lens.
struct LensTrack<Value: Hashable, Segment: View, Lens: View>: View {
    private let options: [Value]
    private let selection: Value
    private let spacing: CGFloat
    /// Options per row; 0 for a single row.
    private let columns: Int
    private let bubbleShape: AnyShape
    private let liftScale: CGSize
    private let select: @MainActor (Value) -> Void
    private let label: (Value) -> String
    private let identifier: (Value) -> String
    private let segment: (Value, Bool, Bool) -> Segment
    private let lens: (Value, Bool) -> Lens

    /// Where each option is, measured in the track.
    @State private var frames: [Int: CGRect] = [:]
    /// The finger while it slides the lens. In an object of its own so that only the lens layers, which read the
    /// finger's position, redraw on every move (120 times a second): the options and the track only change when the
    /// finger crosses into another option.
    @State private var drag = LensDrag()
    @State private var glideTask: Task<Void, Never>?
    @Environment(\.calmMotion) private var calmMotion
    @Environment(\.isEnabled) private var isEnabled

    /// - Parameters:
    ///   - bubble: the outline of the clear glass the lens turns into while lifted.
    ///   - liftScale: how much bigger than its option the lifted bubble is (it can stand out of the track).
    ///   - select: called when the finger lets go on another option; the control stores it, with its animation.
    ///   - segment: an option; `highlighted` is the one under the lens (it follows the finger while sliding), and
    ///     `lifted` says the lens over it is the clear bubble rather than the tinted glass.
    ///   - lens: the glass under the highlighted option; `lifted` while it's dragged or travelling.
    init(options: [Value], selection: Value, spacing: CGFloat = 4, columns: Int = 0,
         bubble: AnyShape = AnyShape(Capsule()), liftScale: CGSize = CGSize(width: 1.1, height: 1.35),
         select: @escaping @MainActor (Value) -> Void,
         label: @escaping (Value) -> String,
         identifier: @escaping (Value) -> String,
         @ViewBuilder segment: @escaping (_ option: Value, _ highlighted: Bool, _ lifted: Bool) -> Segment,
         @ViewBuilder lens: @escaping (_ option: Value, _ lifted: Bool) -> Lens) {
        self.options = options
        self.selection = selection
        self.spacing = spacing
        self.columns = columns
        self.bubbleShape = bubble
        self.liftScale = liftScale
        self.select = select
        self.label = label
        self.identifier = identifier
        self.segment = segment
        self.lens = lens
    }

    var body: some View {
        let chosen = options.firstIndex(of: selection) ?? 0
        let current = drag.index ?? chosen
        // With calm motion the lens only slides, tinted: no bubble.
        let lifted = (drag.index != nil || drag.gliding) && !calmMotion || LaunchOptions.liftsLenses
        let place = LensPlacement(drag: drag, frames: frames, chosen: chosen, count: options.count, calm: calmMotion)
        Group {
            if columns > 0 {
                // A grid of rows; the last one is padded with empty cells so every cell keeps the same width.
                VStack(spacing: spacing) {
                    ForEach(0..<(options.count + columns - 1) / columns, id: \.self) { row in
                        HStack(spacing: spacing) {
                            ForEach(row * columns..<(row + 1) * columns, id: \.self) { index in
                                if index < options.count {
                                    cell(index, current: current, lifted: lifted)
                                } else {
                                    Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                                }
                            }
                        }
                    }
                }
            } else {
                HStack(spacing: spacing) {
                    ForEach(options.indices, id: \.self) { index in
                        cell(index, current: current, lifted: lifted)
                    }
                }
            }
        }
        // The bubble, right under the options: clear glass, bigger than the track. The options stay on top of it,
        // sharp (glass laid over them would blur them away under the finger), and magnify themselves when lifted.
        .background(alignment: .topLeading) {
            LensLayer(place: place, lifted: lifted, grow: liftScale, resizes: true) {
                if lifted {
                    LensBubble(shape: bubbleShape)
                        .transition(.scale(scale: 0.7).combined(with: .opacity))
                }
            }
        }
        // The tinted lens, under the bubble. Lifted, it swells with the bubble and almost clears.
        .background(alignment: .topLeading) {
            LensLayer(place: place, lifted: lifted, grow: liftScale, resizes: false) {
                lens(options[current], lifted)
            }
        }
        .contentShape(.rect)
        // Taps and sideways drags only: neither keeps the screen from scrolling when a drag starts here.
        .onTapGesture { location in
            guard isEnabled else { return }
            choose(options[LensPlacement.nearest(to: location, in: frames, count: options.count)], glide: true)
        }
        .gesture(SidewaysPan.Representable(enabled: isEnabled) { point in
            slide(to: point, chosen: chosen)
        } ended: { point in
            drag.point = nil
            drag.index = nil
            // Each option already ticked under the finger.
            if let point { choose(options[LensPlacement.nearest(to: point, in: frames, count: options.count)], haptic: false) }
        })
        .onDisappear { glideTask?.cancel() }
        // Outermost, so the options and the gesture both find it above them: the same origin for the frames and
        // the finger.
        .coordinateSpace(.named(lensTrackSpace))
    }

    /// One option, measured where it sits in the track.
    private func cell(_ index: Int, current: Int, lifted: Bool) -> some View {
        let option = options[index]
        return segment(option, index == current, lifted)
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

    /// The finger moved: the lens layers follow it; the options only hear about it when it crosses into another one.
    private func slide(to point: CGPoint, chosen: Int) {
        if drag.index == nil, drag.gliding {
            glideTask?.cancel()
            drag.gliding = false
        }
        drag.point = point
        let near = LensPlacement.nearest(to: point, in: frames, count: options.count)
        if near != drag.index {
            if near != (drag.index ?? chosen) { Haptics.select() }
            drag.index = near
        }
    }

    private func choose(_ option: Value, haptic: Bool = true, glide: Bool = false) {
        guard option != selection else { return }
        if haptic { Haptics.select() }
        // A tapped option: the lens lifts as a bubble for the trip and drops in when it arrives. (Never in UI tests:
        // a screenshot must not catch it in the air.)
        if glide && !calmMotion && !LaunchOptions.isUITesting {
            drag.gliding = true
            glideTask?.cancel()
            glideTask = Task { [drag] in
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                drag.gliding = false
            }
        }
        select(option)
    }
}

/// The finger on a lens track while it slides.
@MainActor
@Observable
private final class LensDrag {
    /// Where the finger is, in the track; nil when it isn't sliding. Read only by the lens layers.
    var point: CGPoint?
    /// The option under the finger while sliding; nil otherwise. Changes only when the finger crosses an option.
    var index: Int?
    /// The lens is on its way to a tapped option, lifted.
    var gliding = false
}

/// Where the lens goes: under the chosen option, or under the finger while it slides.
@MainActor
private struct LensPlacement {
    let drag: LensDrag
    let frames: [Int: CGRect]
    let chosen: Int
    let count: Int
    let calm: Bool

    /// Read from inside a lens layer's body, so the finger's moves redraw that layer alone.
    func rect() -> CGRect? {
        guard let point = drag.point else { return frames[chosen] }
        guard let target = frames[Self.nearest(to: point, in: frames, count: count)] else { return frames[chosen] }
        // The centre follows the finger between the outermost options (a little past them, with resistance). In a
        // single row it stays on the row's line.
        var minX = CGFloat.infinity, maxX = -CGFloat.infinity, minY = CGFloat.infinity, maxY = -CGFloat.infinity
        for (index, frame) in frames where index < count {
            minX = min(minX, frame.midX); maxX = max(maxX, frame.midX)
            minY = min(minY, frame.midY); maxY = max(maxY, frame.midY)
        }
        let x = Self.rubberBand(point.x, from: minX, to: maxX)
        let y = maxY - minY > 1 ? Self.rubberBand(point.y, from: minY, to: maxY) : target.midY
        return CGRect(x: x - target.width / 2, y: y - target.height / 2, width: target.width, height: target.height)
    }

    /// Glued to the finger while sliding (a hint of smoothing, no lag you can feel); a springy landing otherwise.
    var animation: Animation {
        if drag.point != nil { return .interactiveSpring(response: 0.16, dampingFraction: 0.86) }
        return calm ? .smooth(duration: 0.2) : .bouncy(duration: 0.42, extraBounce: 0.12)
    }

    /// The option closest to a point (in a single row, the one closest sideways).
    static func nearest(to point: CGPoint, in frames: [Int: CGRect], count: Int) -> Int {
        var best = 0
        var distance = CGFloat.infinity
        for (index, frame) in frames where index < count {
            let d = hypot(frame.midX - point.x, frame.midY - point.y)
            if d < distance {
                best = index
                distance = d
            }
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

/// One layer of the lens (the tinted glass under the options, or the bubble over them), placed by `LensPlacement`.
/// Moving it is an offset, a transform: nothing around it is laid out again while the finger slides.
private struct LensLayer<Content: View>: View {
    let place: LensPlacement
    let lifted: Bool
    let grow: CGSize
    /// The bubble grows by its frame, so a capsule stays a true capsule (a stretched one would have oval ends);
    /// the tinted lens under it by a cheaper scale.
    let resizes: Bool
    @ViewBuilder let content: Content

    var body: some View {
        if let rect = place.rect() {
            let width = resizes ? rect.width * grow.width : rect.width
            let height = resizes ? rect.height * grow.height : rect.height
            let scale = !resizes && lifted ? grow : CGSize(width: 1, height: 1)
            ZStack { content }
                .frame(width: width, height: height)
                .scaleEffect(scale)
                .offset(x: rect.midX - width / 2, y: rect.midY - height / 2)
                // When the lens moves and lands at once, the springy landing wins, so the drop back into the track
                // wobbles like a drop of liquid.
                .motion(place.animation, value: rect)
                .motion(.snappy(duration: 0.24), value: lifted)
                .allowsHitTesting(false)
        }
    }
}

/// The lifted lens: a bubble of clear Liquid Glass with a bright rim, like the iOS 26 switches when they're dragged.
/// It bends the track behind it; the option it carries sits on top.
private struct LensBubble: View {
    let shape: AnyShape

    var body: some View {
        Color.clear
            .glassEffect(.clear, in: shape)
            // Light caught on the top edge and, fainter, on the bottom one.
            .overlay {
                shape.stroke(LinearGradient(colors: [.white.opacity(0.95), .white.opacity(0.12), .white.opacity(0.5)],
                                            startPoint: .top, endPoint: .bottom), lineWidth: 1.3)
            }
            .overlay {
                shape.fill(LinearGradient(colors: [.white.opacity(0.2), .clear], startPoint: .top, endPoint: .center))
            }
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
        /// The finger in the track, on every move.
        let moved: @MainActor (CGPoint) -> Void
        /// Where the finger let go, or nil if the drag was cancelled.
        let ended: @MainActor (CGPoint?) -> Void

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
            let point = context.converter.localLocation
            switch recognizer.state {
            case .began, .changed: moved(point)
            case .ended: ended(point)
            default: ended(nil)
            }
        }
    }
}

/// The lens of the tile pickers (Apariencia, Icono de la app): tinted glass with a neon rim. Lifted, the bubble of
/// clear glass goes over it and it keeps only a hint of colour.
struct TileLens: View {
    var lifted = false

    /// The outline of the lens, and of the bubble it turns into when lifted.
    static let shape = RoundedRectangle(cornerRadius: 20, style: .continuous)
    /// Tiles are big: lifted, they only grow a little.
    static let liftScale = CGSize(width: 1.05, height: 1.07)

    var body: some View {
        let shape = Self.shape
        shape
            .fill(LinearGradient(colors: [Neon.magenta.opacity(lifted ? 0.06 : 0.16), Neon.violet.opacity(lifted ? 0.03 : 0.08)],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .glassEffect(.regular.tint(Neon.violet.opacity(lifted ? 0.06 : 0.22)), in: shape)
            .overlay {
                shape.strokeBorder(LinearGradient(colors: [Neon.magenta.opacity(lifted ? 0.3 : 0.7), .white.opacity(0.2), Neon.cyan.opacity(lifted ? 0.2 : 0.5)],
                                                  startPoint: .topLeading, endPoint: .bottomTrailing),
                                   lineWidth: 1)
            }
    }
}
