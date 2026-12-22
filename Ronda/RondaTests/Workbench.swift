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

    /// Puts a view on the screen again and again, and takes the middle one of all the times.
    private func time(_ name: String, _ view: some View) async throws {
        let scene = try Self.scene()
        // The app itself stays out of it.
        for window in scene.windows where window.rootViewController != nil {
            window.isHidden = true
            window.rootViewController = UIViewController()
        }
        var firsts: [Double] = [], totals: [Double] = []
        for _ in 0..<Self.rounds {
            // Whatever the last one left behind is over and done with.
            try await Task.sleep(for: .milliseconds(60))
            let window = UIWindow(windowScene: scene)
            let start = Self.worked()
            window.rootViewController = UIHostingController(rootView: view.displaySettings(session).environment(session).environment(tips)
                .modelContainer(CardStore.container))
            window.isHidden = false
            window.layoutIfNeeded()
            CATransaction.flush()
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
        try await time("16 cristales en un contenedor", GlassEffectContainer(spacing: 4) {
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
        try await time("16 que se arrastran", grid { kind in
            empty.reorderable(kind, among: games, drag: drag, session: session, calm: false, conductor: conductor) { Color.clear }
        })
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
        try await time("… en un contenedor", GlassEffectContainer(spacing: 4) { grid { kind in tile(kind) } })
        try await time("… que son botones", grid { kind in
            Button {} label: { tile(kind) }.buttonStyle(GlassKeyStyle())
        })
        try await time("la portada entera", HomeView(arrivesWhole: true))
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
    }
}

/// A place for what grows into another screen.
private struct Zoomed<Content: View>: View {
    @ViewBuilder let content: (Namespace.ID) -> Content
    @Namespace private var zoom

    var body: some View { content(zoom) }
}
