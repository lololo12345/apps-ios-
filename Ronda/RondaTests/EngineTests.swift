import Foundation
import SwiftData
import Testing
@testable import Ronda

private func players(_ names: String...) -> [Player] { names.map { Player(name: $0) } }

@Suite("ShuffledDeck")
struct ShuffledDeckTests {
    @Test func drawsEveryCardOncePerCycle() {
        var deck = ShuffledDeck(Array(1...20))
        var generator = SeededGenerator(seed: 7)
        let firstCycle = (0..<20).compactMap { _ in deck.draw(using: &generator) }
        #expect(Set(firstCycle).count == 20)
        #expect(deck.remainingInCycle == 0)
        // Second cycle reshuffles and keeps going.
        #expect(deck.draw(using: &generator) != nil)
        #expect(deck.drawnCount == 21)
    }

    @Test func emptyDeckReturnsNil() {
        var deck = ShuffledDeck<String>([])
        #expect(deck.draw() == nil)
    }

    @Test func seededGeneratorIsDeterministic() {
        var a = SeededGenerator(seed: 42), b = SeededGenerator(seed: 42)
        #expect((0..<5).map { _ in a.next() } == (0..<5).map { _ in b.next() })
    }
}

@Suite("Players and turns")
struct PlayerTests {
    @Test func sanitizesNames() {
        let existing = players("Ana")
        #expect(PlayerRules.sanitize("  Leo   Messi ", existing: existing) == "Leo Messi")
        #expect(PlayerRules.sanitize("   ", existing: existing) == nil)
        #expect(PlayerRules.sanitize("ÁNA", existing: existing) == nil)
        #expect(PlayerRules.sanitize(String(repeating: "x", count: 40), existing: [])?.count == PlayerRules.maxNameLength)
        // The cut never leaves a space at the end, and braces (used by the cards for names) are dropped.
        #expect(PlayerRules.sanitize("abcdefghijklmno pqrs", existing: []) == "abcdefghijklmno")
        #expect(PlayerRules.sanitize("{Ana}", existing: []) == "Ana")
        #expect(PlayerRules.sanitize("{}", existing: []) == nil)
    }

    @Test func seatOrderWrapsAround() {
        var turn = TurnOrder(count: 4)
        #expect(turn.left(of: 3) == 0)
        #expect(turn.right(of: 0) == 3)
        for _ in 0..<5 { turn.advance() }
        #expect(turn.current == 1)
        #expect(TurnOrder(count: 3, start: 7).current == 1)
        #expect(TurnOrder(count: 0).left(of: 0) == 0)
    }
}

@Suite("SipLedger")
struct LedgerTests {
    @Test func tallyAndStandingsWithTies() {
        let group = players("Ana", "Leo", "Sara", "Dani")
        var ledger = SipLedger()
        ledger.add(3, to: group[1].id)
        ledger.add(3, to: group[2].id)
        ledger.add(1, to: group[0].id)
        ledger.add(0, to: group[3].id)
        ledger.add(-2, to: group[3].id)

        #expect(ledger.total == 7)
        let standings = ledger.standings(for: group)
        #expect(standings.map(\.player.name) == ["Leo", "Sara", "Ana", "Dani"])
        #expect(standings.map(\.position) == [1, 1, 3, 4])
    }

    @Test func multiPlayerAddCountsEachOnce() {
        let group = players("Ana", "Leo")
        var ledger = SipLedger()
        ledger.add(2, to: [group[0].id, group[0].id, group[1].id])
        #expect(ledger.count(for: group[0].id) == 2)
        #expect(ledger.total == 4)
        ledger.reset()
        #expect(ledger.total == 0)
    }

    @Test func totalIgnoresRemovedPlayers() {
        let group = players("Ana", "Leo", "Sara")
        var ledger = SipLedger()
        ledger.add(2, to: group[0].id)
        ledger.add(5, to: group[2].id)
        #expect(ledger.total(for: group) == 7)
        #expect(ledger.total(for: Array(group.prefix(2))) == 2)
    }

    @Test func removeCorrectsWithoutGoingNegative() {
        let id = UUID(), other = UUID()
        var ledger = SipLedger()
        ledger.add(3, to: id)
        ledger.remove(1, from: id)
        #expect(ledger.count(for: id) == 2)
        #expect(ledger.total == 2)
        ledger.remove(10, from: id)
        #expect(ledger.count(for: id) == 0)
        #expect(ledger.total == 0)
        ledger.remove(1, from: other)
        ledger.remove(-4, from: id)
        #expect(ledger.total == 0)
    }

    @Test func ledgerRoundTripsThroughJSON() throws {
        let id = UUID()
        var ledger = SipLedger()
        ledger.add(5, to: id)
        let decoded = try JSONDecoder().decode(SipLedger.self, from: JSONEncoder().encode(ledger))
        #expect(decoded == ledger)
    }
}

@Suite("Card text")
struct CardTextTests {
    @Test func fillsDistinctPlayersPreferringCurrent() {
        let group = players("Ana", "Leo", "Sara")
        var generator = SeededGenerator(seed: 1)
        for _ in 0..<20 {
            let result = CardText.fill("{1}, baila con {2}.", players: group, first: group[2], using: &generator)
            #expect(result.involved.count == 2)
            #expect(result.involved[0] == group[2])
            #expect(result.involved[0] != result.involved[1])
            #expect(result.text.hasPrefix("Sara, baila con "))
            #expect(!result.text.contains("{"))
        }
    }

    @Test func leavesPlainCardsUntouched() {
        var generator = SeededGenerator(seed: 1)
        let result = CardText.fill("Yo nunca he volado.", players: players("Ana"), using: &generator)
        #expect(result.text == "Yo nunca he volado.")
        #expect(result.involved.isEmpty)
    }

    /// On their sheet the rules go one to a line: each of them has to be a whole sentence.
    @Test(arguments: GameKind.allCases)
    func theRulesAreWholeSentences(game: GameKind) {
        for sober in [false, true] {
            let text = Lexicon(soberMode: sober).adapt(game.howToPlay), rules = text.sentences
            #expect(rules.joined(separator: " ") == text)
            for rule in rules {
                #expect(rule.count > 12 && rule.hasSuffix(".") && rule.first?.isUppercase == true, "\(game): «\(rule)»")
            }
        }
    }

