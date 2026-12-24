import SwiftData
import SwiftUI
import Testing
import UIKit
@testable import Ronda

/// What comes in and goes away, followed frame by frame as it is drawn: it sets off from afar, goes little by little and ends exactly in its place.
@MainActor
@Suite("Entradas y salidas", .serialized)
struct PassageTests {
    init() { LastWords.listen() }

    /// One way of coming in and going away, and how far from its place it starts and ends.
    private struct Way {
        let name: String
        let transition: AnyTransition
        let from: CGPoint
        let to: CGPoint
        var fades = true
    }

    private static let box = CGSize(width: 80, height: 40)

    private static let ways: [Way] = [
        Way(name: "pop", transition: .pop(calm: false), from: CGPoint(x: 0, y: 20), to: .zero),
        Way(name: "swap", transition: .swap(calm: false), from: CGPoint(x: 0, y: 20), to: .zero),
        Way(name: "controls", transition: .controls(calm: false), from: CGPoint(x: 0, y: 14), to: .zero),
        Way(name: "phrase", transition: .phrase(calm: false, speed: .normal), from: CGPoint(x: 0, y: 9), to: CGPoint(x: 0, y: -6)),
        Way(name: "deal", transition: .deal(reduceMotion: false), from: CGPoint(x: 480, y: 14), to: CGPoint(x: -480, y: -14), fades: false),
        Way(name: "pose", transition: .pose(y: -16, fades: true), from: CGPoint(x: 0, y: -16), to: CGPoint(x: 0, y: -16)),
        Way(name: "screen", transition: .screen(calm: false), from: CGPoint(x: 80, y: 0), to: CGPoint(x: -80, y: 0), fades: false),
        Way(name: "modePage", transition: .modePage(.hot, calm: false, speed: .normal), from: CGPoint(x: 460, y: 0), to: CGPoint(x: 460, y: 0), fades: false),
        Way(name: "alongside", transition: .alongside(spacing: 10, calm: false), from: CGPoint(x: 45, y: 0), to: CGPoint(x: 45, y: 0))
    ]

    @MainActor @Observable
    fileprivate final class Stage {
        var shows = false
        /// Where the page goes, once it knows.
        var leaves: PartyMode?
    }

    /// Where something is drawn at one moment, counted from its place, and how much of it can be seen.
    private struct Moment {
        let time: CFTimeInterval
        let away: CGPoint
        let opacity: Double

        var isAtHome: Bool { abs(away.x) < 0.01 && abs(away.y) < 0.01 && opacity > 0.999 }
    }

    /// A plain view of UIKit's: SwiftUI has to put it where it is drawn on every frame, and there it can be asked.
    @MainActor
    fileprivate final class Probe {
        weak var view: UIView?
        /// Its place, the same for as long as the test lasts.
        weak var place: UIView?
    }

    fileprivate struct Mark: UIViewRepresentable {
        let tell: @MainActor (UIView) -> Void

        func makeUIView(context: Context) -> UIView {
            let view = UIView()
            tell(view)
            return view
        }

        func updateUIView(_ view: UIView, context: Context) {}
    }

    /// SwiftUI moves things from a thread of its own, straight on the screen, and their views don't hear of it until they stop: asked from here, a
    /// card that was leaving seemed to stay a third of the way. With something turning inside a pane of glass every frame goes through the main
    /// thread, as the workbench found out (`whatLetsGlassGo`), and each view is where it is drawn.
    private struct Beat: View {
        @State private var turns = false

        var body: some View {
            Image(systemName: "gearshape.fill")
                .rotationEffect(.degrees(turns ? 360 : 0))
                .padding(6)
                .glassEffect(.regular, in: .circle)
                .animation(.linear(duration: 2).repeatForever(autoreverses: false), value: turns)
                .onAppear { turns = true }
        }
    }

    private struct Boxes: View {
        let stage: Stage
        let probes: [Probe]

