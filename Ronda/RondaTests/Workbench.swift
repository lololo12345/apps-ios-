import SwiftData
import SwiftUI
import Testing
import UIKit
@testable import Ronda

/// Not a check: how long each piece of the app takes to go from nothing to the screen, one by one. Only `profile.yml` runs it, with the app
/// built like the real one (a line `banco` in `.github/profile-request`), and what it finds goes to the file that `BENCH` names.
///
/// Three numbers for each piece, in milliseconds: until its first picture (what a tap waits for), everything it does until it settles, and
/// the first picture the very first time, when all of it is new to iOS.
@MainActor
@Suite("Banco de pruebas", .serialized, .enabled(if: ProcessInfo.processInfo.environment["BENCH"] != nil))
struct Workbench {
    private static let rounds = 8
    private let session: PartySession
    private let tips = TipJar()

    init() {
        let name = "ronda.banco.\(UUID().uuidString)"
        session = PartySession(defaults: UserDefaults(suiteName: name)!, uiTesting: true)
        session.hotUnlocked = true
    }

    private static func scene() throws -> UIWindowScene {
        try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
    }

    /// What this thread has worked so far, in milliseconds: waiting does not count.
    private static func worked() -> Double {
        var time = timespec()
        clock_gettime(CLOCK_THREAD_CPUTIME_ID, &time)
        return Double(time.tv_sec) * 1000 + Double(time.tv_nsec) / 1_000_000
    }

    /// What the rest of the app has worked so far: above all, SwiftUI's own thread, the one where it moves things without troubling this one.
    private static func workedBehind() -> Double {
        var time = timespec()
        clock_gettime(CLOCK_PROCESS_CPUTIME_ID, &time)
        return Double(time.tv_sec) * 1000 + Double(time.tv_nsec) / 1_000_000 - worked()
    }

    /// The app's own window, as iOS sets it up, with its first screen: kept aside.
    private static var own: (window: UIWindow, root: UIViewController)?

    /// An empty window, with the app itself out of the way.
    private static func stage() throws -> UIWindow {
        let scene = try scene()
        for window in scene.windows {
            guard let root = window.rootViewController else { continue }
            if own == nil { own = (window, root) }
            window.isHidden = true
            window.rootViewController = UIViewController()
        }
        return UIWindow(windowScene: scene)
    }

    private func show(_ view: some View, in window: UIWindow) {
        window.rootViewController = UIHostingController(rootView: view.displaySettings(session).environment(session).environment(tips)
            .modelContainer(CardStore.container))
        window.isHidden = false
        window.layoutIfNeeded()
        CATransaction.flush()
    }

    /// Puts a view on the screen again and again, and takes the middle one of all the times.
    private func time(_ name: String, _ view: some View) async throws {
        var firsts: [Double] = [], totals: [Double] = []
        for _ in 0..<Self.rounds {
            // Whatever the last one left behind is over and done with.
            try await Task.sleep(for: .milliseconds(60))
            let window = try Self.stage()
            let start = Self.worked()
            show(view, in: window)
            firsts.append(Self.worked() - start)
            try await Task.sleep(for: .milliseconds(180))
            totals.append(Self.worked() - start)
            window.isHidden = true
            window.rootViewController = nil
        }
        let new = firsts.removeFirst()
        totals.removeFirst()
        note(String(format: "%8.1f %8.1f %8.1f  %@", firsts.sorted()[firsts.count / 2], totals.sorted()[totals.count / 2], new, name as NSString))
    }

    /// How much this thread works while something moves by itself and nobody touches anything, in milliseconds for each second; how much
    /// the rest of the app does; and how many of the frames are put together in this one, out of a hundred.
    ///
    /// SwiftUI has a thread of its own for what moves, and then this one has next to nothing to do and nothing that happens in it can be seen
    /// as a jump. But it only uses it when nobody on the screen has to be asked on every frame: here is who does.
    private func watch(_ name: String, after settled: Double = 0.7, for seconds: Double = 0.8, bare: Bool = false, _ view: some View) async throws {
        let window = try Self.stage()
        let spy = Spy()
        if bare {
            window.rootViewController = UIHostingController(rootView: view.overlay(alignment: .topLeading) { SpyDot(spy: spy) })
            window.isHidden = false
        } else {
            show(view.overlay(alignment: .topLeading) { SpyDot(spy: spy) }, in: window)
        }
        try await Task.sleep(for: .seconds(settled))
        let start = Self.worked(), behind = Self.workedBehind()
        try await Task.sleep(for: .seconds(seconds))
        let work = (Self.worked() - start) / seconds, other = (Self.workedBehind() - behind) / seconds
        // Now with something that never stops, and that knows who moves it.
        spy.moves = true
        try await Task.sleep(for: .milliseconds(250))
        Tally.here = 0
        Tally.elsewhere = 0
        try await Task.sleep(for: .milliseconds(500))
        let here = Tally.here, elsewhere = Tally.elsewhere
        note(String(format: "%8.1f %8.1f %6.0f %%  %@", work, other, 100 * Double(here) / Double(max(1, here + elsewhere)), name as NSString))
        window.isHidden = true
        window.rootViewController = nil
    }

    private func note(_ line: String) {
        print("BANCO \(line)")
        guard let path = ProcessInfo.processInfo.environment["BENCH"] else { return }
        if !FileManager.default.fileExists(atPath: path) { FileManager.default.createFile(atPath: path, contents: nil) }
        guard let file = FileHandle(forWritingAtPath: path) else { return }
        file.seekToEndOfFile()
        file.write(Data((line + "\n").utf8))
        file.closeFile()
    }

    /// Sixteen cells laid out like the games of the home.
    private func grid<Cell: View>(@ViewBuilder _ cell: @escaping (GameKind) -> Cell) -> some View {
        let games = Array(GameOrder.games(for: .normal, order: []).prefix(16))
        return ScrollView {
            EvenGrid(columns: .fixed(2), spacing: 12) {
                ForEach(games) { kind in cell(kind) }
            }
            .padding(.horizontal, Metrics.gutter)
        }
    }

    private static let corners = RoundedRectangle(cornerRadius: 22, style: .continuous)

