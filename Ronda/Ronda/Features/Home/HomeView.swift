import SwiftData
import SwiftUI

struct ActiveGame: Identifiable, Hashable {
    let kind: GameKind
    let mode: PartyMode
    var id: String { "\(mode.rawValue)-\(kind.rawValue)" }
}

/// What is open over the home screen. An object of its own, not state of the screen: opening a game or a sheet redraws
/// only what presents it, never the grid of tiles underneath, right when the zoom starts and every frame counts.
///
/// One thing at a time: iOS closes the app if a game still growing out of its tile, or shrinking back into it, has to make room for another one,
/// and two quick fingers are enough for that. What is asked for while something is there waits until it has gone.
@MainActor
@Observable
final class HomeRoute: SaidTwice {
    enum Sheet: String, Identifiable {
        case players, scoreboard, settings
        /// What everybody has to agree on before Mezcla.
        case mixing
        var id: String { rawValue }
    }

    private(set) var game: ActiveGame? { didSet { said(\.game) } }
    private(set) var sheet: Sheet? { didSet { said(\.sheet) } }
    /// What has been closed can still be seen, on its way out.
    @ObservationIgnored private var leaving = false
    /// What somebody has touched in the meantime, and until when it still matters; always, without an hour.
    @ObservationIgnored private var next: (open: @MainActor () -> Void, until: ContinuousClock.Instant?)?
    /// Goes up with everything that opens: whoever has been waiting knows whether it still matters.
    @ObservationIgnored private var turn = 0
    /// Lies in what is open: in no window, there is nothing to be seen of it.
    @ObservationIgnored fileprivate(set) weak var content: UIView?
    @ObservationIgnored private var watch: Task<Void, Never>?

    func open(_ game: ActiveGame) {
        // The same tile twice.
        guard game != self.game else { return }
        inTurn { [weak self] in self?.game = game }
    }

    func open(_ sheet: Sheet) {
        guard sheet != self.sheet else { return }
        inTurn { [weak self] in self?.sheet = sheet }
    }

    /// What is open sets off.
    func close() {
        guard game != nil || sheet != nil else { return }
        game = nil
        sheet = nil
        leaving = true
        // iOS says when it has gone. If it ever forgot, the home could not stay shut for that.
        let closed = turn
        Task {
            try? await Task.sleep(for: .seconds(1.5))
            if turn == closed { settle() }
        }
        clearTheWay()
    }

    /// With several fingers on a game that is closing (one on the cross, another one on its way down), iOS may take it for closed and leave its
    /// screen up all the same: empty, clear, and with every finger for itself. The home could be seen, and nothing in it answered any more. A tile
    /// touched meanwhile is no better: its game cannot come in over that, and only the home knows that it should be there.
    private func clearTheWay() {
        watch?.cancel()
        watch = Task {
            var idle = 0
            for _ in 0..<240 {
                guard (try? await Task.sleep(for: .seconds(0.25))) != nil else { return }
                let open = game != nil || sheet != nil
                if open, content?.window != nil { return }
                guard let left = UIApplication.shared.frontWindow?.rootViewController?.presentedViewController else { return }
                // On its way, it goes by itself. Several times in a row not going anywhere, it never will.
                let busy = left.isBeingDismissed || left.transitionCoordinator != nil || left.presentedViewController != nil
                idle = busy ? 0 : idle + 1
                guard idle >= (open ? 4 : 2) else { continue }
                left.dismiss(animated: false)
                idle = 0
                if open { return comeInAgain() }
            }
        }
    }

    /// What should be open, once more from the start.
    private func comeInAgain() {
        let (game, sheet) = (game, sheet)
        self.game = nil
        self.sheet = nil
        leaving = true
        next = ({ [weak self] in self?.game = game; self?.sheet = sheet }, nil)
        let closed = turn
        Task {
            try? await Task.sleep(for: .seconds(0.3))
            if turn == closed { settle() }
        }
    }

    /// It is no longer on screen. What was waiting comes in right after, once SwiftUI has finished with the one that has gone.
    func gone() {
        let closed = turn
        Task { if turn == closed { settle() } }
    }

    private func inTurn(_ open: @escaping @MainActor () -> Void) {
        guard game == nil, sheet == nil, !leaving else {
            // Closed with a finger, a game only says so at the end: a tile touched just before counts too. One touched while it was opening
            // doesn't, and must not come up when it closes, a whole game later.
            next = (open, leaving ? nil : .now + .seconds(0.8))
            return
        }
        comeIn(open)
    }

    private func comeIn(_ open: @MainActor () -> Void) {
        turn += 1
        open()
        clearTheWay()
    }

    private func settle() {
        guard leaving else { return }
        leaving = false
        defer { next = nil }
        guard let next else { return }
        if let until = next.until, until < .now { return }
        comeIn(next.open)
    }
}

struct HomeView: View {
    @Environment(PartySession.self) private var session
    @Environment(\.calmMotion) private var reduceMotion
    @Namespace private var zoom
    @State private var tilesVisible: Bool
    @State private var route = HomeRoute()
    /// Decides which game icon moves, and when.
    @State private var conductor = IconConductor()
    /// The group has just accepted the Hot section: its card leaves like a page turned, and the games come in.
    @State private var consentAccepted = false
    /// What is already made. The section showing comes first; the other one little by little while nobody needs the phone or, at the
    /// latest, as soon as a finger lands on the picker: by the time it lets go the page is ready, and all that is left is to slide it in.
    @State private var supply: TileSupply
    /// Where the list is. The header and the picker stay there when a much shorter section comes in.
    @State private var place = ListPlace()