    @Test func soberLexiconRewritesDrinking() {
        let sober = Lexicon(soberMode: true)
        #expect(sober.drink(2) == "suma 2 puntos")
        #expect(sober.adapt("Cuenta tu último ligue o bebe 3.") == "Cuenta tu último ligue o suma 3.")
        #expect(!sober.adapt("Brindis general: bebe toda la mesa.").contains("bebe"))
        #expect(sober.adapt("Elige a alguien: os quitáis una prenda, o bebéis 3 cada uno.") == "Elige a alguien: os quitáis una prenda, o sumáis 3 cada uno.")
        #expect(sober.adapt("Todos los demás beben 1 a tu salud.") == "Todos los demás suman 1 a tu salud.")
        #expect(sober.adapt("Reparte 3 sorbos como quieras.") == "Reparte 3 puntos como quieras.")
        #expect(sober.adapt("Reparte 1 sorbo.") == "Reparte 1 punto.")
        #expect(sober.adapt("Reparte 3 entre quien quieras.") == "Reparte puntos: 3 entre quien quieras.")
        #expect(sober.adapt("Bebe 3 sorbos y elige a alguien que beba contigo.") == "Suma 3 puntos y elige a alguien que sume contigo.")
        #expect(sober.adapt("Te libras: elige a quien beba por ti.") == "Te libras: elige a quien sume por ti.")
        // In alcohol-free mode no card ever tells anyone to drink a number of sips.
        let drinkOrders = ["bebe ", "Bebe ", "bebes ", "Bebes ", "bebéis ", "bebed ", "beben ", "beban ", "o beber ", "beba "]
        for card in CardBank.allCards {
            let text = sober.adapt(card)
            for order in drinkOrders {
                if let range = text.range(of: order) {
                    let next = text[range.upperBound...].first
                    #expect(next.map { !$0.isNumber } ?? true, "\(text)")
                }
            }
        }
        // Rules and home tiles never tell anyone to drink in alcohol-free mode either.
        #expect(sober.adapt("La minoría bebe") == "La minoría suma")
        for game in GameKind.allCases {
            for text in [sober.adapt(game.tagline), sober.adapt(game.howToPlay)] {
                #expect(!text.contains("bebe") && !text.contains("beben") && !text.contains("bebéis"), "\(text)")
            }
        }
        // Ajustes → Castigos: what the card says is what is played, and shots are never multiplied.
        let strong = Lexicon(soberMode: false, level: .strong)
        let soft = Lexicon(soberMode: false, level: .soft)
        #expect(strong.adapt("Bebe 1 sorbo y reparte 3.") == "Bebe 2 sorbos y reparte 6.")
        #expect(soft.adapt("Bebe 2 sorbos o cuenta un secreto.") == "Bebe 1 sorbo o cuenta un secreto.")
        #expect(strong.adapt("Tómate 1 chupito en 60 segundos.") == "Tómate 1 chupito en 60 segundos.")
        #expect(strong.sips(3) == "6 sorbos" && soft.sips(1) == "1 sorbo" && soft.amount(3) == 2)
        #expect(Lexicon(soberMode: true, level: .strong).adapt("o bebe 2.") == "o suma 4.")
        let normal = Lexicon(soberMode: false)
        #expect(normal.sips(1) == "1 sorbo")
        #expect(normal.adapt("bebe 2") == "bebe 2")
        // En la frente's rule: the written 2 is scaled once, never twice.
        #expect(strong.adapt("60 segundos. Con 6 aciertos repartes 3; con menos de 3, bebes 2.")
                == "60 segundos. Con 6 aciertos repartes 6; con menos de 3, bebes 4.")
        #expect(Lexicon(soberMode: true, level: .soft).adapt("60 segundos. Con 6 aciertos repartes 3 puntos; con menos de 3, sumas 2.")
                == "60 segundos. Con 6 aciertos repartes 2 puntos; con menos de 3, sumas 1.")
        // Ajustes → Castigos explains itself in points when there is no alcohol.
        #expect(Lexicon(soberMode: true).adapt(PenaltyLevel.normal.detail) == "Los puntos de siempre.")
        // Amounts go in digits: «bebe tres sorbos» would stay three whatever Castigos says.
        let spelled = "\\b(dos|tres|cuatro|cinco|seis|siete|ocho|nueve|diez) (sorbos|tragos|puntos)\\b"
        let roulette = (CardBank.rouletteNormal + CardBank.rouletteHot).flatMap { [$0.title, $0.detail] }
        for text in CardBank.allCards + roulette {
            #expect(text.range(of: spelled, options: [.regularExpression, .caseInsensitive]) == nil, "\(text)")
        }
    }

    /// App Store review: no card speaks of someone «menor», which next to the Hot content could be read as a minor.
    /// Age gaps are always «más joven», between adults.
    @Test func noCardMentionsMinors() {
        let roulette = (CardBank.rouletteNormal + CardBank.rouletteHot).flatMap { [$0.title, $0.detail] }
        for text in CardBank.allCards + roulette {
            #expect(text.range(of: "\\bmenor(es)?\\b", options: [.regularExpression, .caseInsensitive]) == nil, "\(text)")
        }
    }

    /// Nor is there anything in Hot that belongs to children, however innocent the card is: no school, no cartoons, no clowns.
    @Test func hotHasNothingChildish() {
        let childish = "\\b(niñ[oa]s?|colegi\\w*|instituto|guardería|parvulari\\w*|dibujos animados|payasos?|adolescen\\w*|juguetería|quinceañer\\w*)\\b"
        let hot = [CardBank.neverHot, CardBank.mostLikelyHot, CardBank.truthHot, CardBank.daresHot, CardBank.bombHot, CardBank.wouldRatherHot,
                   CardBank.paranoiaHot, CardBank.charadesHot, CardBank.impostorHot, CardBank.foreheadHot, CardBank.spectrumHot, CardBank.juryHot,
                   CardBank.fingerHot, CardBank.confessionsHot].flatMap { $0 }
        #expect(hot.count > 13_000)
        for text in hot + CardBank.rouletteHot.flatMap({ [$0.title, $0.detail] }) {
            #expect(text.range(of: childish, options: [.regularExpression, .caseInsensitive]) == nil, "\(text)")
        }
    }

    /// «…(o bebe 5).»: that is the price on the badge, on the button and in the scoreboard, and the card is left with the dare.
    @Test func aDareCostsWhatItSays() {
        #expect(PricedCard("{1}, dale un beso de tornillo a {2} (o bebe 5).") == PricedCard(text: "{1}, dale un beso de tornillo a {2}.", price: 5))
        #expect(PricedCard("{1}, quítate una prenda sin usar las manos, o bebe 4.") == PricedCard(text: "{1}, quítate una prenda sin usar las manos.", price: 4))
        #expect(PricedCard("{1}, dale a {2} un pico, o bebe 3 sorbos.") == PricedCard(text: "{1}, dale a {2} un pico.", price: 3))
        // As the group writes its own: with no full stop, in a question, with two digits, in alcohol-free mode.
        #expect(PricedCard("Haz diez flexiones o bebe 2") == PricedCard(text: "Haz diez flexiones", price: 2))
        #expect(PricedCard("¿A quién escribirías ahora? (o bebe 3).") == PricedCard(text: "¿A quién escribirías ahora?", price: 3))
        #expect(PricedCard("¡Baila! o suma 12 puntos") == PricedCard(text: "¡Baila!", price: 12))
        // What happens in the middle of the dare is part of it, and so is a price that is not in sips.
        for card in ["{1}, haz reír a {2}; si no se ríe, bebes 2.", "{1}, pon la mejilla: {2} elige entre darte un beso o beber 2.", "Haz el pino o bebe 2 chupitos.",
                     "{1}, susúrrale algo bonito a {2}.", "o bebe 3"] {
            #expect(PricedCard(card) == PricedCard(text: card, price: nil), "\(card)")
        }
    }

    /// Every dare says it in a way that is understood, and what is left of it is a whole sentence.
    @Test func noDareIsLeftWithItsPriceInside() {
        let dares = CardBank.daresHot.map(PricedCard.init)
        #expect(dares.count { $0.price != nil } >= 40)
        for dare in dares {
            #expect(dare.price.map { (1...6).contains($0) } ?? true, "\(dare)")
            #expect(dare.text.range(of: #"\bo beb(e|ed|éis)\b"#, options: .regularExpression) == nil, "\(dare.text)")
            #expect(!dare.text.contains(" .") && !dare.text.contains("..") && !dare.text.hasSuffix(","), "\(dare.text)")
            #expect(dare.text.last.map { ".!?»".contains($0) } == true, "\(dare.text)")
        }
    }

    @Test func aNumberStaysWithTheWordBeforeIt() {
        #expect("Tú eliges la peor y esa persona bebe 1.".tied == "Tú eliges la peor y esa persona bebe\u{A0}1.")
        #expect("Bebe 2 sorbos y reparte 10.".tied == "Bebe\u{A0}2 sorbos y reparte\u{A0}10.")
        #expect("3 segundos".tied == "3 segundos")
        #expect("Sin números".tied == "Sin números")
    }

    @Test func namesAreListedInSpanish() {
        #expect(["Ana", "Leo", "Sara"].spanishList == "Ana, Leo y Sara")
        #expect(["Ana", "Leo"].spanishList == "Ana y Leo")
        #expect(["Ana"].spanishList == "Ana")
    }

    @Test func gameBarTitlesFitBetweenTheButtons() {
        for game in GameKind.allCases {
            #expect(game.barTitle.count <= 15, "\(game.barTitle)")
        }
    }
}

@Suite("Mayor o menor")
struct HigherLowerTests {
    @Test func spanishDeckHas40UniqueCards() {
        let deck = SpanishCard.fullDeck
        #expect(deck.count == 40)
        #expect(Set(deck).count == 40)
        #expect(!deck.contains { [8, 9].contains($0.rank) })
    }

    @Test func outcomesFollowTheRules() {
        var generator = SeededGenerator(seed: 99)
        var game = HigherLowerGame(using: &generator)
        var hits = 0, losses = 0
        for _ in 0..<200 {
            let before = game.current
            let potBefore = game.pot
            let result = game.guess(.higher, using: &generator)
            #expect(game.current == result.card)
            switch result.outcome {
            case .hit(let pot):
                #expect(result.card.rank > before.rank)
                #expect(pot == potBefore + 1)
                hits += 1
            case .miss(let drinks):
                #expect(result.card.rank < before.rank)
                #expect(drinks == max(1, potBefore))
                #expect(game.pot == 0)
                losses += 1
            case .tie(let drinks):
                #expect(result.card.rank == before.rank)
                #expect(drinks == max(1, potBefore))
                losses += 1
            }
        }
        #expect(hits > 0 && losses > 0)
    }

