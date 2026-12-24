import SwiftUI
import Synchronization
import UIKit
// What a recogniser of one's own needs: its touches, and a state it can write.
#if canImport(UIKit.UIGestureRecognizerSubclass)
import UIKit.UIGestureRecognizerSubclass
#endif

/// Where each of the places that games can take is, whatever game is there now. The layout writes it down as it sets them out, maybe away from
/// the main thread: nothing has to measure the tiles one by one, and it already knows where they are going while they are still on their way.
final class PlaceMap: Sendable {
    /// What holds the games (`movesGames`): everything is measured from its corner.
    static let space = "movable.games"

    private struct Places {
        var rects: [CGRect] = []
        var corner = CGPoint.zero
    }

    private let places = Mutex(Places())

    /// The places from first to last, measured from the corner of the layout.
    func write(_ rects: [CGRect]) { places.withLock { $0.rects = rects } }

    /// The corner of the layout, when it isn't that of `space`: rows have a title and an edge around them.
    var corner: CGPoint {
        get { places.withLock { $0.corner } }
        set { places.withLock { $0.corner = newValue } }
    }

    var all: [CGRect] {
        places.withLock { places in places.rects.map { $0.offsetBy(dx: places.corner.x, dy: places.corner.y) } }
    }

    subscript(index: Int) -> CGRect? {
        let places = all
        return places.indices.contains(index) ? places[index] : nil
    }

    /// The place under a finger.
    func index(at point: CGPoint) -> Int? { all.firstIndex { $0.contains(point) } }

    /// The place that a card takes, by where its middle is: well inside one of them, so that it never hesitates between two. Off to a side, above the
    /// first ones or past the last, the nearest.
    func index(for middle: CGPoint, of count: Int) -> Int? {
        let places = all.prefix(count)
        guard let first = places.first, let last = places.last else { return nil }
        let whole = places.reduce(first) { $0.union($1) }
        let edge = CGSize(width: first.width * 0.1, height: first.height * 0.1)
        let point = CGPoint(x: min(max(middle.x, whole.minX + edge.width + 1), whole.maxX - edge.width - 1),
                            y: max(middle.y, whole.minY + edge.height + 1))
        if let index = places.firstIndex(where: { $0.insetBy(dx: edge.width, dy: edge.height).contains(point) }) { return index }
        let isPast = point.y >= last.maxY - edge.height || (point.y > last.minY && point.x > last.maxX)
        return isPast ? places.count - 1 : nil
    }
}

/// Moving the games to another place with a finger, on the home screen and in Ajustes → Juegos visibles: hold one for a moment and it comes off the
/// screen, goes along with the finger, and the others make room for it as it passes by, like the icons of the iPhone.
///
/// It isn't the system's drag and drop, on purpose. That one lifts a picture of the tile without anything that lies on its glass (an empty card),
/// takes a while to start moving, and marks it with the green sign of something that will be copied.
@MainActor
@Observable
final class TileDrag: SaidTwice {
    /// The game in the air. Its place goes on being its own, empty, and moves with it.
    private(set) var kind: GameKind? { didSet { said(\.kind) } }
    /// Up, over the others: a little bigger, with its shadow. It comes down as it lands.
    private(set) var isUp = false { didSet { said(\.isUp) } }
    /// The top left corner of its card, among the games, and its size. Apart from the rest, so that following a finger concerns only the card.
    private(set) var corner = CGPoint.zero { didSet { said(\.corner) } }
    private(set) var size = CGSize.zero { didSet { said(\.size) } }
    /// It is held near the top or the bottom of the screen, and there is more list that way: the list goes on by itself (`EdgeBeat`).
    private(set) var isAtEdge = false { didSet { said(\.isAtEdge) } }

    /// A tile is a key (`GlassKeyStyle`), and by the time it comes off the finger has it sunk and lit up: its card takes off from there.
    @ObservationIgnored let key = GlassKeyPress()
    @ObservationIgnored let places = PlaceMap()
    /// How far to one side the tile waits while its card is in the air: out of the screen, and no further.
    @ObservationIgnored private(set) var away: CGFloat = 0
    @ObservationIgnored fileprivate var rules: Rules?
    /// Unseen, under the games and as big as all of them: the finger and the list are found through it.
    @ObservationIgnored fileprivate weak var ground: UIView?
    @ObservationIgnored private weak var hold: UIGestureRecognizer?
    /// From the corner of the card to the finger that holds it.
    @ObservationIgnored private var grip = CGSize.zero
    /// How many have been picked up: the one that is landing knows that another has taken off.
    @ObservationIgnored private var flights = 0
    @ObservationIgnored private var glide: EdgeGlide?