    @Test func thePartsOfATile() async throws {
        note("  imagen    total  primera")
        let shape = Self.corners
        let conductor = IconConductor()
        try await time("nada", Color.clear)
        try await time("16 huecos", grid { _ in Color.clear.frame(height: 182) })
        try await time("16 insignias con gesto", grid { kind in
            NeonBadge(symbol: kind.symbol, colors: kind.gradient(for: .normal), motion: kind.iconMotion, cue: conductor.cue(for: kind, in: .normal))
                .frame(height: 182)
        })
        try await time("16 insignias quietas", grid { kind in
            NeonBadge(symbol: kind.symbol, colors: kind.gradient(for: .normal)).frame(height: 182)
        })
        try await time("16 símbolos a secas", grid { kind in Image(systemName: kind.symbol).frame(height: 182) })
        let picture = UIGraphicsImageRenderer(size: CGSize(width: 44, height: 44)).image { context in
            UIColor.systemPink.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 44, height: 44))
        }
        try await time("16 fotos", grid { _ in Image(uiImage: picture).frame(height: 182) })
        try await time("16 símbolos de esquina", grid { kind in
            CornerSymbol(symbol: kind.symbol, colors: kind.gradient(for: .normal), size: 76, strength: 0.1, angle: -14, lean: CGSize(width: 8, height: 8))
                .frame(height: 182)
        })
        try await time("16 títulos con su texto", grid { kind in
            VStack(alignment: .leading, spacing: 10) {
                Text(kind.title).font(.headline).lineLimit(2).minimumScaleFactor(0.8)
                Text(kind.tagline).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
            .frame(height: 182)
        })
        try await time("16 bordes", grid { kind in
            Rim(kind.gradient(for: .normal), in: .rounded(22), lineWidth: 1.2).frame(height: 182)
        })
        try await time("16 luces de debajo", grid { kind in SoftLight(colors: kind.gradient(for: .normal)).frame(height: 182) })
        try await time("16 degradados", grid { kind in
            shape.fill(LinearGradient(colors: kind.gradient(for: .normal), startPoint: .topLeading, endPoint: .bottomTrailing)).frame(height: 182)
        })
        try await time("16 cristales", grid { _ in Color.clear.frame(height: 182).glassPane(Neon.violet.opacity(0.16), in: shape) })
        try await time("16 cristales en un contenedor", GlassGroup(spacing: 4) {
            grid { _ in Color.clear.frame(height: 182).glassPane(Neon.violet.opacity(0.16), in: shape) }
        })
        try await time("16 tarjetas vacías", grid { kind in
            Color.clear.frame(height: 150).neonCard(kind.gradient(for: .normal), radius: 22, padding: 16, glow: 0.22)
        })
    }

    /// What a tile does besides being seen, each thing on an empty one.
    @Test func whatATileDoes() async throws {
        let conductor = IconConductor()
        let drag = TileDrag()
        let shape = Self.corners
        let games = GameKind.allCases
        let empty = Color.clear.frame(height: 182)
        try await time("16 botones", grid { _ in Button {} label: { empty }.buttonStyle(GlassKeyStyle()) })
        try await time("16 botones sin estilo", grid { _ in Button {} label: { empty }.buttonStyle(.plain) })
        try await time("16 que crecen al abrirse", Zoomed { zoom in
            grid { kind in
                empty.matchedTransitionSource(id: kind.rawValue, in: zoom) { $0.background(Neon.canvas).clipShape(shape) }
            }
        })
        try await time("16 que se mueven con el dedo", grid { kind in
            empty.movable(kind, drag: drag, session: session, calm: false) { games }
        }.movesGames(drag, session: session, calm: false, conductor: conductor, order: { games }) { _ in Color.clear })
        try await time("16 que avisan de si se ven", grid { kind in
            empty.onScrollVisibilityChange(threshold: 0.6) { conductor.setVisible(kind, in: .normal, $0) }
        })
        try await time("16 que suben al entrar", grid { _ in empty.offset(y: 0).motion(.smooth, value: true) })
    }

    @Test func aTileStepByStep() async throws {
        let conductor = IconConductor()
        func tile(_ kind: GameKind) -> GameTile {
            GameTile(kind: kind, mode: .normal, enabled: true, cue: conductor.cue(for: kind, in: .normal))
        }
        try await time("16 fichas", grid { kind in tile(kind) })
        try await time("… en un contenedor", GlassGroup(spacing: 4) { grid { kind in tile(kind) } })
        try await time("… que son botones", grid { kind in
            Button {} label: { tile(kind) }.buttonStyle(GlassKeyStyle())
        })
        try await time("la portada entera", HomeView(arrivesWhole: true))
    }

    /// The home makes the tiles it lacks in steps, and each step has a price of its own, however many come in it. How many at a time, then?
    @Test func howManyTilesAtATime() async throws {
        Watchman.start()
        let missing = GameKind.games(for: .normal).count - TileSupply.screenful
        note("  el paso  la peor   todas   (las \(missing) fichas que faltan en la portada…)")
        for batch in [1, 2, 3, 5, missing] {
            var steps: [Double] = [], longest: [Double] = [], totals: [Double] = []
            // The first time is when all of it is new to iOS.
            for round in 0..<4 {
                let supply = TileSupply()
                let window = try Self.stage()
                // As a page that waits for its turn, it makes nothing by itself.
                show(HomeView(arrivesWhole: true, supply: supply).environment(\.pageTurn, PageTurn(waiting: true)), in: window)
                try await Task.sleep(for: .milliseconds(800))
                var total = 0.0
                for _ in stride(from: 0, to: missing, by: batch) {
                    Watchman.longest = 0
                    let start = Self.worked()
                    supply.add(batch, to: .normal)
                    try await Task.sleep(for: .milliseconds(120))
                    let work = Self.worked() - start
                    total += work
                    guard round > 0 else { continue }
                    steps.append(work)
                    longest.append(Watchman.longest)
                }
                if round > 0 { totals.append(total) }
                window.isHidden = true
                window.rootViewController = nil
            }
            note(String(format: "%8.1f %8.1f %7.1f  de %d en %d", steps.sorted()[steps.count / 2], longest.sorted()[longest.count / 2],
                        totals.sorted()[totals.count / 2], batch, batch))
        }
    }

    @Test func thePartsOfAGame() async throws {
        let colors = GameKind.neverHave.gradient(for: .normal)
        try await time("una partida sin nada dentro", GameScaffold(game: .neverHave, mode: .normal) { Color.clear } controls: { Color.clear.frame(height: 1) })
        try await time("la carta", PromptCardView(text: "Yo nunca he cantado en un karaoke", colors: colors, eyebrow: "Yo nunca", symbol: "wineglass.fill"))
        try await time("el mazo de detrás", DeckStack(colors: colors))
        try await time("los sorbos", SipBadge(count: 1, lexicon: session.lexicon, prefix: "Quien sí, bebe"))
        try await time("los nombres", PlayerPicker(players: session.players, selection: .constant([])))
        try await time("un botón", BigButton(title: "Siguiente", symbol: "arrow.right") {})
        try await time("un botón que espera", BigButton(title: "Siguiente", symbol: "arrow.right", waits: true) {})
        try await time("el fondo", NightBackground(colors: colors))
        try await time("un número", Text(verbatim: "128").font(.largeTitle))
        try await time("un número que rueda", Rolling(128).font(.largeTitle))
    }

    @Test(arguments: GameKind.allCases) func aGame(kind: GameKind) async throws {
        let mode: PartyMode = kind == .dares ? .hot : .normal
        try await time("juego: \(kind.title)", GameRouter(game: ActiveGame(kind: kind, mode: mode)))
    }

    @Test func theSheets() async throws {
        try await time("Ajustes", SettingsView())
        try await time("¿Quién juega?", NavigationStack { PlayersView() })
        try await time("Marcador vacío", ScoreboardView())
        session.give(3, to: session.players.prefix(3).map(\.id))
        try await time("Marcador", ScoreboardView())
        try await time("Mis cartas", NavigationStack { CustomCardsView() })
        try await time("Juegos visibles", NavigationStack { GameVisibilityView() })
        try await time("Cómo se juega", TutorialView {})
    }

    @Test func thePartsOfTheSheets() async throws {
        try await time("barra y título vacíos", NavigationStack {
            Color.clear.navigationTitle("Marcador").navigationBarTitleDisplayMode(.inline).toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Listo") {} }
            }
        })
        try await time("una lista de cuatro filas", List { ForEach(0..<4, id: \.self) { Text(verbatim: "\($0)") } })
        try await time("un apartado con tres interruptores", GlassSection(title: "Pantalla", footer: "Una nota debajo.") {
            ForEach(0..<3, id: \.self) { _ in
                Toggle(isOn: .constant(true)) { RowLabel(title: "Luz tenue", symbol: "sun.min.fill") }
            }
        })
        try await time("un apartado con tres textos", GlassSection(title: "Pantalla", footer: "Una nota debajo.") {
            ForEach(0..<3, id: \.self) { _ in Text("Luz tenue") }
        })
        try await time("tres filas con su icono", VStack { ForEach(0..<3, id: \.self) { _ in RowLabel(title: "Luz tenue", symbol: "sun.min.fill") } })
        try await time("tres interruptores", VStack { ForEach(0..<3, id: \.self) { _ in Toggle(isOn: .constant(true)) { Text("Luz tenue") } } })
        try await time("un selector de tres", GlassSegmented(options: PenaltyLevel.allCases, selection: .constant(.normal), compact: true, title: \.title,
                                                            colors: { _ in [Neon.violet, Neon.cyan] }, identifier: { "banco.\($0.rawValue)" }))
        try await time("un campo de texto", TextField("Nombre", text: .constant("")))
        try await time("un título grande", ScreenTitle(title: "Ajustes", colors: [Neon.violet, Neon.magenta]))
        try await time("tres pantallas en pequeño", HStack { ForEach(Appearance.allCases) { LittleScreen(option: $0).frame(height: 58) } })
        try await time("un selector de dos con icono", GlassSegmented(options: PartyMode.allCases, selection: .constant(.normal), title: \.title,
                                                                    symbol: { $0.symbol }, colors: { _ in [Neon.violet, Neon.cyan] },
                                                                    identifier: { "banco.\($0.rawValue)" }))
    }

    /// Ajustes, one group at a time.
    @Test func theGroupsOfAjustes() async throws {
        try await time("grupo: Apariencia", AppearanceSettings())
        try await time("grupo: Juego", GameSettings())
        try await time("grupo: Castigos y turnos", PenaltySettings())
        try await time("grupo: Tiempos", TimeSettings())
        try await time("grupo: Pantalla", ScreenSettings())
        try await time("grupo: Contenido", NavigationStack { ContentSettings() })
        try await time("grupo: Hot", HotSettings())
        try await time("grupo: Ayuda", HelpSettings())
        try await time("grupo: Restablecer", ResetSettings())
        try await time("grupo: Invítame a un café", TipJarSection())
        try await time("grupo: Responsabilidad", ResponsibilitySettings())
    }

    /// The longest page of all, Juegos visibles: what each of its rows is made of, eighteen times.
    @Test func theRowsOfAPage() async throws {
        let drag = TileDrag()
        let games = GameKind.allCases
        func rows<Row: View>(@ViewBuilder _ row: @escaping (GameKind) -> Row) -> some View {
            ScrollView { VStack(spacing: 22) { ForEach(games) { row($0) } } }
        }
        func label(_ kind: GameKind) -> RowLabel { RowLabel(title: kind.title, symbol: kind.symbol, colors: kind.gradient(for: .normal)) }
        func grip(_ kind: GameKind) -> some View {
            HStack(spacing: 10) {
                label(kind)
                Spacer(minLength: 0)
                Image(systemName: "line.3.horizontal").font(.subheadline.weight(.semibold)).foregroundStyle(.tertiary)
            }
        }
        try await time("18 textos", rows { Text($0.title) })
        try await time("18 filas con su icono", rows { label($0) })
        try await time("… y su asa", rows { grip($0) })
        try await time("18 interruptores a secas", rows { _ in Toggle("Luz", isOn: .constant(true)).labelsHidden() })
        try await time("18 interruptores con un texto", rows { kind in Toggle(kind.title, isOn: .constant(true)) })
        try await time("18 interruptores con su fila", rows { kind in Toggle(isOn: .constant(true)) { grip(kind) } })
        try await time("… que se mueven con el dedo", rows { kind in
            Toggle(isOn: .constant(true)) { grip(kind) }
                .movable(kind, drag: drag, session: session, calm: false) { games }
        }.movesGames(drag, session: session, calm: false, order: { games }) { _ in Color.clear })
        try await time("… en su apartado", ScrollView {
            GlassSection(title: "Juegos") { ForEach(games) { kind in Toggle(isOn: .constant(true)) { grip(kind) } } }
        })
    }

    /// Opening something over something else, and closing it: how much of it is what comes in, and how much whatever lies underneath.
    @Test func whatOpeningCosts() async throws {
        note("   abrir  la peor  cerrar  la peor   (ms de trabajo de este hilo; la peor pasada, entera)")
        let nothing = Color.clear
        let home = HomeView(arrivesWhole: true)
        try await open("una hoja vacía sobre nada", .sheet, over: nothing, nothing)
        try await open("una hoja vacía sobre la portada", .sheet, over: home, nothing)
        try await open("Ajustes sobre nada", .sheet, over: nothing, SettingsView())
        try await open("Ajustes sobre la portada", .sheet, over: home, SettingsView())
        try await open("¿Quién juega? sobre nada", .sheet, over: nothing, NavigationStack { PlayersView() })
        try await open("¿Quién juega? sobre la portada", .sheet, over: home, NavigationStack { PlayersView() })
        try await open("Marcador sobre la portada", .sheet, over: home, ScoreboardView())
        try await open("una pantalla vacía sobre nada", .cover, over: nothing, nothing)
        try await open("una pantalla vacía sobre la portada", .cover, over: home, nothing)
        try await open("Yo nunca sobre nada", .cover, over: nothing, GameRouter(game: ActiveGame(kind: .neverHave, mode: .normal)))
        try await open("Yo nunca sobre la portada", .cover, over: home, GameRouter(game: ActiveGame(kind: .neverHave, mode: .normal)))
    }

    /// iOS tells everything under a sheet, and all that is in it, that it has come up or gone down. Glass passes it on to whatever it carries,
    /// and its words are drawn again: what each way of laying it costs.
    @Test func whatASheetWakesUp() async throws {
        note("   abrir  la peor  cerrar  la peor   (una hoja vacía, sobre…)")
        let nothing = Color.clear
        let shape = Self.corners
        let conductor = IconConductor()
        func tile(_ kind: GameKind) -> GameTile { GameTile(kind: kind, mode: .normal, enabled: true, cue: conductor.cue(for: kind, in: .normal)) }
        func words(_ kind: GameKind) -> some View {
            VStack { Text(kind.title); Text(kind.tagline); Text(kind.title) }.frame(maxWidth: .infinity, minHeight: 150)
        }
        func under(_ name: String, _ room: some View) async throws { try await open(name, .sheet, over: room, nothing, times: 3) }
        try await under("la noche", NightBackground(colors: [Neon.violet, Neon.cyan]))
        try await under("48 textos", grid { words($0) })
        try await under("… dentro de 16 cristales", grid { words($0).glassPane(in: shape) }.environment(\.panesTogether, true))
        try await under("… con 16 cristales detrás", grid { words($0).glassPane(in: shape) })
        try await under("… dentro de 16 cristales en un grupo", GlassGroup(spacing: 4) { grid { words($0).glassPane(in: shape) } })
        try await under("16 fichas en un grupo", GlassGroup(spacing: 4) { grid { tile($0) } })
        try await under("16 fichas, cada una con su cristal detrás", grid { tile($0) })
        try await under("16 fichas sobre un grupo de cristales", ZStack {
            GlassGroup(spacing: 4) { grid { _ in Color.clear.frame(height: 182).glassPane(in: shape) } }
            grid { tile($0) }.environment(\.paintedPanes, true)
        })
        try await under("la portada", HomeView(arrivesWhole: true))
        note("   abrir  la peor  cerrar  la peor   (sobre nada…)")
        try await open("Ajustes, cada cosa dentro de su cristal", .sheet, over: nothing, SettingsView().environment(\.panesTogether, true), times: 4)
        try await open("Ajustes, con los cristales detrás", .sheet, over: nothing, SettingsView(), times: 4)
        try await open("Marcador", .sheet, over: nothing, ScoreboardView(), times: 4)
        try await open("¿Quién juega?", .sheet, over: nothing, NavigationStack { PlayersView() }, times: 4)
        try await open("una barra vacía", .sheet, over: nothing, NavigationStack { nothing }, times: 4)
        try await open("… con su botón", .sheet, over: nothing, NavigationStack {
            nothing.toolbar { ToolbarItem(placement: .confirmationAction) { Button("Listo") {} } }
        }, times: 4)
    }

    /// Half of the tiles of the home wait off the screen, and their glass answers all the same to whatever opens. Put out, does it still? And
    /// how long does it take to light it again, once a finger lands on the picker?
    @Test func whatGlassThatSleepsCosts() async throws {
        let nothing = Color.clear, conductor = IconConductor()
        func tile(_ kind: GameKind) -> GameTile { GameTile(kind: kind, mode: .normal, enabled: true, cue: conductor.cue(for: kind, in: .normal)) }
        let tiles = GlassGroup(spacing: 4) { grid { tile($0) } }
        note("   abrir  la peor  cerrar  la peor   (una hoja vacía, sobre…)")
        try await open("16 fichas en un grupo", .sheet, over: tiles, nothing)
        try await open("… con el cristal apagado", .sheet, over: tiles.environment(\.panesAsleep, true), nothing)
        try await open("… que no existen", .sheet, over: nothing, nothing)
        // With the glass in a layer of its own, under them, it can be taken away and put back without touching the tiles.
        let apart = ApartPanes {
            GlassGroup(spacing: 4) { grid { _ in Color.clear.frame(height: 182).glassPane(in: Self.corners) } }
        } tiles: {
            grid { tile($0) }.environment(\.paintedPanes, true)
        }
        try await open("… con sus cristales en otra capa", .sheet, over: apart, nothing)
        try await open("… y la capa quitada", .sheet, over: apart.environment(\.panesAsleep, true), nothing)
        note("  apagar  la peor  encender la peor")
        try await open("16 fichas en un grupo", .sleep, over: tiles, nothing)
        try await open("… fuera de la pantalla", .sleep, over: tiles.offset(x: 600), nothing)
        try await open("… con sus cristales en otra capa", .sleep, over: apart, nothing)
    }

    /// Loose panes, like those of a game, against the same ones with a container for each: what a sheet that opens over them pays.
    @Test func whatAContainerForEachPaneCosts() async throws {
        let nothing = Color.clear, pane = Color.clear.frame(height: 182)
        let boxed = pane.background { GlassEffectContainer(spacing: 0) { Color.clear.glassEffect(.regular, in: Self.corners) } }
        let loose = pane.glassPane(in: Self.corners)
        note("   abrir  la peor  cerrar  la peor   (una hoja vacía, sobre…)")
        try await open("16 cristales sueltos", .sheet, over: grid { _ in loose }, nothing)
        try await open("… cada uno en su contenedor", .sheet, over: grid { _ in boxed }, nothing)
        try await open("… todos en el mismo", .sheet, over: GlassGroup(spacing: 4) { grid { _ in loose } }, nothing)
        try await open("3 cristales sueltos", .sheet, over: VStack { loose; loose; loose }, nothing)
        try await open("… cada uno en su contenedor", .sheet, over: VStack { boxed; boxed; boxed }, nothing)
    }

    /// Not a measure either: the same things with each pane round what it carries, and with each pane behind it. Two pictures of each, in dark
    /// and in light, next to the file of the bench: they must look the same.
    @Test func bothWaysOfLayingGlass() async throws {
        guard let path = ProcessInfo.processInfo.environment["BENCH"] else { return }
        let folder = URL(fileURLWithPath: path).deletingLastPathComponent()
        let colors = [Neon.violet, Neon.cyan], conductor = IconConductor()
        func page(_ content: some View) -> some View {
            ScrollView { VStack(spacing: 20) { content }.padding(.horizontal, Metrics.gutter).padding(.top, 60) }
                .background { NightBackground(colors: colors) }
        }
        func pictures(_ name: String, _ view: some View) async throws {
            for (style, shade) in [(UIUserInterfaceStyle.dark, "oscuro"), (.light, "claro")] {
                for together in [true, false] {
                    let window = try Self.stage()
                    window.overrideUserInterfaceStyle = style
                    show(view.environment(\.panesTogether, together).environment(\.idleMotion, false), in: window)
                    try await Task.sleep(for: .milliseconds(900))
                    let format = UIGraphicsImageRendererFormat()
                    format.scale = 2
                    let picture = UIGraphicsImageRenderer(size: window.bounds.size, format: format).image { _ in
                        window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
                    }
                    let file = folder.appending(path: "cristal-\(name)-\(shade)-\(together ? "alrededor" : "detras").png")
                    try #require(picture.pngData()).write(to: file)
                    window.isHidden = true
                    window.rootViewController = nil
                }
            }
        }
        try await pictures("ajustes", page(Group { AppearanceSettings(); GameSettings(); PenaltySettings() }))
        try await pictures("contenido", page(Group { ContentSettings(); HotSettings() }))
        try await pictures("aviso", page(Group { HotConsentCard {}; ResponsibilitySettings() }))
        try await pictures("carta", page(Group {
            GlassSegmented(options: PartyMode.allCases, selection: .constant(.normal), title: \.title, symbol: { $0.symbol },
                           colors: { _ in colors }, identifier: { "banco.\($0.rawValue)" })
            PromptCardView(text: "Yo nunca he cantado en un karaoke", colors: colors, eyebrow: "Yo nunca", symbol: "wineglass.fill")
                .frame(height: 300)
            SipBadge(count: 2, lexicon: session.lexicon, prefix: "Quien sí, bebe")
            PlayerPicker(players: session.players, selection: .constant(Set(session.players.prefix(1).map(\.id))))
            BigButton(title: "Siguiente", symbol: "arrow.right") {}
        }))
        // The tiles of the home, the only thing here in a container: does what lies on its glass show?
        try await pictures("fichas", page(GlassEffectContainer(spacing: 4) {
            EvenGrid(columns: .fixed(2), spacing: 12) {
                ForEach(GameKind.allCases.prefix(6)) { kind in GameTile(kind: kind, mode: .normal, enabled: true, cue: conductor.cue(for: kind, in: .normal)) }
            }
        }))
        for kind in [GameKind.wouldRather, .thermometer, .impostor, .roulette] {
            try await pictures(kind.rawValue, GameRouter(game: ActiveGame(kind: kind, mode: .normal)))
        }
    }

    /// The price of each thing that screens are made of: sixty of each, on sixty little boxes. What to use less of.
    @Test func thePriceOfEachThing() async throws {
        note("  imagen    total  primera   (sesenta de cada)")
        let box = Rectangle().fill(Neon.violet).frame(width: 40, height: 40)
        let shape = RoundedRectangle(cornerRadius: 12, style: .continuous)
        let colors = GameKind.neverHave.gradient(for: .normal)
        func many<Piece: View>(@ViewBuilder _ piece: @escaping (Int) -> Piece) -> some View {
            EvenGrid(columns: .fixed(6), spacing: 8) { ForEach(0..<60, id: \.self) { piece($0) } }
        }
        try await time("nada", many { _ in Color.clear.frame(width: 40, height: 40) })
        try await time("cajas", many { _ in box })
        try await time("+ opacity", many { _ in box.opacity(0.5) })
        try await time("+ offset", many { _ in box.offset(x: 2) })
        try await time("+ posed", many { _ in box.posed(x: 2) })
        try await time("+ rotationEffect", many { _ in box.rotationEffect(.degrees(8)) })
        try await time("+ scaleEffect", many { _ in box.scaleEffect(0.9) })
        try await time("+ padding", many { _ in box.padding(2) })
        try await time("+ frame", many { _ in box.frame(maxWidth: .infinity, minHeight: 42) })
        try await time("+ background", many { _ in box.background { box } })
        try await time("+ overlay", many { _ in box.overlay { box } })
        try await time("+ clipShape", many { _ in box.clipShape(shape) })
        try await time("+ allowsHitTesting", many { _ in box.allowsHitTesting(false) })
        try await time("+ accessibilityHidden", many { _ in box.accessibilityHidden(true) })
        try await time("+ accessibilityLabel", many { _ in box.accessibilityLabel("Una caja") })
        try await time("+ accessibilityIdentifier", many { _ in box.accessibilityIdentifier("caja") })
        try await time("+ accessibilityElement(combine)", many { _ in box.accessibilityElement(children: .combine) })
        try await time("+ environment", many { _ in box.environment(\.largeCards, true) })
        try await time("+ transition", many { _ in box.transition(.opacity) })
        try await time("+ transition(.pop)", many { _ in box.transition(.pop(calm: false)) })
        let fade = AnyTransition.opacity.animation(.easeOut(duration: 0.14))
        func apart(_ pose: PoseEffect) -> AnyTransition { .modifier(active: pose.ignoredByLayout(), identity: PoseEffect().ignoredByLayout()).combined(with: fade) }
        let pieces = AnyTransition.asymmetric(insertion: apart(PoseEffect(y: 20, scale: 0.8)), removal: apart(PoseEffect(scale: 0.9)))
        try await time("… hecha con las piezas de iOS", many { _ in box.transition(pieces) })
        try await time("+ animation(value:)", many { _ in box.animation(.smooth, value: 1) })
        try await time("+ motion(value:)", many { _ in box.motion(.smooth, value: 1) })
        try await time("+ id", many { box.id("caja \($0)") })
        try await time("+ onChange", many { box.onChange(of: $0) {} })
        try await time("+ onAppear", many { _ in box.onAppear {} })
        try await time("+ task", many { _ in box.task {} })
        try await time("+ onGeometryChange", many { _ in box.onGeometryChange(for: CGSize.self) { $0.size } action: { _ in } })
        try await time("+ contentShape", many { _ in box.contentShape(.rect) })
        try await time("+ disabled", many { _ in box.disabled(false) })
        try await time("+ geometryGroup", many { _ in box.geometryGroup() })
        try await time("+ tint", many { _ in box.tint(Neon.rose) })
        try await time("+ onTapGesture", many { _ in box.onTapGesture {} })
        try await time("GeometryReader con una caja", many { _ in GeometryReader { _ in box }.frame(height: 40) })
        try await time("HStack con una caja", many { _ in HStack { box } })
        try await time("Group(subviews:) con una caja", many { _ in Group(subviews: box) { $0 } })
        try await time("botón sin estilo", many { _ in Button {} label: { box }.buttonStyle(.plain) })
        try await time("botón de cristal", many { _ in Button {} label: { box }.buttonStyle(GlassKeyStyle()) })
        try await time("texto", many { Text(verbatim: "Ana \($0)") })
        try await time("texto en degradado", many { Text(verbatim: "Ana \($0)").gradientText(colors) })
        try await time("texto que se encoge", many { Text(verbatim: "Ana \($0)").lineLimit(1).minimumScaleFactor(0.7) })
        try await time("frase", many { Text(verbatim: "Ana \($0)").phrase($0) })
        try await time("número que rueda", many { Rolling($0) })
        try await time("número que rueda entero", many { Rolling($0, whole: true) })
        try await time("etiqueta", many { Label("Ana \($0)", systemImage: "star.fill") })
        try await time("símbolo", many { _ in Image(systemName: "star.fill") })
        try await time("símbolo en degradado", many { _ in Image(systemName: "star.fill").gradientText(colors) })
        try await time("símbolo con su gesto", many { Image(systemName: "star.fill").iconMotion(.fitting("star.fill"), trigger: $0) })
        try await time("llama", many { _ in LivingFlame(ink: .white) })
        try await time("cristal", many { _ in Color.clear.frame(width: 40, height: 40).glassPane(in: shape) })
        try await time("cristal con color", many { _ in Color.clear.frame(width: 40, height: 40).glassPane(Neon.violet.opacity(0.16), in: shape) })
        try await time("borde", many { _ in Rim(colors, in: .rounded(12)).frame(width: 40, height: 40) })
        try await time("luz", many { _ in SoftLight(colors: colors).frame(width: 40, height: 40) })
        try await time("tarjeta", many { _ in Color.clear.frame(width: 30, height: 30).neonCard(colors, radius: 12, padding: 5) })
        try await time("placa", many { _ in IconPlate(.badge, side: 40, colors: colors).frame(width: 40, height: 40) })
        try await time("insignia", many { _ in NeonBadge(symbol: "star.fill", colors: colors, size: 40) })
        try await time("interruptor", many { _ in Toggle("Luz", isOn: .constant(true)).labelsHidden() })
    }

    /// The first time anything opens, iOS has to get to know everything in it: that is most of what somebody waits for the first time they tap a
    /// game. How much of it can be done beforehand, where nobody sees it: every other game is made once out of sight, and then all of them open.
    ///
    /// It only means something in an app that has not shown anything yet, so each half is asked for by its name:
    /// `banco: theFirstTime theFirstTimeOfTheOthers`.
    @Test func theFirstTime() async throws { try await openEverything(preparing: 0) }

    @Test func theFirstTimeOfTheOthers() async throws { try await openEverything(preparing: 1) }

    /// The same, once the home has rehearsed everything (`Rehearsal`): what each piece takes, all at once and unseen, and what is left for the
    /// finger that opens it.
    @Test func theFirstTimeRehearsed() async throws {
        let games = GameKind.allCases.map { ActiveGame(kind: $0, mode: .normal) }
        for piece in Rehearsal.pieces(games: games) {
            try await Task.sleep(for: .milliseconds(60))
            let start = Self.worked()
            Rehearsal.rehearse(piece, session: session, tips: tips)
            note(String(format: "%8.1f  ensayo de %@", Self.worked() - start, piece.name as NSString))
        }
        note("  aparte  imagen  segunda   (ya ensayado todo)")
        for kind in GameKind.allCases { try await firstTime("juego: \(kind.title)", prepared: false, GameRouter(game: ActiveGame(kind: kind, mode: .normal))) }
        try await firstTime("Ajustes", prepared: false, HomeSheet(sheet: .settings) {})
        try await firstTime("¿Quién juega?", prepared: false, HomeSheet(sheet: .players) {})
        try await firstTime("Marcador", prepared: false, HomeSheet(sheet: .scoreboard) {})
    }

    private func openEverything(preparing half: Int) async throws {
        note("  aparte  imagen  segunda   (hacerlo sin enseñarlo; su primera imagen; y la segunda vez)")
        for (index, kind) in GameKind.allCases.enumerated() {
            try await firstTime("juego: \(kind.title)", prepared: index % 2 == half, GameRouter(game: ActiveGame(kind: kind, mode: .normal)))
        }
        try await firstTime("Ajustes", prepared: half == 0, SettingsView())
        try await firstTime("¿Quién juega?", prepared: half == 1, NavigationStack { PlayersView() })
        try await firstTime("Marcador", prepared: half == 0, ScoreboardView())
    }

    private func firstTime(_ name: String, prepared: Bool, _ view: some View) async throws {
        let window = try Self.stage()
        var aside = 0.0
        if prepared {
            let start = Self.worked()
            // Made and measured as if it were on the screen, in no window at all: nothing in it knows that it has appeared.
            let host = UIHostingController(rootView: view.displaySettings(session).environment(session).environment(tips).modelContainer(CardStore.container))
            _ = host.sizeThatFits(in: window.bounds.size)
            aside = Self.worked() - start
        }
        var firsts: [Double] = []
        for _ in 0..<2 {
            try await Task.sleep(for: .milliseconds(120))
            let window = try Self.stage()
            let start = Self.worked()
            show(view, in: window)
            firsts.append(Self.worked() - start)
            try await Task.sleep(for: .milliseconds(250))
            window.isHidden = true
            window.rootViewController = nil
        }
        note(String(format: "%8.1f %7.1f %8.1f  %@%@", aside, firsts[0], firsts[1], name as NSString, prepared ? " (preparado)" : ""))
    }

    /// The first sheets and the first game to open, really opening, in an app that has not opened anything yet: each of these in its own one.
    /// `banco: firstDoors firstDoorsRehearsed firstDoorsAfterAHiddenBar firstDoorsAfterAHiddenSheet`.
    @Test func firstDoors() async throws { try await openFirstDoors("sin ensayar nada") }

    @Test func firstDoorsRehearsed() async throws {
        try await rehearseEverything()
        try await openFirstDoors("con todo ensayado")
    }

    /// And after a bar with its button, or a whole sheet as plain as can be, have come and gone in a window behind all the others: what iOS only
    /// makes for a window is not rehearsed otherwise.
    @Test func firstDoorsAfterAHiddenBar() async throws {
        try await rehearseEverything()
        try await showBehind(asSheet: false)
        try await openFirstDoors("con todo ensayado y una barra detrás de todo")
    }

    @Test func firstDoorsAfterAHiddenSheet() async throws {
        try await rehearseEverything()
        try await showBehind(asSheet: true)
        try await openFirstDoors("con todo ensayado y una hoja detrás de todo")
    }

    private func rehearseEverything() async throws {
        let start = Self.worked()
        for piece in Rehearsal.pieces(games: GameKind.allCases.map { ActiveGame(kind: $0, mode: .normal) }) {
            try await Task.sleep(for: .milliseconds(20))
            Rehearsal.rehearse(piece, session: session, tips: tips)
        }
        note(String(format: "%8.1f  todos los ensayos", Self.worked() - start))
    }

    private func showBehind(asSheet: Bool) async throws {
        let window = UIWindow(windowScene: try Self.scene())
        window.windowLevel = UIWindow.Level(rawValue: UIWindow.Level.normal.rawValue - 1)
        window.isUserInteractionEnabled = false
        window.accessibilityElementsHidden = true
        let plain = UIHostingController(rootView: NavigationStack {
            Color.clear.toolbar { ToolbarItem(placement: .confirmationAction) { Button("Listo") {} } }
        })
        let start = Self.worked()
        window.rootViewController = asSheet ? UIViewController() : plain
        window.isHidden = false
        if asSheet { window.rootViewController?.present(plain, animated: false) }
        try await Task.sleep(for: .milliseconds(300))
        if asSheet { window.rootViewController?.dismiss(animated: false) }
        try await Task.sleep(for: .milliseconds(100))
        window.isHidden = true
        window.rootViewController = nil
        note(String(format: "%8.1f  %@ detrás de todo", Self.worked() - start, (asSheet ? "la hoja" : "la barra") as NSString))
    }

    private func openFirstDoors(_ how: String) async throws {
        Watchman.start()
        let settings = Door(), score = Door(), game = Door()
        let window = try Self.stage()
        show(Color.black.ignoresSafeArea()
            .modifier(Doorway(door: settings, kind: .sheet, beyond: AnyView(HomeSheet(sheet: .settings) {}.displaySettings(session))))
            .modifier(Doorway(door: score, kind: .sheet, beyond: AnyView(HomeSheet(sheet: .scoreboard) {}.displaySettings(session))))
            .modifier(Doorway(door: game, kind: .cover, beyond: AnyView(GameRouter(game: ActiveGame(kind: .neverHave, mode: .normal)).displaySettings(session)))),
             in: window)
        try await Task.sleep(for: .seconds(1.5))
        note("  abrir    peor   cerrar    peor   \(how)")
        for (door, name) in [(settings, "Ajustes"), (score, "Marcador"), (game, "Yo nunca")] {
            for time in ["la primera vez", "la segunda"] {
                var times: [Double] = []
                for opens in [true, false] {
                    Watchman.longest = 0
                    let start = Self.worked()
                    door.isOpen = opens
                    try await Task.sleep(for: .milliseconds(1400))
                    times += [Self.worked() - start, Watchman.longest]
                }
                note(String(format: "%7.1f %7.1f %8.1f %7.1f   %@, %@", times[0], times[1], times[2], times[3], name as NSString, time as NSString))
            }
        }
        window.isHidden = true
        window.rootViewController = nil
    }

    /// What closes the app, to be sure that `whatMovesIsLaidOutAwayFromTheMainThread` would see it: a list that SwiftUI makes at the last moment. Each says
    /// what it is about to try; with nothing after that, it was the end of it.
    @Test func aLazyListMadeLate() async throws {
        try await stretch("una rejilla perezosa", LazyVGrid(columns: [GridItem(.adaptive(minimum: 90))]) { Self.numbers })
    }

    @Test func aListThatMayNotFit() async throws {
        try await stretch("una lista en un ViewThatFits", VStack {
            Text(verbatim: "Título")
            ViewThatFits(in: .vertical) {
                VStack { Self.numbers }
                ScrollView { VStack { Self.numbers } }
            }
        })
    }

    private static var numbers: some View { ForEach(0..<16, id: \.self) { Text(verbatim: "\($0)").padding(4) } }

    private func stretch(_ name: String, _ view: some View) async throws {
        note("\(name): a ver si aguanta…")
        let window = try Self.stage()
        window.rootViewController = UIHostingController(rootView: Elastic(sizes: [CGSize(width: 380, height: 620), CGSize(width: 260, height: 300)]) { view })
        window.isHidden = false
        try await Task.sleep(for: .seconds(1.5))
        note("… aguanta (colocada \(Surveyed.here) veces aquí y \(Surveyed.elsewhere) en el otro hilo)")
        window.isHidden = true
    }

    /// A night is long: every screen opened and closed again and again. What each time leaves in memory for good, and how many of those screens
    /// are still there long after they were closed.
    @Test func whatStaysBehind() async throws {
        note("KB cada vez   sin irse   (ya conocida, cuatro veces más)")
        for kind in GameKind.allCases {
            try await leaveBehind("juego: \(kind.title)", GameRouter(game: ActiveGame(kind: kind, mode: kind == .dares ? .hot : .normal)))
        }
        try await leaveBehind("Ajustes", HomeSheet(sheet: .settings) {})
        try await leaveBehind("¿Quién juega?", HomeSheet(sheet: .players) {})
        try await leaveBehind("Marcador", HomeSheet(sheet: .scoreboard) {})
        try await leaveBehind("Juegos visibles", GameVisibilityView())
        try await leaveBehind("Mis cartas", CustomCardsView())
        try await leaveBehind("la portada", HomeView(arrivesWhole: true))
    }

    private func leaveBehind(_ name: String, _ view: some View) async throws {
        var ghosts: [Ghost] = [], before = 0.0
        for time in 0..<6 {
            if time == 2 { before = Self.heap() }
            let window = try Self.stage(), ghost = Ghost()
            show(view, in: window)
            ghost.screen = window.rootViewController
            ghosts.append(ghost)
            try await Task.sleep(for: .milliseconds(280))
            window.isHidden = true
            window.rootViewController = nil
            try await Task.sleep(for: .milliseconds(100))
        }
        try await Task.sleep(for: .milliseconds(500))
        let left = ghosts.filter { $0.screen != nil }.count
        note(String(format: "%11.0f %10d   %@", (Self.heap() - before) / 4, left, name as NSString))
    }

    /// Everything the app has asked for in memory and not given back, in KB.
    private static func heap() -> Double {
        #if canImport(Darwin)
        var tally = malloc_statistics_t()
        malloc_zone_statistics(nil, &tally)
        return Double(tally.size_in_use) / 1024
        #else
        return 0
        #endif
    }

    /// Whether what is made in no window finds out: a game would deal its first card, and nobody has opened it.
    @Test func whatNobodySees() async throws {
        final class Witness { var seen: [String] = [] }
        let witness = Witness()
        let host = UIHostingController(rootView: Text("hola")
            .onAppear { witness.seen.append("onAppear") }
            .task { witness.seen.append("task") }
            .onGeometryChange(for: CGSize.self) { $0.size } action: { witness.seen.append("medida \(Int($0.width))") })
        host.view.frame = CGRect(x: 0, y: 0, width: 402, height: 874)
        host.view.layoutIfNeeded()
        CATransaction.flush()
        try await Task.sleep(for: .milliseconds(400))
        note("sin ventana ha pasado: \(witness.seen.isEmpty ? "nada" : witness.seen.joined(separator: ", ")); capas: \(host.view.layer.sublayers?.count ?? 0)")
    }

    /// - Parameters:
    ///   - room: what is there all the time.
    ///   - beyond: what comes over it and goes away again, that many times. The first one, when all of it is new, does not count.
    private func open(_ name: String, _ kind: Doorway.Kind, over room: some View, _ beyond: some View, times: Int = 5) async throws {
        Watchman.start()
        let door = Door()
        let window = try Self.stage()
        show(room.modifier(Doorway(door: door, kind: kind, beyond: AnyView(beyond.displaySettings(session)))), in: window)
        // Whatever is underneath has to be finished.
        try await Task.sleep(for: .seconds(2.5))
        // What it does by itself, with nobody opening anything.
        let still = Self.worked()
        try await Task.sleep(for: .milliseconds(500))
        let rest = (Self.worked() - still) / 500
        var openings: [Double] = [], closings: [Double] = [], opened: [Double] = [], closed: [Double] = []
        for _ in 0..<times {
            for opens in [true, false] {
                Watchman.longest = 0
                let start = Self.worked()
                door.isOpen = opens
                try await Task.sleep(for: .milliseconds(1100))
                let work = Self.worked() - start - rest * 1100
                if opens { openings.append(work); opened.append(Watchman.longest) } else { closings.append(work); closed.append(Watchman.longest) }
            }
        }
        func middle(_ times: [Double]) -> Double { times.dropFirst().sorted()[(times.count - 1) / 2] }
        note(String(format: "%8.1f %8.1f %7.1f %8.1f  %@", middle(openings), middle(opened), middle(closings), middle(closed), name as NSString))
        window.isHidden = true
        window.rootViewController = nil
    }
}