    @Test func standRequiresStreakAndKeepsPot() {
        var generator = SeededGenerator(seed: 3)
        var game = HigherLowerGame(using: &generator)
        #expect(!game.canStand)
        var guard_ = 0
        while game.streak < HigherLowerGame.hitsNeededToStand && guard_ < 500 {
            let guess: HigherLowerGame.Guess = game.current.rank <= 6 ? .higher : .lower
            _ = game.guess(guess, using: &generator)
            guard_ += 1
        }
        #expect(game.canStand)
        let pot = game.pot
        game.stand()
        #expect(game.pot == pot)
        #expect(!game.canStand)
    }
}

@Suite("El Círculo")
struct CircleTests {
    @Test func fourthKingEndsTheRound() {
        var generator = SeededGenerator(seed: 5)
        var game = CircleGame(hot: false, using: &generator)
        var kings = 0
        var finalSeen = false
        while let result = game.draw() {
            if result.card.rank == 12 { kings += 1 }
            if result.isFinalKing {
                finalSeen = true
                #expect(result.rule.drawerSips == 5)
            }
        }
        #expect(kings == 4)
        #expect(finalSeen)
        #expect(game.isFinished)
        #expect(game.draw() == nil)
    }

    @Test func kingTextCountsDown() {
        #expect(CircleGame.rule(for: 12, hot: false, kingsDrawn: 1).detail.contains("Quedan 3 reyes"))
        #expect(CircleGame.rule(for: 12, hot: false, kingsDrawn: 3).detail.contains("Solo queda 1 Rey"))
        #expect(CircleGame.rule(for: 12, hot: true, kingsDrawn: 4).drawerSips == 5)
        #expect(CircleGame.rule(for: 12, hot: false, kingsDrawn: 2).title == "Rey nº 2")
    }

    @Test func everyRankHasARuleInBothModes() {
        for rank in SpanishCard.ranks where rank != 12 {
            #expect(CircleGame.normalRules[rank] != nil)
            #expect(CircleGame.hotRules[rank] != nil)
        }
    }
}

@Suite("Bomba, duelos y ruleta")
struct PartyMechanicsTests {
    @Test func fuseStaysInRangeAndAccelerates() {
        var generator = SeededGenerator(seed: 11)
        for _ in 0..<50 {
            let fuse = BombFuse(using: &generator)
            #expect(BombFuse.durationRange.contains(fuse.duration))
            #expect(fuse.tickInterval(elapsed: 0) > fuse.tickInterval(elapsed: fuse.duration * 0.9))
            #expect(fuse.tickInterval(elapsed: fuse.duration * 2) >= 0.15)
            #expect(fuse.hasExploded(elapsed: fuse.duration))
            #expect(!fuse.hasExploded(elapsed: fuse.duration - 0.01))
        }
    }

    @Test func duelResolution() {
        #expect(Duel.resolveReflex(tap: .top, beforeGo: true) == .winner(.bottom))
        #expect(Duel.resolveReflex(tap: .top, beforeGo: false) == .winner(.top))
        #expect(Duel.resolveTaps(top: 30, bottom: 28) == .winner(.top))
        #expect(Duel.resolveTaps(top: 10, bottom: 10) == .tie)
        let match = Duel.ColorRound(word: 1, ink: 1)
        let mismatch = Duel.ColorRound(word: 1, ink: 2)
        #expect(Duel.resolveColorTap(side: .bottom, round: match) == .winner(.bottom))
        #expect(Duel.resolveColorTap(side: .bottom, round: mismatch) == .winner(.top))
    }

    @Test func colorRoundsAlwaysContainAnEarlyMatch() {
        for seed in UInt64(0)..<200 {
            var generator = SeededGenerator(seed: seed)
            let rounds = Duel.colorRounds(using: &generator)
            #expect(rounds.count == 12)
            #expect(rounds.prefix(7).contains { $0.matches })
            #expect(rounds.allSatisfy { (0..<4).contains($0.word) && (0..<4).contains($0.ink) })
        }
    }

    @Test func rouletteLandsOnPickedSegment() {
        let wheel = Roulette(segments: CardBank.rouletteNormal)
        var generator = SeededGenerator(seed: 2)
        var rotation = 0.0
        var seen = Set<Int>()
        for _ in 0..<300 {
            let index = wheel.pick(using: &generator)
            let jitter = Double.random(in: -1...1, using: &generator)
            rotation = wheel.rotation(landingOn: index, from: rotation, jitter: jitter)
            #expect(wheel.segment(atRotation: rotation) == index)
            seen.insert(index)
        }
        #expect(seen.count == wheel.segments.count)
    }

    @Test func thePointerFlicksExactlyWhenASliceGoesPast() {
        let wheel = Roulette(segments: CardBank.rouletteNormal)
        let slice = 360.0 / Double(wheel.segments.count)
        var generator = SeededGenerator(seed: 4)
        var rotation = 0.0
        for _ in 0..<50 {
            let start = rotation
            rotation = wheel.rotation(landingOn: wheel.pick(using: &generator), from: start,
                                      jitter: Double.random(in: -1...1, using: &generator))
            let crossings = wheel.crossings(from: start, to: rotation)
            // One for every line that goes past, in order, all of them while the wheel is still turning.
            #expect(crossings.count == Int((rotation / slice).rounded(.down)) - Int((start / slice).rounded(.down)))
            #expect(crossings.allSatisfy { $0 > 0 && $0 < 1 })
            #expect(zip(crossings, crossings.dropFirst()).allSatisfy { $0 < $1 })
            // At each of those moments of the spin the wheel is on a line between two slices.
            let lines = crossings.map { (start + (rotation - start) * (1 - pow(1 - $0, 3))) / slice }
            #expect(lines.allSatisfy { abs($0 - $0.rounded()) < 0.0001 })
        }
        #expect(wheel.crossings(from: 90, to: 90).isEmpty)
    }

    @Test func thePointerIsHeldAsideWhileTheWheelFliesAndEndsPointingStraightDown() {
        let wheel = Roulette(segments: CardBank.rouletteHot)
        let seconds = 3.2
        let crossings = wheel.crossings(from: 0, to: wheel.rotation(landingOn: 3, from: 0)).map { $0 * seconds }
        let swing = PointerSwing(moments: crossings)
        let frames = stride(from: 0, through: swing.end + 0.1, by: 1.0 / 120).map { (time: $0, angle: swing.angle(at: $0)) }
        #expect(PointerSwing(moments: []).angle(at: 1) == 0 && PointerSwing(moments: []).end == 0)
        // Never further than a slice can push it, and it barely lets go while they come one on top of another.
        #expect(frames.allSatisfy { abs($0.angle) <= PointerSwing.push + 0.001 })
        #expect(frames.filter { $0.time > 0.1 && $0.time < 0.6 }.allSatisfy { $0.angle > 10 })
        // Whole swings at the end: aside, past the middle, and still when it is over (nobody sees it stop).
        let last = crossings.last ?? 0
        #expect(swing.angle(at: last + PointerSwing.rise) > 13.9)
        #expect(frames.contains { $0.time > last && $0.angle < -3 })
        #expect(abs(swing.angle(at: swing.end - 0.001)) < 0.05 && swing.angle(at: swing.end + 1) == 0)
        // No jumps: a push is quick, everything else moves little by little.
        for (now, next) in zip(frames, frames.dropFirst()) where !crossings.contains(where: { $0 > now.time - PointerSwing.rise && $0 <= next.time }) {
            #expect(abs(next.angle - now.angle) < 3.2)
        }
    }

    @Test func theTicksInTheHandAreNeverCloserThanTheMotorCanGive() {
        let wheel = Roulette(segments: CardBank.rouletteNormal)
        let crossings = wheel.crossings(from: 0, to: wheel.rotation(landingOn: 0, from: 0)).map { $0 * 3.2 }
        let felt = Roulette.felt(crossings, apart: 0.045)
        #expect(felt.first == crossings.first && felt.last == crossings.last && felt.count < crossings.count)
        #expect(zip(felt, felt.dropFirst()).allSatisfy { $1 - $0 >= 0.045 })
        // Once the wheel is slow enough, every slice is felt.
        let slow = zip(crossings, crossings.dropFirst()).filter { $1 - $0 >= 0.09 }.map(\.1)
        #expect(slow.count > 3 && slow.allSatisfy { felt.contains($0) })
        #expect(Roulette.felt([], apart: 0.045).isEmpty)
    }

