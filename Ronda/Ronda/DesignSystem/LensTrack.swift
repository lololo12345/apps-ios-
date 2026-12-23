import SwiftUI
import UIKit
// What a recogniser of one's own needs: its touches, and a state it can write.
#if canImport(UIKit.UIGestureRecognizerSubclass)
import UIKit.UIGestureRecognizerSubclass
#endif

/// A row of options under one glass lens that moves like the iOS 26 switches and tab bar. Tap an option and the
/// lens glides to it. Slide sideways, and the lens lifts off the track as a bubble of clear Liquid Glass, bigger than
/// the track, under an option that grows as if magnified; it follows the finger (with a little resistance past the
/// ends) and drops back, tinted, onto the nearest option when you let go. A tap lifts it too, while it travels.
/// Up-and-down drags are left to the scroll view around it (`SidewaysPan`).
///
/// All the options are as wide as each other, so the place of each one follows from the width of the track: the lens is there in the very first
/// picture. Measured one by one, the whole track was made twice, and it came without its lens the first time.
///
/// It only handles the geometry, the touches and the bubble: each control paints its own options and lens.
struct LensTrack<Value: Hashable, Segment: View, Lens: View>: View {
    private let options: [Value]
    private let selection: Value
    private let spacing: CGFloat
    private let bubble: Rim.Outline
    private let liftScale: CGSize
    private let touched: @MainActor () -> Void
    private let select: @MainActor (Value) -> Void
    private let label: (Value) -> String
    private let identifier: (Value) -> String
    private let segment: (Value, Bool, Bool) -> Segment
    private let lens: (Value, Bool) -> Lens

    /// The finger while it slides the lens. In an object of its own so that only the lens layers, which read the
    /// finger's position, redraw on every move (120 times a second): the options and the track only change when the
    /// finger crosses into another option.
    @State private var drag = LensDrag()
    @State private var glideTask: Task<Void, Never>?
    @Environment(\.calmMotion) private var calmMotion
    @Environment(\.paintedPanes) private var painted
    /// iOS → Accesibilidad → Reducir transparencia: clear glass comes out dull and grey there.
    @Environment(\.accessibilityReduceTransparency) private var opaque
    @Environment(\.isEnabled) private var isEnabled

    /// - Parameters:
    ///   - bubble: the outline of the clear glass the lens turns into while lifted.
    ///   - liftScale: how much bigger than its option the lifted bubble is (it can stand out of the track).
    ///   - touched: a finger has just landed on the track, before anyone knows what it will do. Whatever the choice may
    ///     bring can be made ready while it is still down.
    ///   - select: called when the finger lets go on another option; the control stores it, with its animation.
    ///   - segment: an option; `highlighted` is the one under the lens (it follows the finger while sliding), and
    ///     `lifted` says the lens over it is the clear bubble rather than the tinted glass.
    ///   - lens: the glass under the highlighted option; `lifted` while it's dragged or travelling.
    init(options: [Value], selection: Value, spacing: CGFloat = 4,
         bubble: Rim.Outline = .capsule, liftScale: CGSize = CGSize(width: 1.1, height: 1.35),
         touched: @escaping @MainActor () -> Void = {},
         select: @escaping @MainActor (Value) -> Void,
         label: @escaping (Value) -> String,
         identifier: @escaping (Value) -> String,
         @ViewBuilder segment: @escaping (_ option: Value, _ highlighted: Bool, _ lifted: Bool) -> Segment,
         @ViewBuilder lens: @escaping (_ option: Value, _ lifted: Bool) -> Lens) {
        self.options = options
        self.selection = selection
        self.spacing = spacing
        self.bubble = bubble
        self.liftScale = liftScale
        self.touched = touched
        self.select = select
        self.label = label
        self.identifier = identifier
        self.segment = segment
        self.lens = lens
    }