/// A screen that has been closed: nothing here holds it.
@MainActor
private final class Ghost { weak var screen: UIViewController? }

/// Times each turn of the main thread, from waking up to going back to sleep: the longest one is what a finger or an animation has to wait for.
@MainActor
private enum Watchman {
    static var longest = 0.0
    private static var woke: Double?
    private static var isOnDuty = false

    static func start() {
        guard !isOnDuty else { return }
        isOnDuty = true
        let moments = CFRunLoopActivity.afterWaiting.rawValue | CFRunLoopActivity.beforeWaiting.rawValue
        let observer = CFRunLoopObserverCreateWithHandler(kCFAllocatorDefault, moments, true, 0) { _, moment in
            let now = ProcessInfo.processInfo.systemUptime * 1000
            MainActor.assumeIsolated {
                if moment == .afterWaiting { woke = now } else if let start = woke { longest = max(longest, now - start) }
            }
        }
        CFRunLoopAddObserver(CFRunLoopGetMain(), observer, .commonModes)
    }
}

@MainActor
@Observable
private final class Door {
    var isOpen = false
}

/// Tiles over a layer with their panes, which goes away when nobody can see it.
private struct ApartPanes<Panes: View, Tiles: View>: View {
    @ViewBuilder let panes: Panes
    @ViewBuilder let tiles: Tiles
    @Environment(\.panesAsleep) private var asleep