    /// - Parameters:
    ///   - arrivesWhole: made beforehand to slide in as a page, with every tile already in its place. Opening the app, the tiles rise one
    ///     after another instead.
    ///   - supply: what is already made, for the bench.
    init(arrivesWhole: Bool = false, supply: TileSupply = TileSupply()) {
        _tilesVisible = State(initialValue: arrivesWhole)
        _supply = State(initialValue: supply)
    }

    var body: some View {
        let mode = session.mode
        ZStack {
            HomeBackground(mode: mode)

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    HomeStats(route: route, hotReady: supply.sections.contains(.hot)).appearAnimation(order: 1)
                    modePicker.appearAnimation(order: 2)
                    // Each section is a page: what belongs to it (Suave/Fiesta, the Hot cards, the games) slides
                    // in and out with it, as one piece. Both are always there, side by side: changing section only moves
                    // them. Nothing is made at that moment, and no pane of glass is ever faded.
                    SectionPages {
                        if mode == .normal || supply.sections.contains(.normal) {
                            page(.normal)
                                .modifier(SectionPage(section: .normal, showing: mode == .normal))
                        }
                        if mode == .hot || supply.sections.contains(.hot) {
                            if !session.canUseHot || !session.hotUnlocked {
                                hotWarning
                                    .modifier(SectionPage(section: .hot, showing: mode == .hot, leaving: consentAccepted ? .normal : nil))
                            }
                            // While the group reads the warning, the games get ready beside it: accepting only has to slide them in.
                            if session.canUseHot {
                                page(.hot)
                                    .modifier(SectionPage(section: .hot, showing: mode == .hot && session.hotUnlocked))
                            }
                        }
                    }
                }
                .padding(.horizontal, Metrics.gutter)
                .padding(.bottom, 32)
                .modifier(HeldInPlace(place: place))
            }
            .scrollIndicators(.hidden)
            // Whatever moves as the section changes has a pace of its own (`motion`). The height of the list just changes: nobody
            // sees it, and stretching it little by little would lay out the list again on every frame of the slide. Said on the
            // list itself and not on what it holds, or it would still follow the spring of the picker, which goes a little past its
            // end: for an instant the content was too short, and the header came down some twenty points.
            .animation(nil, value: mode)
            // The icons keep still while the list moves.
            .onScrollPhaseChange { _, phase in
                conductor.setScrolling(phase.isScrolling)
                if phase == .interacting, mode == .normal || session.hotUnlocked { supply.complete(mode) }
            }

            HomeVeil(mode: mode)
        }
        .background { FingerWatch(fingers: conductor.fingers).frame(width: 1, height: 1) }
        .onChange(of: consentAccepted) { _, accepted in
            guard accepted else { return }
            supply.need(.hot)
            withAnimation(.page) { session.hotUnlocked = true }
        }
        .onChange(of: mode, initial: true) { prepare(mode) }
        .modifier(HomeStock(route: route, supply: supply, conductor: conductor))
        .modifier(HomeIcons(route: route, conductor: conductor))
        .modifier(HomePresentations(route: route, zoom: zoom))
        .modifier(MixConsent(route: route))
        .onAppear {
            guard !tilesVisible else { return }
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.5)) { tilesVisible = true }
        }
    }

    // MARK: - Sections

    /// `section` may be about to show. Hot starts with its warning, if nobody has accepted it yet: its games can wait until it has been read.
    private func prepare(_ section: PartyMode) {
        if section == .hot && !session.hotUnlocked { supply.start(section) } else { supply.need(section) }
    }

    private func page(_ section: PartyMode) -> some View {
        GamesPage(mode: section, settled: tilesVisible, route: route, conductor: conductor, supply: supply, zoom: zoom)
    }

    /// What stands before the games of Hot until the group says yes.
    @ViewBuilder private var hotWarning: some View {
        if session.canUseHot {
            HotConsentCard {
                // The card first learns how it will leave, by the left, like a page turned; the games come in on the next update.
                consentAccepted = true
            }
        } else {
            lockedHot
        }
    }

    private var header: some View {
        let hot = session.mode == .hot
        let ready = supply.sections.contains(.hot)
        return HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                ModeFaces(hot: hot, hotReady: ready) { hot in
                    Text("Ronda")
                        .font(.system(size: 40, weight: .black, design: .rounded))
                        .gradientText(hot ? [Neon.rose, Neon.crimson] : [Neon.magenta, Neon.cyan])
                }
                ModeFaces(hot: hot, hotReady: ready) { hot in
                    Text(hot ? "Modo Hot · solo adultos" : "La fiesta empieza aquí")
                        .font(.subheadline)
                        .foregroundStyle(.quiet)
                }
            }
            Spacer()
            GlassGroup(spacing: 8) {
                HStack(spacing: 8) {
                    HeaderIconButton(symbol: "person.2.fill", label: "Jugadores", id: "home.players",
                                     hot: hot, hotReady: ready) { route.open(.players) }
                    HeaderIconButton(symbol: "trophy.fill", label: "Marcador", id: "home.scoreboard",
                                     hot: hot, hotReady: ready) { route.open(.scoreboard) }
                    HeaderIconButton(symbol: "gearshape.fill", label: "Ajustes", id: "home.settings",
                                     hot: hot, hotReady: ready) { route.open(.settings) }
                }
            }
        }
        .padding(.top, 8)
    }

    /// Normal ⇄ Hot on Liquid Glass: the tinted lens glides to the chosen section and takes its colours.
    private var modePicker: some View {
        @Bindable var session = session
        return GlassSegmented(options: PartyMode.allCases, selection: $session.mode,
                              title: \.title, symbol: { $0.symbol },
                              colors: { $0 == .hot ? [Neon.crimson, Neon.magenta] : [Neon.violet, Neon.cyan] },
                              identifier: { "mode.\($0.rawValue)" },
                              touched: {
                                  PartyMode.allCases.forEach(prepare)
                                  place.hold()
                              })
            .background { ListAnchor(place: place).frame(width: 1, height: 1) }
    }

    private var lockedHot: some View {
        VStack(spacing: 12) {
            Image(systemName: "lock.fill").font(.largeTitle).foregroundStyle(Neon.crimson)
                .accessibilityHidden(true)
            Text("El apartado Hot es solo para mayores de edad.")
                .font(.headline)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .neonCard([Neon.crimson, Neon.magenta])
    }
}