    var body: some View {
        let chosen = options.firstIndex(of: selection) ?? 0
        let current = min(drag.index ?? chosen, options.count - 1)
        // With calm motion, or without see-through glass, the lens only slides, tinted: no bubble.
        let lifted = (drag.index != nil || drag.gliding || LaunchOptions.liftsLenses) && !calmMotion && !painted && !opaque
        // All as tall as the tallest one (some icons are taller than others): the lens travels, but it never changes its height, so
        // its glass is only moved and not made again on every frame.
        EvenGrid(columns: .fixed(options.count), spacing: spacing) {
            ForEach(options.indices, id: \.self) { index in
                cell(index, current: current, lifted: lifted)
            }
        }
        .background {
            GeometryReader { track in
                let place = LensPlacement(drag: drag, row: LensRow(size: track.size, count: options.count, spacing: spacing), chosen: chosen, calm: calmMotion)
                ZStack(alignment: .topLeading) {
                    // The tinted lens. Lifted, it swells with the bubble and almost clears.
                    LensLayer(place: place, lifted: lifted, grow: liftScale, resizes: false) {
                        lens(options[current], lifted)
                    }
                    // The bubble, right under the options: clear glass, bigger than the track. The options stay on top of it,
                    // sharp (glass laid over them would blur them away under the finger), and magnify themselves when lifted.
                    LensLayer(place: place, lifted: lifted, grow: liftScale, resizes: true) {
                        if lifted {
                            LensBubble(outline: bubble) { lens(options[current], true) }
                                .transition(.pose(scale: 0.7, fades: true))
                        }
                    }
                }
            }
        }
        .contentShape(.rect)
        // Taps and sideways drags only: neither keeps the screen from scrolling when a drag starts here.
        .gesture(SteadyTap.Representable(enabled: isEnabled) { point in
            choose(options[row.nearest(to: point.x)], glide: true)
        })
        .gesture(SidewaysPan.Representable(enabled: isEnabled, landed: touched) { point in
            slide(to: point, chosen: chosen)
        } ended: { point in
            land {
                drag.point = nil
                drag.index = nil
            }
            // Each option already ticked under the finger.
            if let point { choose(options[row.nearest(to: point.x)], haptic: false) }
        })
        .onGeometryChange(for: CGSize.self) { $0.size } action: { drag.track = $0 }
        .onDisappear { glideTask?.cancel() }
    }

    /// The options as they are laid out now: for the finger.
    private var row: LensRow { LensRow(size: drag.track, count: options.count, spacing: spacing) }

    private func cell(_ index: Int, current: Int, lifted: Bool) -> some View {
        let option = options[index]
        return segment(option, index == current, lifted)
            .frame(maxHeight: .infinity)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(label(option))
            .accessibilityAddTraits(option == selection ? [.isButton, .isSelected] : [.isButton])
            .accessibilityIdentifier(identifier(option))
            .accessibilityAction {
                touched()
                choose(option)
            }
    }

    /// The finger moved: the lens layers follow it; the options only hear about it when it crosses into another one.
    private func slide(to point: CGPoint, chosen: Int) {
        if drag.index == nil, drag.gliding {
            glideTask?.cancel()
            drag.gliding = false
        }
        drag.point = point
        let near = row.nearest(to: point.x)
        if near != drag.index {
            if near != (drag.index ?? chosen) { Haptics.select() }
            drag.index = near
        }
    }

    /// The lens comes down: the bubble shrinks into it as it goes. Said out loud (`withAnimation`), since a view that is taken
    /// away by a change with no animation of its own is gone at once.
    private func land(_ change: () -> Void) {
        withAnimation(.snappy(duration: 0.24), change)
    }

    private func choose(_ option: Value, haptic: Bool = true, glide: Bool = false) {
        guard option != selection else { return }
        if haptic { Haptics.select() }
        // A tapped option: the lens lifts as a bubble for the trip and drops in when it arrives. (Never in UI tests:
        // a screenshot must not catch it in the air.)
        if glide && !calmMotion && !LaunchOptions.holdsStill {
            drag.gliding = true
            glideTask?.cancel()
            glideTask = Task { [drag] in
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                land { drag.gliding = false }
            }
        }
        select(option)
    }
}

/// The finger on a lens track while it slides.
@MainActor
@Observable
private final class LensDrag: SaidTwice {
    /// Where the finger is, in the track; nil when it isn't sliding. Read only by the lens layers.
    var point: CGPoint? { didSet { said(\.point) } }
    /// The option under the finger while sliding; nil otherwise. Changes only when the finger crosses an option.
    var index: Int? { didSet { said(\.index) } }
    /// The lens is on its way to a tapped option, lifted.
    var gliding = false { didSet { said(\.gliding) } }
    /// How big the track is. Only the finger asks, when it lands: nothing is drawn again because of it.
    @ObservationIgnored var track = CGSize.zero
}

/// Options of the same width, one after another.
struct LensRow {
    let size: CGSize
    let count: Int
    let spacing: CGFloat

    private var width: CGFloat { max(0, (size.width - spacing * CGFloat(count - 1)) / CGFloat(max(1, count))) }

    func option(_ index: Int) -> CGRect {
        CGRect(x: CGFloat(index) * (width + spacing), y: 0, width: width, height: size.height)
    }

    /// The option closest to a point along the row.
    func nearest(to x: CGFloat) -> Int {
        guard width > 0 else { return 0 }
        // Each one ends in the middle of the space that follows it.
        return min(max(Int(((x + spacing / 2) / (width + spacing)).rounded(.down)), 0), count - 1)
    }
}