        var body: some View {
            VStack(spacing: 8) {
                ForEach(Array(PassageTests.ways.enumerated()), id: \.offset) { index, way in
                    ZStack {
                        Mark { probes[index].place = $0 }
                        if stage.shows {
                            Mark { probes[index].view = $0 }.transition(way.transition)
                        }
                    }
                    .frame(width: PassageTests.box.width, height: PassageTests.box.height)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .bottom) { Beat() }
        }
    }

    /// All of them on plain colours, and what turns over or rolls: nothing here needs the main thread.
    private struct Colors: View {
        let stage: Stage

        var body: some View {
            VStack(spacing: 8) {
                ForEach(Array(PassageTests.ways.enumerated()), id: \.offset) { _, way in
                    box { if stage.shows { Color.red.transition(way.transition) } }
                }
                box { if stage.shows { Color.green.transition(AnyTransition(Asked())) } }
                box { Color.blue.id(stage.shows).transition(.flip(reduceMotion: false)) }
                Rolling(stage.shows ? 7 : 12)
                Text(stage.shows ? "Le toca a Sara" : "Le toca a Dani").phrase(stage.shows)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }

        private func box(@ViewBuilder _ content: () -> some View) -> some View {
            ZStack { content() }.frame(width: PassageTests.box.width, height: PassageTests.box.height)
        }
    }

    /// It counts how many times it is asked for from the main thread and how many from somewhere else.
    private struct Asked: Transition {
        nonisolated(unsafe) static var here = 0
        nonisolated(unsafe) static var elsewhere = 0

        func body(content: Content, phase: TransitionPhase) -> some View {
            if Thread.isMainThread { Self.here += 1 } else { Self.elsewhere += 1 }
            return content.opacity(phase.isIdentity ? 1 : 0)
        }
    }

    /// Two pages made before they show: one with the home's own transition from the start, and one that has none until it knows where to go.
    private struct Pages: View {
        let stage: Stage
        let probes: [Probe]

        var body: some View {
            VStack(spacing: 8) {
                page(probes[0], .modePage(stage.leaves, calm: false, speed: .normal))
                page(probes[1], stage.leaves.map { .modePage($0, calm: false, speed: .normal) } ?? .identity)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .overlay(alignment: .bottom) { Beat() }
        }

        private func page(_ probe: Probe, _ transition: AnyTransition) -> some View {
            ZStack {
                Mark { probe.place = $0 }
                if stage.shows {
                    Mark { probe.view = $0 }.transition(transition)
                }
            }
            .frame(width: PassageTests.box.width, height: PassageTests.box.height)
        }
    }

    /// What was seen of all of them for a while.
    private struct Film {
        var paths: [[Moment]]
        /// The longest that the app stopped while something was on its way. On a busy Mac it happens, and nobody sees what falls in there.
        var hole = 0.0
    }

    private func moment(of probe: Probe, at time: CFTimeInterval) -> Moment? {
        guard let view = probe.view, let place = probe.place, view.window != nil else { return nil }
        var opacity = 1.0
        var outer: UIView? = view
        while let one = outer {
            opacity *= Double(one.alpha)
            outer = one.superview
        }
        let here = view.convert(CGPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil)
        let home = place.convert(CGPoint(x: place.bounds.midX, y: place.bounds.midY), to: nil)
        return Moment(time: time, away: CGPoint(x: here.x - home.x, y: here.y - home.y), opacity: opacity)
    }

    /// Where all of them are drawn, over and over, for so many seconds and until they have finished: a page takes its time to arrive to the last pixel.
    private func film(_ probes: [Probe], for seconds: Double, until isOver: ([Moment?]) -> Bool = { _ in true }) async throws -> Film {
        var film = Film(paths: probes.map { _ in [] })
        let start = CACurrentMediaTime()
        var before: (time: CFTimeInterval, moments: [Moment?])?
        while true {
            let now = CACurrentMediaTime()
            let moments = probes.map { moment(of: $0, at: now) }
            for (index, moment) in moments.enumerated() {
                if let moment { film.paths[index].append(moment) }
            }
            if let before {
                let changed = zip(before.moments, moments).contains { ($0 == nil) != ($1 == nil) || $0?.isAtHome == false || $1?.isAtHome == false }
                if changed { film.hole = max(film.hole, now - before.time) }
            }
            before = (now, moments)
            if now - start > 5 || (now - start > seconds && isOver(moments)) { return film }
            try await Task.sleep(for: .milliseconds(8))
        }
    }