/// Where the list of the home is. When a section shorter than the screen comes in (the warning of Hot, a home with only a few
/// games), a list that is down a little would have nothing left to scroll and would drop to its end from one frame to the next,
/// header and all, while the page slides in.
@MainActor
@Observable
private final class ListPlace: SaidTwice {
    /// The content is never shorter than this.
    private(set) var floor: CGFloat = 0 { didSet { said(\.floor) } }
    /// Something inside the list, to get to it.
    @ObservationIgnored weak var anchor: UIView?

    /// A finger is on the picker: another section may be about to come in, and the content has to measure enough for the list to stay
    /// where it is, read from the list itself.
    func hold() {
        var view = anchor
        while let inner = view, !(inner is UIScrollView) { view = inner.superview }
        guard let list = view as? UIScrollView else { return }
        let needed = min(list.contentSize.height, list.contentOffset.y + list.bounds.height - list.adjustedContentInset.bottom)
        if floor != needed { floor = needed }
    }
}

/// Unseen, inside the list: through it, `ListPlace` finds the list.
private struct ListAnchor: UIViewRepresentable {
    let place: ListPlace

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        place.anchor = view
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {}
}

/// Reads the place of the list by itself: holding it lays out the list again, and redraws nothing in it.
private struct HeldInPlace: ViewModifier {
    let place: ListPlace

    func body(content: Content) -> some View {
        content.frame(minHeight: place.floor, alignment: .top)
    }
}

/// The sections of the home, one over another: as tall as the one that shows, whatever the others measure.
private struct SectionPages: Layout {
    /// Marks the section that shows. While the warning of Hot leaves it still says so, and it is the last one that counts.
    struct Showing: LayoutValueKey {
        static let defaultValue = false
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        subviews.last { $0[Showing.self] }?.sizeThatFits(proposal) ?? .zero
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for page in subviews {
            page.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(width: bounds.width, height: nil))
        }
    }
}

/// A section in its place beside the other, in the order of the picker above them: Normal on the left, Hot on the right.
/// The one that does not show waits just off screen, still and out of reach.
private struct SectionPage: ViewModifier {
    let section: PartyMode
    let showing: Bool
    /// Taken away for good (the warning of Hot, once accepted), it goes where this other section waits.
    var leaving: PartyMode?
    /// It has finished leaving. Until then only its drawing had moved (see `PageShift`); now it really gets out of the way, once: whoever
    /// asks where its tiles are (the conductor of the icons, a finger that holds one) finds them off the screen.
    @State private var parked = true
    @Environment(\.calmMotion) private var calmMotion
    @Environment(\.motionSpeed) private var speed

    func body(content: Content) -> some View {
        content
            .keptStill(!showing)
            // With calm motion they fade in place instead.
            .modifier(PageShift(points: showing || calmMotion ? 0 : PageShift.offScreen(section)).ignoredByLayout())
            .opacity(showing || !calmMotion ? 1 : 0)
            // The pace is the page's own: the lens of the picker bounces as it lands, a whole screen of cards must not.
            .motion(calmMotion ? .smooth(duration: 0.2) : .page, value: showing)
            .offset(x: showing || !parked ? 0 : PageShift.offScreen(section))
            .animation(nil, value: showing)
            .task(id: showing) {
                guard !showing else { return parked = false }
                guard (try? await Task.sleep(for: .seconds(1))) != nil else { return }
                parked = true
            }
            .allowsHitTesting(showing)
            .accessibilityHidden(true, isEnabled: !showing)
            .transition(arrival)
            .layoutValue(key: SectionPages.Showing.self, value: showing)
    }