    var body: some View {
        ZStack {
            if !asleep { panes }
            tiles
        }
    }
}

/// Something that opens over what is there.
private struct Doorway: ViewModifier {
    /// The last one opens nothing: the glass of the room is put out, and closing it lights it again.
    enum Kind { case sheet, cover, sleep }

    let door: Door
    let kind: Kind
    let beyond: AnyView

    func body(content: Content) -> some View {
        @Bindable var door = door
        switch kind {
        case .sheet: content.sheet(isPresented: $door.isOpen) { beyond }
        case .cover: content.fullScreenCover(isPresented: $door.isOpen) { beyond }
        case .sleep: content.environment(\.panesAsleep, door.isOpen)
        }
    }
}

/// The other half of the bench: which thread moves what moves.
extension Workbench {
    private static var gear: some View { Image(systemName: "gear").font(.largeTitle) }
    private static var turning: some View { Restless { gear.modifier(Nod(angle: $0 ? 90 : 0).ignoredByLayout()) } }

    /// The same turning icon, always, next to whatever repeats: each of these is asked again and again whether it has to let go of some view.
    @Test func whoStopsItRepeating() async throws {
        let turning = Self.turning, gear = Self.gear
        let letters = ["a", "b", "c", "d"]
        note("    aquí   detrás  fotogramas aquí, mientras algo se mueve solo junto a…")
        try await watch("nada", turning)
        try await watch("nada, sin los ajustes de la app", bare: true, turning)
        try await watch("nada que se mueva", gear)
        try await watch("cuatro letras, una a una", VStack { turning; Text("a"); Text("b"); Text("c"); Text("d") })
        try await watch("un ForEach de números fijos", VStack { turning; ForEach(0..<4) { Text(verbatim: "\($0)") } })
        try await watch("un ForEach con nombres", VStack { turning; ForEach(letters, id: \.self) { Text($0) } })
        try await watch("un ForEach con nombres, sin los ajustes de la app", bare: true, VStack { turning; ForEach(letters, id: \.self) { Text($0) } })
        try await watch("un ForEach en un HStack", HStack { turning; ForEach(letters, id: \.self) { Text($0) } })
        try await watch("un ForEach en un ZStack", ZStack { turning; ForEach(letters, id: \.self) { Text($0) } })
        try await watch("un ForEach en su propio VStack", VStack { turning; VStack { ForEach(letters, id: \.self) { Text($0) } } })
        try await watch("un ForEach en un diseño propio", VStack { turning; EvenGrid(columns: .fixed(2), spacing: 12) { ForEach(letters, id: \.self) { Text($0) } } })
        try await watch("un ForEach en una lista que se desplaza", VStack { turning; ScrollView { VStack { ForEach(letters, id: \.self) { Text($0) } } } })
        try await watch("un ForEach perezoso", VStack { turning; ScrollView { LazyVStack { ForEach(letters, id: \.self) { Text($0) } } } })
        try await watch("un número que rueda, quieto", VStack { turning; Rolling(38) })
        try await watch("un Group de varias", VStack { turning; Group(subviews: Group { Text("a"); Text("b") }) { $0 } })
        try await watch("(dentro) de un ForEach", VStack { ForEach(letters.prefix(1), id: \.self) { _ in turning } })
        try await watch("(dentro) de una lista que se desplaza", ScrollView { turning })
        try await watch("(dentro) de un if", VStack { if letters.count > 2 { turning } })
        try await watch("(dentro) de un switch", VStack {
            switch letters.count {
            case 4: turning
            default: gear
            }
        })
        try await watch("(dentro) de algo con identidad", turning.id(7))
        try await watch("(dentro) de algo que entra y sale", VStack { if letters.count > 2 { turning.transition(.opacity) } })
        try await watch("algo que se fue hace un momento", Leaving { turning })
    }