    private static func haveArrived(_ moments: [Moment?]) -> Bool { moments.allSatisfy { $0?.isAtHome == true } }
    private static func haveGone(_ moments: [Moment?]) -> Bool { moments.allSatisfy { $0 == nil } }

    /// Films the same scene again, from the start, for as long as there is a hole in it (up to six times).
    private func take(_ name: String, _ scene: () async throws -> [Film]) async throws -> [Film] {
        // The app itself, out of the way: with something of its own on the screen, it would stop now and then.
        let windows = try Self.scene().windows.filter { !$0.isHidden }
        windows.forEach { $0.isHidden = true }
        defer { windows.forEach { $0.isHidden = false } }
        var films: [Film] = []
        for attempt in 1...6 {
            films = try await scene()
            let hole = films.map(\.hole).max() ?? 0
            print("✔ \(name), toma \(attempt): \(films.map { $0.paths.map(onTheWay) }) momentos en camino, y lo más que se ha parado son \(Int(hole * 1000)) ms")
            if hole < 0.06 { break }
        }
        return films
    }

    private static func scene() throws -> UIWindowScene {
        try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
    }

    private func onScreen(_ stage: Stage, _ probes: [Probe]) throws -> UIWindow { try onScreen(Boxes(stage: stage, probes: probes)) }

    private func onScreen(_ view: some View) throws -> UIWindow {
        let window = UIWindow(windowScene: try Self.scene())
        window.rootViewController = UIHostingController(rootView: view)
        window.isHidden = false
        window.layoutIfNeeded()
        return window
    }

    /// The most that something has gone, out of the way it had to go (1: all of it).
    private func share(_ away: CGPoint, of way: CGPoint) -> CGFloat {
        let length = way.x * way.x + way.y * way.y
        return length == 0 ? 1 : (away.x * way.x + away.y * way.y) / length
    }

    /// In how many different places it was seen out of its own, or how many times fainter or clearer.
    private func onTheWay(_ path: [Moment]) -> Int {
        Set(path.filter { !$0.isAtHome }.map { "\($0.away.x) \($0.away.y) \($0.opacity)" }).count
    }