/// Where the lens goes: under the chosen option, or under the finger while it slides.
@MainActor
private struct LensPlacement {
    let drag: LensDrag
    let row: LensRow
    let chosen: Int
    let calm: Bool

    /// Read from inside a lens layer's body, so the finger's moves redraw that layer alone.
    func rect() -> CGRect {
        let place = row.option(chosen)
        guard let point = drag.point else { return place }
        // The centre follows the finger along the row, between the outermost options (a little past them, with resistance).
        let x = Self.rubberBand(point.x, from: row.option(0).midX, to: row.option(row.count - 1).midX)
        return place.offsetBy(dx: x - place.midX, dy: 0)
    }

    /// What makes the lens travel: another option chosen, or the finger. Whatever else moves it (the sheet around it
    /// finds its size, the text gets bigger) puts it where it belongs at once: nobody should ever see a lens looking for
    /// its place as a screen comes in.
    var cause: Cause { Cause(chosen: chosen, finger: drag.point) }

    struct Cause: Equatable {
        let chosen: Int
        let finger: CGPoint?
    }

    /// Glued to the finger while sliding (a hint of smoothing, no lag you can feel); a springy landing otherwise.
    var animation: Animation {
        if drag.point != nil { return .interactiveSpring(response: 0.16, dampingFraction: 0.86) }
        return calm ? .smooth(duration: 0.2) : .lens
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
/// Moving it only moves its drawing: nothing around it, nor the glass itself, has to be worked out again while the finger slides.
private struct LensLayer<Content: View>: View {
    let place: LensPlacement
    let lifted: Bool
    let grow: CGSize
    /// The bubble grows by its frame, so a capsule stays a true capsule (a stretched one would have oval ends);
    /// the tinted lens under it by a cheaper scale.
    let resizes: Bool
    @ViewBuilder let content: Content

    var body: some View {
        let rect = place.rect()
        let width = resizes ? rect.width * grow.width : rect.width
        let height = resizes ? rect.height * grow.height : rect.height
        let scale = !resizes && lifted ? grow : CGSize(width: 1, height: 1)
        ZStack { content }
            .frame(width: width, height: height)
            .posed(stretch: scale)
            .posed(x: rect.midX - width / 2, y: rect.midY - height / 2)
            // When the lens moves and lands at once, its springy landing wins.
            .motion(place.animation, value: place.cause)
            .motion(.snappy(duration: 0.24), value: lifted)
            .allowsHitTesting(false)
    }
}

/// The lifted lens: a bubble of clear Liquid Glass with a bright rim, like the iOS 26 switches when they're dragged.
/// It bends the track behind it; the option it carries sits on top.
private struct LensBubble<Hint: View>: View {
    let outline: Rim.Outline
    /// The lens it grew out of, almost cleared. By night it shows through the glass. By day the glass comes out white over a pale
    /// track, and hides it: there it is painted again, over the glass.
    @ViewBuilder let hint: Hint

    @Environment(\.colorScheme) private var scheme
    private static var rim: CGFloat { 1.3 }

    var body: some View {
        let shape = outline.shape
        Color.clear
            .glassEffect(.clear, in: shape)
            .overlay { if scheme == .light { hint } }
            // Light caught on the top edge and, fainter, on the bottom one. It rides on the edge: half in, half out.
            .overlay {
                Rim([.white.opacity(0.95), .white.opacity(0.12), .white.opacity(0.5)], in: outline.grown(by: Self.rim / 2), lineWidth: Self.rim,
                    from: .top, to: .bottom)
                    .padding(-Self.rim / 2)
            }
            .overlay {
                shape.fill(LinearGradient(colors: [.white.opacity(0.2), .clear], startPoint: .top, endPoint: .center))
            }
    }
}

/// A tap on a lens track, told from a drag by how far the finger goes, never by the clock. SwiftUI's own tap gives up on a finger
/// that stays too long, and the clock also runs while the iPhone is busy: the first tap on «Hot» makes a whole page as it lands,
/// and by the time the finger could be heard to lift, the tap might have been given up. Nothing happened, and it had to be said twice.
///
/// A busy iPhone can also hear of a whole slide at once: a finger that lands here and lifts there, with nothing in between for `SidewaysPan` to
/// follow. It counts where it lifts, and not as a tap where it landed, on the option that was already chosen.
final class SteadyTap: UIGestureRecognizer {
    /// Where the finger landed and where it was last seen, in the window.
    private var landing: CGPoint?
    private var finger: CGPoint?
    /// Further than this it is on its way somewhere: a drag, or the start of a scroll.
    private static let reach: CGFloat = 12

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesBegan(touches, with: event)
        guard landing == nil, touches.count == 1, let touch = touches.first, !isListMoving else { return state = .failed }
        landing = touch.location(in: nil)
        finger = landing
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesMoved(touches, with: event)
        guard let landing, let touch = touches.first else { return }
        let point = touch.location(in: nil)
        finger = point
        if hypot(point.x - landing.x, point.y - landing.y) > Self.reach { state = .failed }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesEnded(touches, with: event)
        guard state == .possible, let landing, let touch = touches.first else { return }
        let point = touch.location(in: nil)
        let across = abs(point.x - landing.x), along = abs(point.y - landing.y)
        // Up or down, it was the list that it meant to move.
        guard hypot(across, along) <= Self.reach || across > along else { return state = .failed }
        finger = point
        state = .ended
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesCancelled(touches, with: event)
        state = .failed
    }

    override func reset() {
        super.reset()
        landing = nil
        finger = nil
    }

    override func location(in view: UIView?) -> CGPoint {
        guard let finger else { return super.location(in: view) }
        return view?.convert(finger, from: nil) ?? finger
    }

    /// A finger that lands on a list on the move is only there to stop it.
    private var isListMoving: Bool {
        var view = self.view
        while let inner = view {
            if let list = inner as? UIScrollView, list.isDragging || list.isDecelerating { return true }
            view = inner.superview
        }
        return false
    }

    struct Representable: UIGestureRecognizerRepresentable {
        let enabled: Bool
        /// Where the finger tapped, in the track.
        let tapped: @MainActor (CGPoint) -> Void

        func makeUIGestureRecognizer(context: Context) -> SteadyTap {
            let tap = SteadyTap()
            tap.isEnabled = enabled
            return tap
        }

        func updateUIGestureRecognizer(_ recognizer: SteadyTap, context: Context) {
            recognizer.isEnabled = enabled
        }

        func handleUIGestureRecognizerAction(_ recognizer: SteadyTap, context: Context) {
            if recognizer.state == .ended { tapped(context.converter.localLocation) }
        }
    }
}

/// The sideways drag of a lens track, in UIKit. It only starts when the finger moves more sideways than up or down,
/// and the scroll view around it waits for it to give up first: an up-and-down drag fails it at once and scrolls as
/// always. (A SwiftUI DragGesture there would keep the screen from scrolling whenever a drag started on a picker.)
private final class SidewaysPan: UIPanGestureRecognizer, UIGestureRecognizerDelegate {
    var landed: @MainActor () -> Void = {}