    /// Something that everybody can read changes, while something else moves. SwiftUI hears of a change just before it is made; and if what it is
    /// drawing in its own thread needs this one right then, it may ask on the spot. Whoever answers at that moment says the old value, and is not told
    /// of the new one: it had already been announced. How many times somebody stays behind for good, and how many somebody was asked at that moment.
    @Test func whoIsLeftBehind() async throws {
        note("   veces  de   a mitad  que alguien se queda con lo de antes, si algo cambia mientras…")
        try await countLeftBehind("… nada se mueve", .nothing) { usleep(4000); $0.second = $1 }
        try await countLeftBehind("… algo se mueve solo", .loose) { usleep(4000); $0.second = $1 }
        // With the glass round it, SwiftUI has to ask this thread on every frame.
        try await countLeftBehind("… algo se mueve dentro de un cristal", .panes(1)) { usleep(4000); $0.second = $1 }
        try await countLeftBehind("… algo se mueve dentro de seis", .panes(6)) { usleep(4000); $0.second = $1 }
        try await countLeftBehind("… lo mismo, y se lee en el ForEach", .panes(6), by: .cells) { usleep(4000); $0.second = $1 }
        try await countLeftBehind("… lo mismo, y se avisa también después", .panes(6), by: .cells, read: { $0.saidTwice }) { usleep(4000); $0.saidTwice = $1 }
        try await countLeftBehind("… lo mismo, y lo mira uno solo", .panes(6), by: .cells, readers: 1) { usleep(4000); $0.second = $1 }
        // As in a button: SwiftUI itself calls whoever does it.
        try await countLeftBehind("… lo mismo, y lo cambia SwiftUI", .panes(6), by: .cells) { $0.asked = $1 }
        try await countLeftBehind("… lo mismo, con un @State", .panes(6), by: .state) { usleep(4000); $0.tell($1) }
    }

    /// The same with the screen where it was seen, as it was then: one of the four tips stayed faded, as if somebody were still paying.
    @Test func whichTipStaysFaded() async throws {
        note("   veces  de   a mitad  que una ficha se queda apagada, si cada una mira por su cuenta…")
        try await countFaded("… lo que se comparte")
        try await countFaded("… sin confeti", confetti: false)
        try await countFaded("… y todo cambia de una vez", atOnce: true)
        // Whoever holds the tiles is not drawn again, so nobody puts right the one that has read too early.
        try await countFaded("… y quien las lleva no mira nada", alone: true)
        try await countFaded("… y quien las lleva no mira nada, de una vez", alone: true, atOnce: true)
        try await countFaded("… y quien las lleva no mira nada, y se avisa también después", alone: true, twice: true)
    }

    /// One invitation after another: the tapped tile waits, the rest fade, and all of them have to come back.
    private func countFaded(_ name: String, confetti: Bool = true, alone: Bool = false, atOnce: Bool = false, twice: Bool = false) async throws {
        let till = Till(twice: twice), said = Said(), window = try Self.stage(), invitations = 120
        show(TipsAsTheyWere(till: till, said: said, confetti: confetti, alone: alone), in: window)
        try await Task.sleep(for: .milliseconds(1200))
        var behind = 0
        for number in 1...invitations {
            till.pay(for: Tip.allCases[number % 4])
            try await Task.sleep(for: .milliseconds(60) + .microseconds(Int.random(in: 0...16_000)))
            said.isChanging = true
            if atOnce {
                withAnimation(.snappy) { till.given += 1; till.paid() }
            } else {
                withAnimation(.snappy) { till.given += 1 }
                usleep(2000)
                till.paid()
            }
            said.isChanging = false
            try await Task.sleep(for: .milliseconds(60))
            if !said.all(0) {
                try await Task.sleep(for: .milliseconds(400))
                if !said.all(0) { behind += 1 }
            }
        }
        note(String(format: "%8d %4d %8d   %@", behind, invitations, said.between, name as NSString))
        // Who asked, the first time.
        if let asked = said.asked { print("QUIEN \(name)\n" + asked.joined(separator: "\n")) }
        window.isHidden = true
        window.rootViewController = nil
    }