    @Test func everythingComesInLittleByLittleAndEndsInItsPlace() async throws {
        let films = try await take("Todas") {
            let stage = Stage(), probes = Self.ways.map { _ in Probe() }
            let window = try onScreen(stage, probes)
            defer { window.isHidden = true }
            try await Task.sleep(for: .milliseconds(100))
            withAnimation(.linear(duration: 0.4)) { stage.shows = true }
            let coming = try await film(probes, for: 0.6, until: Self.haveArrived)
            withAnimation(.linear(duration: 0.4)) { stage.shows = false }
            let going = try await film(probes, for: 0.6, until: Self.haveGone)
            for (way, probe) in zip(Self.ways, probes) { #expect(probe.view?.window == nil, "\(way.name) no se ha ido") }
            return [coming, going]
        }
        for (way, path) in zip(Self.ways, films[0].paths) {
            let first = try #require(path.first, "\(way.name) no ha llegado a salir"), last = try #require(path.last)
            #expect(share(first.away, of: way.from) > 0.5, "\(way.name) empieza a \(first.away) de su sitio, no a \(way.from)")
            #expect(way.fades ? first.opacity < 0.5 : first.opacity > 0.999, "\(way.name) empieza con opacidad \(first.opacity)")
            #expect(onTheWay(path) >= 4, "\(way.name) aparece de golpe")
            #expect(last.isAtHome, "\(way.name) se queda a \(last.away) de su sitio, con opacidad \(last.opacity)")
        }
        for (way, path) in zip(Self.ways, films[1].paths) {
            let last = try #require(path.last, "\(way.name) desaparece de golpe")
            #expect(share(last.away, of: way.to) > 0.5, "\(way.name) se va a \(last.away) de su sitio, no a \(way.to)")
            #expect(way.fades ? last.opacity < 0.5 : last.opacity > 0.999, "\(way.name) se va con opacidad \(last.opacity)")
            #expect(onTheWay(path) >= 2, "\(way.name) se va de golpe")
        }
    }

    /// The warning of Hot is made as the finger lands on the picker, still out of sight and with nowhere to go. Accepted, it has to be seen leaving.
    @Test func aPageMadeOutOfSightIsSeenLeaving() async throws {
        let films = try await take("Una página que al crearse no tenía a dónde ir, y otra que ni tenía transición") {
            let stage = Stage(), probes = [Probe(), Probe()]
            let window = try onScreen(Pages(stage: stage, probes: probes))
            defer { window.isHidden = true }
            try await Task.sleep(for: .milliseconds(100))
            stage.shows = true
            try await Task.sleep(for: .milliseconds(200))
            stage.leaves = .normal
            try await Task.sleep(for: .milliseconds(200))
            withAnimation(.page) { stage.shows = false }
            let going = try await film(probes, for: 0.6, until: Self.haveGone)
            #expect(probes[0].view?.window == nil, "No se ha ido")
            return [going]
        }
        let last = try #require(films[0].paths[0].last, "Desaparece de golpe")
        #expect(onTheWay(films[0].paths[0]) >= 4, "Se va de golpe")
        #expect(share(last.away, of: CGPoint(x: PageShift.offScreen(.normal), y: 0)) > 0.5, "Se va a \(last.away) de su sitio")
    }

    /// A phrase changes when what it says does, and nobody asks for an animation: it brings its own.
    @Test func aPhraseGoesAtItsOwnPaceWhateverMovesAroundIt() async throws {
        let index = try #require(Self.ways.firstIndex { $0.name == "phrase" })
        let films = try await take("Una frase sin que nadie pida una animación") {
            let stage = Stage(), probes = Self.ways.map { _ in Probe() }
            let window = try onScreen(stage, probes)
            defer { window.isHidden = true }
            try await Task.sleep(for: .milliseconds(100))
            stage.shows = true
            let coming = try await film(probes, for: 0.4, until: Self.haveArrived)
            stage.shows = false
            let going = try await film(probes, for: 0.3, until: Self.haveGone)
            #expect(probes[index].view?.window == nil, "No se ha ido")
            return [coming, going]
        }
        #expect(onTheWay(films[0].paths[index]) >= 4, "Aparece de golpe")
        #expect(films[0].paths[index].last?.isAtHome == true)
        #expect(onTheWay(films[1].paths[index]) >= 2, "Se va de golpe")
    }

    /// While something moves, SwiftUI lays the screen out over and over in a thread of its own, and asks from there for whatever it needs. Nothing
    /// may need the main one to answer. What SwiftUI makes at the last moment does, if there is a `ForEach` in it: the cells of a lazy grid, or the
    /// alternatives of a `ViewThatFits`; Swift closed the app at the end of a round. Whoever lays others out, stretched and squeezed with nobody
    /// else moving, and then whole screens. If one of them can't, there is no failure to read: the tests end here.
    @Test func whatMovesIsLaidOutAwayFromTheMainThread() async throws {
        let defaults = try #require(UserDefaults(suiteName: "ronda.estirar.\(UUID().uuidString)"))
        let session = PartySession(defaults: defaults, uiTesting: true), tips = TipJar(defaults: defaults, uiTesting: true, testStore: nil)
        session.hotUnlocked = true
        for name in ["Guadalupe Sofía", "Maximiliano José"] { session.addPlayer(named: name) }
        for (index, player) in session.players.reversed().enumerated() { session.give(9 - index, to: player) }
        let windows = try Self.scene().windows.filter { !$0.isHidden }
        windows.forEach { $0.isHidden = true }
        defer { windows.forEach { $0.isHidden = false } }

        func check(_ name: String, whole: Bool = false, _ view: some View) async throws {
            print("✔ Estirando \(name)…")
            Surveyed.here = 0
            Surveyed.elsewhere = 0
            let sizes = whole ? [CGSize(width: 402, height: 780), CGSize(width: 330, height: 540)] : [CGSize(width: 380, height: 420), CGSize(width: 260, height: 300)]
            let window = try onScreen(Elastic(sizes: sizes) { view }.displaySettings(session).environment(session).environment(tips)
                .modelContainer(CardStore.container))
            defer { window.isHidden = true }
            // As long as it takes to go there and most of the way back, however slow the Mac is.
            let start = ContinuousClock.now
            while Surveyed.here + Surveyed.elsewhere < 28, start.duration(to: .now) < .seconds(6) { try await Task.sleep(for: .milliseconds(40)) }
            print("✔ … \(name): colocado \(Surveyed.here) veces en el hilo principal y \(Surveyed.elsewhere) en el suyo")
            #expect(Surveyed.here + Surveyed.elsewhere > 9, "\(name) no se ha movido")
        }
        func result(_ count: Int) -> some View {
            ForeheadSummary(player: "Ana", answers: (0..<count).map { ForeheadAnswer(word: "Palabra \($0)", correct: $0.isMultiple(of: 3)) }, seconds: 60,
                            lexicon: Lexicon(soberMode: false), colors: [Neon.violet, Neon.cyan])
        }

        try await check("un color", Color.red)
        // Which thread it uses is up to SwiftUI. If it keeps to the main one, what follows proves nothing, and here it says so.
        withKnownIssue("SwiftUI no usa su hilo", isIntermittent: true) { #expect(Surveyed.elsewhere > Surveyed.here) }
        try await check("el resultado de una ronda corta", VStack { Spacer(); result(3); Spacer() })
        try await check("el de una larga", VStack { Spacer(); result(24); Spacer() })
        try await check("los nombres", PlayerPicker(players: session.players, selection: .constant([session.players[1].id])))
        try await check("un selector", GlassSegmented(options: PenaltyLevel.allCases, selection: .constant(.normal), compact: true, title: \.title,
                                                      colors: { _ in [Neon.violet, Neon.cyan] }, identifier: { "prueba.\($0.rawValue)" }))
        try await check("una carta", PromptCardView(text: "Yo nunca he cantado en un karaoke", colors: [Neon.violet, Neon.cyan], eyebrow: "Yo nunca",
                                                    symbol: "wineglass.fill"))
        try await check("una carta con una palabra muy larga", PromptCardView(text: "Yo nunca he roto el deshumidificador de alguien", colors: [Neon.violet, Neon.cyan]))
        try await check("una palabra enorme", WholeWords("Un deshumidificador", fits: 6).font(.system(size: 54, weight: .black, design: .rounded)))
        try await check("los datos de la portada", HStack {
            StatTile(value: "4", label: "Jugadores", symbol: "person.2.fill", colors: [Neon.cyan, Neon.violet])
            StatTile(value: "Maximiliano José", label: "Más bebe", symbol: "drop.fill", colors: [Neon.cyan, Neon.violet], compactValue: "Maximiliano")
        })
        try await check("la noche", NightBackground(colors: [Neon.violet, Neon.cyan]))
        try await check("un botón con su icono", BigButton(title: "Siguiente", symbol: "arrow.right", tint: Neon.violet) {})
        try await check("el marcador", whole: true, ScoreboardView())
        for kind in GameKind.allCases {
            try await check("«\(kind.title)»", whole: true, GameRouter(game: ActiveGame(kind: kind, mode: kind == .dares ? .hot : .normal)))
        }
    }

    /// SwiftUI asks for a transition from a thread of its own while nothing on the screen needs the main one. If one of them can only be asked for from
    /// there, there is no failure to read: the app closes itself, and the log says where (`LastWords`).
    @Test func everyWayMayBeAskedForFromAnyThread() async throws {
        let windows = try Self.scene().windows.filter { !$0.isHidden }
        windows.forEach { $0.isHidden = true }
        defer { windows.forEach { $0.isHidden = false } }
        Asked.here = 0
        Asked.elsewhere = 0
        let stage = Stage()
        let window = try onScreen(Colors(stage: stage))
        defer { window.isHidden = true }
        for shows in [true, false, true, false] {
            withAnimation(.dealing) { stage.shows = shows }
            try await Task.sleep(for: .milliseconds(600))
        }
        print("✔ Pedidas \(Asked.here) veces desde el hilo principal y \(Asked.elsewhere) desde el de SwiftUI")
        #expect(Asked.here + Asked.elsewhere > 3)
    }

    /// The finger that changes its mind: whatever was still on its way in goes back from where it is, without a jump.
    @Test func whatHasToLeaveHalfwayTurnsRoundWhereItIs() async throws {
        let films = try await take("Media vuelta") {
            let stage = Stage(), probes = Self.ways.map { _ in Probe() }
            let window = try onScreen(stage, probes)
            defer { window.isHidden = true }
            try await Task.sleep(for: .milliseconds(100))
            withAnimation(.linear(duration: 0.6)) { stage.shows = true }
            let coming = try await film(probes, for: 0.2)
            withAnimation(.linear(duration: 0.6)) { stage.shows = false }
            let going = try await film(probes, for: 0.6, until: Self.haveGone)
            for (way, probe) in zip(Self.ways, probes) { #expect(probe.view?.window == nil, "\(way.name) no se ha ido") }
            return [coming, going]
        }
        for (index, way) in Self.ways.enumerated() {
            let path = films[0].paths[index] + films[1].paths[index]
            // As fast as the quickest of them goes, with a couple of frames to spare: what is drawn may be that late.
            let speed = (hypot(way.from.x, way.from.y) + hypot(way.to.x, way.to.y)) / 0.1
            for (one, next) in zip(path, path.dropFirst()) {
                let step = hypot(next.away.x - one.away.x, next.away.y - one.away.y)
                #expect(step <= speed * (next.time - one.time + 0.034), "\(way.name) salta \(step) puntos de un fotograma al siguiente")
            }
        }
    }
}

/// Something that never stops getting bigger and smaller.
struct Elastic<Content: View>: View {
    let sizes: [CGSize]
    @ViewBuilder let content: Content
    @State private var small = false

    var body: some View {
        Surveyed(share: small ? 1 : 0, big: sizes[0], small: sizes[1]) { content }
            .animation(.linear(duration: 0.3).repeatForever(autoreverses: true), value: small)
            .onAppear { small = true }
    }
}

/// As big as it says, on every frame, and it counts how many times it lays out what it carries in the main thread and how many somewhere else.
/// A `frame` that grows would be laid out only once: from there on, SwiftUI just moves what is drawn.
struct Surveyed: Layout {
    var share: CGFloat
    let big: CGSize
    let small: CGSize

    nonisolated(unsafe) static var here = 0
    nonisolated(unsafe) static var elsewhere = 0

    var animatableData: CGFloat {
        get { share }
        set { share = newValue }
    }

    private var size: CGSize {
        CGSize(width: big.width + (small.width - big.width) * share, height: big.height + (small.height - big.height) * share)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize { size }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        if Thread.isMainThread { Self.here += 1 } else { Self.elsewhere += 1 }
        for part in subviews { part.place(at: bounds.origin, anchor: .topLeading, proposal: ProposedViewSize(size)) }
    }
}