    /// Made in the very change that shows it (VoiceOver chose it, with no finger on the picker), it comes in all the same.
    private var arrival: AnyTransition {
        .modePage(showing ? leaving ?? section : nil, calm: calmMotion, speed: speed)
    }
}

/// One section of the home: Suave/Fiesta (Normal only, and only for adults) and its games. A view of its own that only reads what its tiles
/// show: whatever opens over the home screen, or happens in a game, leaves it as it is, and so does the change of section.
private struct GamesPage: View {
    let mode: PartyMode
    /// The home has appeared: the tiles are in their places (they rise one after another the first time).
    let settled: Bool
    let route: HomeRoute
    let conductor: IconConductor
    let supply: TileSupply
    let zoom: Namespace.ID

    @Environment(PartySession.self) private var session
    @Environment(\.calmMotion) private var reduceMotion
    /// The tile on its way to another place.
    @State private var drag = TileDrag()

    var body: some View {
        let games = session.shownGames(for: mode)
        let movable = games.filter { session.players.count >= $0.minimumPlayers }
        VStack(alignment: .leading, spacing: 20) {
            // For somebody under 18 there is nothing to choose: Fiesta is only for adults.
            if mode == .normal, session.canUseHot {
                // The first time it comes in with the rest, between the picker above and the tiles (it stood there alone
                // while everything else was still on its way).
                intensityPicker
                    .opacity(settled ? 1 : 0)
                    .posed(y: settled || reduceMotion ? 0 : 16, scale: settled || reduceMotion ? 1 : 0.96)
                    .motion(reduceMotion ? nil : .spring(duration: 0.55, bounce: 0.2).delay(0.18), value: settled)
            }
            // One container for every tile, like the stats above: the glass of the whole grid is drawn in one pass
            // while it scrolls, instead of one pass per tile. Its spacing is well under the gap, so tiles never melt.
            GlassGroup(spacing: 4) {
                tiles(games)
            }
            // Hold a tile and take it to the place of another: the rest make room, live.
            .movesGames(drag, session: session, calm: reduceMotion, conductor: conductor,
                        isOpen: { session.mode == mode && (mode == .normal || session.hotUnlocked) },
                        order: { session.shownGames(for: mode) }) { kind in
                // The same tile, painted: glass can't pass over the glass of the others, nor go so lightly after a finger.
                GameTile(kind: kind, mode: mode, enabled: session.players.count >= kind.minimumPlayers, mixed: mode == .normal && session.mixes && kind.mixes,
                         lexicon: session.lexicon, solid: true)
                    .background { RoundedRectangle(cornerRadius: GameTile.radius, style: .continuous).fill(Neon.canvas) }
                    .environment(\.paintedPanes, true)
            }
            // Over the line below too, when it goes that far.
            .zIndex(1)
            // The first time, the whole grid lights up at once while each tile rises to its place. On the container, never
            // on one tile: see `tiles`.
            .opacity(settled ? 1 : 0)
            .motion(reduceMotion ? nil : .easeOut(duration: 0.3), value: settled)
            Label("Mantén pulsado un juego y arrástralo para cambiarlo de sitio.", systemImage: "hand.draw.fill")
                .font(.footnote)
                .foregroundStyle(.quiet)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("home.reorderHint")
        }
        .onChange(of: [games, movable], initial: true) { conductor.show(games, movable: movable, in: mode) }
    }

    private var intensityPicker: some View {
        @Bindable var session = session
        return GlassSegmented(options: Intensity.allCases, selection: $session.intensity, compact: true,
                              title: \.title, symbol: { $0.symbol },
                              colors: { option in
                                  switch option {
                                  case .soft: [Neon.cyan, Neon.violet]
                                  case .party: [Neon.magenta, Neon.violet]
                                  case .mix: [Neon.magenta, Neon.crimson]
                                  }
                              },
                              identifier: { "intensity.\($0.rawValue)" })
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("home.intensity")
    }

    /// The container draws the glass of every tile and follows where each one goes, but not its size nor its opacity: a
    /// tile here only ever moves. Scaled, it would leave the edge of its own glass sticking out behind it.
    private func tiles(_ games: [GameKind]) -> some View {
        let mixes = mode == .normal && session.mixes
        return EvenGrid(columns: .fixed(2), spacing: 12, places: drag.places) {
            ForEach(Array(games.enumerated()), id: \.element) { index, kind in
                TilePlace(index: index, supply: supply, tile: HomeTile(kind: kind, mode: mode, index: index, mixed: mixes && kind.mixes,
                                                                       enabled: session.players.count >= kind.minimumPlayers,
                                                                       lexicon: session.lexicon, settled: settled,
                                                                       route: route, conductor: conductor, drag: drag, zoom: zoom))
                    // Retos comes and goes with Mezcla, and the rest make room for it.
                    .transition(.pose(y: reduceMotion ? 0 : 26, fades: true))
            }
        }
    }
}

/// A cell of the grid: its tile, or the room for it for as long as it takes to be made (see `TileSupply`). A view of its own: one more tile
/// changes nothing in the others.
private struct TilePlace: View {
    let index: Int
    let supply: TileSupply
    let tile: HomeTile

    var body: some View {
        // At once, whatever else is moving: for an instant there would be both, and the grid would have a cell too many.
        if index < supply.count(in: tile.mode) {
            tile.transition(.identity)
        } else {
            TileRoom().transition(.identity)
        }
    }
}

