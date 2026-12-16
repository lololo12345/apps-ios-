import Foundation
import Testing
@testable import Ronda

@MainActor
@Suite("PartySession")
struct SessionTests {
    private func makeDefaults() -> UserDefaults {
        let name = "ronda.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    @Test func freshInstallAsksForAgeAndPlayers() {
        let session = PartySession(defaults: makeDefaults(), uiTesting: false)
        #expect(session.ageStatus == nil)
        #expect(session.players.isEmpty)
        #expect(!session.setupDone)
    }

    @Test func appearanceStartsDarkAndIsRemembered() {
        let defaults = makeDefaults()
        let session = PartySession(defaults: defaults, uiTesting: false)
        #expect(session.appearance == .dark)
        session.appearance = .light
        #expect(PartySession(defaults: defaults, uiTesting: false).appearance == .light)
        #expect(Appearance.system.colorScheme == nil)
        #expect(Appearance.allCases.map(\.title) == ["Automático", "Claro", "Oscuro"])
    }

    @Test func minorsAreAlwaysSoberAndCannotUseHot() {
        let session = PartySession(defaults: makeDefaults(), uiTesting: false)
        session.ageStatus = .minor
        session.soberPreference = false
        #expect(session.soberMode)
        #expect(!session.canUseHot)
        session.ageStatus = .adult
        #expect(!session.soberMode)
        #expect(session.canUseHot)
    }

    @Test func playersAndTurnsAndNeighbours() {
        let session = PartySession(defaults: makeDefaults(), uiTesting: false)
        #expect(session.addPlayer(named: "Ana"))
        #expect(session.addPlayer(named: "Leo"))
        #expect(session.addPlayer(named: "Sara"))
        #expect(!session.addPlayer(named: "ana"))
        #expect(session.currentPlayer?.name == "Ana")
        session.nextTurn()
        #expect(session.currentPlayer?.name == "Leo")
        let leo = session.players[1]
        #expect(session.player(leftOf: leo)?.name == "Sara")
        #expect(session.player(rightOf: leo)?.name == "Ana")
    }

    @Test func persistsAcrossLaunches() {
        let defaults = makeDefaults()
        let first = PartySession(defaults: defaults, uiTesting: false)
        first.ageStatus = .adult
        first.addPlayer(named: "Ana")
        first.addPlayer(named: "Leo")
        first.setupDone = true
        first.give(3, to: first.players[0])
        first.nextTurn()
        first.undoSip(for: first.players[0])

        let second = PartySession(defaults: defaults, uiTesting: false)
        #expect(second.ageStatus == .adult)
        #expect(second.players.map(\.name) == ["Ana", "Leo"])
        #expect(second.setupDone)
        #expect(second.ledger.count(for: second.players[0].id) == 2)
        #expect(second.currentPlayer?.name == "Leo")
    }
}

@MainActor
@Suite("TipJar")
struct TipJarTests {
    @Test func productIDsAreUniqueAndRoundTrip() {
        let ids = Tip.allCases.map(\.productID)
        #expect(Set(ids).count == Tip.allCases.count)
        #expect(ids.allSatisfy { $0.hasPrefix("app.ronda.party.tip.") })
        for tip in Tip.allCases {
            #expect(Tip(productID: tip.productID) == tip)
        }
        #expect(Tip(productID: "app.ronda.party.tip.otro") == nil)
        #expect(Set(Tip.allCases.map(\.referencePrice)).count == Tip.allCases.count)
    }

    @Test func uiTestingThanksWithoutTheStore() async {
        let defaults = UserDefaults(suiteName: "ronda.tests.tips.\(UUID().uuidString)")!
        let jar = TipJar(defaults: defaults, uiTesting: true)
        #expect(jar.given == 0)
        await jar.load()
        #expect(jar.status == .ready)
        #expect(jar.canBuy(.coffee))
        #expect(jar.price(for: .legend) == "9,99 €")
    }
}
