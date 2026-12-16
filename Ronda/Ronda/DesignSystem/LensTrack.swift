import SwiftUI
import UIKit

/// The space where a lens track measures its options and follows the finger.
private let lensTrackSpace = "lensTrack"

/// A row of options under one glass lens that moves like the iOS 26 switches and tab bar. Tap an option and the
/// lens glides to it. Slide sideways, and the lens lifts off the track as a bubble of clear Liquid Glass, bigger than
/// the track, that bends and magnifies what's under it; it follows the finger (with a little resistance past the
/// ends) and drops back, tinted, onto the nearest option when you let go. A tap lifts it too, while it travels.
/// Up-and-down drags are left to the scroll view around it (`SidewaysPan`).
///
/// It only handles the geometry, the touches and the bubble: each control paints its own options and lens.
struct LensTrack<Value: Hashable, Segment: View, Lens: View>: View {
    private let options: [Value]
    private let selection: Value
    private let spacing: CGFloat
    private let bubbleShape: AnyShape
    private let liftScale: CGSize
    private let select: @MainActor (Value) -> Void
    private let label: (Value) -> String
    private let identifier: (Value) -> String
    private let segment: (Value, Bool, Bool) -> Segment
    private let lens: (Value, Bool) -> Lens

    /// Where each option is, measured in the track.
    @State private var frames: [Int: CGRect] = [:]
    /// Where the finger is while it slides the lens sideways; nil otherwise.
    @State private var slideX: CGFloat?
    /// The lens is travelling to an option that was tapped: lifted on the way.
    @State private var gliding = false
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
    init(options: [Value], selection: Value, spacing: CGFloat = 4,
         bubble: AnyShape = AnyShape(Capsule()), liftScale: CGSize = CGSize(width: 1.1, height: 1.35),
         select: @escaping @MainActor (Value) -> Void,
         label: @escaping (Value) -> String,
         identifier: @escaping (Value) -> String,
         @ViewBuilder segment: @escaping (_ option: Value, _ highlighted: Bool, _ lifted: Bool) -> Segment,
         @ViewBuilder lens: @escaping (_ option: Value, _ lifted: Bool) -> Lens) {
        self.options = options
        self.selection = selection
        self.spacing = spacing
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
        let sliding = slideX != nil
        let current = slideX.map { nearest(to: $0) } ?? chosen
        // With calm motion the lens only slides, tinted: no bubble.
        let lifted = (sliding || gliding) && !calmMotion || LaunchOptions.liftsLenses
        let settle: Animation = calmMotion ? .smooth(duration: 0.2) : .bouncy(duration: 0.4, extraBounce: 0.1)
        let follow: Animation = sliding ? .interactiveSpring(response: 0.2, dampingFraction: 0.86) : settle
        let rect = lensRect(chosen: chosen)
        HStack(spacing: spacing) {
            ForEach(Array(options.enumerated()), id: \.offset) { index, option in
                segment(option, index == current, lifted)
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
        // The tinted lens, under the options. Lifted, it swells with the bubble and almost clears.
        .background(alignment: .topLeading) {
            if let rect {
                lens(options[current], lifted)
                    .frame(width: rect.width, height: rect.height)
                    .scaleEffect(lifted ? liftScale : CGSize(width: 1, height: 1))
                    .offset(x: rect.minX, y: rect.minY)
                    // Close behind the finger while sliding; a little bounce when it settles (it wins when the lens
                    // moves and lands at once, so the drop back into the track wobbles like a drop of liquid).
                    .motion(follow, value: rect)
                    .motion(.snappy(duration: 0.24), value: lifted)
                    .allowsHitTesting(false)
            }
        }
        // The bubble, over the options: clear glass that bends the label under it at its rim.
        .overlay(alignment: .topLeading) {
            if let rect {
                ZStack {
                    if lifted {
                        LensBubble(shape: bubbleShape)
                            .transition(.scale(scale: 0.7).combined(with: .opacity))
                    }
                }
                .frame(width: rect.width, height: rect.height)
                .scaleEffect(liftScale)
                .offset(x: rect.minX, y: rect.minY)
                .motion(follow, value: rect)
                .motion(.snappy(duration: 0.24), value: lifted)
                .allowsHitTesting(false)
            }
        }
        .contentShape(.rect)
        // Taps and sideways drags only: neither keeps the screen from scrolling when a drag starts here.
        .onTapGesture { location in
            guard isEnabled else { return }
            choose(options[nearest(to: location.x)], glide: true)
        }
        .gesture(SidewaysPan.Representable(enabled: isEnabled) { x in
            if slideX == nil { glideTask?.cancel(); gliding = false }
            slideX = x
        } ended: { x in
            slideX = nil
            // Each option already ticked under the finger.
            if let x { choose(options[nearest(to: x)], haptic: false) }
        })
        .onChange(of: current) {
            if slideX != nil { Haptics.select() }
        }
        .onDisappear { glideTask?.cancel() }
        // Outermost, so the options and the gesture both find it above them: the same origin for the frames and
        // the finger.
        .coordinateSpace(.named(lensTrackSpace))
    }

    private func choose(_ option: Value, haptic: Bool = true, glide: Bool = false) {
        guard option != selection else { return }
        if haptic { Haptics.select() }
        // A tapped option: the lens lifts as a bubble for the trip and drops in when it arrives. (Never in UI tests:
        // a screenshot must not catch it in the air.)
        if glide && !calmMotion && !LaunchOptions.isUITesting {
            gliding = true
            glideTask?.cancel()
            glideTask = Task {
                try? await Task.sleep(for: .milliseconds(300))
                guard !Task.isCancelled else { return }
                gliding = false
            }
        }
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

/// The lifted lens: a bubble of clear Liquid Glass with a bright rim, like the iOS 26 switches when they're dragged.
/// The glass itself bends and magnifies what is under it.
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