    /// What moves while something changes.
    private enum Moving {
        case nothing, loose, panes(Int)
    }

    /// Who reads what changes: twelve views, the cells of a list themselves, or the readers of something that a view keeps.
    private enum Readership {
        case views, cells, state
    }

    /// Changes something again and again, and counts the times that some of its readers is still showing what there was before.
    private func countLeftBehind(_ name: String, _ moving: Moving, by readership: Readership = .views, readers: Int = 12,
                                 read: @escaping (Shared) -> Int = { $0.second }, _ change: (Shared, Int) -> Void) async throws {
        let shared = Shared(), said = Said(), window = try Self.stage(), changes = 250
        show(VStack {
            switch moving {
            case .nothing: Self.gear
            case .loose: Self.turning
            case .panes(let count):
                HStack { ForEach(0..<count, id: \.self) { _ in Self.turning.padding(4).glassPane(in: Self.corners) } }
                    .environment(\.panesTogether, true)
            }
            switch readership {
            case .views: ForEach(0..<readers, id: \.self) { Reader(index: $0, shared: shared, said: said, read: read) }
            case .cells: ForEach(0..<readers, id: \.self) { said.words($0, read(shared)) }
            case .state: Teller(readers: readers, shared: shared, said: said)
            }
            Errand(shared: shared)
        }, in: window)
        try await Task.sleep(for: .milliseconds(500))
        var behind = 0
        for value in 1...changes {
            said.isChanging = true
            change(shared, value)
            said.isChanging = false
            // Time enough to be drawn; and for whoever is only slow, more.
            try await Task.sleep(for: .milliseconds(25))
            if !said.all(value) {
                try await Task.sleep(for: .milliseconds(250))
                if !said.all(value) { behind += 1 }
            }
            // The next one, at another moment of the frame.
            try await Task.sleep(for: .microseconds(Int.random(in: 0...9000)))
        }
        note(String(format: "%8d %4d %8d   %@", behind, changes, said.between, name as NSString))
        window.isHidden = true
        window.rootViewController = nil
    }

    @Test func whoMovesEachEffect() async throws {
        let gear = Self.gear
        note("    aquí   detrás  fotogramas aquí, mientras se mueve solo un…")
        try await watch("giro", Restless { gear.rotationEffect(.degrees($0 ? 90 : 0)) })
        try await watch("desplazamiento", Restless { gear.offset(x: $0 ? 40 : 0) })
        try await watch("opacidad", Restless { gear.opacity($0 ? 0.3 : 1) })
        try await watch("escala", Restless { gear.scaleEffect($0 ? 1.4 : 1) })
        try await watch("efecto propio", Restless { gear.modifier(Nod(angle: $0 ? 90 : 0)) })
        try await watch("efecto propio en 3D", Restless { gear.modifier(FlipEffect(angle: $0 ? 60 : 0).ignoredByLayout()) })
        try await watch("modificador con cuerpo", Restless { gear.modifier(Bodily(angle: $0 ? 90 : 0)) })
        try await watch("color", Restless { gear.foregroundStyle($0 ? Neon.violet : Neon.cyan) })
        try await watch("ancho", Restless { Color.red.frame(width: $0 ? 200 : 100, height: 40) })
        try await watch("trazo", Restless { Circle().trim(from: 0, to: $0 ? 1 : 0.2).stroke(Neon.violet, lineWidth: 8).frame(width: 90, height: 90) })
        try await watch("giro con un ritmo propio", Restless(.init(Wave())) { gear.rotationEffect(.degrees($0 ? 90 : 0)) })
        try await watch("keyframeAnimator", gear.keyframeAnimator(initialValue: 0.0, repeating: true) { $0.rotationEffect(.degrees($1)) } keyframes: { _ in
            LinearKeyframe(90, duration: 1)
            LinearKeyframe(0, duration: 1)
        })
        try await watch("phaseAnimator", gear.phaseAnimator([0.0, 90.0]) { $0.rotationEffect(.degrees($1)) } animation: { _ in .linear(duration: 1) })
        try await watch("TimelineView", TimelineView(.animation) { context in
            gear.rotationEffect(.degrees(context.date.timeIntervalSinceReferenceDate * 90))
        })
    }