    /// What it needs to know about the games, read at each moment: moving one changes the order before the screen has been told.
    struct Rules {
        /// These games are the ones that show, and a finger may move them.
        let isOpen: () -> Bool
        let order: () -> [GameKind]
        let move: (_ kind: GameKind, _ target: GameKind) -> Void
        /// Rows only go up and down.
        let onlyUpAndDown: Bool
        let calm: Bool
        let speed: MotionSpeed
        let conductor: IconConductor?
    }

    // MARK: - The finger

    /// There is a game under the finger that has just landed.
    fileprivate func hasGame(under hold: UIGestureRecognizer) -> Bool {
        guard let ground, let rules, rules.isOpen(), let index = places.index(at: hold.location(in: ground)) else { return false }
        return index < rules.order().count
    }

    /// The game at a point of the window.
    func game(at point: CGPoint) -> GameKind? {
        guard let ground, let rules, rules.isOpen(), let index = places.index(at: ground.convert(point, from: nil)) else { return nil }
        let order = rules.order()
        return index < order.count ? order[index] : nil
    }

    fileprivate func pickUp(with hold: UIGestureRecognizer) {
        guard let ground, let rules else { return }
        let finger = hold.location(in: ground), order = rules.order()
        guard let index = places.index(at: finger), index < order.count, let place = places[index] else { return }
        self.hold = hold
        flights += 1
        grip = CGSize(width: finger.x - place.minX, height: finger.y - place.minY)
        // The card takes the place of the tile at once, exactly over it, and rises from there (`rise`).
        var still = Transaction()
        still.disablesAnimations = true
        withTransaction(still) {
            isUp = false
            key.isDown = !rules.onlyUpAndDown
            away = ground.bounds.width + 80
            corner = place.origin
            size = place.size
            kind = order[index]
        }
        Haptics.tap(.medium)
        rules.conductor?.touched()
        let list = ground.list
        // The scroll was waiting for this same finger: it won't have it.
        list?.panGestureRecognizer.isEnabled = false
        list?.panGestureRecognizer.isEnabled = true
        glide = EdgeGlide(list: list, ground: ground, finger: hold)
    }

    /// The card is there.
    fileprivate func rise() {
        guard let rules, hold != nil else { return }
        withAnimation(rules.calm ? nil : rules.speed.adjust(.spring(duration: 0.3, bounce: 0.35))) {
            isUp = true
            key.isDown = false
        }
    }

    /// The finger has moved, or the list under it.
    fileprivate func follow() {
        guard let kind, let hold, let ground, let rules else { return }
        let finger = hold.location(in: ground)
        corner = CGPoint(x: rules.onlyUpAndDown ? corner.x : finger.x - grip.width, y: finger.y - grip.height)
        rules.conductor?.touched()
        let pulls = glide?.follow(hold) ?? false
        if isAtEdge != pulls { isAtEdge = pulls }
        let order = rules.order()
        guard let index = places.index(for: CGPoint(x: corner.x + size.width / 2, y: corner.y + size.height / 2), of: order.count),
              index < order.count, order[index] != kind else { return }
        withAnimation(rules.calm ? nil : rules.speed.adjust(.snappy(duration: 0.32))) { rules.move(kind, order[index]) }
        Haptics.select()
    }

    /// One frame more near the edge: what is under a finger that keeps still is another place by now.
    fileprivate func goOn(for time: TimeInterval) {
        if let glide, glide.go(for: time) { follow() } else if isAtEdge { isAtEdge = false }
    }

    /// The finger lets go: the card goes to its place, and becomes the tile again.
    fileprivate func letGo() {
        glide = nil
        if isAtEdge { isAtEdge = false }
        hold = nil
        guard let kind, let rules, let index = rules.order().firstIndex(of: kind), let place = places[index] else { return self.kind = nil }
        let flight = flights
        guard !rules.calm else { return land(flight) }
        withAnimation(rules.speed.adjust(.spring(duration: 0.34, bounce: 0.16)), completionCriteria: .logicallyComplete) {
            corner = place.origin
            isUp = false
        } completion: { [weak self] in
            self?.land(flight)
        }
    }

    private func land(_ flight: Int) {
        guard flight == flights, let kind else { return }
        self.kind = nil
        rules?.conductor?.landed(kind)
    }
}

private extension UIView {
    /// The list this view is in.
    var list: UIScrollView? {
        var view = superview
        while let inner = view, !(inner is UIScrollView) { view = inner.superview }
        return view as? UIScrollView
    }
}

