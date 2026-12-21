import SwiftUI

struct ActiveGame: Identifiable, Hashable {
    let kind: GameKind
    let mode: PartyMode
    var id: String { "\(mode.rawValue)-\(kind.rawValue)" }
}

struct HomeView: View {
    @Environment(PartySession.self) private var session
    @Environment(\.calmMotion) private var reduceMotion
    @Environment(\.motionSpeed) private var speed
    @Environment(\.scenePhase) private var scenePhase
    @Namespace private var zoom
    @State private var tilesVisible = false
    @State private var activeGame: ActiveGame?
    @State private var showPlayers = false
    @State private var showScoreboard = false
    @State private var showSettings = false
    /// Decides which game icon moves, and when.
    @State private var conductor = IconConductor()
    /// The tile being dragged to another place.
    @State private var drag = TileDrag()
    /// The group has just accepted the Hot section: its card leaves like a page turned, and the games come in.
    @State private var consentAccepted = false

    private let columns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        @Bindable var session = session
        let mode = session.mode
        ZStack {
            NightBackground(colors: mode == .hot ? [Neon.crimson, Neon.magenta] : [Neon.violet, Neon.cyan])
                .motion(.smooth(duration: 0.5), value: mode)

            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    HomeStats().appearAnimation(order: 1)
                    modePicker.appearAnimation(order: 2)
                    // Each section is a page: what belongs to it (Suave/Fiesta, the Hot cards, the games) slides
                    // in and out with it, as one piece. Moves only: no pane of glass is ever faded.
                    if mode == .hot && !session.canUseHot {
                        lockedHot
                            .transition(.modePage(.hot, calm: reduceMotion))
                    } else if mode == .hot && !session.hotUnlocked {
                        HotConsentCard {
                            // The card first learns how it will leave; the games come in on the next update.
                            consentAccepted = true
                        }
                        .transition(.asymmetric(insertion: .modePage(.hot, calm: reduceMotion),
                                                removal: consentAccepted && !reduceMotion ? .move(edge: .leading) : .modePage(.hot, calm: reduceMotion)))
                    } else {
                        page(for: mode)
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
            withAnimation(.smooth(duration: 0.45)) { session.hotUnlocked = true }
        }
        // A new section greets with a wave of its icons once it has slid in.
        .onChange(of: mode) {
            conductor.touched(quiet: 0)
            conductor.wave()
        }
        // The icons play only while the home screen is really in front: not under a game or a sheet, not in the
        // background, never with calm motion or in UI tests. Each time it comes back, a wave says hello.
        .task(id: conducting) {
            guard conducting else { return }
            await conductor.run(speed: speed.symbolSpeed)
        }
        // A game covers the home screen: its icons stop moving underneath, and wake up in a wave when it closes.
        // Set inside the cover's modifier, so the game itself never inherits it.
        .environment(\.iconsResting, activeGame != nil)
        .fullScreenCover(item: $activeGame) { game in
            // Native zoom: the tile grows into the game and shrinks back when closing.
            GameRouter(game: game)
                .navigationTransition(.zoom(sourceID: game.id, in: zoom))
        }
        .onAppear {
            guard !tilesVisible else { return }
            withAnimation(reduceMotion ? nil : .smooth(duration: 0.5)) { tilesVisible = true }
        }
        .sheet(isPresented: $showPlayers) {
            NavigationStack {
                PlayersView()
                    .toolbar {
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Listo") { showPlayers = false }
                        }
                    }
            }
            // Each sheet is a root of its own: it gets the display settings (Animaciones, Luz tenue…) again.
            .displaySettings(session)
        }
        .sheet(isPresented: $showScoreboard) {
            ScoreboardView()
                .displaySettings(session)
        }
        .sheet(isPresented: $showSettings) {
            SettingsView()
                .displaySettings(session)
        }
    }

    // MARK: - Sections

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Ronda")
                    .font(.system(size: 40, weight: .black, design: .rounded))
                    .gradientText(session.mode == .hot ? [Neon.rose, Neon.crimson] : [Neon.magenta, Neon.cyan])
                Text(session.mode == .hot ? "Modo Hot · solo adultos" : "La fiesta empieza aquí")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
            GlassEffectContainer(spacing: 8) {
                HStack(spacing: 8) {
                    HeaderIconButton(symbol: "person.2.fill", label: "Jugadores", id: "home.players", motion: .bounce,
                                     tint: headerTint) { showPlayers = true }
                    HeaderIconButton(symbol: "trophy.fill", label: "Marcador", id: "home.scoreboard", motion: .wiggle,
                                     tint: headerTint) { showScoreboard = true }
                    HeaderIconButton(symbol: "gearshape.fill", label: "Ajustes", id: "home.settings", motion: .rotate,
                                     tint: headerTint) { showSettings = true }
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

    private var intensityPicker: some View {
        @Bindable var session = session
        return GlassSegmented(options: Intensity.allCases, selection: $session.intensity, compact: true,
                              title: \.title, symbol: { $0.symbol },
                              colors: { $0 == .soft ? [Neon.cyan, Neon.violet] : [Neon.magenta, Neon.violet] },
                              identifier: { "intensity.\($0.rawValue)" })
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("home.intensity")
    }

    /// Whether the game icons may move right now.
    private var conducting: Bool {
        activeGame == nil && !showPlayers && !showScoreboard && !showSettings && !reduceMotion
            && scenePhase == .active && !LaunchOptions.isUITesting
    }

    /// One section: Suave/Fiesta (Normal only) and its games.
    private func page(for mode: PartyMode) -> some View {
        let games = visibleGames(for: mode)
        return VStack(alignment: .leading, spacing: 20) {
            if mode == .normal {
                intensityPicker
            }
            // One container for every tile, like the stats above: the glass of the whole grid is drawn in one pass
            // while it scrolls, instead of one pass per tile. Its spacing is well under the gap, so tiles never melt.
            GlassEffectContainer(spacing: 4) {
                tiles(games, mode: mode)
            }
            Label("Mantén pulsado un juego y arrástralo para cambiarlo de sitio.", systemImage: "hand.draw.fill")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity)
                .accessibilityIdentifier("home.reorderHint")
        }
        .onChange(of: games, initial: true) { _, games in conductor.order = games }
        // Normal ⇄ Hot swaps the whole page instead of recolouring tiles in place: it slides across like a page.
        .id(mode)
        .transition(.modePage(mode, calm: reduceMotion))
    }

    private func tiles(_ games: [GameKind], mode: PartyMode) -> some View {
        LazyVGrid(columns: columns, spacing: 12) {
            ForEach(Array(games.enumerated()), id: \.element) { index, kind in
                let enabled = session.players.count >= kind.minimumPlayers
                let game = ActiveGame(kind: kind, mode: mode)
                Button {
                    Haptics.tap(.medium)
                    activeGame = game
                } label: {
                    GameTile(kind: kind, mode: mode, enabled: enabled, lexicon: session.lexicon, cue: conductor.cue(for: kind))
                        .matchedTransitionSource(id: game.id, in: zoom)
                }
                .buttonStyle(PressableStyle())
                .disabled(!enabled)
                // Hold and drag a tile onto another one: it takes that place and the rest make room, live.
                .reorderable(kind, among: games, drag: drag, session: session, calm: reduceMotion, conductor: conductor) {
                    TileDragPreview(kind: kind, mode: mode)
                }
                // Only a tile most of which can be seen ever moves its icon.
                .onScrollVisibilityChange(threshold: 0.6) { conductor.setVisible(kind, $0 && enabled) }
                .accessibilityIdentifier("game.\(mode.rawValue).\(kind.rawValue)")
                // Tiles settle in as they scroll onto the screen. Scale only: a transform is free, while fading a glass
                // tile would force an extra off-screen pass for every tile at the edges on every frame of the scroll.
                .scrollTransition(.interactive, axis: .vertical) { content, phase in
                    content.scaleEffect(phase.isIdentity || reduceMotion ? 1 : 0.94)
                }
                // Staggered entrance the first time the home appears: each tile rises and grows into place.
                .opacity(tilesVisible ? 1 : 0)
                .scaleEffect(tilesVisible || reduceMotion ? 1 : 0.92)
                .offset(y: tilesVisible || reduceMotion ? 0 : 22)
                .motion(reduceMotion ? nil : .spring(duration: 0.5, bounce: 0.2).delay(Double(index) * 0.035), value: tilesVisible)
            }
        }
    }

    /// Ajustes → Juegos visibles, in the group's order. If every game were hidden, the home would show them all
    /// rather than nothing.
    private func visibleGames(for mode: PartyMode) -> [GameKind] {
        let all = session.games(for: mode)
        let shown = all.filter { !session.hiddenGames.contains($0) }
        return shown.isEmpty ? all : shown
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

/// A round glass button of the home bar. Its icon plays its gesture on every tap (the people hop, the trophy shakes,
/// the gear turns), with the tap count kept here: a tap never recalculates the home screen.
private struct HeaderIconButton: View {
    let symbol: String
    let label: String
    let id: String
    let motion: IconMotion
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
                .iconMotion(motion, trigger: taps)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .tint(tint)
        .motion(.smooth(duration: 0.3), value: tint)
        .accessibilityLabel(label)
        .accessibilityIdentifier(id)
    }
}

/// Players, the tally and whose turn it is, in three small neon tiles. A view of its own: a sip given during a game
/// redraws these three tiles, not the whole home screen waiting under the game.
private struct HomeStats: View {
    @Environment(PartySession.self) private var session

    /// Players, the tally and whose turn it is, in three small neon tiles.
    var body: some View {
        let total = session.ledger.total(for: session.players)
        return GlassEffectContainer(spacing: 0) {
            HStack(spacing: 10) {
                // One family of colours per section: cool neons in Normal, warm ones in Hot.
                let hot = session.mode == .hot
                StatTile(value: "\(session.players.count)", label: "Jugadores", symbol: "person.2.fill",
                         colors: hot ? [Neon.rose, Neon.crimson] : [Neon.cyan, Neon.violet])
                StatTile(value: "\(total)", label: session.lexicon.unitTitle, symbol: session.soberMode ? "star.fill" : "drop.fill",
                         colors: hot ? [Neon.magenta, Neon.rose] : [Neon.violet, Neon.magenta])
                let name = session.currentPlayer?.name ?? "—"
                let firstName = name.split(separator: " ").first.map(String.init)
                StatTile(value: name, label: "Le toca", symbol: "sparkles",
                         colors: hot ? [Neon.orange, Neon.magenta] : [Neon.magenta, Neon.cyan],
                         compactValue: firstName == name ? nil : firstName)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home.stats")
    }
}

struct GameTile: View {
    let kind: GameKind
    let mode: PartyMode
    let enabled: Bool
    var lexicon = Lexicon(soberMode: false)
    /// The home screen's conductor tells the icon when to move.
    var cue: IconConductor.Cue?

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
                .lineLimit(2)
        }
        .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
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
            Label("Antes de entrar", systemImage: "flame.fill")
                .flameFlicker("flame.fill")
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
