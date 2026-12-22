import SwiftData
import SwiftUI

struct ActiveGame: Identifiable, Hashable {
    let kind: GameKind
    let mode: PartyMode
    var id: String { "\(mode.rawValue)-\(kind.rawValue)" }
}

/// What is open over the home screen. An object of its own, not state of the screen: opening a game or a sheet redraws
/// only what presents it, never the grid of tiles underneath, right when the zoom starts and every frame counts.
@MainActor
@Observable
final class HomeRoute {
    enum Sheet: String, Identifiable {
        case players, scoreboard, settings
        var id: String { rawValue }
    }

    var game: ActiveGame?
    var sheet: Sheet?
}

struct HomeView: View {
    @Environment(PartySession.self) private var session
    @Environment(\.calmMotion) private var reduceMotion
    @Environment(\.motionSpeed) private var speed
    @Namespace private var zoom
    @State private var tilesVisible = false
    @State private var route = HomeRoute()
    /// Decides which game icon moves, and when.
    @State private var conductor = IconConductor()
    /// The tile being dragged to another place.
    @State private var drag = TileDrag()
    /// The group has just accepted the Hot section: its card leaves like a page turned, and the games come in.
    @State private var consentAccepted = false

    var body: some View {
        let mode = session.mode
        ZStack {
            HomeBackground(mode: mode)

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    HomeStats(route: route).appearAnimation(order: 1)
                    modePicker.appearAnimation(order: 2)
                    // Each section is a page: what belongs to it (Suave/Fiesta, the Hot cards, the games) slides
                    // in and out with it, as one piece. Moves only: no pane of glass is ever faded.
                    if mode == .hot && !session.canUseHot {
                        lockedHot
                            .transition(.modePage(.hot, calm: reduceMotion, speed: speed))
                    } else if mode == .hot && !session.hotUnlocked {
                        HotConsentCard {
                            // The card first learns how it will leave; the games come in on the next update.
                            consentAccepted = true
                        }
                        .transition(consentTransition)
                    } else {
                        // Normal ⇄ Hot swaps the whole page instead of recolouring tiles in place.
                        GamesPage(mode: mode, settled: tilesVisible, route: route, conductor: conductor, drag: drag, zoom: zoom)
                            .id(mode)
                            .transition(.modePage(mode, calm: reduceMotion, speed: speed))
                    }
                }
                .padding(.horizontal, Metrics.gutter)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            // The icons keep still while the list moves.
            .onScrollPhaseChange { _, phase in conductor.setScrolling(phase.isScrolling) }
        }
        .onChange(of: consentAccepted) { _, accepted in
            guard accepted else { return }
            withAnimation(.page) { session.hotUnlocked = true }
        }
        // A new section greets with a wave of its icons once it has slid in.
        .onChange(of: mode) {
            conductor.touched(quiet: 0)
            conductor.wave()
        }
        .modifier(HomeIcons(route: route, conductor: conductor))
        .modifier(HomePresentations(route: route, zoom: zoom))
        .onAppear {
            guard !tilesVisible else { return }
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.5)) { tilesVisible = true }
        }
    }

    /// The Hot warning comes in from its side of the picker. Accepted, it leaves by the left as the games come in after
    /// it; otherwise (back to Normal) it goes back where it came from.
    private var consentTransition: AnyTransition {
        let side = AnyTransition.modePage(.hot, calm: reduceMotion, speed: speed)
        guard consentAccepted, !reduceMotion else { return side }
        return .asymmetric(insertion: side, removal: AnyTransition.move(edge: .leading).animation(speed.adjust(.page)))
    }

    // MARK: - Sections

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Ronda")
                    .font(.system(size: 40, weight: .black, design: .rounded))
                    .gradientText(session.mode == .hot ? [Neon.rose, Neon.crimson] : [Neon.magenta, Neon.cyan])
                Text(session.mode == .hot ? "Modo Hot · solo adultos" : "La fiesta empieza aquí")
                    .contentTransition(.opacity)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    HeaderIconButton(symbol: "person.2.fill", label: "Jugadores", id: "home.players",
                                     tint: headerTint) { route.sheet = .players }
                    HeaderIconButton(symbol: "trophy.fill", label: "Marcador", id: "home.scoreboard",
                                     tint: headerTint) { route.sheet = .scoreboard }
                    HeaderIconButton(symbol: "gearshape.fill", label: "Ajustes", id: "home.settings",
                                     tint: headerTint) { route.sheet = .settings }
                }
            }
        }
        .padding(.top, 8)
    }

    /// Icons follow the section: violet at night, rose in Hot (never violet on the red background).
    private var headerTint: Color { (session.mode == .hot ? Neon.rose : Neon.violet).ink }

    /// Normal ⇄ Hot on Liquid Glass: the tinted lens glides to the chosen section and takes its colours.
    private var modePicker: some View {
        @Bindable var session = session
        return GlassSegmented(options: PartyMode.allCases, selection: $session.mode,
                              title: \.title, symbol: { $0.symbol },
                              colors: { $0 == .hot ? [Neon.crimson, Neon.magenta] : [Neon.violet, Neon.cyan] },
                              identifier: { "mode.\($0.rawValue)" })
    }

    private var lockedHot: some View {
        VStack(spacing: 12) {
            Image(systemName: "lock.fill").font(.largeTitle).foregroundStyle(Neon.crimson)
            Text("El apartado Hot es solo para mayores de edad.")
                .font(.headline)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .neonCard([Neon.crimson, Neon.magenta])
    }
}

