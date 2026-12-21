import SwiftUI

/// Conducts the game icons of the home screen, so they move with some sense instead of each on its own clock:
/// - one gesture at a time, never on the tile that just moved nor right next to it;
/// - only tiles that can be seen (most of their surface on screen) ever move;
/// - a wave across the screen when the home shows up, comes back from a game or changes section;
/// - still while the list scrolls or a tile is being dragged, and for a moment after;
/// - livelier right after a touch, calmer the longer nobody touches the phone (less distraction, less battery).
/// Each badge watches only its own cue: a beat redraws one icon, never the grid.
@MainActor
@Observable
final class IconConductor {
    /// What one badge watches: the number of gestures it has been asked to play.
    @MainActor
    @Observable
    final class Cue {
        fileprivate(set) var plays = 0
    }

    @ObservationIgnored private var cues: [GameKind: Cue] = [:]
    /// The section on screen, its games in the order of the grid, and those that may move (enough players).
    @ObservationIgnored private var section = PartyMode.normal
    @ObservationIgnored private var order: [GameKind] = []
    @ObservationIgnored private var movable: Set<GameKind> = []
    /// Tiles on screen, kept apart for each section: while one slides out and the other in, both have tiles for the
    /// same games, and the ones leaving must not switch off the ones arriving.
    @ObservationIgnored private var onScreen: [PartyMode: Set<GameKind>] = [:]
    @ObservationIgnored private var scrolling = false
    @ObservationIgnored private var quietUntil = Date.distantPast
    @ObservationIgnored private var lastTouch = Date.now
    @ObservationIgnored private var last: GameKind?
    @ObservationIgnored private var waveWanted = true

    func cue(for kind: GameKind) -> Cue {
        if let cue = cues[kind] { return cue }
        let cue = Cue()
        cues[kind] = cue
        return cue
    }

    /// The games on the home screen changed: another section, another order, more or fewer players.
    func show(_ games: [GameKind], movable: [GameKind], section: PartyMode) {
        self.section = section
        order = games
        self.movable = Set(movable)
    }

    /// A tile came on screen or left it.
    func setVisible(_ kind: GameKind, in section: PartyMode, _ isVisible: Bool) {
        if isVisible { onScreen[section, default: []].insert(kind) } else { onScreen[section]?.remove(kind) }
    }

    /// The list started or stopped scrolling.
    func setScrolling(_ isScrolling: Bool) {
        scrolling = isScrolling
        touched(quiet: 1.2)
    }

    /// Someone is doing something (dragging a tile, switching section): the icons keep still for `quiet` seconds,
    /// then come back lively.
    func touched(quiet: Double = 2.5) {
        lastTouch = .now
        quietUntil = max(quietUntil, .now.addingTimeInterval(quiet))
    }

    /// The tiles on screen will greet with a wave on the next beat (a new section slid in).
    func wave() { waveWanted = true }

    /// Plays until the task is cancelled (a game covers the home, the app goes to the background, calm motion).
    /// `speed` is Ajustes → Animaciones: «Rápidas» shortens every pause.
    func run(speed: Double) async {
        waveWanted = true
        lastTouch = .now
        while !Task.isCancelled {
            if waveWanted {
                waveWanted = false
                // Lets the tiles settle (entrance, slide, zoom back from a game) before greeting.
                guard await pause(0.6 / speed) else { return }
                for kind in order.filter(visible.contains) {
                    if waveWanted || isQuiet { break }
                    play(kind)
                    guard await pause(0.14 / speed) else { return }
                }
                continue
            }
            guard await pause(Self.rest(idle: Date.now.timeIntervalSince(lastTouch)) / speed) else { return }
            var generator = SystemRandomNumberGenerator()
            guard !isQuiet, let kind = Self.nextSolo(order: order, visible: visible, after: last, using: &generator) else { continue }
            play(kind)
        }
    }

    // MARK: - Choosing

    private var isQuiet: Bool { scrolling || Date.now < quietUntil }

    /// Seconds between two gestures, `idle` seconds after the last touch: lively for a while, then calmer and calmer.
    nonisolated static func rest(idle: TimeInterval) -> Double {
        idle < 20 ? 2.2 : idle < 90 ? 4.5 : 9
    }

    /// The icons that can move now: on screen, in the section showing, with enough players.
    private var visible: Set<GameKind> { (onScreen[section] ?? []).intersection(movable) }

    /// The next icon to move: any tile on screen but the last one and its neighbours (beside, above and below it
    /// in the two columns). With only the last one or its neighbours on screen, any of them but the last; with only
    /// the last, that one; with none, none.
    nonisolated static func nextSolo(order: [GameKind], visible: Set<GameKind>, after last: GameKind?,
                                     using generator: inout some RandomNumberGenerator) -> GameKind? {
        let options = order.filter(visible.contains)
        guard !options.isEmpty else { return nil }
        let lastIndex = last.flatMap(order.firstIndex(of:))
        let far = options.filter { kind in
            guard let lastIndex, let index = order.firstIndex(of: kind) else { return true }
            return abs(index - lastIndex) > 2
        }
        let pool = far.isEmpty ? options.filter { $0 != last } : far
        return (pool.isEmpty ? options : pool).randomElement(using: &generator)
    }

    private func play(_ kind: GameKind) {
        last = kind
        cue(for: kind).plays += 1
    }

    /// Sleeps; false once the task is cancelled.
    private func pause(_ seconds: Double) async -> Bool {
        (try? await Task.sleep(for: .seconds(seconds))) != nil
    }
}
