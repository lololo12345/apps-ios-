import Foundation
import StoreKit
import StoreKitTest
import SwiftUI
import Testing
import UIKit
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

    @Test func welcomePagesShowOnceAndNeverToGroupsThatAlreadyPlayed() {
        let defaults = makeDefaults()
        let session = PartySession(defaults: defaults, uiTesting: false)
        #expect(!session.tutorialSeen)
        session.tutorialSeen = true
        #expect(PartySession(defaults: defaults, uiTesting: false).tutorialSeen)
        // Installed before «Cómo se juega» existed: no welcome pages in the middle of the party.
        let veterans = makeDefaults()
        veterans.set(true, forKey: "setupDone")
        #expect(PartySession(defaults: veterans, uiTesting: false).tutorialSeen)
        // Every page has its words, and the counts in the first one are real.
        for step in TutorialStep.allCases {
            #expect(!step.title.isEmpty)
            for (sober, hot) in [(false, true), (true, true), (true, false)] {
                #expect(step.message(sober: sober, canUseHot: hot).count > 40)
            }
        }
        let thousands = CardBank.cardCount / 1000
        #expect(thousands >= 11)
        #expect(TutorialStep.welcome.message(sober: false, canUseHot: true).hasPrefix("\(GameKind.allCases.count) juegos y más de \(thousands).000 cartas"))
        #expect(!TutorialStep.play.message(sober: true, canUseHot: false).contains("bebe"))
        #expect(!TutorialStep.rules.message(sober: true, canUseHot: false).contains("sin alcohol"))
    }

    @Test func gameIconsMoveInTurnsAndNoneIsAlwaysMoving() {
        let rests = GameKind.allCases.map(\.idleRest)
        #expect(rests.allSatisfy { (5...11).contains($0) })
        // Neighbouring tiles never rest the same time, so they don't move together.
        for (one, next) in zip(rests, rests.dropFirst()) { #expect(one != next) }
        // The Hot flame burns; the bomb, whose flame is shut in a circle, ticks when its turn comes.
        #expect(IconGesture.isFlame(PartyMode.hot.symbol))
        #expect(!GameKind.allCases.contains { IconGesture.isFlame($0.symbol) })
        #expect(GameKind.bomb.iconMotion == .fuse)
        #expect(MotionSpeed.fast.symbolSpeed > MotionSpeed.normal.symbolSpeed)
    }

    @Test func everyIconGestureStartsAndEndsAtRest() {
        for gesture in IconGesture.allCases {
            #expect(gesture.pose(at: 0) == .rest && gesture.pose(at: 1) == .rest)
            // Short, all of them but the flame, which burns for a while.
            #expect((0.4...1.6).contains(gesture.duration) || gesture == .flicker)
            // Frame by frame at 120 Hz: no jumps, nothing out of its place, and it settles where it started.
            let frames = Int(gesture.duration * 120)
            var last = IconPose.rest
            var smooth = true, inPlace = true
            for frame in 1...frames {
                let pose = frame == frames ? gesture.pose(at: 0.999999) : gesture.pose(at: Double(frame) / Double(frames))
                let jump = max(abs(pose.x - last.x), abs(pose.y - last.y), abs(pose.scaleX - last.scaleX),
                               abs(pose.scaleY - last.scaleY), abs(pose.lean - last.lean))
                if jump > 0.15 || abs(pose.angle - last.angle) > 20 || abs(pose.flip - last.flip) > 12 { smooth = false }
                if max(abs(pose.x), abs(pose.y)) > 0.35 || max(pose.scaleX, pose.scaleY) > 1.35 { inPlace = false }
                last = pose
            }
            #expect(smooth, "\(gesture) jumps")
            #expect(inPlace, "\(gesture) goes too far")
            let turn = abs((last.angle + last.flip).truncatingRemainder(dividingBy: 360))
            #expect(min(turn, 360 - turn) < 0.1 && abs(last.x) < 0.01 && abs(last.y) < 0.01, "\(gesture) ends crooked")
        }
        // In a group those behind jump later than the one in front, and they have to be back before the gesture is over too.
        #expect(IconGesture.crowd.pose(at: 1 - IconGesture.followersLag) == .rest)
        #expect(IconGesture.crowd.pose(at: 0.29).y < -0.25)
    }

    @Test func iconsActOutWhatTheyAre() {
        // No two games share a gesture.
        #expect(Set(GameKind.allCases.map(\.iconMotion)).count == GameKind.allCases.count)
        #expect(GameKind.roulette.iconMotion == .spin && GameKind.paranoia.iconMotion == .blink)
        #expect(GameKind.neverHave.iconMotion == .wave && GameKind.dares.iconMotion == .heartbeat)
        // The same symbol makes the same gesture on a button or in Ajustes, and any other one hops.
        #expect(IconGesture.fitting("arrow.right") == .nudge && IconGesture.fitting("arrow.counterclockwise") == .turnBack)
        #expect(IconGesture.fitting("arrow.up") == .soar && IconGesture.fitting("arrow.up.arrow.down") == .climb)
        #expect(IconGesture.fitting("checkmark") == .stamp && IconGesture.fitting("gearshape.fill") == .turn)
        #expect(IconGesture.fitting("tortoise") == .hop)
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
        // Nor the cards of Fiesta, although it is what the home had chosen.
        #expect(session.intensity == .party && session.cardIntensity == .soft && session.audience == .minors)
        #expect(session.deck(for: .neverHave, mode: .normal).count < CardBank.neverSoft.count)
        session.ageStatus = .adult
        #expect(!session.soberMode)
        #expect(session.canUseHot)
        #expect(session.cardIntensity == .party && session.audience == .adults)
        #expect(session.deck(for: .neverHave, mode: .normal, own: ["Yo nunca he escrito una carta."]).count
                == CardBank.neverSoft.count + CardBank.neverParty.count + 1)
        session.soberPreference = true
        #expect(session.audience == .sober)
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

    @Test func settingsStartAsTheAppCame() {
        let session = PartySession(defaults: makeDefaults(), uiTesting: false)
        #expect(session.hasDefaultSettings)
        #expect(session.keepAwake && session.autoSaver)
        #expect(!session.dimLights && !session.fullScreenGames && !session.lightEffects)
        #expect(session.motionSpeed == .normal)
        // The UI tests start from the same settings as a fresh install.
        #expect(PartySession(defaults: makeDefaults(), uiTesting: true).hasDefaultSettings)
    }

    @Test func gamesCanBePutInAnyOrder() {
        // Both sections follow one order, each with its own games, as the app came.
        #expect(GameOrder.complete([]) == GameKind.standardOrder)
        #expect(Set(GameKind.standardOrder) == Set(GameKind.allCases) && GameKind.standardOrder.count == GameKind.allCases.count)
        #expect(!GameKind.games(for: .normal).contains(.dares) && GameKind.games(for: .hot).contains(.dares))
        #expect(!GameKind.games(for: .hot).contains(.duels) && !GameKind.games(for: .hot).contains(.higherLower))
        // A tile dropped on another takes its place; the ones in between shift towards where it was.
        let forward = GameOrder.moving(.neverHave, to: .truthOrDrink, in: [])
        #expect(Array(forward.prefix(3)) == [.mostLikely, .truthOrDrink, .neverHave])
        let back = GameOrder.moving(.roulette, to: .neverHave, in: [])
        #expect(GameOrder.games(for: .normal, order: back).first == .roulette)
        #expect(GameOrder.games(for: .hot, order: back).first == .roulette)
        #expect(GameOrder.moving(.bomb, to: .bomb, in: []) == GameKind.standardOrder)
        // An order saved before a game existed still holds every game once, the new one next to its neighbour.
        let old = GameOrder.complete([.roulette, .neverHave, .neverHave])
        #expect(old.count == GameKind.allCases.count && Set(old) == Set(GameKind.allCases))
        #expect(Array(old.prefix(3)) == [.roulette, .neverHave, .mostLikely])

        let defaults = makeDefaults()
        let session = PartySession(defaults: defaults, uiTesting: false)
        session.moveGame(.charades, to: .neverHave)
        #expect(session.games(for: .normal).first == .charades)
        #expect(!session.hasDefaultSettings)
        // VoiceOver moves one place at a time, among the games on screen.
        session.moveGame(.charades, by: 1, among: session.games(for: .normal))
        #expect(Array(session.games(for: .normal).prefix(2)) == [.neverHave, .charades])
        session.moveGame(.neverHave, by: -1, among: session.games(for: .normal))
        #expect(session.games(for: .normal).first == .neverHave)
        // Remembered after the app closes.
        #expect(PartySession(defaults: defaults, uiTesting: false).games(for: .normal) == session.games(for: .normal))
        // Moved back by hand to where the app had it: the order counts as the original again.
        session.moveGame(.charades, to: .paranoia)
        #expect(session.gameOrder.isEmpty && GameOrder.isStandard(session.gameOrder))
        session.moveGame(.bomb, to: .mostLikely)
        session.resetGameOrder()
        #expect(session.games(for: .hot) == GameKind.games(for: .hot))
        #expect(session.hasDefaultSettings)
        // Restablecer ajustes puts it back too.
        session.moveGame(.jury, to: .neverHave)
        session.resetSettings()
        #expect(session.gameOrder.isEmpty && session.hasDefaultSettings)
    }

    @Test func homeIconsTakeTurnsWithSense() {
        let order = GameKind.games(for: .normal)
        let all = Set(order)
        var generator = SystemRandomNumberGenerator()
        // Never the icon that just moved, nor one beside, above or below it in the two columns.
        for _ in 0..<200 {
            let last = order.randomElement(using: &generator)
            let next = IconConductor.nextSolo(order: order, visible: all, after: last, using: &generator)
            let gap = abs((order.firstIndex(of: next!) ?? 0) - (order.firstIndex(of: last!) ?? 0))
            #expect(gap > 2)
        }
        // Only tiles on screen move.
        let onScreen: Set<GameKind> = [.neverHave, .mostLikely, .truthOrDrink, .impostor]
        for _ in 0..<50 {
            let next = IconConductor.nextSolo(order: order, visible: onScreen, after: .neverHave, using: &generator)
            #expect(next.map(onScreen.contains) == true && next != .neverHave)
        }
        #expect(IconConductor.nextSolo(order: order, visible: [.bomb], after: .bomb, using: &generator) == .bomb)
        #expect(IconConductor.nextSolo(order: order, visible: [], after: nil, using: &generator) == nil)
        // A game nobody has opened yet invites about three times as often as the others.
        var invitations: [GameKind: Int] = [:]
        for _ in 0..<6000 {
            guard let next = IconConductor.nextSolo(order: order, visible: all, after: nil, opened: all.subtracting([.bomb]), using: &generator) else { continue }
            invitations[next, default: 0] += 1
        }
        let bomb = invitations.removeValue(forKey: .bomb) ?? 0
        #expect(Double(bomb) > 1.5 * Double(invitations.values.max() ?? 0))
        // Calmer the longer nobody touches the phone.
        #expect(IconConductor.rest(idle: 0) < IconConductor.rest(idle: 30))
        #expect(IconConductor.rest(idle: 30) < IconConductor.rest(idle: 300))
    }

    @Test func theWaveSpreadsFromTheGameJustClosed() {
        let order = GameKind.games(for: .normal)
        let all = Set(order)
        // From nowhere in particular: one after another, as they are in the grid, and only those on screen.
        #expect(IconConductor.wave(order: order, visible: all, from: nil) == order.map { [$0] })
        let some = Set(order.prefix(5))
        #expect(IconConductor.wave(order: order, visible: some, from: nil).flatMap { $0 } == Array(order.prefix(5)))
        #expect(IconConductor.wave(order: order, visible: some, from: order[8]).count == 5)
        #expect(IconConductor.wave(order: order, visible: [], from: order[0]).isEmpty)
        // From the fifth tile (third row, left): itself, then the one beside, above and below it, and so on. Each once.
        let steps = IconConductor.wave(order: order, visible: all, from: order[4])
        #expect(steps.first == [order[4]])
        #expect(Set(steps[1]) == [order[2], order[5], order[6]])
        #expect(steps.flatMap { $0 }.count == order.count)
        #expect(Set(steps.flatMap { $0 }) == all)
    }

    @Test func newDisplaySettingsAreRemembered() {
        let defaults = makeDefaults()
        let first = PartySession(defaults: defaults, uiTesting: false)
        first.dimLights = true
        first.motionSpeed = .off
        first.autoSaver = false
        first.fullScreenGames = true
        let second = PartySession(defaults: defaults, uiTesting: false)
        #expect(second.dimLights)
        #expect(second.motionSpeed == .off)
        #expect(!second.autoSaver)
        #expect(second.fullScreenGames)
        #expect(!second.hasDefaultSettings)
    }

    @Test func lowPowerModeLightensTheEffectsOnlyWithAutoSaver() {
        let session = PartySession(defaults: makeDefaults(), uiTesting: false)
        session.powerStateChanged(lowPower: false)
        session.heatChanged(.nominal)
        #expect(!session.effectiveLightEffects && session.saving == nil)
        session.powerStateChanged(lowPower: true)
        #expect(session.effectiveLightEffects && session.saving == .battery)
        session.autoSaver = false
        #expect(!session.effectiveLightEffects && session.saving == nil)
        // Chosen by hand, Efectos ligeros stays on whatever the battery does, and the note about the battery goes.
        session.lightEffects = true
        session.autoSaver = true
        #expect(session.effectiveLightEffects && session.saving == nil)
        session.powerStateChanged(lowPower: false)
        #expect(session.effectiveLightEffects)
    }

    @Test func aHotIPhoneLightensTheEffectsUntilItCoolsDown() {
        let session = PartySession(defaults: makeDefaults(), uiTesting: false)
        session.powerStateChanged(lowPower: false)
        // A little warm is what any phone gets during a party.
        for state in [ProcessInfo.ThermalState.nominal, .fair] {
            session.heatChanged(state)
            #expect(!session.effectiveLightEffects && session.saving == nil)
        }
        for state in [ProcessInfo.ThermalState.serious, .critical] {
            session.heatChanged(state)
            #expect(session.effectiveLightEffects && session.saving == .heat)
        }
        // With both, the note is about what the group chose.
        session.powerStateChanged(lowPower: true)
        #expect(session.saving == .battery)
        session.powerStateChanged(lowPower: false)
        session.heatChanged(.fair)
        #expect(!session.effectiveLightEffects && session.saving == nil)
    }

    /// Mezcla: only for adults who have said yes to Hot, and as many cards of one as of the other.
    @Test func mixingPutsTheQuestionsOfHotAmongTheOthers() {
        let defaults = makeDefaults()
        let session = PartySession(defaults: defaults, uiTesting: false)
        session.ageStatus = .adult
        session.intensity = .mix
        // Chosen, but nobody has agreed to anything yet.
        #expect(!session.mixes && !session.games(for: .normal).contains(.dares))
        var deck = session.questions(for: .neverHave, mode: .normal)
        #expect(!deck.isMixed)

        session.hotUnlocked = true
        #expect(session.mixes && session.cardIntensity == .party)
        #expect(session.games(for: .normal).contains(.dares) && session.games(for: .hot) == GameKind.games(for: .hot))
        // What other tests have dealt, or this one the last time, is kept on the iPhone: with little left to come out, the played ones come back.
        DeckMemory.standard.forgetAll()
        let hot = Set(CardBank.neverHot), party = Set(CardBank.neverSoft + CardBank.neverParty)
        deck = session.questions(for: .neverHave, mode: .normal) { $0 == .hot ? ["Yo nunca he escrito una carta."] : [] }
        #expect(deck.isMixed)
        var dealt: [GameDeck.Card] = []
        for _ in 0..<400 { if let card = deck.draw() { dealt.append(card) } }
        #expect(dealt.filter { $0.mode == .hot }.count == 200 && dealt.count == 400)
        #expect(dealt.allSatisfy { $0.mode == .hot ? hot.contains($0.text) || $0.text.hasSuffix("escrito una carta.") : party.contains($0.text) })
        #expect(Set(dealt.map(\.text)).count == 400)
        // By fours, never more than four of the same one after another.
        #expect(!(0..<396).contains { start in Set(dealt[start..<start + 5].map(\.mode)).count == 1 })

        // Games without questions stay as they were, and so does Hot.
        #expect(!session.questions(for: .impostor, mode: .normal).isMixed && !session.questions(for: .neverHave, mode: .hot).isMixed)
        for game in GameKind.allCases where game.mixes && game != .dares { #expect(session.questions(for: game, mode: .normal).isMixed, "\(game)") }
        var dares = session.questions(for: .dares, mode: .normal)
        #expect(!dares.isMixed && dares.draw()?.mode == .hot)

        // What comes out in Mezcla has come out in Hot too.
        let played = Set(dealt.filter { $0.mode == .hot }.map(\.text))
        var alone = session.deck(for: .neverHave, mode: .hot)
        #expect(!(0..<400).contains { _ in alone.draw().map(played.contains) ?? true })
    }

    @Test func mixingEndsWithTheConsentAndIsNeverForMinors() {
        let defaults = makeDefaults()
        let session = PartySession(defaults: defaults, uiTesting: false)
        session.ageStatus = .adult
        session.hotUnlocked = true
        session.intensity = .mix
        // Remembered, it is there on the next launch. If not, it is asked again, and until then it is Fiesta.
        session.rememberHot = true
        #expect(PartySession(defaults: defaults, uiTesting: false).mixes)
        session.rememberHot = false
        #expect(PartySession(defaults: defaults, uiTesting: false).intensity == .party)
        session.ageStatus = .minor
        #expect(!session.mixes && session.cardIntensity == .soft && !session.games(for: .normal).contains(.dares))
        #expect(!session.questions(for: .neverHave, mode: .normal).isMixed)
        session.hotUnlocked = false
        #expect(session.intensity == .party)
    }

    @Test func theHomeShowsTheGamesTheGroupHasNotHidden() {
        let session = PartySession(defaults: makeDefaults(), uiTesting: false)
        #expect(session.shownGames(for: .normal) == GameKind.games(for: .normal))
        session.hiddenGames = [.bomb]
        #expect(session.shownGames(for: .normal) == GameKind.games(for: .normal).filter { $0 != .bomb })
        // All of them hidden, there would be nothing to play.
        session.hiddenGames = Set(GameKind.allCases)
        #expect(session.shownGames(for: .hot) == GameKind.games(for: .hot))
    }

    @Test func resetSettingsKeepsPlayersScoreAndAge() {
        let defaults = makeDefaults()
        let session = PartySession(defaults: defaults, uiTesting: false)
        session.ageStatus = .adult
        session.addPlayer(named: "Ana")
        session.addPlayer(named: "Leo")
        session.setupDone = true
        session.give(2, to: session.players[1])
        session.appearance = .light
        session.soberPreference = true
        session.penaltyLevel = .strong
        session.roundLength = .long
        session.fuseLength = .short
        session.hiddenGames = [.bomb, .duels]
        session.randomTurns = true
        session.keepAwake = false
        session.largeCards = true
        session.rememberHot = true
        session.lightEffects = true
        session.dimLights = true
        session.motionSpeed = .fast
        session.autoSaver = false
        session.fullScreenGames = true
        #expect(!session.hasDefaultSettings)

        session.resetSettings()
        #expect(session.hasDefaultSettings)
        #expect(session.appearance == .dark && session.penaltyLevel == .normal && session.hiddenGames.isEmpty)
        #expect(session.ageStatus == .adult)
        #expect(session.players.map(\.name) == ["Ana", "Leo"])
        #expect(session.ledger.count(for: session.players[1].id) == 2)

        // Saved too: the next launch starts with the settings as the app came.
        let next = PartySession(defaults: defaults, uiTesting: false)
        #expect(next.hasDefaultSettings)
        #expect(next.players.count == 2)
    }
}

@MainActor
@Suite("Ajustes de pantalla")
struct DisplaySettingTests {
    @Test func fastAnimationsRunQuickerOnce() {
        var transaction = SwiftUI.Transaction(animation: .smooth)
        MotionSpeed.fast.adjust(&transaction)
        #expect(transaction.animation == Animation.smooth.speed(MotionSpeed.fastFactor))
        #expect(transaction.motionApplied)
        // A sheet or a game inside the app never speeds the same change up a second time.
        MotionSpeed.fast.adjust(&transaction)
        #expect(transaction.animation == Animation.smooth.speed(MotionSpeed.fastFactor))
        #expect(MotionSpeed.fast.adjust(Animation.snappy) == Animation.snappy.speed(MotionSpeed.fastFactor))
    }

    @Test func noAnimationsRemovesThemAll() {
        var transaction = SwiftUI.Transaction(animation: .bouncy)
        MotionSpeed.off.adjust(&transaction)
        #expect(transaction.animation == nil)
        #expect(transaction.disablesAnimations)
        #expect(MotionSpeed.off.adjust(Animation.smooth) == nil)
    }

    @Test func normalAndTimedAnimationsAreLeftAlone() {
        var normal = SwiftUI.Transaction(animation: .smooth)
        MotionSpeed.normal.adjust(&normal)
        #expect(normal.animation == .smooth)
        #expect(!normal.disablesAnimations)
        #expect(MotionSpeed.normal.adjust(Animation.smooth) == .smooth)
        // A countdown ring measures real time: never faster, never removed.
        let ring = Animation.linear(duration: 60)
        for speed in MotionSpeed.allCases {
            var timed = SwiftUI.Transaction(animation: ring)
            timed.keepsTiming = true
            speed.adjust(&timed)
            #expect(timed.animation == ring)
            #expect(!timed.disablesAnimations)
        }
    }
}

/// Finds the test bundle (Tips.storekit lives there, not in the app).
private final class TipsBundleToken {}

/// The grid of the game tiles and of the players' names.
@Suite("Rejilla")
struct EvenGridTests {
    @Test func tilesAlwaysGoInPairs() {
        let grid = EvenGrid(columns: .fixed(2), spacing: 12)
        #expect(grid.count(in: 370) == 2)
        #expect(grid.cellWidth(370) == 179)
        #expect(grid.rows(5, width: 370) == [0..<2, 2..<4, 4..<5])
        #expect(grid.rows(0, width: 370).isEmpty)
    }

    /// Three short names in a row; long ones or big text, fewer; never none, however little room there is.
    @Test func namesTakeTheRoomTheyNeed() {
        #expect(EvenGrid(columns: .atLeast(92), spacing: 8).count(in: 370) == 3)
        #expect(EvenGrid(columns: .atLeast(92), spacing: 8).cellWidth(370) == 118)
        #expect(EvenGrid(columns: .atLeast(170), spacing: 8).count(in: 370) == 2)
        #expect(EvenGrid(columns: .atLeast(181), spacing: 8).count(in: 370) == 2)
        #expect(EvenGrid(columns: .atLeast(182), spacing: 8).count(in: 370) == 1)
        #expect(EvenGrid(columns: .atLeast(320), spacing: 8).count(in: 0) == 1)
        #expect(EvenGrid(columns: .atLeast(320), spacing: 8).cellWidth(0) == 0)
    }
}

/// Moving the games with a finger: which place is under it, which one the card takes, and how the list goes on near its edges.
@MainActor
@Suite("Mover los juegos")
struct ReorderTests {
    /// Five tiles in two columns, as the grid of the home sets them out, after a title of 40 points.
    private func places() -> PlaceMap {
        let places = PlaceMap()
        let tiles = EvenGrid(columns: .fixed(2), spacing: 12, places: places) {
            ForEach(0..<5, id: \.self) { _ in Color.red.frame(height: 100) }
        }
        let renderer = ImageRenderer(content: tiles.frame(width: 212))
        #expect(renderer.cgImage != nil)
        places.corner = CGPoint(x: 0, y: 40)
        return places
    }

    @Test func theGridWritesDownWhereEachPlaceIs() {
        let places = places()
        #expect(places.all == [CGRect(x: 0, y: 40, width: 100, height: 100), CGRect(x: 112, y: 40, width: 100, height: 100),
                               CGRect(x: 0, y: 152, width: 100, height: 100), CGRect(x: 112, y: 152, width: 100, height: 100),
                               CGRect(x: 0, y: 264, width: 100, height: 100)])
        #expect(places[4]?.minY == 264 && places[5] == nil)
        // A finger picks up what it is on, and nothing between two tiles nor over the title.
        #expect(places.index(at: CGPoint(x: 150, y: 200)) == 3)
        #expect(places.index(at: CGPoint(x: 106, y: 200)) == nil)
        #expect(places.index(at: CGPoint(x: 50, y: 20)) == nil)
    }

    @Test func aCardTakesThePlaceItsMiddleIsWellInside() {
        let places = places()
        #expect(places.index(for: CGPoint(x: 50, y: 90), of: 5) == 0)
        #expect(places.index(for: CGPoint(x: 160, y: 90), of: 5) == 1)
        // Between two of them it stays where it is.
        #expect(places.index(for: CGPoint(x: 106, y: 90), of: 5) == nil)
        #expect(places.index(for: CGPoint(x: 50, y: 146), of: 5) == nil)
        #expect(places.index(for: CGPoint(x: 50, y: 155), of: 5) == nil)
        // Off to a side or above the first ones, the nearest.
        #expect(places.index(for: CGPoint(x: -60, y: 200), of: 5) == 2)
        #expect(places.index(for: CGPoint(x: 400, y: 200), of: 5) == 3)
        #expect(places.index(for: CGPoint(x: 160, y: -300), of: 5) == 1)
        // Past the last one, the last: below it, or in the gap beside it.
        #expect(places.index(for: CGPoint(x: 50, y: 900), of: 5) == 4)
        #expect(places.index(for: CGPoint(x: 160, y: 320), of: 5) == 4)
        #expect(places.index(for: CGPoint(x: 160, y: 900), of: 4) == 3)
        #expect(places.index(for: .zero, of: 0) == nil)
    }

    @Test func theListGoesFasterTheNearerTheEdge() {
        // Nothing in the middle of the screen, nor just outside the reach of its edges.
        #expect(EdgePull.pace(at: 430, from: 62, to: 840) == 0)
        #expect(EdgePull.pace(at: 62 + EdgePull.reach, from: 62, to: 840) == 0)
        #expect(EdgePull.pace(at: 840 - EdgePull.reach, from: 62, to: 840) == 0)
        // Up near the top, down near the bottom; the nearer the faster, and never beyond the fastest.
        let down = stride(from: 750.0, through: 840, by: 10).map { EdgePull.pace(at: $0, from: 62, to: 840) }
        #expect(down.allSatisfy { $0 > 0 } && zip(down, down.dropFirst()).allSatisfy { $0 < $1 })
        #expect(EdgePull.pace(at: 840, from: 62, to: 840) == EdgePull.fastest)
        #expect(EdgePull.pace(at: 900, from: 62, to: 840) == EdgePull.fastest)
        #expect(EdgePull.pace(at: 100, from: 62, to: 840) < 0)
        #expect(EdgePull.pace(at: 0, from: 62, to: 840) == -EdgePull.fastest)
    }

    @Test func theListStopsAtItsEnds() {
        func next(_ offset: CGFloat, _ pace: CGFloat, _ time: TimeInterval) -> CGFloat {
            EdgePull.next(after: offset, pace: pace, for: time, first: 200, end: 700)
        }
        #expect(abs(next(300, 600, 0.01) - 306) < 0.001 && abs(next(300, -600, 0.01) - 294) < 0.001)
        // Nobody has let the time go backwards, and a hiccup of a whole second counts as four frames of 120 a second.
        #expect(next(300, 600, 0) == 300 && next(300, 600, -1) == 300)
        #expect(abs(next(300, 600, 1) - 320) < 0.001)
        // Down to the end of the list and up to where the first games show; from beyond either, it doesn't come back by itself.
        #expect(next(699, 600, 0.02) == 700 && next(700, 600, 0.02) == 700 && next(720, 600, 0.02) == 720)
        #expect(next(201, -600, 0.02) == 200 && next(200, -600, 0.02) == 200 && next(120, -600, 0.02) == 120)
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
    /// Loaded from the test bundle by its exact address, and only handed over once it serves the four tips: if it
    /// cannot, the test says so here instead of failing further on with an empty tip jar.
    /// The local store, or nil where it serves no products: the CI builds the tests unsigned and StoreKit can't tell
    /// which app is asking. That is recorded as a known issue; in Xcode on a Mac the tests run in full.
    private func makeStore() async throws -> SKTestSession? {
        let url = try #require(Bundle(for: TipsBundleToken.self).url(forResource: "Tips", withExtension: "storekit"),
                               "Falta Tips.storekit en el paquete de los tests")
        let store = try SKTestSession(contentsOf: url)
        store.resetToDefaultState()
        store.disableDialogs = true
        store.askToBuyEnabled = false
        store.storefront = "ESP"
        store.locale = Locale(identifier: "es_ES")
        store.clearTransactions()
        let ids = Tip.allCases.map(\.productID)
        var served = 0
        for _ in 0..<20 {
            served = (try? await Product.products(for: ids))?.count ?? 0
            if served == ids.count { break }
            try await Task.sleep(for: .milliseconds(150))
        }
        guard served == ids.count else {
            withKnownIssue("La tienda local de StoreKit sirve \(served) de \(ids.count) propinas (tests sin firmar)") {
                Issue.record("Sin productos en la tienda local")
            }
            return nil
        }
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
        // Each invitation is known by its number and by what was tapped, and nobody has to wait any more.
        await jar.buy(.round) { _ in throw CancellationError() }
        #expect(jar.arrivals == [.init(id: 1, tip: .coffee), .init(id: 2, tip: .round)])
        #expect(jar.purchasing == nil)
    }

    @Test func aTapOutsideTheAppStoreExplainsWhy() async {
        let jar = TipJar(defaults: makeDefaults(), uiTesting: true, testStore: "unavailable")
        await jar.load()
        #expect(jar.status == .unavailable)
        #expect(!jar.isOpen)
        await jar.buy(.coffee) { _ in
            Issue.record("Nothing to buy outside the App Store")
            throw CancellationError()
        }
        #expect(jar.explanation == .notInStore)
        #expect(jar.given == 0)
        #expect(jar.arrivals.isEmpty)
        #expect(jar.purchasing == nil)
    }

    @Test func aTapAfterAFailedRequestAsksAgainAndBuys() async {
        let jar = TipJar(defaults: makeDefaults(), uiTesting: true, testStore: "offline")
        await jar.load()
        #expect(jar.status == .offline)
        await jar.buy(.churros) { _ in
            Issue.record("Under -uiTesting a tip never reaches the App Store")
            throw CancellationError()
        }
        #expect(jar.status == .ready)
        #expect(jar.explanation == nil)
        #expect(jar.given == 1)
    }

    @Test func buysFinishesAndThanksOnce() async throws {
        guard let store = try await makeStore() else { return }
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
        guard let store = try await makeStore() else { return }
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
        // Nobody tapped anything this time.
        #expect(jar.arrivals == [.init(id: 1, tip: nil)])
        #expect(jar.notice == nil)
        try await Task.sleep(for: .milliseconds(500))
        #expect(await unfinishedCount() == 0)
    }

    @Test func failedPurchaseExplainsAndCountsNothing() async throws {
        guard let store = try await makeStore() else { return }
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