/// One section of the home: Suave/Fiesta (Normal only) and its games. A view of its own that only reads what its tiles
/// show: whatever opens over the home screen, or happens in a game, leaves it as it is.
private struct GamesPage: View {
    let mode: PartyMode
    /// The home has appeared: the tiles are in their places (they rise one after another the first time).
    let settled: Bool
    let route: HomeRoute
    let conductor: IconConductor
    let drag: TileDrag
    let zoom: Namespace.ID

    @Environment(PartySession.self) private var session
    @Environment(\.calmMotion) private var reduceMotion

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        let games = visibleGames
        let movable = games.filter { session.players.count >= $0.minimumPlayers }
        VStack(alignment: .leading, spacing: 20) {
            if mode == .normal {
                // The first time it comes in with the rest, between the picker above and the tiles (it stood there alone
                // while everything else was still on its way).
                intensityPicker
                    .opacity(settled ? 1 : 0)
                    .scaleEffect(settled || reduceMotion ? 1 : 0.96)
                    .offset(y: settled || reduceMotion ? 0 : 16)
                    .motion(reduceMotion ? nil : .spring(duration: 0.55, bounce: 0.2).delay(0.18), value: settled)
            }
            // One container for every tile, like the stats above: the glass of the whole grid is drawn in one pass
            // while it scrolls, instead of one pass per tile. Its spacing is well under the gap, so tiles never melt.
            GlassEffectContainer(spacing: 4) {
                tiles(games)
            }
            // The first time, the whole grid lights up at once while each tile rises to its place. On the container, never
            // on one tile: see `tiles`.
            .opacity(settled ? 1 : 0)
            .motion(reduceMotion ? nil : .easeOut(duration: 0.3), value: settled)
            Label("Mantén pulsado un juego y arrástralo para cambiarlo de sitio.", systemImage: "hand.draw.fill")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("home.reorderHint")
        }
        .onChange(of: [games, movable], initial: true) { conductor.show(games, movable: movable, section: mode) }
    }

    private var intensityPicker: some View {
        @Bindable var session = session
        return GlassSegmented(options: Intensity.allCases, selection: $session.intensity, compact: true,
                              title: \.title, symbol: { $0.symbol },
                              colors: { $0 == .soft ? [Neon.cyan, Neon.violet] : [Neon.magenta, Neon.violet] },
                              identifier: { "intensity.\($0.rawValue)" })
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("home.intensity")
    }

    /// The container draws the glass of every tile and follows where each one goes, but not its size nor its opacity: a
    /// tile here only ever moves. Scaled, it would leave the edge of its own glass sticking out behind it.
    private func tiles(_ games: [GameKind]) -> some View {
        let shape = RoundedRectangle(cornerRadius: 22, style: .continuous)
        return LazyVGrid(columns: columns, spacing: 12) {
            ForEach(Array(games.enumerated()), id: \.element) { index, kind in
                let enabled = session.players.count >= kind.minimumPlayers
                let game = ActiveGame(kind: kind, mode: mode)
                Button {
                    Haptics.tap(.medium)
                    conductor.open(kind)
                    route.game = game
                } label: {
                    GameTile(kind: kind, mode: mode, enabled: enabled, lexicon: session.lexicon, cue: conductor.cue(for: kind))
                        // What grows into the game carries the tile's own colour and corners (its glass stays in the
                        // grid, with the container), so the whole tile seems to lift off and to land back.
                        .matchedTransitionSource(id: game.id, in: zoom) { source in
                            source
                                .background((kind.gradient(for: mode).first ?? Neon.violet).mix(with: Neon.canvas, by: 0.7))
                                .clipShape(shape)
                        }
                }
                .buttonStyle(GlassKeyStyle(shape: shape))
                .disabled(!enabled)
                // Hold and drag a tile onto another one: it takes that place and the rest make room, live.
                .reorderable(kind, among: games, drag: drag, session: session, calm: reduceMotion, conductor: conductor) {
                    TileDragPreview(kind: kind, mode: mode)
                }
                // Only a tile most of which can be seen ever moves its icon.
                .onScrollVisibilityChange(threshold: 0.6) { conductor.setVisible(kind, in: mode, $0) }
                .accessibilityIdentifier("game.\(mode.rawValue).\(kind.rawValue)")
                // Staggered entrance the first time the home appears: each tile rises into place after the one before.
                .offset(y: settled || reduceMotion ? 0 : 48 + CGFloat(index) * 10)
                .motion(reduceMotion ? nil : .spring(duration: 0.55, bounce: 0.18).delay(Double(index) * 0.035), value: settled)
            }
        }
    }

    /// Ajustes → Juegos visibles, in the group's order. If every game were hidden, the home would show them all
    /// rather than nothing.
    private var visibleGames: [GameKind] {
        let all = session.games(for: mode)
        let shown = all.filter { !session.hiddenGames.contains($0) }
        return shown.isEmpty ? all : shown
    }
}