// MARK: - Holding

/// A finger that stays where it landed for a moment, and then goes wherever it wants. It is told straight away what it does, with no action to call.
///
/// SwiftUI's own would leave the way clear for the button under it, which every tile is; this one comes first as soon as it starts, and whatever
/// was going on under the finger (the button, the scroll of the list) is over.
final class SteadyHold: UIGestureRecognizer {
    var canStart: () -> Bool = { false }
    var started: () -> Void = {}
    var moved: () -> Void = {}
    var ended: () -> Void = {}
    /// Seven naps, some 0.42 s: longer than any tap, however unhurried.
    private static let nap: Duration = .milliseconds(60)
    private static let naps = 7
    /// Further than this before its time, it is on its way somewhere: it scrolls.
    private static let reach: CGFloat = 10

    /// Where the finger landed and where it is now, in the window.
    private var landing: CGPoint?
    private var finger: CGPoint?
    private var waiting: Task<Void, Never>?
    private var isHolding = false

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesBegan(touches, with: event)
        // One finger at a time: another one that lands meanwhile changes nothing.
        guard landing == nil else { return touches.forEach { ignore($0, for: event) } }
        guard touches.count == 1, let touch = touches.first, !isListMoving, !isOnControl(touch) else { return state = .failed }
        landing = touch.location(in: nil)
        finger = landing
        guard canStart() else { return state = .failed }
        waiting = Task { [weak self] in
            // A busy app hears late that the finger has already gone, and a tap would pass for a hold: the time it was busy doesn't count.
            var left = Self.naps
            while left > 0 {
                let start = ContinuousClock.now
                guard (try? await Task.sleep(for: Self.nap)) != nil else { return }
                if ContinuousClock.now - start < Self.nap * 3 { left -= 1 }
            }
            guard let self, state == .possible else { return }
            // By now the list may be going with the finger.
            guard !isListMoving else { return state = .failed }
            isHolding = true
            state = .began
            started()
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesMoved(touches, with: event)
        guard let landing, let touch = touches.first else { return }
        let point = touch.location(in: nil)
        finger = point
        if isHolding {
            state = .changed
            moved()
        } else if hypot(point.x - landing.x, point.y - landing.y) > Self.reach {
            state = .failed
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesEnded(touches, with: event)
        guard isHolding else { return state = .failed }
        // The last stretch counts too, if the iPhone was too busy to hear of it until the finger was lifted.
        if let point = touches.first?.location(in: nil), point != finger {
            finger = point
            moved()
        }
        state = .ended
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent) {
        super.touchesCancelled(touches, with: event)
        state = isHolding ? .cancelled : .failed
    }

    /// Always at the end, however it ends.
    override func reset() {
        super.reset()
        waiting?.cancel()
        waiting = nil
        landing = nil
        finger = nil
        if isHolding {
            isHolding = false
            ended()
        }
    }

    /// Asked again after the list has moved under a finger that stays still, it is another place in there.
    override func location(in view: UIView?) -> CGPoint {
        guard let finger else { return super.location(in: view) }
        return view?.convert(finger, from: nil) ?? finger
    }

    override func canBePrevented(by preventingGestureRecognizer: UIGestureRecognizer) -> Bool { false }

    /// A switch can also be slid, slowly: it keeps its finger.
    private func isOnControl(_ touch: UITouch) -> Bool {
        var view = touch.view
        while let inner = view, inner !== self.view {
            if inner is UIControl { return true }
            view = inner.superview
        }
        return false
    }

    /// A finger that lands on a list on the move is only there to stop it.
    private var isListMoving: Bool {
        guard let list = view as? UIScrollView else { return false }
        return list.isDragging || list.isDecelerating
    }
}

/// Unseen, as big as the games over it. It brings the list the finger that holds them.
private struct DragGround: UIViewRepresentable {
    let drag: TileDrag
    let rules: TileDrag.Rules

    func makeUIView(context: Context) -> GroundView {
        let view = GroundView(frame: .zero)
        view.isUserInteractionEnabled = false
        // Until it is known whether a finger holds or taps, whatever is under it (a switch) hears of everything all the same.
        view.hold.delaysTouchesEnded = false
        drag.ground = view
        drag.rules = rules
        view.hold.canStart = { [weak drag, unowned hold = view.hold] in drag?.hasGame(under: hold) ?? false }
        view.hold.started = { [weak drag, unowned hold = view.hold] in drag?.pickUp(with: hold) }
        view.hold.moved = { [weak drag] in drag?.follow() }
        view.hold.ended = { [weak drag] in drag?.letGo() }
        return view
    }