/// As tall as a tile.
private struct TileRoom: View {
    @ScaledMetric(relativeTo: .title3) private var height = GameTile.height

    var body: some View {
        Color.clear.frame(height: height + 2 * GameTile.padding)
    }
}

/// A tile of the home and everything it does: it opens its game, it is dragged to another place, it tells whether it can be seen.
private struct HomeTile: View {
    let kind: GameKind
    let mode: PartyMode
    let index: Int
    /// Mezcla: it has cards of Hot too.
    let mixed: Bool
    let enabled: Bool
    let lexicon: Lexicon
    let settled: Bool
    let route: HomeRoute
    let conductor: IconConductor
    let drag: TileDrag
    let zoom: Namespace.ID

    @Environment(PartySession.self) private var session
    @Environment(\.calmMotion) private var reduceMotion

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: GameTile.radius, style: .continuous)
        let game = ActiveGame(kind: kind, mode: mode)
        Button {
            // A finger that was moving a tile does nothing else.
            guard drag.kind == nil else { return }
            Haptics.tap(.medium)
            conductor.open(kind)
            route.open(game)
        } label: {
            GameTile(kind: kind, mode: mode, enabled: enabled, mixed: mixed, lexicon: lexicon, cue: conductor.cue(for: kind, in: mode))
                // What grows into the game carries the tile's own colour and corners (its glass stays in the
                // grid, with the container), so the whole tile seems to lift off and to land back.
                .matchedTransitionSource(id: game.id, in: zoom) { source in
                    source
                        .background((kind.gradient(for: mode).first ?? Neon.violet).mix(with: Neon.canvas, by: 0.7))
                        .clipShape(shape)
                }
        }
        .buttonStyle(GlassKeyStyle())
        // The whole tile and nothing else, for a finger and for VoiceOver alike.
        .contentShape([.interaction, .accessibility], shape)
        .disabled(!enabled)
        .movable(kind, drag: drag, session: session, calm: reduceMotion) { session.shownGames(for: mode) }
        // Only a tile most of which can be seen ever moves its icon.
        .onScrollVisibilityChange(threshold: 0.6) { conductor.setVisible(kind, in: mode, $0) }
        .accessibilityIdentifier("game.\(mode.rawValue).\(kind.rawValue)")
        // Staggered entrance the first time the home appears: each tile rises into place after the one before.
        .offset(y: settled || reduceMotion ? 0 : 48 + CGFloat(index) * 10)
        .motion(reduceMotion ? nil : .spring(duration: 0.55, bounce: 0.18).delay(Double(index) * 0.035), value: settled)
    }
}

/// The night behind the home: cool lights in Normal, warm ones in Hot. Both are drawn once and stay as they are;
/// switching only fades the warm one over the other, instead of painting the whole screen again on every frame while
/// two pages of glass slide on top.
private struct HomeBackground: View {
    let mode: PartyMode

    static let normal = [Neon.violet, Neon.cyan]
    static let hot = [Neon.crimson, Neon.magenta]

    var body: some View {
        ZStack {
            NightBackground(colors: Self.normal)
            NightBackground(colors: Self.hot)
                .opacity(mode == .hot ? 1 : 0)
        }
        .motion(.smooth(duration: 0.5), value: mode)
    }
}

/// The same night in front of the list, only as far down as the clock goes (see `NightVeil`).
private struct HomeVeil: View {
    let mode: PartyMode

    var body: some View {
        ZStack {
            NightVeil(colors: HomeBackground.normal)
                .opacity(mode == .hot ? 0 : 1)
            NightVeil(colors: HomeBackground.hot)
                .opacity(mode == .hot ? 1 : 0)
        }
        .motion(.smooth(duration: 0.5), value: mode)
    }
}

/// The game or the sheet open over the home. A modifier of its own: it is the only thing redrawn when one opens.
private struct HomePresentations: ViewModifier {
    let route: HomeRoute
    let zoom: Namespace.ID

    func body(content: Content) -> some View {
        content
            // Under a game or a sheet nothing moves: the phone never animates what nobody can see.
            .keptStill(route.game != nil || route.sheet != nil)
            .fullScreenCover(item: Binding { route.game } set: { if $0 == nil, route.game != nil { route.close() } }, onDismiss: { route.gone() }) { game in
                // Native zoom: the tile grows into the game and shrinks back when closing.
                GameRouter(game: game)
                    .background { Sighting(route: route) }
                    .navigationTransition(.zoom(sourceID: game.id, in: zoom))
            }
            .sheet(item: Binding { route.sheet } set: { if $0 == nil, route.sheet != nil { route.close() } }, onDismiss: { route.gone() }) { sheet in
                HomeSheet(sheet: sheet) { route.close() }
                    .background { Sighting(route: route) }
            }
    }
}

/// Mezcla has cards of Hot, so it asks for the same as Hot the first time. Closed without a yes, the picker goes back to where it was.
private struct MixConsent: ViewModifier {
    let route: HomeRoute
    @Environment(PartySession.self) private var session
    @State private var before = Intensity.party
    @State private var asked = false