    @Test func rouletteRespectsWeights() {
        let wheel = Roulette(segments: [
            .init(title: "A", detail: "", spinnerSips: 0, everyoneSips: 0, weight: 9),
            .init(title: "B", detail: "", spinnerSips: 0, everyoneSips: 0, weight: 1),
        ])
        var generator = SeededGenerator(seed: 8)
        let picks = (0..<2000).map { _ in wheel.pick(using: &generator) }
        let share = Double(picks.filter { $0 == 0 }.count) / 2000
        #expect(share > 0.85 && share < 0.95)
    }
}

@Suite("Contenido")
struct ContentTests {
    /// In Mezcla both decks are on the same table.
    @Test func noQuestionIsBothInNormalAndInHot() {
        for game in GameKind.allCases where game.mixes && game != .dares {
            let normal = Set(PromptDecks.prompts(for: game, mode: .normal, intensity: .party, audience: .adults))
            let both = normal.intersection(PromptDecks.prompts(for: game, mode: .hot, intensity: .party, audience: .adults))
            #expect(both.isEmpty, "\(game): \(both)")
        }
    }

    @Test func everyGameHasEnoughCardsInEveryMode() {
        for mode in PartyMode.allCases {
            for game in GameKind.games(for: mode) where game.supportsCustomCards || game == .bomb {
                for intensity in Intensity.allCases {
                    let prompts = PromptDecks.prompts(for: game, mode: mode, intensity: intensity, audience: .adults)
                    #expect(prompts.count >= 20, "\(game) \(mode) \(intensity)")
                    #expect(Set(prompts).count == prompts.count, "Duplicate card in \(game) \(mode)")
                }
            }
        }
    }