    func updateUIView(_ view: GroundView, context: Context) { drag.rules = rules }

    final class GroundView: UIView {
        let hold = SteadyHold()

        override func didMoveToWindow() {
            super.didMoveToWindow()
            // Of the list and not of the tiles: it hears of every finger, whatever is under it, exactly as its own scroll does.
            hold.view?.removeGestureRecognizer(hold)
            if window != nil { list?.addGestureRecognizer(hold) }
        }
    }
}

// MARK: - Beyond the edge

/// How fast the list goes on by itself while a card is held near the top or the bottom of the screen, in points per second.
enum EdgePull {
    /// This near the edge it starts.
    static let reach: CGFloat = 96
    static let fastest: CGFloat = 760

    /// Nothing in the middle of the screen; from there on, more and more until the very edge.
    static func pace(at y: CGFloat, from top: CGFloat, to bottom: CGFloat) -> CGFloat {
        let above = (top + reach - y) / reach, below = (y - bottom + reach) / reach
        let depth = min(1, max(above, below, 0))
        return depth * depth * fastest * (above > below ? -1 : 1)
    }

    /// Where a list that is at `offset` gets to in `time`, between `first` and `end`. Never backwards: one that is already higher up than the
    /// first games stays where it is.
    static func next(after offset: CGFloat, pace: CGFloat, for time: TimeInterval, first: CGFloat, end: CGFloat) -> CGFloat {
        // A hiccup doesn't make it leap.
        let wanted = offset + pace * min(max(0, time), 1.0 / 30)
        return pace < 0 ? max(wanted, min(first, offset)) : min(wanted, max(end, offset))
    }
}

/// Takes the list further under a card that is held near the edge.
@MainActor
private final class EdgeGlide {
    private weak var list: UIScrollView?
    private weak var ground: UIView?
    /// How high the finger was as it picked the card up, until it goes somewhere: a tile that was already near the edge must not set off the list.
    private var start: CGFloat?
    private var pace: CGFloat = 0
    /// Where it has got to, to the last decimal: a list stops at whole pixels, and going slowly it would never reach the next one.
    private var offset: CGFloat?

    init(list: UIScrollView?, ground: UIView, finger hold: UIGestureRecognizer) {
        self.list = list
        self.ground = ground
        start = list.map { hold.location(in: $0).y - $0.contentOffset.y }
    }

    /// - Returns: whether the finger is where the list goes on, and there is more of it that way.
    func follow(_ hold: UIGestureRecognizer) -> Bool {
        guard let list else { return false }
        let now = list.contentOffset.y, y = hold.location(in: list).y - now
        if let start, abs(y - start) < 24 { return false }
        start = nil
        pace = EdgePull.pace(at: y, from: list.adjustedContentInset.top, to: list.bounds.height - list.adjustedContentInset.bottom)
        return pace != 0 && abs(next(after: now, for: 1) - now) > 0.5
    }

    /// - Returns: whether there was somewhere to go.
    func go(for time: TimeInterval) -> Bool {
        guard let list, pace != 0 else { return false }
        let now = list.contentOffset
        let from = offset.flatMap { abs($0 - now.y) < 1 ? $0 : nil } ?? now.y
        let next = next(after: from, for: time)
        offset = next
        guard next != from || time <= 0 else { return false }
        list.contentOffset = CGPoint(x: now.x, y: next)
        return true
    }

    /// Up to where the first games show, and down to the end of the list.
    private func next(after offset: CGFloat, for time: TimeInterval) -> CGFloat {
        guard let list, let ground else { return offset }
        let inset = list.adjustedContentInset
        return EdgePull.next(after: offset, pace: pace, for: time,
                             first: max(-inset.top, ground.convert(CGPoint.zero, to: list).y - inset.top - EdgePull.reach),
                             end: max(-inset.top, list.contentSize.height - list.bounds.height + inset.bottom))
    }
}

/// The beat of a list that goes on by itself, once per frame: SwiftUI's own clock, there only while it is needed.
private struct EdgeBeat: View {
    let drag: TileDrag

