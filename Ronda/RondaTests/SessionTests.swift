import Foundation
import StoreKit
import StoreKitTest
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

    @Test func theTurnStaysWithItsPlayer() {
        let session = PartySession(defaults: makeDefaults(), uiTesting: false)
        for name in ["Ana", "Leo", "Sara", "Dani"] { session.addPlayer(named: name) }
        session.nextTurn()
        session.nextTurn()
        #expect(session.currentPlayer?.name == "Sara")
        // Someone before her leaves: still Sara's turn.
        session.removePlayer(session.players[0])
        #expect(session.currentPlayer?.name == "Sara")
        // Seats change: the turn moves with her.
        session.movePlayers(from: IndexSet(integer: 1), to: 0)
        #expect(session.players.map(\.name) == ["Sara", "Leo", "Dani"])
        #expect(session.currentPlayer?.name == "Sara")
        // Someone joins: still hers.
        session.addPlayer(named: "Eva")
        #expect(session.currentPlayer?.name == "Sara")
        // She leaves: whoever sat next takes the turn.
        session.removePlayer(session.players[0])
        #expect(session.currentPlayer?.name == "Leo")
        // The last seat leaves while it is their turn: back to the first seat.
        session.nextTurn()
        session.nextTurn()
        #expect(session.currentPlayer?.name == "Eva")
        session.removePlayer(session.players[2])
        #expect(session.currentPlayer?.name == "Leo")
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
@Suite("TipJar", .serialized)
struct TipJarTests {
    private func makeDefaults() -> UserDefaults {
        let name = "ronda.tests.tips.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: name)!
        defaults.removePersistentDomain(forName: name)
        return defaults
    }

    /// The local App Store of the tests (RondaTests/Tips.storekit): same product ids as App Store Connect.
    private func makeStore() throws -> SKTestSession {
        let store = try SKTestSession(configurationFileNamed: "Tips")
        store.resetToDefaultState()
        store.disableDialogs = true
        store.askToBuyEnabled = false
        store.storefront = "ESP"
        store.locale = Locale(identifier: "es_ES")
        store.clearTransactions()
        return store
    }

    private func waitUntil(_ condition: () -> Bool) async throws {
        for _ in 0..<60 where !condition() {
            try await Task.sleep(for: .milliseconds(100))
        }
    }

    private func unfinishedCount() async -> Int {
        var count = 0
        for await _ in StoreKit.Transaction.unfinished { count += 1 }
        return count
    }

    @Test func productIDsAreUniqueAndRoundTrip() {
        let ids = Tip.allCases.map(\.productID)
        #expect(Set(ids).count == Tip.allCases.count)
        #expect(ids.allSatisfy { $0.hasPrefix("app.ronda.party.tip.") })
        for tip in Tip.allCases {
            #expect(Tip(productID: tip.productID) == tip)
        }
        #expect(Tip(productID: "app.ronda.party.tip.otro") == nil)
        #expect(Set(Tip.allCases.map(\.referencePrice)).count == Tip.allCases.count)
        #expect(Set(Tip.allCases.map(\.title)).count == Tip.allCases.count)
    }

    @Test func uiTestingThanksWithoutTheStore() async {
        let defaults = makeDefaults()
        let jar = TipJar(defaults: defaults, uiTesting: true)
        #expect(jar.given == 0)
        await jar.load()
        #expect(jar.status == .ready)
        #expect(jar.canBuy(.coffee))
        #expect(jar.price(for: .legend) == "9,99 €")
        await jar.buy(.coffee) { _ in
            Issue.record("Under -uiTesting a tip never reaches the App Store")
            throw CancellationError()
        }
        #expect(jar.given == 1)
        // UI tests never write to the real defaults.
        #expect(defaults.integer(forKey: "tips.given") == 0)
    }

    @Test func buysFinishesAndThanksOnce() async throws {
        let store = try makeStore()
        let defaults = makeDefaults()
        let jar = TipJar(defaults: defaults, uiTesting: false)
        await jar.start()
        #expect(jar.status == .ready)
        #expect(Tip.allCases.allSatisfy { jar.canBuy($0) })
        #expect(jar.price(for: .coffee).contains("99"))

        await jar.buy(.coffee) { try await $0.purchase() }
        #expect(jar.given == 1)
        #expect(jar.notice == nil)
        #expect(jar.purchasing == nil)
        #expect(defaults.integer(forKey: "tips.given") == 1)
        #expect(store.allTransactions().count == 1)
        #expect(await unfinishedCount() == 0)

        // A refund comes back through Transaction.updates: finished, never thanked.
        let bought = try #require(store.allTransactions().first)
        try store.refundTransaction(identifier: bought.identifier)
        try await Task.sleep(for: .seconds(1))
        #expect(jar.given == 1)

        // Consumable: the same tip can be given again.
        await jar.buy(.coffee) { try await $0.purchase() }
        #expect(jar.given == 2)
        #expect(await unfinishedCount() == 0)

        // A new jar (next launch) remembers the count.
        #expect(TipJar(defaults: defaults, uiTesting: false).given == 2)
    }

    @Test func askToBuyArrivesLater() async throws {
        let store = try makeStore()
        store.askToBuyEnabled = true
        let jar = TipJar(defaults: makeDefaults(), uiTesting: false)
        await jar.start()
        await jar.buy(.churros) { try await $0.purchase() }
        #expect(jar.given == 0)
        #expect(jar.notice?.contains("pendiente") == true)

        let pending = try #require(store.allTransactions().first(where: { $0.pendingAskToBuyConfirmation }))
        try store.approveAskToBuyTransaction(identifier: pending.identifier)
        try await waitUntil { jar.given == 1 }
        #expect(jar.given == 1)
        #expect(jar.notice == nil)
        try await Task.sleep(for: .milliseconds(500))
        #expect(await unfinishedCount() == 0)
    }

    @Test func failedPurchaseExplainsAndCountsNothing() async throws {
        let store = try makeStore()
        store.failTransactionsEnabled = true
        store.failureError = .unknown
        defer { store.failTransactionsEnabled = false }
        let jar = TipJar(defaults: makeDefaults(), uiTesting: false)
        await jar.start()
        await jar.buy(.legend) { try await $0.purchase() }
        #expect(jar.given == 0)
        #expect(jar.notice != nil)
        #expect(jar.purchasing == nil)
    }
}