    /// The same turning icon, with one thing or another round it.
    @Test func whoStopsIt() async throws {
        let turning = Self.turning
        let shape = Self.corners
        let conductor = IconConductor()
        let drag = TileDrag()
        note("    aquí   detrás  fotogramas aquí, mientras algo se mueve solo…")
        try await watch("… en una lista de iOS", List { turning })
        try await watch("… en una barra de navegación", NavigationStack { turning.navigationTitle("Marcador") })
        try await watch("… en un botón", Button {} label: { turning }.buttonStyle(.plain))
        try await watch("… en una tecla de cristal", Button {} label: { turning.padding().glassKeyLight(in: shape).glassPane(in: shape) }.buttonStyle(GlassKeyStyle()))
        try await watch("… en un botón de cristal de iOS", Button {} label: { turning }.buttonStyle(.glassProminent))
        try await watch("… sobre cristal", turning.padding().glassPane(in: shape))
        try await watch("… sobre cristal, en un contenedor", GlassGroup(spacing: 4) { turning.padding().glassPane(in: shape) })
        try await watch("… en una tarjeta", turning.neonCard([Neon.violet, Neon.cyan]))
        try await watch("… en algo que VoiceOver lee de una vez", VStack { turning; Text("Uno"); Text("Dos") }.accessibilityElement(children: .combine))
        try await watch("… en algo que se mide", turning.onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { _ in })
        try await watch("… en algo que avisa de si se ve", ScrollView { turning.onScrollVisibilityChange(threshold: 0.6) { _ in } })
        try await watch("… en algo que crece al abrirse", Zoomed { zoom in turning.matchedTransitionSource(id: 1, in: zoom) })
        try await watch("… en algo que se mueve con el dedo", turning.movable(.neverHave, drag: drag, session: session, calm: false) { [.neverHave] }
            .movesGames(drag, session: session, calm: false, conductor: conductor, order: { [.neverHave] }) { _ in Color.clear })
        try await watch("… en un hueco que se mide", GeometryReader { _ in turning })
        try await watch("… junto a una vista de UIKit", VStack { turning; KeepsItsTint().frame(width: 1, height: 1) })
        try await watch("… junto a un anillo del reloj", VStack {
            turning
            TimedRing(start: .now, end: .now.addingTimeInterval(60), lineWidth: 7, colors: [Neon.violet]).frame(width: 60, height: 60)
        })
        try await watch("… junto a un interruptor", VStack { turning; Toggle("Luz", isOn: .constant(true)) })
        try await watch("… junto a un selector", VStack {
            turning
            GlassSegmented(options: PenaltyLevel.allCases, selection: .constant(.normal), compact: true, title: \.title,
                           colors: { _ in [Neon.violet, Neon.cyan] }, identifier: { "banco.\($0.rawValue)" })
        })
        try await watch("… junto a algo que se escribe", VStack { turning; TextField("Nombre", text: .constant("")) })
        try await watch("… sobre la noche", ZStack { NightBackground(colors: [Neon.violet, Neon.cyan]); turning })
        try await watch("… con una hoja por abrir", turning.sheet(isPresented: .constant(false)) { Color.clear })
        try await watch("… con los gestos de una página", turning.simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { _ in }))
        // Moved along with all it holds, or only its drawing.
        let face = VStack { Text("Yo nunca he cantado en un karaoke"); Rim([Neon.violet, Neon.cyan], in: .rounded(22)).frame(width: 200, height: 90) }
        try await watch("desplazar un texto y un borde", Restless { face.offset(x: $0 ? 40 : 0) })
        try await watch("desplazar solo su dibujo", Restless { face.modifier(PageShift(points: $0 ? 40 : 0).ignoredByLayout()) })
        let pane = Text("Yo nunca he cantado en un karaoke").padding().glassPane(in: shape)
        try await watch("desplazar un cristal", Restless { pane.offset(x: $0 ? 40 : 0) })
        try await watch("desplazar solo el dibujo de un cristal", Restless { pane.modifier(PageShift(points: $0 ? 40 : 0).ignoredByLayout()) })
        let card = PromptCardView(text: "Yo nunca he cantado en un karaoke", colors: [Neon.violet, Neon.cyan], eyebrow: "Yo nunca", symbol: "wineglass.fill")
        try await watch("una carta", card)
        try await watch("la luz que da la vuelta a una carta", LivingRim(colors: [Neon.violet, Neon.cyan]).frame(width: 300, height: 290))
        let ring = TimedRing(start: .now, end: .now.addingTimeInterval(60), lineWidth: 7, colors: [Neon.violet]).frame(width: 60, height: 60)
        try await watch("desplazar una vista de UIKit", Restless { ring.offset(x: $0 ? 40 : 0) })
        try await watch("desplazar solo el dibujo de una vista de UIKit", Restless { ring.modifier(PageShift(points: $0 ? 40 : 0).ignoredByLayout()) })
        try await watch("desplazar una carta", Restless { card.offset(x: $0 ? 40 : 0) })
        try await watch("desplazar solo el dibujo de una carta", Restless { card.modifier(PageShift(points: $0 ? 40 : 0).ignoredByLayout()) })
    }

    /// Glass keeps whatever moves over it in this thread, and with it everything else on the screen that moves meanwhile. Which ways of laying
    /// one on the other don't.
    @Test func whatLetsGlassGo() async throws {
        let turning = Self.turning, shape = Self.corners
        let pane = Color.clear.glassPane(in: shape)
        let square = pane.frame(width: 120, height: 120)
        note("    aquí   detrás  fotogramas aquí, con algo que se mueve solo y un cristal…")
        try await watch("… que lo lleva dentro", turning.padding().glassPane(in: shape).environment(\.panesTogether, true))
        try await watch("… de fondo", turning.padding().background { pane })
        try await watch("… debajo, en un ZStack", ZStack { square; turning })
        try await watch("… debajo, y él por encima", square.overlay { turning })
        try await watch("… al lado", VStack { turning; square })
        try await watch("… al lado, los dos en un contenedor", GlassEffectContainer(spacing: 4) { VStack { turning; square } })
        try await watch("… de fondo, en un contenedor", GlassEffectContainer(spacing: 4) { turning.padding().background { pane } })
        try await watch("… en un contenedor que tiene debajo", GlassEffectContainer(spacing: 4) { square }.overlay { turning })
        try await watch("… en un grupo", GlassGroup(spacing: 4) { turning.padding().glassPane(in: shape) })
        try await watch("… pintado", turning.padding().glassPane(in: shape).environment(\.paintedPanes, true))
        try await watch("… en un grupo, y lo mueve el sistema", GlassGroup(spacing: 4) {
            LivingRim(colors: [Neon.violet, Neon.cyan]).frame(width: 90, height: 90).glassPane(in: shape)
        })
        note("    aquí   detrás  fotogramas aquí, junto a…")
        let conductor = IconConductor()
        try await watch("una ficha quieta", GameTile(kind: .neverHave, mode: .normal, enabled: true, cue: conductor.cue(for: .neverHave, in: .normal)))
        try await watch("el selector de Normal y Hot", GlassSegmented(options: PartyMode.allCases, selection: .constant(.normal), title: \.title, symbol: { $0.symbol },
                                                                     colors: { _ in [Neon.violet, Neon.cyan] }, identifier: { "banco.\($0.rawValue)" }))
        try await watch("un botón", BigButton(title: "Siguiente", symbol: "arrow.right") {})
        try await watch("un botón con llama", BigButton(title: "Encender", symbol: "flame.fill") {})
        try await watch("una carta Hot", PromptCardView(text: "Yo nunca he cantado en un karaoke", colors: [Neon.crimson, Neon.rose], eyebrow: "Yo nunca", symbol: "flame.fill"))
    }

    /// A card is what is dealt most often, a tap after another all night long. What it takes from this thread by itself and next to other things, and
    /// the longest it goes without looking up: from the tap to the first frame of the card.
    @Test func whatDealingACardCosts() async throws {
        Watchman.start()
        let colors = [Neon.violet, Neon.cyan], pane = Color.clear.frame(height: 50)
        let card = PromptCardView(text: "Yo nunca he cantado en un karaoke", colors: colors, eyebrow: "Yo nunca", symbol: "wineglass.fill")
        func dealt(_ count: Int) -> some View { ZStack { card.id(count).transition(.deal(reduceMotion: false)) } }
        func button(_ plays: Int) -> some View {
            Button {} label: {
                Label { Text("Siguiente") } icon: { LivingIcon(symbol: "arrow.right", ink: .white, gesture: .fitting("arrow.right"), plays: plays) }
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 8)
            }
        }
        func measure(_ name: String, @ViewBuilder _ changing: @escaping (Int) -> some View) async throws {
            let window = try Self.stage()
            show(Ticking(changing: changing), in: window)
            var works: [Double] = [], longest: [Double] = [], others: [Double] = []
            try await Task.sleep(for: .milliseconds(1100))
            for _ in 0..<4 {
                // From the middle of the rest between two cards to the middle of the next one.
                Watchman.longest = 0
                let start = Self.worked(), behind = Self.workedBehind()
                try await Task.sleep(for: .milliseconds(800))
                works.append(Self.worked() - start)
                others.append(Self.workedBehind() - behind)
                longest.append(Watchman.longest)
            }
            note(String(format: "%8.1f %8.1f %8.1f  %@", works.sorted()[1], longest.sorted()[1], others.sorted()[1], name as NSString))
            window.isHidden = true
            window.rootViewController = nil
        }
        note("    aquí  la peor   detrás   (por cada carta que se reparte…)")
        try await measure("nada") { _ in pane }
        try await measure("una carta sola") { dealt($0) }
        try await measure("… lisa") { count in ZStack { Self.corners.fill(.red).id(count).transition(.deal(reduceMotion: false)) } }
        try await measure("… con el mazo detrás") { count in dealt(count).background { DeckStack(colors: colors) } }
        try await measure("… y un hueco debajo") { count in VStack { dealt(count); pane } }
        try await measure("… y un cristal debajo") { count in VStack { dealt(count); pane.glassPane(in: .capsule) } }
        try await measure("… y un botón de iOS debajo") { count in VStack { dealt(count); button(0).buttonStyle(.glassProminent) } }
        try await measure("… que hace su gesto") { count in VStack { dealt(count); button(count).buttonStyle(.glassProminent) } }
        try await measure("… que es de cristal claro") { count in VStack { dealt(count); button(0).buttonStyle(.glass) } }
        try await measure("… que no es de cristal") { count in VStack { dealt(count); button(0).buttonStyle(.borderedProminent) } }
        try await measure("… que va aparte, encima de todo") { count in dealt(count).overlay(alignment: .bottom) { button(0).buttonStyle(.glassProminent) } }
        try await measure("… y los nombres debajo") { count in VStack { dealt(count); PlayerPicker(players: session.players, selection: .constant([])) } }
        // A pane by itself, against the same one in a container of its own.
        let sips = SipBadge(count: 2, lexicon: session.lexicon, prefix: "Quien sí, bebe")
        try await measure("… y un cristal debajo, en su contenedor") { count in
            VStack { dealt(count); pane.background { GlassEffectContainer(spacing: 0) { Color.clear.glassEffect(.regular, in: .capsule) } } }
        }
        try await measure("… y los sorbos debajo") { count in VStack { dealt(count); sips } }
        try await measure("… y los sorbos pintados") { count in VStack { dealt(count); sips.environment(\.paintedPanes, true) } }
        try await measure("… y el botón de iOS en un contenedor") { count in
            VStack { dealt(count); GlassEffectContainer(spacing: 0) { button(0).buttonStyle(.glassProminent) } }
        }
        try await measure("… y dos botones debajo") { count in
            VStack { dealt(count); ButtonRow { BigButton(title: "Pasa", prominent: false) {}; BigButton(title: "Ha contestado") {} } }
        }
        try await measure("en una partida, sin botones") { count in
            GameScaffold(game: .neverHave, mode: .normal) { dealt(count) } controls: { Color.clear.frame(height: 1) }
        }
        try await measure("… con los sorbos y los botones") { count in
            GameScaffold(game: .neverHave, mode: .normal) { VStack(spacing: 18) { dealt(count); sips } } controls: {
                PickAndContinue(players: session.players, accent: Neon.violet, identifier: "banco.siguiente") { _ in }
            }
        }
        try await measure("en una partida entera") { count in
            GameScaffold(game: .neverHave, mode: .normal) { dealt(count) } controls: {
                PickAndContinue(players: session.players, accent: Neon.violet, identifier: "banco.siguiente") { _ in }
            }
        }
        try await measure("… con efectos ligeros") { count in
            GameScaffold(game: .neverHave, mode: .normal) { dealt(count) } controls: {
                PickAndContinue(players: session.players, accent: Neon.violet, identifier: "banco.siguiente") { _ in }
            }
            .environment(\.paintedPanes, true)
        }
    }

    /// Each icon's gesture, and each way of changing one thing for another, again and again.
    @Test func whoMovesEachChange() async throws {
        let gear = Self.gear
        note("    aquí   detrás  fotogramas aquí: los gestos de los iconos")
        try await watch("la llama", Image(systemName: "flame.fill").font(.largeTitle).idleIconMotion(.flicker, rest: 0))
        try await watch("un gesto tras otro", gear.idleIconMotion(.fitting("gear"), rest: 0))
        try await watch("un grupo que salta", Image(systemName: "person.2.fill").font(.largeTitle).idleIconMotion(.crowd, rest: 0))
        try await watch("la llama, movida por el sistema", LivingFlame(ink: Neon.crimson, rest: 0))
        try await watch("… en un botón de iOS", BigButton(title: "Encender", symbol: "flame.fill") {})
        try await watch("… en la barra de un juego Hot", GameScaffold(game: .dares, mode: .hot) { Color.clear } controls: { EmptyView() })
        try await watch("… y SwiftUI se la lleva consigo", Restless { LivingFlame(ink: Neon.crimson, rest: 0).modifier(Nod(angle: $0 ? 90 : 0).ignoredByLayout()) })
        let words = ["Le toca a Ana", "Le toca a Leo"]
        note("    aquí   detrás  fotogramas aquí: algo que cambia cada 0,8 s")
        try await turn("nada cambia") { _ in gear }
        try await turn("una frase") { Text(words[$0 % 2]).phrase($0) }
        try await turn("un número") { Rolling(38 + $0) }
        try await turn("entra y sale con opacidad") { gear.id($0).transition(.opacity) }
        try await turn("entra y sale de un salto") { gear.id($0).transition(.pop(calm: false)) }
        try await turn("se da la vuelta") {
            RoundedRectangle(cornerRadius: 20).fill(Neon.violet).frame(width: 200, height: 290).id($0).transition(.flip(reduceMotion: false))
        }
        try await turn("se reparte una lisa") {
            RoundedRectangle(cornerRadius: 20).fill(Neon.violet).frame(width: 300, height: 290).id($0).transition(.deal(reduceMotion: false))
        }
        try await turn("se reparte una carta") { count in
            PromptCardView(text: "Yo nunca he cantado en un karaoke", colors: [Neon.violet, Neon.cyan], eyebrow: "Yo nunca", symbol: "wineglass.fill")
                .id(count).transition(.deal(reduceMotion: false))
        }
        try await turn("se reparte el resultado de una ronda") { count in
            ForeheadSummary(player: "Ana", answers: (0..<7).map { ForeheadAnswer(word: "Palabra \($0)", correct: $0 < 3) }, seconds: 60,
                            lexicon: Lexicon(soberMode: false), colors: [Neon.violet, Neon.cyan])
                .id(count).transition(.deal(reduceMotion: false))
        }
        try await turn("un nombre que se marca") { count in
            PlayerPicker(players: session.players, selection: .constant(count.isMultiple(of: 2) ? [] : Set(session.players.prefix(1).map(\.id))))
        }
        try await turn("… mientras se reparte una carta") { count in
            VStack {
                ZStack {
                    PromptCardView(text: "Yo nunca he cantado en un karaoke", colors: [Neon.violet, Neon.cyan], eyebrow: "Yo nunca", symbol: "wineglass.fill")
                        .id(count).transition(.deal(reduceMotion: false))
                }
                PlayerPicker(players: session.players, selection: .constant(count.isMultiple(of: 2) ? [] : Set(session.players.prefix(1).map(\.id))))
            }
        }
        try await turn("… con el cristal pintado") { count in
            PlayerPicker(players: session.players, selection: .constant(count.isMultiple(of: 2) ? [] : Set(session.players.prefix(1).map(\.id))))
                .environment(\.paintedPanes, true)
        }
        try await turn("la lente de un selector") { count in
            GlassSegmented(options: PenaltyLevel.allCases, selection: .constant(PenaltyLevel.allCases[count % 3]), compact: true, title: \.title,
                           colors: { _ in [Neon.violet, Neon.cyan] }, identifier: { "banco.\($0.rawValue)" })
        }
    }

    private func turn(_ name: String, @ViewBuilder _ changing: @escaping (Int) -> some View) async throws {
        try await watch(name, for: 1.6, Ticking(changing: changing))
    }

    /// The icon of a button makes its gesture just as the next card is dealt: who moves the two of them, with an icon of SwiftUI's and with one that
    /// the system moves, and whether the button can still come and go by itself.
    @Test func whoMovesTheButtons() async throws {
        func button(_ plays: Int, living: Bool) -> some View {
            Button {} label: {
                Label { Text("Siguiente") } icon: {
                    if living {
                        LivingIcon(symbol: "arrow.right", ink: .white, gesture: .fitting("arrow.right"), plays: plays)
                    } else {
                        Image(systemName: "arrow.right").iconMotion(.fitting("arrow.right"), trigger: plays)
                    }
                }
                .font(.headline)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
            }
            .buttonStyle(.glassProminent)
        }
        let card = PromptCardView(text: "Yo nunca he cantado en un karaoke", colors: [Neon.violet, Neon.cyan], eyebrow: "Yo nunca", symbol: "wineglass.fill")
        for living in [false, true] {
            note("    aquí   detrás  fotogramas aquí: un botón cada 0,8 s, con su icono \(living ? "movido por el sistema" : "de SwiftUI")")
            try await turn("hace su gesto") { button($0, living: living) }
            try await turn("… mientras se reparte una carta") { count in
                VStack { ZStack { card.id(count).transition(.deal(reduceMotion: false)) }; button(count, living: living) }
            }
            try await turn("entra y sale") { button(0, living: living).id($0).transition(.controls(calm: false)) }
            try await turn("dos juntos hacen su gesto") { count in ButtonRow { button(count, living: living); button(count, living: living) } }
            try await turn("dos juntos entran y salen") { count in
                ButtonRow { button(0, living: living); button(0, living: living) }.id(count).transition(.controls(calm: false))
            }
            try await watch("crece y mengua", Restless { button(0, living: living).scaleEffect($0 ? 1.08 : 1) })
        }
    }

    /// Ajustes stands still and yet this thread goes on working: each of its groups by itself, and the whole page a good while later.
    @Test func whatAjustesDoesAtRest() async throws {
        note("    aquí   detrás  fotogramas aquí: cada apartado de Ajustes, ya quieto")
        func page(_ group: some View) -> some View {
            ScrollView { VStack(spacing: 24) { group }.padding(.horizontal, Metrics.gutter) }
        }
        try await watch("Ajustes, a los 2 s", after: 2, for: 1, SettingsView())
        try await watch("Ajustes, a los 5 s", after: 5, for: 2, SettingsView())
        try await watch("Apariencia", after: 1.5, for: 1.5, page(AppearanceSettings()))
        try await watch("Juego", after: 1.5, for: 1.5, page(GameSettings()))
        try await watch("Castigos y tiempos", after: 1.5, for: 1.5, page(Group { PenaltySettings(); TimeSettings() }))
        try await watch("Pantalla", after: 1.5, for: 1.5, page(ScreenSettings()))
        try await watch("Contenido y Hot", after: 1.5, for: 1.5, page(Group { ContentSettings(); HotSettings() }))
        try await watch("Ayuda y restablecer", after: 1.5, for: 1.5, page(Group { HelpSettings(); ResetSettings() }))
        try await watch("Invítame a un café", after: 1.5, for: 1.5, page(TipJarSection()))
        try await watch("Bebe con cabeza", after: 1.5, for: 1.5, page(ResponsibilitySettings()))
        try await watch("un interruptor de iOS", after: 1.5, for: 1.5, page(Toggle("Luz", isOn: .constant(true))))
        try await watch("una barra de navegación vacía", after: 1.5, for: 1.5, NavigationStack { page(Text("Nada")) })
        try await watch("… con su fondo", after: 1.5, for: 1.5, NavigationStack { page(Text("Nada")).nightPage([Neon.violet, Neon.cyan]) })
        try await watch("… y su botón", after: 1.5, for: 1.5, NavigationStack {
            page(Text("Nada")).nightPage([Neon.violet, Neon.cyan]).toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Listo") {} }
            }
        })
    }

    /// The screens of the app, standing there with nobody touching them.
    @Test func whoMovesEachScreen() async throws {
        note("    aquí   detrás  fotogramas aquí: cada pantalla, ya quieta")
        // The same first screen in the window iOS gives the app, and in one like all the others here.
        _ = try Self.stage()
        if let own = Self.own {
            own.window.rootViewController = own.root
            own.window.isHidden = false
            try await Task.sleep(for: .seconds(2.5))
            let start = Self.worked(), behind = Self.workedBehind()
            try await Task.sleep(for: .seconds(2))
            note(String(format: "%8.1f %8.1f          la ventana de verdad de la app", (Self.worked() - start) / 2, (Self.workedBehind() - behind) / 2))
        }
        try await watch("la app entera, como se abre la primera vez", after: 2.5, for: 1.5, RootView())
        try await watch("la portada", after: 2.5, for: 1.5, HomeView(arrivesWhole: true))
        try await watch("Cómo se juega", after: 2.5, for: 1.5, TutorialView {})
        try await watch("Ajustes", after: 2.5, for: 1.5, SettingsView())
        try await watch("Marcador", after: 2.5, for: 1.5, ScoreboardView())
        try await watch("¿Quién juega?", after: 2.5, for: 1.5, PlayersView())
        for kind in GameKind.allCases {
            try await watch(kind.title, after: 2, for: 1, GameRouter(game: ActiveGame(kind: kind, mode: kind == .dares ? .hot : .normal)))
        }
    }
}

