import SwiftUI
import Testing
import UIKit
@testable import Ronda

/// What comes in and goes away, followed frame by frame as it is drawn: it sets off from afar, goes little by little and ends exactly in its place.
@MainActor
@Suite("Entradas y salidas", .serialized)
struct PassageTests {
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

    /// Where all of them are drawn, over and over, for so many seconds.
    private func film(_ probes: [Probe], for seconds: Double) async throws -> [[Moment]] {
        var paths = probes.map { _ in [Moment]() }
        let start = CACurrentMediaTime()
        while CACurrentMediaTime() - start < seconds {
            let now = CACurrentMediaTime()
            for (index, probe) in probes.enumerated() {
                guard let view = probe.view, let place = probe.place, view.window != nil else { continue }
                var opacity = 1.0
                var outer: UIView? = view
                while let one = outer {
                    opacity *= Double(one.alpha)
                    outer = one.superview
                }
                let here = view.convert(CGPoint(x: view.bounds.midX, y: view.bounds.midY), to: nil)
                let home = place.convert(CGPoint(x: place.bounds.midX, y: place.bounds.midY), to: nil)
                paths[index].append(Moment(time: now, away: CGPoint(x: here.x - home.x, y: here.y - home.y), opacity: opacity))
            }
            try await Task.sleep(for: .milliseconds(8))
        }
        return paths
    }

    private func onScreen(_ stage: Stage, _ probes: [Probe]) throws -> UIWindow { try onScreen(Boxes(stage: stage, probes: probes)) }

    private func onScreen(_ view: some View) throws -> UIWindow {
        let scene = try #require(UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first)
        let window = UIWindow(windowScene: scene)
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

    /// How many times it was seen out of its place, or half gone.
    private func onTheWay(_ path: [Moment]) -> Int { path.filter { !$0.isAtHome }.count }

    @Test func everythingComesInLittleByLittleAndEndsInItsPlace() async throws {
        let stage = Stage(), probes = Self.ways.map { _ in Probe() }
        let window = try onScreen(stage, probes)
        defer { window.isHidden = true }
        try await Task.sleep(for: .milliseconds(100))

        withAnimation(.linear(duration: 0.4)) { stage.shows = true }
        for (way, path) in zip(Self.ways, try await film(probes, for: 0.9)) {
            let first = try #require(path.first, "\(way.name) no ha llegado a salir"), last = try #require(path.last)
            #expect(share(first.away, of: way.from) > 0.5, "\(way.name) empieza a \(first.away) de su sitio, no a \(way.from)")
            #expect(way.fades ? first.opacity < 0.5 : first.opacity > 0.999, "\(way.name) empieza con opacidad \(first.opacity)")
            #expect(onTheWay(path) >= 4, "\(way.name) aparece de golpe")
            #expect(last.isAtHome, "\(way.name) se queda a \(last.away) de su sitio, con opacidad \(last.opacity)")
        }

        withAnimation(.linear(duration: 0.4)) { stage.shows = false }
        for ((way, path), probe) in zip(zip(Self.ways, try await film(probes, for: 0.9)), probes) {
            let last = try #require(path.last, "\(way.name) desaparece de golpe")
            #expect(share(last.away, of: way.to) > 0.5, "\(way.name) se va a \(last.away) de su sitio, no a \(way.to)")
            #expect(way.fades ? last.opacity < 0.5 : last.opacity > 0.999, "\(way.name) se va con opacidad \(last.opacity)")
            #expect(onTheWay(path) >= 4, "\(way.name) se va de golpe")
            #expect(probe.view?.window == nil, "\(way.name) no se ha ido")
        }
    }

    /// The warning of Hot is made as the finger lands on the picker, still out of sight and with nowhere to go. Accepted, it has to be seen leaving.
    @Test func aPageMadeOutOfSightIsSeenLeaving() async throws {
        let stage = Stage(), probes = [Probe(), Probe()]
        let window = try onScreen(Pages(stage: stage, probes: probes))
        defer { window.isHidden = true }
        try await Task.sleep(for: .milliseconds(100))
        stage.shows = true
        try await Task.sleep(for: .milliseconds(200))
        stage.leaves = .normal
        try await Task.sleep(for: .milliseconds(200))

        withAnimation(.page) { stage.shows = false }
        let paths = try await film(probes, for: 1.2)
        let last = try #require(paths[0].last, "Desaparece de golpe")
        #expect(onTheWay(paths[0]) >= 4, "Se va de golpe")
        #expect(share(last.away, of: CGPoint(x: PageShift.offScreen(.normal), y: 0)) > 0.5, "Se va a \(last.away) de su sitio")
        #expect(probes[0].view?.window == nil, "No se ha ido")
        print("✔ Una página que al crearse no tenía transición y luego sí: \(onTheWay(paths[1])) fotogramas yéndose (la otra, \(onTheWay(paths[0])))")
    }

    /// A phrase changes when what it says does, and nobody asks for an animation: it brings its own.
    @Test func aPhraseGoesAtItsOwnPaceWhateverMovesAroundIt() async throws {
        let index = try #require(Self.ways.firstIndex { $0.name == "phrase" })
        let stage = Stage(), probes = Self.ways.map { _ in Probe() }
        let window = try onScreen(stage, probes)
        defer { window.isHidden = true }
        try await Task.sleep(for: .milliseconds(100))

        stage.shows = true
        let coming = try await film(probes, for: 0.7)[index]
        #expect(onTheWay(coming) >= 4, "Aparece de golpe")
        #expect(coming.last?.isAtHome == true)
        stage.shows = false
        let going = try await film(probes, for: 0.5)[index]
        #expect(onTheWay(going) >= 2, "Se va de golpe")
        #expect(probes[index].view?.window == nil, "No se ha ido")
    }

    /// The finger that changes its mind: whatever was still on its way in goes back from where it is, without a jump.
    @Test func whatHasToLeaveHalfwayTurnsRoundWhereItIs() async throws {
        let stage = Stage(), probes = Self.ways.map { _ in Probe() }
        let window = try onScreen(stage, probes)
        defer { window.isHidden = true }
        try await Task.sleep(for: .milliseconds(100))

        withAnimation(.linear(duration: 0.6)) { stage.shows = true }
        let coming = try await film(probes, for: 0.2)
        withAnimation(.linear(duration: 0.6)) { stage.shows = false }
        let going = try await film(probes, for: 1)
        for (index, way) in Self.ways.enumerated() {
            let path = coming[index] + going[index]
            #expect(probes[index].view?.window == nil, "\(way.name) no se ha ido")
            // As fast as the quickest of them goes, with a couple of frames to spare: what is drawn may be that late.
            let speed = (hypot(way.from.x, way.from.y) + hypot(way.to.x, way.to.y)) / 0.1
            for (one, next) in zip(path, path.dropFirst()) {
                let step = hypot(next.away.x - one.away.x, next.away.y - one.away.y)
                #expect(step <= speed * (next.time - one.time + 0.034), "\(way.name) salta \(step) puntos de un fotograma al siguiente")
            }
        }
    }
}