    @Test func everyListIsBigAndNothingRepeatsAnywhere() {
        let lists = [CardBank.neverSoft, CardBank.neverParty, CardBank.neverHot, CardBank.mostLikelySoft, CardBank.mostLikelyParty,
                     CardBank.mostLikelyHot, CardBank.truthSoft, CardBank.truthParty, CardBank.truthHot, CardBank.daresHot]
        for list in lists { #expect(list.count >= 85) }
        #expect(CardBank.neverHot.count >= 260 && CardBank.daresHot.count >= 210 && CardBank.truthHot.count >= 210 && CardBank.mostLikelyHot.count >= 200)
        #expect(CardBank.bombNormal.count >= 100 && CardBank.bombHot.count >= 55)
        let newDecks = [CardBank.wouldRatherNormal, CardBank.wouldRatherHot, CardBank.paranoiaNormal, CardBank.paranoiaHot,
                        CardBank.charadesNormal, CardBank.charadesHot]
        for deck in newDecks { #expect(deck.count >= 45) }
        #expect(CardBank.neverHot.count >= 340 && CardBank.daresHot.count >= 250 && CardBank.truthHot.count >= 250)
        let all = lists.flatMap { $0 } + CardBank.bombNormal + CardBank.bombHot + newDecks.flatMap { $0 }
        #expect(Set(all).count == all.count)
    }

    /// The cards left out for some groups are listed one by one: changed in their deck and not there, they would come back.
    @Test func theCardsNotForEverybodyAreWrittenAsInTheirDecks() {
        let decks = Set(CardBank.allCards)
        for card in CardBank.adultsOnly + CardBank.needsDrinks { #expect(decks.contains(card), "\(card)") }
        #expect(Set(CardBank.adultsOnly + CardBank.needsDrinks).count == CardBank.adultsOnly.count + CardBank.needsDrinks.count)
    }

    /// Somebody has said «soy menor»: nothing about drinking, sex or flings comes out in any game, whatever was chosen before, and there
    /// is still a lot to play with.
    @Test func minorsNeverGetACardForAdults() {
        let sober = Lexicon(soberMode: true)
        let words = #"\b(beb(e|er|es|ido|iste)|\w*borrach\w*|resacas?|cervezas?|chupitos?|cubatas?|alcohol|vinos?|cava|cañas?|copas?|"#
            + #"cóctel(es)?|mojitos?|sangría|tinto|petaca|botellón|after|topless|strip|desnud\w*|sexy|sexo|sexual\w*|er[óo]tic\w*|"#
            + #"preservativos?|líe|liar|liarse|liado|enrollad\w*|ligues?|rollo|body|orgasm\w*|porros?|drogas?|fumad\w*|sin carné)\b"#
        let innocent: Set = ["Bebidas sin alcohol", "Beber solo agua caliente|Beber solo refrescos sin gas", "Beber un café muy caliente"]
        for game in GameKind.games(for: .normal) where ![.higherLower, .circle, .duels, .roulette].contains(game) {
            let cards = PromptDecks.prompts(for: game, mode: .normal, intensity: .party, audience: .minors)
            #expect(cards.count >= 150, "\(game)")
            #expect(PromptDecks.prompts(for: game, mode: .hot, intensity: .party, audience: .minors) == cards)
            for card in cards where !innocent.contains(card) {
                let text = sober.adapt(card)
                #expect(text.range(of: words, options: [.regularExpression, .caseInsensitive]) == nil, "\(text)")
            }
        }
        #expect(PromptDecks.prompts(for: .dares, mode: .hot, intensity: .party, audience: .minors).isEmpty)
    }

    /// Without alcohol nobody is sent to drink from a glass, nor off anybody: «suma un chupito del ombligo» makes no sense. (Somebody
    /// giving you something to drink does.)
    @Test func withoutAlcoholTheTasksStillMakeSense() {
        let sober = Lexicon(soberMode: true)
        let words = #"\b(chupitos?|body shots?|tragos?|puntos? de(l| la| su| tu)|bebe|bebed|bebéis|beba|beban|compañero de bebida|que te toque beber)\b"#
        for (game, mode) in [(GameKind.finger, PartyMode.normal), (.finger, .hot), (.dares, .hot)] {
            let cards = PromptDecks.prompts(for: game, mode: mode, intensity: .party, audience: .sober)
            #expect(cards.count >= 150 && cards.count < PromptDecks.prompts(for: game, mode: mode, intensity: .party, audience: .adults).count)
            for card in cards {
                let text = sober.adapt(card)
                #expect(text.range(of: words, options: [.regularExpression, .caseInsensitive]) == nil, "\(text)")
            }
        }
    }

    @Test func hotSectionHasItsOwnGamesAndDaresUseTwoPlayers() {
        #expect(GameKind.games(for: .hot).contains(.dares))
        #expect(!GameKind.games(for: .normal).contains(.dares))
        #expect(!GameKind.games(for: .hot).contains(.duels))
        #expect(CardBank.daresHot.allSatisfy { CardText.requiredPlayers($0) >= 1 })
    }

    @Test func neverHaveCardsStartConsistently() {
        for card in CardBank.neverSoft + CardBank.neverParty + CardBank.neverHot {
            #expect(card.hasPrefix("Yo nunca"), "\(card)")
            // It goes on with something of mine: «Yo nunca me han echado de un bar» starts with one subject and ends with another.
            let words = card.split(separator: " ").dropFirst(2)
            #expect(words.first == "he" || words.dropFirst().first == "he" && ["me", "le", "les", "lo"].contains(words.first), "\(card)")
        }
        for card in CardBank.mostLikelySoft + CardBank.mostLikelyParty + CardBank.mostLikelyHot {
            #expect(card.hasPrefix("¿Quién es más probable") && card.hasSuffix("?"), "\(card)")
        }
    }

    @Test func newGamesHaveWellFormedCards() {
        for card in CardBank.wouldRatherNormal + CardBank.wouldRatherHot {
            #expect(Dilemma(card) != nil, "\(card)")
        }
        // Nor does either half of a dilemma come out again with another one.
        for deck in [CardBank.wouldRatherNormal, CardBank.wouldRatherHot] {
            let halves = Dictionary(grouping: deck.flatMap { $0.split(separator: "|") }, by: \.self)
            let repeated = halves.filter { $0.value.count > 1 }.keys.map(String.init)
            #expect(repeated.isEmpty, "\(repeated)")
        }
        for card in CardBank.paranoiaNormal + CardBank.paranoiaHot {
            #expect(card.hasPrefix("¿") && card.hasSuffix("?") && card.contains("de la mesa"), "\(card)")
        }
        for word in CardBank.charadesNormal + CardBank.charadesHot {
            #expect(word.split(separator: " ").count <= 9 && !word.hasSuffix("."), "\(word)")
        }
        for mode in PartyMode.allCases {
            for game in [GameKind.wouldRather, .paranoia, .charades] {
                #expect(GameKind.games(for: mode).contains(game))
                #expect(PromptDecks.prompts(for: game, mode: mode, intensity: .party, audience: .adults).count >= 45)
            }
        }
    }

    @Test func impostorThermometerAndForeheadCardsAreWellFormed() {
        for card in CardBank.impostorNormal + CardBank.impostorHot {
            #expect(ImpostorRound.parse(card) != nil, "\(card)")
        }
        for card in CardBank.spectrumNormal + CardBank.spectrumHot {
            #expect(Spectrum(card) != nil, "\(card)")
        }
        for word in CardBank.foreheadNormal + CardBank.foreheadHot {
            #expect(!word.contains("|") && word.split(separator: " ").count <= 7, "\(word)")
        }
        #expect(CardBank.impostorNormal.count >= 1265 && CardBank.impostorHot.count >= 845)
        #expect(CardBank.foreheadNormal.count >= 885 && CardBank.foreheadHot.count >= 670)
        #expect(CardBank.spectrumNormal.count >= 455 && CardBank.spectrumHot.count >= 455)
        // The secret word is never repeated inside a deck, whatever its category: «Los payasos» and «Payaso» are the same one.
        let articles: Set<String> = ["el", "la", "los", "las", "un", "una", "unos", "unas"]
        for deck in [CardBank.impostorNormal, CardBank.impostorHot] {
            var seen: [String: String] = [:]
            for card in deck {
                var words = (ImpostorRound.parse(card)?.word.lowercased() ?? "").split(separator: " ").map(String.init)
                if words.count > 1, articles.contains(words[0]) { words.removeFirst() }
                let word = words.map { $0.count > 4 && $0.hasSuffix("s") ? String($0.dropLast()) : $0 }.joined(separator: " ")
                let before = seen.updateValue(card, forKey: word)
                #expect(before == nil, "\(card) · \(before ?? "")")
            }
        }
        for mode in PartyMode.allCases {
            for game in [GameKind.impostor, .forehead, .thermometer] {
                #expect(GameKind.games(for: mode).contains(game))
                #expect(!PromptDecks.prompts(for: game, mode: mode, intensity: .soft, audience: .adults).isEmpty)
            }
        }
    }

    @Test func impostorRules() {
        var generator = SeededGenerator(seed: 3)
        for players in 3...10 {
            for _ in 0..<50 {
                let round = ImpostorRound(card: "Lugares|Playa", playerCount: players, using: &generator)
                #expect(round != nil)
                if let round {
                    #expect((0..<players).contains(round.impostor) && (0..<players).contains(round.starter))
                    #expect(round.starter != round.impostor)
                    #expect(round.category == "Lugares" && round.word == "Playa")
                }
            }
        }
        #expect(ImpostorRound(card: "Lugares|Playa", playerCount: 2, using: &generator) == nil)
        #expect(ImpostorRound.parse("Playa") == nil && ImpostorRound.parse("A|A") == nil)
        #expect(ImpostorRound.outcome(accusedImpostor: false, impostorGuessedWord: true) == .escaped)
        #expect(ImpostorRound.outcome(accusedImpostor: true, impostorGuessedWord: false) == .caught)
        #expect(ImpostorRound.outcome(accusedImpostor: true, impostorGuessedWord: true) == .caughtButGuessed)
    }

    @Test func foreheadTiltsCountOnceUntilThePhoneIsUprightAgain() {
        var detector = Forehead.TiltDetector()
        #expect(detector.feed(z: 0.1) == nil)
        #expect(detector.feed(z: 0.9) == .correct)
        #expect(detector.feed(z: 0.95) == nil)
        #expect(detector.feed(z: -0.9) == nil) // not upright in between: ignored
        #expect(detector.feed(z: 0.2) == nil)
        #expect(detector.feed(z: -0.8) == .pass)
        #expect(Forehead.verdict(correct: 7) == .star(give: 3))
        #expect(Forehead.verdict(correct: 4) == .fine)
        #expect(Forehead.verdict(correct: 1) == .flop(drink: 2))
        // The marks follow Ajustes → Rondas: a short round asks for fewer words, a long one for more.
        for (seconds, star, safe) in [(60, 6, 3), (30, 3, 2), (90, 9, 5)] {
            let marks = Forehead.marks(seconds: seconds)
            #expect(marks.star == star && marks.safe == safe)
        }
        #expect(Forehead.verdict(correct: 3, seconds: 30) == .star(give: 3))
        #expect(Forehead.verdict(correct: 6, seconds: 90) == .fine)
        #expect(Forehead.verdict(correct: 4, seconds: 90) == .flop(drink: 2))
        // The rules sheet swaps these two phrases for the marks of the group's rounds.
        #expect(GameKind.forehead.howToPlay.contains("con 6 aciertos") && GameKind.forehead.howToPlay.contains("con menos de 3,"))
        #expect(Forehead.remaining(elapsed: 0) == 60 && Forehead.remaining(elapsed: 61) == 0)
    }

    @Test func thermometerScoresAndDial() {
        #expect(Thermometer.score(target: 50, guess: 53) == .bullseye)
        #expect(Thermometer.score(target: 50, guess: 41) == .close)
        #expect(Thermometer.score(target: 50, guess: 66) == .near)
        #expect(Thermometer.score(target: 50, guess: 90) == .far)
        #expect(Thermometer.reward(for: .bullseye) > Thermometer.reward(for: .close))
        #expect(Thermometer.value(dx: -100, dy: 0) == 0)
        #expect(Thermometer.value(dx: 0, dy: -100) == 50)
        #expect(Thermometer.value(dx: 100, dy: 0) == 100)
        #expect(Thermometer.value(dx: 100, dy: 30) == 100) // below the dial: snaps to the end
        #expect(Thermometer.value(dx: -100, dy: 30) == 0)
        var generator = SeededGenerator(seed: 9)
        for _ in 0..<200 { #expect(Thermometer.targetRange.contains(Thermometer.target(using: &generator))) }
        #expect(Spectrum("Frío|Caliente") == Spectrum(" Frío | Caliente "))
    }

    @Test func juryFingerAndConfessionCards() {
        for card in CardBank.juryNormal + CardBank.juryHot {
            #expect(card.hasPrefix("¿Quién") && card.hasSuffix("?"), "\(card)")
        }
        for card in CardBank.fingerNormal + CardBank.fingerHot + CardBank.confessionsNormal + CardBank.confessionsHot {
            #expect(card.hasSuffix(".") && !card.contains("|"), "\(card)")
        }
        #expect(CardBank.juryNormal.count >= 700 && CardBank.juryHot.count >= 840)
        #expect(CardBank.fingerNormal.count >= 565 && CardBank.fingerHot.count >= 640)
        #expect(CardBank.confessionsNormal.count >= 615 && CardBank.confessionsHot.count >= 740)
        for mode in PartyMode.allCases {
            for game in [GameKind.jury, .finger, .confessions] {
                #expect(GameKind.games(for: mode).contains(game))
                #expect(!PromptDecks.prompts(for: game, mode: mode, intensity: .soft, audience: .adults).isEmpty)
            }
        }
    }

    @Test func juryCountsVotesAndTies() {
        let (a, b, c) = (UUID(), UUID(), UUID())
        var tally = JuryTally()
        #expect(tally.verdict.isEmpty)
        tally.vote(for: a)
        tally.vote(for: b)
        tally.vote(for: a)
        #expect(tally.verdict == [a] && tally.count(for: a) == 2 && tally.count(for: c) == 0 && tally.ballots == 3)
        #expect(tally.ranking(of: [c, b, a]) == [a, b, c])
        tally.vote(for: b)
        #expect(tally.verdict == [a, b])
        #expect(tally.ranking(of: [c, b, a]) == [b, a, c]) // ties keep table order
    }

    @Test func fingerPicksAndTeams() {
        var generator = SeededGenerator(seed: 4)
        #expect(!FingerPick.ready(fingers: 1, stillFor: 10))
        #expect(!FingerPick.ready(fingers: 3, stillFor: 1))
        #expect(FingerPick.ready(fingers: 3, stillFor: FingerPick.settle))
        for count in 2...5 {
            let fingers = Array(1...count)
            let pick = FingerPick.chooseOne(fingers, using: &generator)
            #expect(pick.map { fingers.contains($0) } == true)
            let teams = FingerPick.teams(fingers, using: &generator)
            #expect(abs(teams.first.count - teams.second.count) <= 1)
            #expect(Set(teams.first + teams.second) == Set(fingers) && Set(teams.first).isDisjoint(with: teams.second))
        }
        #expect(FingerPick.chooseOne([Int](), using: &generator) == nil)
    }

    /// The result of El Dedo never hides who has been chosen, wherever their finger is.
    @Test func theResultOfElDedoHidesNobody() {
        func hides(_ middle: Double, _ result: Double, _ marks: [FingerPick.Mark]) -> Bool {
            marks.contains { abs($0.y - middle) < $0.radius + result / 2 }
        }
        // From a small iPhone to a big one, and a finger from one end of the board to the other.
        for height in stride(from: 380.0, through: 640, by: 20) {
            for y in stride(from: 0.0, through: height, by: 5) {
                let marks = [FingerPick.Mark(y: y, radius: 66)]
                let middle = FingerPick.clearSpot(on: height, for: 110, marks: marks)
                #expect(!hides(middle, 110, marks), "\(height) \(y)")
                #expect(middle >= 12 + 55 && middle <= height - 12 - 55)
            }
        }
        // At the bottom while nobody is there, as ever; at the top when somebody is.
        #expect(FingerPick.clearSpot(on: 440, for: 110, marks: [.init(y: 100, radius: 66)]) == 440 - 12 - 55)
        #expect(FingerPick.clearSpot(on: 440, for: 110, marks: [.init(y: 400, radius: 66)]) == 12 + 55)
        // Two teams sitting at both ends of the phone: between them.
        let ends = [40.0, 60, 390, 410].map { FingerPick.Mark(y: $0, radius: 42) }
        let between = FingerPick.clearSpot(on: 440, for: 88, marks: ends)
        #expect(!hides(between, 88, ends) && between > 100 && between < 340)
        // Nobody on the board, or a board with no room at all: it does not go off it.
        #expect(FingerPick.clearSpot(on: 440, for: 110, marks: []) == 440 - 12 - 55)
        #expect(FingerPick.clearSpot(on: 60, for: 110, marks: [.init(y: 30, radius: 66)]) == 30)
    }

    @Test func confessionsCleanAndJudge() {
        #expect(Confession.clean("   ") == nil)
        #expect(Confession.clean("  hola   que \n tal ") == "hola que tal")
        #expect(Confession.clean(String(repeating: "a", count: 300))?.count == Confession.maxLength)
        let (author, other) = (UUID(), UUID())
        #expect(Confession.verdict(guess: author, author: author) == .caught)
        #expect(Confession.verdict(guess: other, author: author) == .hidden)
        var generator = SeededGenerator(seed: 2)
        let list = (0..<6).map { Confession(author: UUID(), text: "\($0)") }
        let mixed = Confession.shuffled(list, using: &generator)
        #expect(Set(mixed.map(\.id)) == Set(list.map(\.id)))
    }

    @Test func nightGameRules() {
        #expect(Dilemma("A|B") == Dilemma("A | B"))
        #expect(Dilemma("A|A") == nil && Dilemma("A") == nil && Dilemma("A|B|C") == nil && Dilemma("|B") == nil)
        #expect(Dilemma.minority(first: 2, second: 5) == .first)
        #expect(Dilemma.minority(first: 4, second: 1) == .second)
        #expect(Dilemma.minority(first: 3, second: 3) == nil)
        #expect(Dilemma.minority(first: 0, second: 6) == nil)
        #expect(Charades.remaining(elapsed: 0) == 60 && Charades.remaining(elapsed: 59.2) == 1 && Charades.remaining(elapsed: 70) == 0)
        #expect(!Charades.isHurry(elapsed: 49) && Charades.isHurry(elapsed: 50.5))
        #expect(Charades.progress(elapsed: 30) == 0.5)
    }

    @Test func thereAreThousandsOfCardsAndNoneRepeats() {
        let all = CardBank.allCards
        #expect(all.count >= 25_800)
        #expect(Set(all).count == all.count)
    }

    @Test func normalDecksAreBigAndClean() {
        #expect(CardBank.neverSoft.count >= 760 && CardBank.neverParty.count >= 715 && CardBank.mostLikelySoft.count >= 605)
        #expect(CardBank.mostLikelyParty.count >= 580 && CardBank.truthSoft.count >= 585 && CardBank.truthParty.count >= 535)
        #expect(CardBank.wouldRatherNormal.count >= 655 && CardBank.paranoiaNormal.count >= 525 && CardBank.bombNormal.count >= 885)
        #expect(CardBank.charadesNormal.count >= 980 && CardBank.impostorNormal.count >= 1960 && CardBank.spectrumNormal.count >= 655)
        let verbena = CardBank.neverSoftVerbena + CardBank.neverPartyVerbena + CardBank.mostLikelySoftVerbena
            + CardBank.mostLikelyPartyVerbena + CardBank.truthSoftVerbena + CardBank.truthPartyVerbena
            + CardBank.paranoiaNormalVerbena + CardBank.fingerNormalVerbena + CardBank.confessionsNormalVerbena
            + CardBank.juryNormalVerbena + CardBank.charadesNormalVerbena + CardBank.bombNormalVerbena
        let sobremesa = [CardBank.neverSoftSobremesa, CardBank.neverPartySobremesa, CardBank.mostLikelySoftSobremesa,
                         CardBank.mostLikelyPartySobremesa, CardBank.truthSoftSobremesa, CardBank.truthPartySobremesa,
                         CardBank.bombNormalSobremesa, CardBank.wouldRatherNormalSobremesa, CardBank.paranoiaNormalSobremesa,
                         CardBank.charadesNormalSobremesa, CardBank.impostorNormalSobremesa, CardBank.foreheadNormalSobremesa,
                         CardBank.spectrumNormalSobremesa, CardBank.juryNormalSobremesa, CardBank.fingerNormalSobremesa,
                         CardBank.confessionsNormalSobremesa].flatMap { $0 }
        let merienda = [CardBank.neverSoftMerienda, CardBank.neverPartyMerienda, CardBank.mostLikelySoftMerienda,
                        CardBank.mostLikelyPartyMerienda, CardBank.truthSoftMerienda, CardBank.truthPartyMerienda,
                        CardBank.bombNormalMerienda, CardBank.wouldRatherNormalMerienda,
                        CardBank.paranoiaNormalMerienda, CardBank.charadesNormalMerienda,
                        CardBank.impostorNormalMerienda, CardBank.foreheadNormalMerienda,
                        CardBank.spectrumNormalMerienda, CardBank.juryNormalMerienda, CardBank.fingerNormalMerienda,
                        CardBank.confessionsNormalMerienda].flatMap { $0 }
        // Normal mode is what a sober table (or a younger one) plays: nothing sexual in the new batches.
        let adult = ["sexo", "sexual", "desnud", "lencer", "condón", "orgasm", "porno", "erótic", "excitad"]
        for card in verbena + sobremesa + merienda {
            #expect(!adult.contains { card.lowercased().contains($0) }, "\(card)")
        }
        for card in CardBank.wouldRatherNormalVerbena + CardBank.spectrumNormalVerbena {
            #expect(card.split(separator: "|").count == 2, "\(card)")
        }
    }

    @Test func hotDecksAreHuge() {
        #expect(CardBank.neverHot.count >= 1640 && CardBank.mostLikelyHot.count >= 1065 && CardBank.truthHot.count >= 1175)
        #expect(CardBank.daresHot.count >= 1105 && CardBank.wouldRatherHot.count >= 895 && CardBank.paranoiaHot.count >= 740)
        #expect(CardBank.charadesHot.count >= 845 && CardBank.bombHot.count >= 885 && CardBank.impostorHot.count >= 1130)
        #expect(CardBank.foreheadHot.count >= 875 && CardBank.spectrumHot.count >= 650)
        for dare in CardBank.daresHotPlus + CardBank.daresHotMax + CardBank.daresHotInferno {
            #expect(CardText.requiredPlayers(dare) >= 1, "\(dare)")
        }
        for card in CardBank.wouldRatherHotPlus + CardBank.wouldRatherHotMax + CardBank.wouldRatherHotInferno {
            #expect(Dilemma(card) != nil, "\(card)")
        }
    }

    @Test func playedCardsWaitUntilTheWholeDeckHasComeOut() throws {
        let defaults = try #require(UserDefaults(suiteName: "ronda.tests.memory"))
        defaults.removePersistentDomain(forName: "ronda.tests.memory")
        let memory = DeckMemory(defaults: defaults)
        let cards = ["a", "b", "c", "d", "e", "f"]
        var tonight = CardDeck(cards, key: "test", memory: memory)
        let first = (0..<4).compactMap { _ in tonight.draw() }
        // Another night: the two cards nobody has seen come out first.
        var tomorrow = CardDeck(cards, key: "test", memory: memory)
        let next = (0..<2).compactMap { _ in tomorrow.draw() }
        #expect(Set(first).isDisjoint(with: next))
        #expect(Set(first + next) == Set(cards))
        // All six have come out: the memory starts over.
        #expect(memory.seen(in: "test").isEmpty)
    }

    /// What an earlier version wrote down still counts once the app is updated: on disk, a card is always the same text.
    @Test func whatHadComeOutBeforeAnUpdateStillCounts() throws {
        let defaults = try #require(UserDefaults(suiteName: "ronda.tests.update"))
        defaults.removePersistentDomain(forName: "ronda.tests.update")
        // «a», «b» and one that is no longer in the deck, as the first version kept them.
        defaults.set(["2o0ongoiv4rrg", "2o0oomrulmxt1", "zzz"], forKey: "deck.seen.test")
        let memory = DeckMemory(defaults: defaults)
        var deck = CardDeck(["a", "b", "c", "d"], key: "test", memory: memory)
        let third = deck.draw()
        // The one that is gone does not count: with it, these would already be the four of them.
        #expect(memory.seen(in: "test").count == 3)
        let last = deck.draw()
        #expect(Set([third, last]) == ["c", "d"])
        #expect(memory.seen(in: "test").isEmpty)
    }

    @Test func customCardNormalization() {
        #expect(CustomCardRules.normalize("he ido a Ibiza", for: .neverHave) == "Yo nunca he ido a Ibiza")
        #expect(CustomCardRules.normalize("Yo nunca he cantado", for: .neverHave) == "Yo nunca he cantado")
        #expect(CustomCardRules.normalize("se duerma primero", for: .mostLikely) == "¿Quién es más probable que se duerma primero?")
        #expect(CustomCardRules.normalize("  ", for: .truthOrDrink) == nil)
        // Questions always come out as «¿Quién…?», and every card starts with a capital letter.
        #expect(CustomCardRules.normalize("quien llega tarde", for: .mostLikely) == "¿Quién llega tarde?")
        #expect(CustomCardRules.normalize("¿Quién se ríe más", for: .mostLikely) == "¿Quién se ríe más?")
        #expect(CustomCardRules.normalize("yo nunca he mentido", for: .neverHave) == "Yo nunca he mentido")
        #expect(CustomCardRules.normalize("{1}, cántale a {2}", for: .dares) == "{1}, cántale a {2}")
        #expect(CustomCardRules.normalize("cuál es tu mayor miedo", for: .truthOrDrink) == "¿Cuál es tu mayor miedo?")
        #expect(CustomCardRules.normalize("has mentido hoy?", for: .truthOrDrink) == "¿Has mentido hoy?")
        #expect(CustomCardRules.normalize("Con quién te liarías.", for: .truthOrDrink) == "¿Con quién te liarías?")
        #expect(CustomCardRules.normalize("cuenta tu peor cita", for: .truthOrDrink) == "Cuenta tu peor cita")
        #expect(CustomCardRules.normalize("Nunca he ido a Ibiza", for: .neverHave) == "Yo nunca he ido a Ibiza")
        #expect(CustomCardRules.normalize("es más probable que llore", for: .mostLikely) == "¿Quién es más probable que llore?")
        #expect(CustomCardRules.normalize("¿Más probable que ronque?", for: .mostLikely) == "¿Quién es más probable que ronque?")
        #expect(CustomCardRules.isDuplicate("Yo nunca he MENTIDO", of: ["Yo nunca he mentido"]))
        #expect(CustomCardRules.isDuplicate("¿Quién llora más?", of: ["¿Quien llora mas?"]))
        #expect(!CustomCardRules.isDuplicate("Yo nunca he mentido hoy", of: ["Yo nunca he mentido"]))
        // «Yo nunca» is never a question.
        #expect(CustomCardRules.normalize("¿Yo nunca he ido a Ibiza?", for: .neverHave) == "Yo nunca he ido a Ibiza")
    }

    @Test func pastedListFromAChatBecomesCards() {
        let text = """
        ¡Claro! Aquí tienes unas preguntas de «Yo nunca» para tu fiesta:

        1. Yo nunca he besado a alguien de este grupo.
        2) Yo nunca he mentido sobre mi edad
        **3. Yo nunca he dormido en la calle.**
        - 🔥 Yo nunca he ligado en una boda
        1️⃣ Yo nunca nunca he robado algo
        6 - He fingido estar enfermo para no ir a clase
        7. ¿Yo nunca he mentido sobre mi edad?

        ¡Espero que os lo paséis genial! 🎉
        """
        let batch = CustomCardRules.batch(from: text, for: .neverHave, existing: ["Yo nunca he besado a alguien de este grupo."])
        #expect(batch.cards == ["Yo nunca he mentido sobre mi edad",
                                "Yo nunca he dormido en la calle.",
                                "Yo nunca he ligado en una boda",
                                "Yo nunca nunca he robado algo",
                                "Yo nunca he fingido estar enfermo para no ir a clase"])
        // One was already in the game, another twice in the text.
        #expect(batch.repeated == 2)
        #expect(CustomCardRules.guessGame(for: text) == .neverHave)
        #expect(CustomCardRules.summary(of: batch) == "Añadidas 5 cartas. 2 repetidas se han quitado.")
        // A list the group already had: nothing «added», just that they were there.
        #expect(CustomCardRules.summary(of: .init(cards: [], repeated: 1)) == "Esa carta ya la tenías en este juego.")
        #expect(CustomCardRules.summary(of: .init(cards: [], repeated: 4)) == "Ya tenías esas 4 cartas en este juego.")
        #expect(CustomCardRules.summary(of: .init(cards: ["Yo nunca he ido a Ibiza"], repeated: 0)) == "Añadida 1 carta.")
    }

    @Test func listsInTheFormatsChatsAndNotesUse() {
        let three = ["¿Cuál es tu mayor miedo?", "¿A quién besarías?", "¿Has mentido hoy?"]
        let formats = [
            "Pregunta 1: ¿Cuál es tu mayor miedo?\nPregunta 2: ¿A quién besarías?\nPregunta 3: ¿Has mentido hoy?",
            "#1 ¿Cuál es tu mayor miedo?\n#2 ¿A quién besarías?\n#3 ¿Has mentido hoy?",
            "1/ ¿Cuál es tu mayor miedo?\n2/ ¿A quién besarías?\n3/ ¿Has mentido hoy?",
            "a) ¿Cuál es tu mayor miedo?\nb) ¿A quién besarías?\nc) ¿Has mentido hoy?",
            "| Nº | Pregunta |\n|---|---|\n| 1 | ¿Cuál es tu mayor miedo? |\n| 2 | ¿A quién besarías? |\n| 3 | ¿Has mentido hoy? |",
            "- [ ] ¿Cuál es tu mayor miedo?\n- [x] ¿A quién besarías?\n- [ ] ¿Has mentido hoy?",
            "1. **¿Cuál es** tu mayor miedo?\n2. *¿A quién* besarías?\n3. `¿Has mentido hoy?`",
            "**1.** ¿Cuál es tu mayor miedo?\n**2.** ¿A quién besarías?\n**3.** ¿Has mentido hoy?",
        ]
        for text in formats {
            #expect(CustomCardRules.batch(from: text, for: .truthOrDrink).cards == three, "\(text)")
        }
        // Only the start of the cards over the list: it goes in front of each one, and tells the game.
        let never = CustomCardRules.batch(from: "Yo nunca he...\n- ido a Ibiza\n- mentido a mi madre\n- bailado en una mesa", for: .neverHave)
        #expect(never.cards == ["Yo nunca he ido a Ibiza", "Yo nunca he mentido a mi madre", "Yo nunca he bailado en una mesa"])
        let likely = "¿Quién es más probable que...\n1. ...se case primero?\n2. ...acabe en la cárcel?\n3. ...llegue tarde?"
        #expect(CustomCardRules.guessGame(for: likely) == .mostLikely)
        #expect(CustomCardRules.batch(from: likely, for: .mostLikely).cards == ["¿Quién es más probable que se case primero?",
                                                                               "¿Quién es más probable que acabe en la cárcel?",
                                                                               "¿Quién es más probable que llegue tarde?"])
        let colon = CustomCardRules.batch(from: "Yo nunca:\nhe ido a Ibiza\nhe mentido\n¡A beber!", for: .neverHave)
        #expect(colon.cards == ["Yo nunca he ido a Ibiza", "Yo nunca he mentido"])
        // A lone asterisk is not markdown, and «Prueba 3…» is a dare, not a numbered line.
        let dares = CustomCardRules.batch(from: "Di p*ta en voz alta\nPrueba 3 chupitos distintos\nReto 2: Llama a tu ex", for: .dares)
        #expect(dares.cards == ["Di p*ta en voz alta", "Prueba 3 chupitos distintos", "Llama a tu ex"])
    }