    private struct Moment: Equatable {
        let intensity: Intensity
        let accepted: Bool
        /// Nothing is open over the home.
        let free: Bool
    }

    func body(content: Content) -> some View {
        content.onChange(of: Moment(intensity: session.intensity, accepted: session.hotUnlocked, free: route.game == nil && route.sheet == nil)) { old, new in
            if new.intensity != old.intensity {
                if new.intensity == .mix { before = old.intensity }
                asked = false
            }
            guard new.intensity == .mix, !new.accepted, new.free else { return }
            if asked {
                withAnimation(.lens) { session.intensity = before }
            } else {
                asked = true
                route.open(.mixing)
            }
        }
    }
}

/// Tells the home that what it has opened is really there.
private struct Sighting: UIViewRepresentable {
    let route: HomeRoute

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: UIView, context: Context) { route.content = view }
}

/// What opens from the header of the home.
struct HomeSheet: View {
    let sheet: HomeRoute.Sheet
    let close: () -> Void
    @Environment(PartySession.self) private var session

    var body: some View {
        Group {
            switch sheet {
            case .players:
                NavigationStack {
                    PlayersView()
                        .toolbar {
                            ToolbarItem(placement: .confirmationAction) {
                                Button("Listo", action: close)
                            }
                        }
                }
            case .scoreboard:
                ScoreboardView()
            case .settings:
                SettingsView()
                    .modelContainer(CardStore.container)
            case .mixing:
                MixingSheet(close: close)
            }
        }
        // Each sheet is a root of its own: it gets the display settings (Animaciones, Luz tenue…) again.
        .displaySettings(session)
    }
}

/// Lets the game icons play only while the home screen is really in front: not under a game or a sheet, not in the
/// background, never when nothing may move by itself (`idleMotion`). Each time it comes back, and each time a section
/// slides in, a wave says hello.
private struct HomeIcons: ViewModifier {
    let route: HomeRoute
    let conductor: IconConductor
    @Environment(PartySession.self) private var session
    @Environment(\.idleMotion) private var idleMotion
    @Environment(\.motionSpeed) private var speed
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        let playing = route.game == nil && route.sheet == nil && idleMotion && scenePhase == .active
        // The section whose icons play; none while they must not, nor while the warning of Hot stands before its games.
        let section = playing && (session.mode == .normal || session.hotUnlocked) ? session.mode : nil
        content.task(id: section) {
            guard let section else { return }
            await conductor.run(in: section, speed: speed.symbolSpeed)
        }
    }
}

/// Makes the tiles that are missing while the home is in front and has settled. Under a game or a sheet, and while it waits for its turn or
/// for the app to come back, it lets the phone be.
private struct HomeStock: ViewModifier {
    let route: HomeRoute
    let supply: TileSupply
    let conductor: IconConductor
    @Environment(PartySession.self) private var session
    @Environment(TipJar.self) private var tips
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.pageTurn) private var turn

    /// What there is to do; nothing while it has to wait.
    private struct Order: Equatable {
        let sections: [PartyMode]
        let games: [PartyMode: Int]
    }

    func body(content: Content) -> some View {
        content.task(id: order) {
            guard let order, (try? await Task.sleep(for: .seconds(0.9))) != nil else { return }
            await supply.fill(order.sections, games: order.games) { conductor.fingers.down == 0 }
            // The bench measures what things take the first time, and the UI tests go straight to what they open.
            guard !Task.isCancelled, !LaunchOptions.isUnitTesting, !LaunchOptions.holdsStill else { return }
            // Of the games of both sections, once: they are the same screens.
            let games = order.sections.flatMap { section in session.shownGames(for: section).map { ActiveGame(kind: $0, mode: section) } }
            let pieces = Rehearsal.pieces(games: games, warnsOfHot: session.canUseHot && !session.hotUnlocked)
            await Rehearsal.run(pieces, session: session, tips: tips) { conductor.isResting }
        }
    }

    private var order: Order? {
        guard route.game == nil, route.sheet == nil, scenePhase == .active, turn?.waiting != true else { return nil }
        // The one that shows goes first. Whoever never looks into Hot has no use for its games: they are only made once somebody does.
        let hot = session.canUseHot && (session.hotUnlocked || session.mode == .hot)
        let sections: [PartyMode] = !hot ? [.normal] : session.mode == .hot ? [.hot, .normal] : [.normal, .hot]
        return Order(sections: sections, games: Dictionary(uniqueKeysWithValues: sections.map { ($0, session.shownGames(for: $0).count) }))
    }
}

/// Something that looks one way in Normal and another in Hot. The Hot one is made as soon as it may be needed, over the other,
/// and from then on changing section only fades them. Colours and words that turn into others little by little are drawn
/// again on every frame, right while two whole pages slide under them.
private struct ModeFaces<Face: View>: View {
    let hot: Bool
    /// A finger has landed on the picker, or Hot has already been seen.
    let hotReady: Bool
    @ViewBuilder let face: (_ hot: Bool) -> Face

    var body: some View {
        ZStack(alignment: .leading) {
            face(false)
                .opacity(hot ? 0 : 1)
                .accessibilityHidden(true, isEnabled: hot)
            if hot || hotReady {
                face(true)
                    .opacity(hot ? 1 : 0)
                    .accessibilityHidden(true, isEnabled: !hot)
            }
        }
        .motion(.smooth(duration: 0.3), value: hot)
    }
}