/// How many frames have been put together in the main thread, and how many somewhere else.
private enum Tally {
    nonisolated(unsafe) static var here = 0
    nonisolated(unsafe) static var elsewhere = 0
}

/// A dot in a corner that never stops once it is told to move, and counts who moves it.
@MainActor
@Observable
private final class Spy {
    var moves = false
}

private struct SpyDot: View {
    let spy: Spy

    var body: some View {
        Color.red
            .frame(width: 2, height: 2)
            .modifier(Counted(place: spy.moves ? 100 : 0).ignoredByLayout())
            .animation(spy.moves ? .linear(duration: 1).repeatForever(autoreverses: true) : nil, value: spy.moves)
            .accessibilityHidden(true)
            .allowsHitTesting(false)
    }
}

private struct Counted: GeometryEffect {
    var place: CGFloat

    nonisolated var animatableData: CGFloat {
        get { place }
        set { place = newValue }
    }

    nonisolated func effectValue(size: CGSize) -> ProjectionTransform {
        if Thread.isMainThread { Tally.here += 1 } else { Tally.elsewhere += 1 }
        return ProjectionTransform(CGAffineTransform(translationX: place, y: 0))
    }
}

/// Something that has just gone away, leaving the rest as it was.
private struct Leaving<Content: View>: View {
    @ViewBuilder let content: Content
    @State private var there = true

    var body: some View {
        VStack {
            content
            if there { Text("Adiós").transition(.opacity) }
        }
        .task { withAnimation(.smooth(duration: 0.2)) { there = false } }
    }
}

/// Something that never stops: it goes there and back, a second each way.
private struct Restless<Content: View>: View {
    let animation: Animation
    let content: (Bool) -> Content
    @State private var on = false

    init(_ animation: Animation = .linear(duration: 1), @ViewBuilder content: @escaping (Bool) -> Content) {
        self.animation = animation
        self.content = content
    }

    var body: some View {
        content(on)
            .animation(animation.repeatForever(autoreverses: true), value: on)
            .onAppear { on = true }
    }
}

/// Something that changes every 0.8 seconds, as a tap would change it.
private struct Ticking<Changing: View>: View {
    let changing: (Int) -> Changing
    @State private var count = 0

    var body: some View {
        ZStack { changing(count) }
            .task {
                while (try? await Task.sleep(for: .milliseconds(800))) != nil {
                    withAnimation(.dealing) { count += 1 }
                }
            }
    }
}

/// A turn, done like the icons' own gestures.
private struct Nod: GeometryEffect {
    var angle: Double

    nonisolated var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    nonisolated func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: -size.width / 2, y: -size.height / 2)
            .concatenating(CGAffineTransform(rotationAngle: CGFloat(angle * .pi / 180)))
            .concatenating(CGAffineTransform(translationX: size.width / 2, y: size.height / 2)))
    }
}

/// The same turn, worked out in the body of a modifier.
private struct Bodily: ViewModifier, Animatable {
    var angle: Double

    nonisolated var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    func body(content: Content) -> some View { content.rotationEffect(.degrees(angle)) }
}

/// A pace of one's own.
private struct Wave: CustomAnimation {
    nonisolated func animate<V: VectorArithmetic>(value: V, time: TimeInterval, context: inout AnimationContext<V>) -> V? {
        time < 1 ? value.scaled(by: sin(time * .pi / 2)) : nil
    }
}

/// A place for what grows into another screen.
private struct Zoomed<Content: View>: View {
    @ViewBuilder let content: (Namespace.ID) -> Content
    @Namespace private var zoom

    var body: some View { content(zoom) }
}

@MainActor @Observable
private final class Shared: SaidTwice {
    var first = 0
    var second = 0
    /// As everything shared does in the app: it says it again once it has changed.
    var saidTwice = 0 { didSet { said(\.saidTwice) } }

    /// For whoever has to change the other two.
    var asked = 0

    /// Changes what a view keeps for itself, from outside.
    @ObservationIgnored var tell: (Int) -> Void = { _ in }
}

/// Whoever changes them when asked, called by SwiftUI like the action of a button.
private struct Errand: View {
    let shared: Shared

    var body: some View {
        Color.clear.frame(width: 1, height: 1)
            .onChange(of: shared.asked) { _, value in
                usleep(4000)
                shared.second = value
            }
    }
}

/// What each reader has read last. Nobody is told when it changes.
@MainActor
private final class Said {
    private var last: [Int: Int] = [:]
    /// Something is changing right now; and how many times somebody has read it meanwhile.
    var isChanging = false
    private(set) var between = 0

    func all(_ value: Int) -> Bool { !last.isEmpty && last.values.allSatisfy { $0 == value } }

    func words(_ index: Int, _ value: Int) -> Text {
        read(index, value)
        return Text(verbatim: "\(value)")
    }

    /// Who asked for it, the first time.
    private(set) var asked: [String]?

    func read(_ index: Int, _ value: Int) {
        last[index] = value
        guard isChanging else { return }
        between += 1
        if asked == nil { asked = Thread.callStackSymbols }
    }
}

private struct Reader: View {
    let index: Int
    let shared: Shared
    let said: Said
    let read: (Shared) -> Int

    var body: some View { said.words(index, read(shared)) }
}

/// The same number, kept by a view and handed to its readers.
private struct Teller: View {
    let readers: Int
    let shared: Shared
    let said: Said
    @State private var value = 0

    var body: some View {
        ForEach(0..<readers, id: \.self) { Listener(index: $0, value: $value, said: said) }
            .onAppear { shared.tell = { value = $0 } }
    }
}

private struct Listener: View {
    let index: Int
    @Binding var value: Int
    let said: Said

    var body: some View { said.words(index, value) }
}

/// What the tips shared then: who is paying, and how many have paid.
@MainActor @Observable
private final class Till: SaidTwice {
    var given = 0
    private(set) var paying: Tip? { didSet { if twice { said(\.paying) } } }
    /// The tile of the confetti.
    private(set) var last: Tip?
    @ObservationIgnored private let twice: Bool

    init(twice: Bool) {
        self.twice = twice
    }

    func pay(for tip: Tip) {
        last = tip
        paying = tip
    }

    func paid() { paying = nil }
}

/// The tips as they were when one of the tiles could stay faded: each of them asks by itself who is paying.
private struct TipsAsTheyWere: View {
    let till: Till
    let said: Said
    let confetti: Bool
    /// The tiles look for themselves at everything they need: what holds them looks at nothing.
    let alone: Bool

    var body: some View {
        let given = alone ? nil : till.given
        ScrollView {
            GlassSection(title: "Invítame a un café", footer: "Lo cobra Apple como cualquier compra.", tint: Neon.amber) {
                TipHero()
                VStack(spacing: 10) {
                    ForEach([[Tip.coffee, .churros], [.round, .legend]], id: \.first) { row in
                        HStack(spacing: 10) {
                            ForEach(row) { tip in
                                tile(tip)
                                    .overlay {
                                        if confetti, till.last == tip, given ?? till.given > 0 {
                                            ConfettiBurst(colors: tip.colors + [Neon.rose], count: 30).id(till.given)
                                        }
                                    }
                            }
                        }
                        .fixedSize(horizontal: false, vertical: true)
                    }
                }
                if let given, given > 0 {
                    Text("Ya me has invitado \(given) veces.")
                        .phrase(given)
                        .transition(.pop(calm: false))
                }
            }
        }
    }

    private func tile(_ tip: Tip) -> some View {
        let paying = till.paying
        // Nobody paying is what all of them have to have read last.
        said.read(Tip.allCases.firstIndex(of: tip) ?? 0, paying == nil ? 0 : 1)
        return TipTile(tip: tip, price: tip.referencePrice, open: true, enabled: paying == nil, buying: paying == tip) {}
    }
}