    @Test func severalCardsOnOneLineAreSplit() {
        let never = CustomCardRules.batch(from: "Yo nunca he ido a Ibiza. Nunca he comido sushi. 3. Yo nunca he cantado 4. Yo nunca he llorado",
                                          for: .neverHave)
        #expect(never.cards == ["Yo nunca he ido a Ibiza.", "Yo nunca he comido sushi.", "Yo nunca he cantado", "Yo nunca he llorado"])
        let likely = CustomCardRules.batch(from: "¿Quién es más probable que se case primero? ¿Quién se hará famoso?", for: .mostLikely)
        #expect(likely.cards == ["¿Quién es más probable que se case primero?", "¿Quién se hará famoso?"])
        let truth = CustomCardRules.batch(from: "Cuál es tu mayor miedo? Con quién te liarías?¿Has mentido hoy?", for: .truthOrDrink)
        #expect(truth.cards == ["¿Cuál es tu mayor miedo?", "¿Con quién te liarías?", "¿Has mentido hoy?"])
        // A sentence that only goes on is not split.
        let dare = CustomCardRules.batch(from: "Bebe dos tragos. Luego elige a alguien", for: .dares)
        #expect(dare.cards == ["Bebe dos tragos. Luego elige a alguien"])
    }

    @Test func longListsKeepEveryCardInOrder() {
        let text = "Aquí tienes 1200 preguntas:\n" + (1...1200).map { "\($0). ¿Qué es lo más loco número \($0)?" }.joined(separator: "\n")
        let batch = CustomCardRules.batch(from: text, for: .truthOrDrink)
        #expect(batch.cards.count == 1200)
        #expect(batch.cards.first == "¿Qué es lo más loco número 1?")
        #expect(batch.cards.last == "¿Qué es lo más loco número 1200?")
        #expect(CustomCardRules.guessGame(for: text) == .truthOrDrink)
    }