    /// Asked for each finger as it lands, whether it will be a tap, a drag or the start of a scroll.
    func gestureRecognizer(_ gestureRecognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
        landed()
        return true
    }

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
        /// A finger has just landed on the track.
        let landed: @MainActor () -> Void
        /// The finger in the track, on every move.
        let moved: @MainActor (CGPoint) -> Void
        /// Where the finger let go, or nil if the drag was cancelled.
        let ended: @MainActor (CGPoint?) -> Void

        func makeUIGestureRecognizer(context: Context) -> SidewaysPan {
            let pan = SidewaysPan()
            pan.delegate = pan
            pan.landed = landed
            pan.isEnabled = enabled
            return pan
        }

        func updateUIGestureRecognizer(_ recognizer: SidewaysPan, context: Context) {
            recognizer.landed = landed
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

/// The lens of the Apariencia tiles: a wash of violet with a neon rim, painted over the glass of their card. Lifted, the bubble of
/// clear glass goes over it and it keeps only a hint of colour.
struct TileLens: View {
    var lifted = false

    /// The outline of the lens, and of the bubble it turns into when lifted.
    static let outline = Rim.Outline.rounded(radius)
    private static let radius: CGFloat = 20
    /// Tiles are big: lifted, they only grow a little.
    static let liftScale = CGSize(width: 1.05, height: 1.07)

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: Self.radius, style: .continuous)
        // Painted once: lifted, both layers only fade.
        shape
            .fill(LinearGradient(colors: [Neon.magenta.mix(with: Neon.violet, by: 0.47).opacity(0.3), Neon.violet.opacity(0.24)],
                                 startPoint: .topLeading, endPoint: .bottomTrailing))
            .opacity(lifted ? scheme == .light ? 0.7 : 0.3 : 1)
            .overlay {
                Rim([Neon.magenta.opacity(0.7), .white.opacity(0.2), Neon.cyan.opacity(0.5)], in: Self.outline)
                    .opacity(lifted ? 0.45 : 1)
            }
    }
}