/// A round glass button of the home bar. Its icon plays its gesture on every tap (the people hop, the trophy is held
/// up, the gear turns), with the tap count kept here: a tap never recalculates the home screen.
private struct HeaderIconButton: View {
    let symbol: String
    let label: String
    let id: String
    let hot: Bool
    let hotReady: Bool
    let action: () -> Void
    @State private var taps = 0

    var body: some View {
        Button {
            taps += 1
            action()
        } label: {
            // The icons follow the section: violet at night, rose in Hot (never violet on the red background).
            ModeFaces(hot: hot, hotReady: hotReady) { hot in
                Image(systemName: symbol)
                    .iconInk((hot ? Neon.rose : Neon.violet).ink)
            }
            .font(.headline)
            .frame(width: 24, height: 24)
            .iconMotion(.fitting(symbol), trigger: taps)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }
}

/// Players, the tally and whose turn it is, in three small neon tiles. While a game or a sheet covers the home they keep
/// saying what they said, so a sip given there redraws nothing here; once it gets out of the way, the numbers roll to
/// the new ones, where everybody can see them.
private struct HomeStats: View {
    let route: HomeRoute
    /// Hot has been seen, or is about to be: its colours are made ready (see `ModeFaces`).
    let hotReady: Bool
    @Environment(PartySession.self) private var session
    /// What the tiles say.
    @State private var shown: Facts?

    var body: some View {
        let news = route.game == nil && route.sheet == nil ? Facts(session) : nil
        let facts = shown ?? news ?? Facts(session)
        // One family of colours per section: cool neons in Normal, warm ones in Hot.
        let hot = session.mode == .hot
        let ready = hot || hotReady
        let firstName = facts.turn.split(separator: " ").first.map(String.init)
        GlassGroup(spacing: 0) {
            HStack(spacing: 10) {
                StatTile(value: "\(facts.players)", label: "Jugadores", symbol: "person.2.fill",
                         colors: [Neon.cyan, Neon.violet], hotColors: ready ? [Neon.rose, Neon.crimson] : nil, hot: hot)
                StatTile(value: "\(facts.total)", label: facts.unit, symbol: facts.sober ? "star.fill" : "drop.fill",
                         colors: [Neon.violet, Neon.magenta], hotColors: ready ? [Neon.magenta, Neon.rose] : nil, hot: hot)
                StatTile(value: facts.turn, label: "Le toca", symbol: "sparkles",
                         colors: [Neon.magenta, Neon.cyan], hotColors: ready ? [Neon.orange, Neon.magenta] : nil, hot: hot,
                         compactValue: firstName == facts.turn ? nil : firstName)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home.stats")
        .task(id: news) {
            guard let news, news != shown else { return }
            // The game shrinks back into its tile, the sheet goes down: then.
            if shown != nil, !LaunchOptions.holdsStill, (try? await Task.sleep(for: .milliseconds(420))) == nil { return }
            withAnimation(.snappy) { shown = news }
        }
    }

    private struct Facts: Equatable {
        let players: Int
        let total: Int
        let unit: String
        let sober: Bool
        let turn: String

        @MainActor
        init(_ session: PartySession) {
            players = session.players.count
            total = session.ledger.total(for: session.players)
            unit = session.lexicon.unitTitle
            sober = session.soberMode
            turn = session.currentPlayer?.name ?? "—"
        }
    }
}

struct GameTile: View {
    let kind: GameKind
    let mode: PartyMode
    let enabled: Bool
    var mixed = false
    var lexicon = Lexicon(soberMode: false)
    /// The home screen's conductor tells the icon when to move.
    var cue: IconConductor.Cue?
    /// It lies over others (see `NeonCard.solid`).
    var solid = false
    static let height: CGFloat = 150, padding: CGFloat = 16, radius: CGFloat = 22
    /// Every tile is as tall as the rest, and all of them grow with the size of the text.
    @ScaledMetric(relativeTo: .title3) private var height = GameTile.height
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.calmMotion) private var calmMotion

    var body: some View {
        let colors = kind.gradient(for: mode)
        VStack(alignment: .leading, spacing: 10) {
            // Every game makes its own gesture when its turn comes: the hand waves, the roulette turns, the eye blinks.
            // A game that needs more players stays still, like its faded tile.
            NeonBadge(symbol: kind.symbol, colors: colors, motion: enabled ? kind.iconMotion : nil, cue: enabled ? cue : nil)
            Spacer(minLength: 0)
            Text(kind.title)
                .font(.headline)
                .foregroundStyle(.primary)
                .multilineTextAlignment(.leading)
                // Whole at any size of the letters: from the big ones up they shrink as much as it takes.
                .lineLimit(2)
                .minimumScaleFactor(0.4)
            Text(enabled ? lexicon.adapt(kind.tagline) : "Mínimo \(kind.minimumPlayers) jugadores")
                .font(.caption)
                .foregroundStyle(.quiet)
                .multilineTextAlignment(.leading)
                .lineLimit(typeSize > .xLarge ? 3 : 2)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, minHeight: height, alignment: .topLeading)
        .overlay(alignment: .topTrailing) {
            if mixed { HotSeal(size: 26).transition(.pop(calm: calmMotion)) }
        }
        .background(alignment: .bottomTrailing) {
            CornerSymbol(symbol: kind.symbol, colors: colors, size: 76, strength: 0.10, angle: -14, lean: CGSize(width: 8, height: 8))
        }
        // A game that needs more players fades its contents and its colours, never the glass itself: a faded pane of
        // glass is drawn off screen again on every frame of the scroll.
        .opacity(enabled ? 1 : 0.45)
        .neonCard(enabled ? colors : colors.map { $0.opacity(0.35) }, radius: Self.radius, padding: Self.padding, glow: enabled && !solid ? 0.22 : 0, solid: solid)
        .accessibilityElement(children: .combine)
    }
}

/// «Mezcla», the first time: what it is, and what everybody has to agree on.
struct MixingSheet: View {
    let close: () -> Void
    @Environment(PartySession.self) private var session
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        // With big letters it is taller than the screen: then it scrolls.
        ScrollView { page }
            .scrollBounceBehavior(.basedOnSize)
            .overlay(alignment: .topTrailing) {
                Button(action: close) {
                    Image(systemName: "xmark").font(.headline).frame(width: 24, height: 24)
                }
                .buttonStyle(.glass)
                .buttonBorderShape(.circle)
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .accessibilityLabel("Cerrar")
                .accessibilityIdentifier("mixing.close")
                .padding(.top, 24)
                .padding(.trailing, 20)
            }
            .tint(Neon.rose.ink)
            .presentationDragIndicator(.visible)
            .presentationBackground { NightBackground(colors: [Neon.crimson, Neon.violet]) }
            .presentationDetents([detent])
    }