    @Test func listsWithoutNumbersAndTheirChatter() {
        // Verdad o trago keeps orders between the questions; only the exclamations around them go.
        let truth = CustomCardRules.batch(from: "¿Cuál es tu mayor miedo?\nCuenta tu peor cita\n¿Has mentido hoy?\n¡Que os divirtáis!", for: .truthOrDrink)
        #expect(truth.cards == ["¿Cuál es tu mayor miedo?", "Cuenta tu peor cita", "¿Has mentido hoy?"])
        let likely = "¿Quién es más probable que llore?\nQuién llega tarde a todo\nes más probable que pierda el móvil"
        #expect(CustomCardRules.guessGame(for: likely) == .mostLikely)
        #expect(CustomCardRules.batch(from: likely, for: .mostLikely).cards.count == 3)
        // Retos can't be guessed; titles ending in «:» are never cards.
        #expect(CustomCardRules.guessGame(for: "RETOS:\nBaila sin música\nLlama a tu ex\nHaz 10 flexiones") == nil)
        #expect(CustomCardRules.batch(from: "RETOS:\nBaila sin música\nLlama a tu ex", for: .dares).cards == ["Baila sin música", "Llama a tu ex"])
        #expect(CustomCardRules.batch(from: "  \n\n ok \n", for: .dares).cards.isEmpty)
    }