/// The night behind the home: cool lights in Normal, warm ones in Hot. Both are drawn once and stay as they are;
/// switching only fades the warm one over the other, instead of painting the whole screen again on every frame while
/// two pages of glass slide on top.
private struct HomeBackground: View {
    let mode: PartyMode

    var body: some View {
        ZStack {
            NightBackground(colors: [Neon.violet, Neon.cyan])
            NightBackground(colors: [Neon.crimson, Neon.magenta])
                .opacity(mode == .hot ? 1 : 0)
        }
        .motion(.smooth(duration: 0.5), value: mode)
    }
}

/// The game or the sheet open over the home. A modifier of its own: it is the only thing redrawn when one opens.
private struct HomePresentations: ViewModifier {
    @Bindable var route: HomeRoute
    let zoom: Namespace.ID
    @Environment(PartySession.self) private var session
    @Environment(\.idleMotion) private var idleMotion

    func body(content: Content) -> some View {
        let covered = route.game != nil || route.sheet != nil
        content
            // Under a game or a sheet nothing moves: the phone never animates what nobody can see. Whatever covers the home
            // starts from its own display settings.
            .environment(\.idleMotion, idleMotion && !covered)
            .fullScreenCover(item: $route.game) { game in
                // Native zoom: the tile grows into the game and shrinks back when closing.
                GameRouter(game: game)
                    .navigationTransition(.zoom(sourceID: game.id, in: zoom))
            }
            .sheet(item: $route.sheet) { sheet in
                Group {
                    switch sheet {
                    case .players:
                        NavigationStack {
                            PlayersView()
                                .toolbar {
                                    ToolbarItem(placement: .confirmationAction) {
                                        Button("Listo") { route.sheet = nil }
                                    }
                                }
                        }
                    case .scoreboard:
                        ScoreboardView()
                    case .settings:
                        SettingsView()
                            .modelContainer(CardStore.container)
                    }
                }
                // Each sheet is a root of its own: it gets the display settings (Animaciones, Luz tenue…) again.
                .displaySettings(session)
            }
    }
}

/// Lets the game icons play only while the home screen is really in front: not under a game or a sheet, not in the
/// background, never when nothing may move by itself (`idleMotion`). Each time it comes back, a wave says hello.
private struct HomeIcons: ViewModifier {
    let route: HomeRoute
    let conductor: IconConductor
    @Environment(\.idleMotion) private var idleMotion
    @Environment(\.motionSpeed) private var speed
    @Environment(\.scenePhase) private var scenePhase

    func body(content: Content) -> some View {
        let playing = route.game == nil && route.sheet == nil && idleMotion && scenePhase == .active
        content.task(id: playing) {
            guard playing else { return }
            await conductor.run(speed: speed.symbolSpeed)
        }
    }
}

/// What follows the finger while a tile is dragged: the tile's face on a solid card. Plain shapes, no glass, which
/// a drag preview could not show over whatever lies under it.
private struct TileDragPreview: View {
    let kind: GameKind
    let mode: PartyMode

