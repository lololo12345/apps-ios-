import Foundation
import Observation
import Testing
@testable import Ronda

/// SwiftUI is told that something shared is about to change, not that it has: whoever looks at it right then would stay with what there was. So
/// everything shared says it again once it has changed (`SaidTwice`).
@MainActor
@Suite("Nadie se queda con lo de antes")
struct HeardTests {
    @MainActor
    private final class Ear {
        var hasHeard = false
    }

    /// Whether somebody who looks again in the middle of the change, too early, hears of it all the same.
    private func hears(_ look: @escaping @MainActor @Sendable () -> Void, _ change: () -> Void) -> Bool {
        let ear = Ear()
        withObservationTracking(look) {
            MainActor.assumeIsolated {
                withObservationTracking(look) {
                    MainActor.assumeIsolated { ear.hasHeard = true }
                }
            }
        }
        change()
        return ear.hasHeard
    }

    @Test func theHome() {
        let supply = TileSupply()
        #expect(hears({ _ = supply.sections }) { supply.start(.hot) })
        #expect(hears({ _ = supply.count(in: .hot) }) { supply.add(3, to: .hot) })
        #expect(hears({ _ = supply.count(in: .hot) }) { supply.complete(.hot) })
        let games = HomeRoute(), sheets = HomeRoute()
        #expect(hears({ _ = games.game }) { games.open(ActiveGame(kind: .neverHave, mode: .normal)) })
        #expect(hears({ _ = games.game }) { games.close() })
        #expect(hears({ _ = sheets.sheet }) { sheets.open(.settings) })
        #expect(hears({ _ = sheets.sheet }) { sheets.close() })
    }

    @Test func theNight() {
        let session = PartySession(defaults: UserDefaults(suiteName: "ronda.tests.\(UUID().uuidString)")!, uiTesting: true)
        #expect(hears({ _ = session.turn }) { session.nextTurn() })
        #expect(hears({ _ = session.ledger }) { session.everyone(1) })
        #expect(hears({ _ = session.players }) { session.addPlayer(named: "Marta") })
        #expect(hears({ _ = session.gameOrder }) { session.moveGame(.neverHave, to: .bomb) })
        #expect(hears({ _ = session.soberPreference }) { session.soberPreference = true })
        #expect(hears({ _ = session.overheated }) { session.heatChanged(.critical) })
        #expect(hears({ _ = session.lowPower }) { session.powerStateChanged(lowPower: true) })
    }

    @Test func theGames() {
        let clock = SecondsLeft(), fuse = FuseState(), board = FingerBoard(), taps = TapCounts(), needle = ThermoNeedle()
        #expect(hears({ _ = clock.value }) { clock.value = 3 })
        #expect(hears({ _ = fuse.ticks }) { fuse.ticks += 1 })
        #expect(hears({ _ = fuse.heat }) { fuse.heat = 1 })
        #expect(hears({ _ = board.points }) { board.points = [1: .zero] })
        #expect(hears({ _ = taps.top }) { taps.top += 1 })
        #expect(hears({ _ = taps.bottom }) { taps.bottom += 1 })
        #expect(hears({ _ = needle.value }) { needle.rest(at: 80) })
    }

    @Test func theScreens() {
        let hush = Hush(), key = GlassKeyPress(), page = PreparedPage(), place = TutorialPlace()
        #expect(hears({ _ = hush.isOn }) { hush.isOn = true })
        #expect(hears({ _ = key.isDown }) { key.isDown = true })
        #expect(hears({ _ = page.page }) { page.page = .home })
        #expect(hears({ _ = place.page }) { place.moved(to: 2) })
    }

    /// In the code itself: every property that a view may look at says it again, the ones still to be written too.
    @Test func nobodyForgetsToSayIt() throws {
        let app = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().appending(path: "Ronda")
        var asked = 0, silent: [String] = []
        for path in FileManager.default.enumerator(atPath: app.path(percentEncoded: false))?.compactMap({ $0 as? String }) ?? [] where path.hasSuffix(".swift") {
            let lines = try String(contentsOf: app.appending(path: path), encoding: .utf8).components(separatedBy: "\n")
            for (index, line) in lines.enumerated() where line.contains(/^ *(@MainActor )?@Observable\b/) {
                guard let start = lines[index...].firstIndex(where: { $0.contains("class ") }) else { continue }
                var depth = 0
                for number in start..<lines.count {
                    let line = lines[number]
                    if depth == 1, !line.contains("@ObservationIgnored"),
                       let name = line.firstMatch(of: /^ *((private|fileprivate)(\(set\))? )*var (\w+)/)?.output.4 {
                        // Neither written on several lines nor worked out from others.
                        let next = lines[number + 1].trimmingCharacters(in: .whitespaces)
                        let isStored = !line.contains("{") || line.contains("didSet") || next.hasPrefix("didSet")
                        if isStored {
                            asked += 1
                            if !lines[number...min(number + 2, lines.count - 1)].contains(where: { $0.contains("said(\\.\(name))") }) {
                                silent.append("\(path): \(name)")
                            }
                        }
                    }
                    depth += line.count { $0 == "{" } - line.count { $0 == "}" }
                    if number > start, depth == 0 { break }
                }
            }
        }
        #expect(silent.isEmpty)
        // It has really read them (on a Mac that does not have the code, there is nothing to read).
        if FileManager.default.fileExists(atPath: app.path(percentEncoded: false)) { #expect(asked > 60) }
    }
}