    /// The keyboard goes away for a list that is pasted, never in the middle of what somebody types or dictates.
    @Test func onlyAPastedListPutsTheKeyboardAway() {
        let list = "1. Yo nunca he ido a Ibiza\n2. Yo nunca he mentido a mi madre"
        #expect(CustomCardRules.looksPasted(list, over: ""))
        #expect(CustomCardRules.looksPasted("Yo nunca he cantado\n" + list, over: "Yo nunca he cantado\n"))
        #expect(!CustomCardRules.looksPasted("Yo nunca he cantado\nY", over: "Yo nunca he cantado\n"))
        #expect(!CustomCardRules.looksPasted("Yo nunca he cantado\nYo nunca he besado a nadie en una boda que no era la mía", over: "Yo nunca he cantado\n"))
        #expect(!CustomCardRules.looksPasted("", over: list))
    }
}

@Suite("Mis cartas guardadas")
@MainActor
struct StoredCustomCardTests {
    @Test func pastedCardsStayInTheirGameAndKeepTheirOrder() throws {
        let container = try ModelContainer(for: CustomCard.self, configurations: ModelConfiguration(isStoredInMemoryOnly: true))
        let context = container.mainContext
        CustomCard.insert(["Yo nunca he ido a Ibiza", "Yo nunca he cantado", "Yo nunca he llorado"],
                          game: .neverHave, mode: .normal, into: context)
        context.insert(CustomCard(game: .mostLikely, mode: .normal, text: "¿Quién llora más?"))
        context.insert(CustomCard(game: .neverHave, mode: .hot, text: "Yo nunca he ligado en una boda"))
        try context.save()

        // Oldest first for the deck; the list (newest first) shows them in the order they were pasted.
        #expect(CustomCard.texts(for: .neverHave, mode: .normal, in: context)
                == ["Yo nunca he llorado", "Yo nunca he cantado", "Yo nunca he ido a Ibiza"])
        #expect(CustomCard.texts(for: .mostLikely, mode: .normal, in: context) == ["¿Quién llora más?"])
        #expect(CustomCard.texts(for: .neverHave, mode: .hot, in: context) == ["Yo nunca he ligado en una boda"])
        #expect(CustomCard.texts(for: .dares, mode: .hot, in: context).isEmpty)
    }
}

@Suite("Ajustes")
struct SettingsLogicTests {
    @Test func randomTurnsVisitEveryoneBeforeRepeating() {
        var turns = TurnOrder(count: 5, start: 2)
        var generator = SeededGenerator(seed: 9)
        var seen = [turns.current]
        for _ in 0..<4 {
            turns.advanceRandomly(using: &generator)
            seen.append(turns.current)
        }
        #expect(Set(seen).count == 5)
        for _ in 0..<40 {
            let before = turns.current
            turns.advanceRandomly(using: &generator)
            #expect(turns.current != before)
        }
    }

    @Test func penaltyLevelsAndTimes() {
        #expect(PenaltyLevel.soft.apply(1) == 1 && PenaltyLevel.soft.apply(4) == 2)
        #expect(PenaltyLevel.normal.apply(3) == 3 && PenaltyLevel.strong.apply(3) == 6)
        #expect(Charades.remaining(elapsed: 0, total: RoundLength.short.seconds) == 30)
        #expect(Forehead.isHurry(elapsed: 81, total: RoundLength.long.seconds))
        #expect(FuseLength.short.range.upperBound < FuseLength.long.range.lowerBound)
    }

    @MainActor @Test func penaltiesLandScaledOnTheScoreboard() throws {
        let defaults = try #require(UserDefaults(suiteName: "ronda.tests.settings"))
        let session = PartySession(defaults: defaults, uiTesting: true)
        session.penaltyLevel = .strong
        let first = try #require(session.players.first)
        session.give(2, to: first)
        #expect(session.ledger.count(for: first.id) == 4)
        session.newNight()
        #expect(session.ledger.total(for: session.players) == 0)
    }
}