    var body: some View {
        let colors = kind.gradient(for: mode)
        VStack(alignment: .leading, spacing: 10) {
            NeonBadge(symbol: kind.symbol, colors: colors)
            Spacer(minLength: 0)
            Text(kind.title)
                .font(.headline)
                .foregroundStyle(.white)
                .lineLimit(2)
        }
        .padding(16)
        .frame(width: 170, height: 150, alignment: .topLeading)
        .background {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .fill(LinearGradient(colors: [(colors.first ?? Neon.violet).opacity(0.55), Neon.surface],
                                     startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .strokeBorder(LinearGradient(colors: [colors.first ?? Neon.violet, .white.opacity(0.3), colors.last ?? Neon.cyan],
                                                     startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.2)
                }
        }
        .environment(\.colorScheme, .dark)
    }
}

/// A round glass button of the home bar. Its icon plays its gesture on every tap (the people hop, the trophy is held
/// up, the gear turns), with the tap count kept here: a tap never recalculates the home screen.
private struct HeaderIconButton: View {
    let symbol: String
    let label: String
    let id: String
    let tint: Color
    let action: () -> Void
    @State private var taps = 0

    var body: some View {
        Button {
            taps += 1
            action()
        } label: {
            Image(systemName: symbol)
                .font(.headline)
                .frame(width: 24, height: 24)
                .iconMotion(.fitting(symbol), trigger: taps)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .tint(tint)
        .motion(.smooth(duration: 0.3), value: tint)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }
}

/// Players, the tally and whose turn it is, in three small neon tiles. While a game or a sheet covers the home they keep
/// saying what they said, so a sip given there redraws nothing here; once it gets out of the way, the numbers roll to
/// the new ones, where everybody can see them.
private struct HomeStats: View {
    let route: HomeRoute
    @Environment(PartySession.self) private var session
    /// What the tiles say.
    @State private var shown: Facts?

    var body: some View {
        let news = route.game == nil && route.sheet == nil ? Facts(session) : nil
        let facts = shown ?? news ?? Facts(session)
        // One family of colours per section: cool neons in Normal, warm ones in Hot.
        let hot = session.mode == .hot
        let firstName = facts.turn.split(separator: " ").first.map(String.init)
        GlassEffectContainer(spacing: 0) {
            HStack(spacing: 10) {
                StatTile(value: "\(facts.players)", label: "Jugadores", symbol: "person.2.fill",
                         colors: hot ? [Neon.rose, Neon.crimson] : [Neon.cyan, Neon.violet])
                StatTile(value: "\(facts.total)", label: facts.unit, symbol: facts.sober ? "star.fill" : "drop.fill",
                         colors: hot ? [Neon.magenta, Neon.rose] : [Neon.violet, Neon.magenta])
                StatTile(value: facts.turn, label: "Le toca", symbol: "sparkles",
                         colors: hot ? [Neon.orange, Neon.magenta] : [Neon.magenta, Neon.cyan],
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
    var lexicon = Lexicon(soberMode: false)
    /// The home screen's conductor tells the icon when to move.
    var cue: IconConductor.Cue?
    /// Every tile is as tall as the rest, and all of them grow with the size of the text.
    @ScaledMetric(relativeTo: .title3) private var height: CGFloat = 150
    @Environment(\.dynamicTypeSize) private var typeSize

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
                .lineLimit(2)
                .minimumScaleFactor(0.8)
            Text(enabled ? lexicon.adapt(kind.tagline) : "Mínimo \(kind.minimumPlayers) jugadores")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.leading)
                .lineLimit(typeSize > .xLarge ? 3 : 2)
        }
        .frame(maxWidth: .infinity, minHeight: height, alignment: .topLeading)
        .background(alignment: .bottomTrailing) {
            Image(systemName: kind.symbol)
                .font(.system(size: 76, weight: .black))
                .gradientText(colors)
                .opacity(0.10)
                .rotationEffect(.degrees(-14))
                .offset(x: 8, y: 8)
                .accessibilityHidden(true)
        }
        // A game that needs more players fades its contents and its colours, never the glass itself: a faded pane of
        // glass is drawn off screen again on every frame of the scroll.
        .opacity(enabled ? 1 : 0.45)
        .neonCard(enabled ? colors : colors.map { $0.opacity(0.35) }, radius: 22, padding: 16, glow: enabled ? 0.22 : 0)
        .accessibilityElement(children: .combine)
    }
}

struct HotConsentCard: View {
    let onAccept: () -> Void
    @Environment(PartySession.self) private var session

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Label {
                Text("Antes de entrar")
            } icon: {
                Image(systemName: "flame.fill")
                    .flameFlicker("flame.fill")
            }
            .font(.title3.weight(.bold))
            .foregroundStyle(Neon.rose.ink)
            VStack(alignment: .leading, spacing: 10) {
                consentLine("person.badge.shield.checkmark.fill", "Todos los que jugáis sois mayores de edad.")
                consentLine("hand.thumbsup.fill", "Todo el grupo quiere jugar al modo Hot.")
                consentLine("hand.raised.fill", session.lexicon.adapt("Cualquiera puede pasar de un reto o pregunta: bebe y listo, sin dar explicaciones."))
            }
            BigButton(title: "Todos estamos de acuerdo", symbol: "flame.fill", tint: Neon.crimson, identifier: "hot.accept", action: onAccept)
        }
        .neonCard([Neon.crimson, Neon.magenta])
    }

    private func consentLine(_ symbol: String, _ text: String) -> some View {
        // Icons in a fixed column, so every line of text starts at the same place.
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: symbol)
                .foregroundStyle(Neon.rose)
                .frame(width: 24)
            Text(text)
                .font(.callout)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}