    private var page: some View {
        MixingPage(lexicon: session.lexicon) {
            session.hotUnlocked = true
            withAnimation(.smooth(duration: 0.45)) { session.intensity = .mix }
            close()
        }
    }

    /// As tall as what it says (see `RulesSheet.detent`).
    private var detent: PresentationDetent {
        guard let window = UIApplication.shared.frontWindow else { return .large }
        let host = UIHostingController(rootView: page.environment(session).dynamicTypeSize(typeSize))
        let height = host.sizeThatFits(in: CGSize(width: window.bounds.width - 16, height: .greatestFiniteMagnitude)).height
        return height < window.bounds.height * 0.85 ? .height(height.rounded(.up)) : .large
    }
}

/// What there is to read in it. A view of its own: it is measured by itself before the sheet comes up.
private struct MixingPage: View {
    let lexicon: Lexicon
    let onAccept: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 14) {
                NeonBadge(symbol: Intensity.mix.symbol, colors: [Neon.magenta, Neon.crimson], motion: nil)
                Text("Mezcla")
                    .font(.title2.weight(.bold))
                    .accessibilityAddTraits(.isHeader)
            }
            // Clear of the cross.
            .padding(.trailing, 48)
            Text("Yo nunca, Verdad o trago y los demás juegos de preguntas, con las de Fiesta y las de Hot en la misma baraja. Las de Hot llevan una llama.")
                .foregroundStyle(.primary.opacity(0.95))
                .fixedSize(horizontal: false, vertical: true)
            HotConsentCard(mixing: true, onAccept: onAccept)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 20)
        .padding(.top, 24)
        .padding(.bottom, 24)
    }
}

struct HotConsentCard: View {
    /// For Mezcla, where Hot comes in among the rest.
    var mixing = false
    let onAccept: () -> Void
    @Environment(PartySession.self) private var session
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The icons grow with their line, and their column with them: with big letters the thumb touched the words.
    @ScaledMetric(relativeTo: .callout) private var iconColumn: CGFloat = 24

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label {
                Text("Antes de entrar")
            } icon: {
                LivingFlame(ink: Neon.rose.ink, size: 20, weight: .bold, growsWith: .title3)
            }
            .font(.title3.weight(.bold))
            .foregroundStyle(Neon.rose.ink)
            VStack(alignment: .leading, spacing: 10) {
                consentLine("person.badge.shield.checkmark.fill", "Todos los que jugáis sois mayores de edad.")
                consentLine("hand.thumbsup.fill", mixing ? "Todo el grupo quiere que salgan cartas de Hot." : "Todo el grupo quiere jugar al modo Hot.")
                consentLine("hand.raised.fill", session.lexicon.adapt("Cualquiera puede pasar de un reto o pregunta: bebe y listo, sin dar explicaciones."))
            }
            // With very big letters the whole sentence does not fit in a small iPhone, however much it shrinks.
            BigButton(title: typeSize.isAccessibilitySize ? "Estamos de acuerdo" : "Todos estamos de acuerdo", symbol: "flame.fill", tint: Neon.crimson, identifier: mixing ? "mixing.accept" : "hot.accept", action: onAccept)
        }
        .neonCard([Neon.crimson, Neon.magenta])
    }

    private func consentLine(_ symbol: String, _ text: String) -> some View {
        // Icons in a fixed column, so every line of text starts at the same place.
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol)
                .foregroundStyle(Neon.rose.ink)
                .font(.callout)
                .frame(width: iconColumn)
                .accessibilityHidden(true)
            Text(text)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