    var body: some View {
        if drag.isAtEdge {
            TimelineView(.animation) { beat in
                Color.clear.onChange(of: beat.date) { last, now in drag.goOn(for: now.timeIntervalSince(last)) }
            }
            .frame(width: 1, height: 1)
            .transition(.identity)
        }
    }
}

// MARK: - The card

/// The game in the air, over the rest.
private struct FlyingCard<Card: View>: View {
    let drag: TileDrag
    let calm: Bool
    @ViewBuilder let card: (GameKind) -> Card
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let kind = drag.kind {
                let isUp = drag.isUp
                card(kind)
                    .frame(width: drag.size.width, height: drag.size.height)
                    .background {
                        SoftLight(colors: [.black.opacity(scheme == .dark ? 0.6 : 0.3), .black.opacity(scheme == .dark ? 0.25 : 0.1)], core: 0.45)
                            .padding(EdgeInsets(top: -10, leading: -30, bottom: -46, trailing: -30))
                            .opacity(isUp ? 1 : 0)
                    }
                    .environment(\.glassKey, drag.key)
                    .posed(y: drag.key.isDown ? GlassKeyStyle.depth : 0, scale: isUp && !calm ? 1.05 : 1)
                    .onAppear { drag.rise() }
                    .modifier(AtItsCorner(drag: drag))
                    // One picture as it goes: layer by layer, its words would dim for an instant over the very same words of the tile.
                    .compositingGroup()
                    .id(kind)
                    // Exactly over its tile, as it takes off and as it lands: it is there at once, and only its colour, more solid than glass, has to go.
                    .transition(.asymmetric(insertion: .identity, removal: .opacity.animation(.easeOut(duration: 0.18))))
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}

/// By itself: it is all that changes while a finger moves the card.
private struct AtItsCorner: ViewModifier {
    let drag: TileDrag

    func body(content: Content) -> some View { content.posed(x: drag.corner.x, y: drag.corner.y) }
}

/// Its place stays empty while the game is in the air: the tile waits off the screen, rather than unseen in there. In a group, glass that is hidden
/// stays in sight for almost a second more, and is late again when it has to come back; what it does follow at once is where each one goes.
private struct LeavesItsPlace: ViewModifier {
    let kind: GameKind
    let drag: TileDrag

    func body(content: Content) -> some View {
        let isInTheAir = drag.kind == kind
        content
            .offset(x: isInTheAir ? -drag.away : 0)
            .accessibilityHidden(true, isEnabled: isInTheAir)
    }
}

extension View {
    /// The games in this view can be moved with a finger: hold one, and take it to the place of another. It goes on whatever holds all of them,
    /// inside a list, and each game brings its `movable`.
    /// - Parameters:
    ///   - onlyUpAndDown: for rows, which have nowhere to go sideways.
    ///   - isOpen: whether these games are the ones that show.
    ///   - order: the games as they are now, from the first place to the last.
    ///   - card: what goes along with the finger, as big as the place of the game: solid, for it passes over the others.
    func movesGames<Card: View>(_ drag: TileDrag, session: PartySession, calm: Bool, conductor: IconConductor? = nil, onlyUpAndDown: Bool = false,
                                isOpen: @escaping () -> Bool = { true }, order: @escaping () -> [GameKind],
                                @ViewBuilder card: @escaping (GameKind) -> Card) -> some View {
        modifier(MovesGames(drag: drag, session: session, calm: calm, conductor: conductor, onlyUpAndDown: onlyUpAndDown,
                            isOpen: isOpen, order: order, card: card))
    }

    /// One of the games of `movesGames`.
    func movable(_ kind: GameKind, drag: TileDrag, session: PartySession, calm: Bool, order: @escaping () -> [GameKind]) -> some View {
        modifier(LeavesItsPlace(kind: kind, drag: drag))
            // VoiceOver can't drag: it moves the game one place at a time instead.
            .accessibilityAction(named: "Mover antes") {
                withAnimation(calm ? nil : .snappy) { session.moveGame(kind, by: -1, among: order()) }
            }
            .accessibilityAction(named: "Mover después") {
                withAnimation(calm ? nil : .snappy) { session.moveGame(kind, by: 1, among: order()) }
            }
    }
}

private struct MovesGames<Card: View>: ViewModifier {
    let drag: TileDrag
    let session: PartySession
    let calm: Bool
    let conductor: IconConductor?
    let onlyUpAndDown: Bool
    let isOpen: () -> Bool
    let order: () -> [GameKind]
    let card: (GameKind) -> Card
    @Environment(\.motionSpeed) private var speed

    func body(content: Content) -> some View {
        content
            .background {
                DragGround(drag: drag, rules: TileDrag.Rules(isOpen: isOpen, order: order, move: { session.moveGame($0, to: $1) },
                                                             onlyUpAndDown: onlyUpAndDown, calm: calm, speed: speed, conductor: conductor))
                EdgeBeat(drag: drag)
            }
            .overlay(alignment: .topLeading) { FlyingCard(drag: drag, calm: calm, card: card) }
            .coordinateSpace(.named(PlaceMap.space))
    }
}
