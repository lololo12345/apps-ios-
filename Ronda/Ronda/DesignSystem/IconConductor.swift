import SwiftUI

/// Conducts the game icons of the home screen, so they move with some sense instead of each on its own clock:
/// - one gesture at a time, never on the tile that just moved nor right next to it;
/// - only tiles that can be seen (most of their surface on screen) ever move;
/// - a wave across the screen when the home shows up or changes section; back from a game, it spreads from the tile of
///   that game, like a drop in water, as the tile lands;
/// - the games nobody has opened yet invite more often than the others;
/// - still while the list scrolls or a tile is being dragged, and for a moment after; the one dropped in a new place
///   settles in with its gesture;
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

    private struct Badge: Hashable {
        let kind: GameKind
        let section: PartyMode
    }

    @ObservationIgnored private var cues: [Badge: Cue] = [:]
    /// The section on screen. Everything about the tiles is kept apart for each one: both are always there, side by side,
    /// with tiles for the same games.
    @ObservationIgnored private var section = PartyMode.normal
    /// The games of each section in the order of the grid, and those that may move (enough players).
    @ObservationIgnored private var orders: [PartyMode: [GameKind]] = [:]
    @ObservationIgnored private var movable: [PartyMode: Set<GameKind>] = [:]
    @ObservationIgnored private var onScreen: [PartyMode: Set<GameKind>] = [:]
    @ObservationIgnored private var isScrolling = false
    @ObservationIgnored private var quietUntil = Date.distantPast
    @ObservationIgnored private var lastTouch = Date.now
    @ObservationIgnored private var last: GameKind?
    @ObservationIgnored private var waveWanted = true
    /// Games opened since the app started.
    @ObservationIgnored private var opened: Set<GameKind> = []
    /// The game just opened: the next wave starts from its tile.
    @ObservationIgnored private var source: GameKind?

    func cue(for kind: GameKind, in section: PartyMode) -> Cue {
        let badge = Badge(kind: kind, section: section)
        if let cue = cues[badge] { return cue }
        let cue = Cue()
        cues[badge] = cue
        return cue
    }

    /// The games of a section changed: another order, more or fewer players.
    func show(_ games: [GameKind], movable: [GameKind], in section: PartyMode) {
        orders[section] = games
        self.movable[section] = Set(movable)
    }

    /// Another section shows.
    func enter(_ section: PartyMode) { self.section = section }

    /// A tile came on screen or left it.
    func setVisible(_ kind: GameKind, in section: PartyMode, _ isVisible: Bool) {
        if isVisible { onScreen[section, default: []].insert(kind) } else { onScreen[section]?.remove(kind) }
    }

    /// The list started or stopped scrolling.
    func setScrolling(_ isScrolling: Bool) {
        self.isScrolling = isScrolling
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

    /// A game opens from its tile.
    func open(_ kind: GameKind) {
        opened.insert(kind)
        source = kind
    }

    /// A tile was dropped in its new place.
    func landed(_ kind: GameKind) {
        Task {
            guard await pause(0.35) else { return }
            play(kind)
        }
    }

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
                let steps = Self.wave(order: order, visible: visible, from: source)
                source = nil
                for step in steps {
                    if waveWanted || isQuiet { break }
                    step.forEach(play)
                    guard await pause(0.14 / speed) else { return }
                }
                continue
            }
            guard await pause(Self.rest(idle: Date.now.timeIntervalSince(lastTouch)) / speed) else { return }
            var generator = SystemRandomNumberGenerator()
            guard !isQuiet,
                  let kind = Self.nextSolo(order: order, visible: visible, after: last, opened: opened, using: &generator) else { continue }
            play(kind)
        }
    }

    // MARK: - Choosing

    private var isQuiet: Bool { isScrolling || Date.now < quietUntil }

    /// Seconds between two gestures, `idle` seconds after the last touch: lively for a while, then calmer and calmer.
    nonisolated static func rest(idle: TimeInterval) -> Double {
        idle < 20 ? 2.2 : idle < 90 ? 4.5 : 9
    }

    private var order: [GameKind] { orders[section] ?? [] }

    /// The icons that can move now: on screen, in the section showing, with enough players.
    private var visible: Set<GameKind> { (onScreen[section] ?? []).intersection(movable[section] ?? []) }

    /// The steps of a wave, and the icons that move in each: the tile it starts from, those round it, those round these…
    /// From no tile in particular, one after another, as they are in the grid.
    nonisolated static func wave(order: [GameKind], visible: Set<GameKind>, from source: GameKind?) -> [[GameKind]] {
        let shown = order.indices.filter { visible.contains(order[$0]) }
        guard let source, visible.contains(source), let start = order.firstIndex(of: source) else { return shown.map { [order[$0]] } }
        // Rows and columns away from the start, in a grid of two columns.
        let rings = Dictionary(grouping: shown) { (index: Int) -> Int in
            let rows: Int = abs(index / 2 - start / 2)
            let columns: Int = abs(index % 2 - start % 2)
            return rows + columns
        }
        return rings.sorted { $0.key < $1.key }.map { ring in ring.value.map { order[$0] } }
    }

    /// The next icon to move: any tile on screen but the last one and its neighbours (beside, above and below it
    /// in the two columns). With only the last one or its neighbours on screen, any of them but the last; with only
    /// the last, that one; with none, none. A game nobody has opened yet has three tickets in the draw; the others, one.
    nonisolated static func nextSolo(order: [GameKind], visible: Set<GameKind>, after last: GameKind?, opened: Set<GameKind> = [],
                                     using generator: inout some RandomNumberGenerator) -> GameKind? {
        let options = order.filter(visible.contains)
        guard !options.isEmpty else { return nil }
        let lastIndex = last.flatMap(order.firstIndex(of:))
        let far = options.filter { kind in
            guard let lastIndex, let index = order.firstIndex(of: kind) else { return true }
            return abs(index - lastIndex) > 2
        }
        let pool = far.isEmpty ? options.filter { $0 != last } : far
        let tickets = (pool.isEmpty ? options : pool).flatMap { Array(repeating: $0, count: opened.contains($0) ? 1 : 3) }
        return tickets.randomElement(using: &generator)
    }

    private func play(_ kind: GameKind) {
        last = kind
        cue(for: kind, in: section).plays += 1
    }

    /// Sleeps; false once the task is cancelled.
    private func pause(_ seconds: Double) async -> Bool {
        (try? await Task.sleep(for: .seconds(seconds))) != nil
    }
}
