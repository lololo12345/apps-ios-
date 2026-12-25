import XCTest
#if canImport(ObjectiveC)
import ObjectiveC
#endif

/// A table full of hands: fingers that land anywhere, several every second, while everything is still on its way somewhere. Nobody plays like
/// that, but whatever can close the app does so here first, and what they leave behind has to be a screen in its place (`mano-…`). They check
/// nothing else. Skipped unless somebody asks for them by their name (`.github/workflows/pruebas.yml`).
final class MonkeyTests: Walk {
    override func setUpWithError() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["ASKED"] == "1", "Solo cuando se piden")
        try super.setUpWithError()
    }

    /// To bring back the fingers that closed the app («semillas»): «portada:152024 mostLikely:154482». The other places are left alone.
    private static let seeds: [String: UInt64] = {
        let asked = ProcessInfo.processInfo.environment["SEEDS"] ?? ""
        let pairs = asked.split(separator: " ").compactMap { pair -> (String, UInt64)? in
            let parts = pair.split(separator: ":")
            guard parts.count == 2, let seed = UInt64(parts[1]) else { return nil }
            return (String(parts[0]), seed)
        }
        return Dictionary(pairs) { $1 }
    }()

    private static func isLeftAlone(_ place: String) -> Bool { !seeds.isEmpty && seeds[place] == nil }

    @MainActor
    func testHandsInHalfOfTheGames() {
        play(["neverHave", "mostLikely", "truthOrDrink", "bomb", "higherLower", "circle", "duels", "roulette", "wouldRather"])
    }

    @MainActor
    func testHandsInTheOtherHalf() {
        play(["paranoia", "charades", "impostor", "forehead", "thermometer", "jury", "finger", "confessions"])
    }

    /// The home and all that opens from it, with nothing out of reach: Hot, the settings that change the whole screen, starting all over again.
    @MainActor
    func testHandsEverywhere() {
        Self.stopWaitingForStillness()
        let app = XCUIApplication()
        for (name, flags) in [("portada", []), ("otra-vez", []), ("primera-noche", ["-freshInstall"])] where !Self.isLeftAlone(name) {
            app.launchArguments = ["-uiTesting", "-film", "-round", "30"] + flags
            launch(app)
            rest(4)
            hands(on: app, for: 100, in: name)
            app.terminate()
        }
    }

    /// Each game, opened from its tile and left to them for longer than one of its rounds lasts.
    @MainActor
    private func play(_ games: [String]) {
        Self.stopWaitingForStillness()
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-film", "-round", "30"]
        for game in games where !Self.isLeftAlone(game) {
            launch(app)
            _ = app.buttons["home.settings"].waitForExistence(timeout: 30)
            rest(1)
            // Down to its tile first: the list is there, too, when the game closes.
            enter("game.normal.\(game)", in: app)
            goHome(app)
            let before = home(), places = tiles(app), cards = chosen(app)
            enter("game.normal.\(game)", in: app)
            // The bar is left alone, and whoever gets out all the same goes back in.
            hands(on: app, for: 46, in: game, above: 0.13) { self.goBackIn(game, app) }
            goHome(app)
            // They may well have closed the game with a swipe and gone on with the home, and even moved a tile, gone from Fiesta to Suave or
            // opened a sheet: then there is nothing to compare.
            if !app.navigationBars.firstMatch.exists, tiles(app) == places, chosen(app) == cards {
                check(home(), before, after: game)
            } else {
                print("☀︎ \(game): las manos han movido la portada")
            }
            app.terminate()
        }
    }

    /// They have closed the game with a swipe, and gone on with the home.
    @MainActor
    private func goBackIn(_ game: String, _ app: XCUIApplication) {
        guard !app.buttons["game.close"].exists else { return }
        // One corner of the home is the gear. A sheet over it (only they have a bar like that), or the first night all over again: who knows what
        // they have changed there, so it starts afresh.
        if app.navigationBars.firstMatch.exists || !app.buttons["home.settings"].exists {
            print("☞ \(game): han abierto otra cosa (\(app.navigationBars.firstMatch.exists ? app.navigationBars.firstMatch.identifier : "sin portada"))")
            launch(app)
            _ = app.buttons["home.settings"].waitForExistence(timeout: 30)
            rest(1)
        }
        // In Hot, where they may have ended up, that tile is another one.
        let normal = app.buttons["mode.normal"]
        if normal.exists, !normal.isSelected { tap("mode.normal", app, then: 1.6) }
        enter("game.normal.\(game)", in: app)
    }

    // MARK: - Eyes

    @MainActor
    private func goHome(_ app: XCUIApplication) {
        for _ in 0..<4 {
            // The rules, if they have asked for them.
            if app.buttons["rules.close"].exists { tap("rules.close", app, then: 1.2) }
            // Over the two halves of a duel there is no way out but this one.
            if app.buttons["duel.back"].exists { tap("duel.back", app, then: 1.2) }
            guard app.buttons["game.close"].exists else { continue }
            tap("game.close", app, then: 1.6)
        }
        // The icons greet, one after another, and what was given is told by numbers that roll.
        rest(4)
    }

    /// Where each tile is, among those that can be seen.
    @MainActor
    private func tiles(_ app: XCUIApplication) -> [String: CGRect] {
        let screen = app.windows.firstMatch.frame
        let all = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'game.normal.'")).allElementsBoundByIndex
        let shown = all.map { ($0.identifier, $0.frame) }.filter { $0.1.intersects(screen) }
        return Dictionary(shown.map { ($0.0, $0.1.integral) }, uniquingKeysWith: { first, _ in first })
    }

    /// Suave or Fiesta.
    @MainActor
    private func chosen(_ app: XCUIApplication) -> [String] {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'intensity.'")).allElementsBoundByIndex.filter(\.isSelected).map(\.identifier)
    }

    @MainActor
    private func home() -> XCUIScreenshot { XCUIScreen.main.screenshot() }

    /// Whatever has happened in a game, the home has to be as it was: nothing faded, half-way or out of its place. Under the numbers, which do change.
    /// An icon may be moving in one of the pictures: that is less than a dozen squares. A tile has some fifty.
    @MainActor
    private func check(_ after: XCUIScreenshot, _ before: XCUIScreenshot, after game: String) {
        guard let now = Look(after.image), let was = Look(before.image) else { return XCTFail("\(game): no hay imagen") }
        let changes = now.changes(since: was, from: 0.31, to: 0.97)
        print("☀︎ \(game): \(changes) cuadros distintos en la portada")
        guard changes > 12 else { return }
        for (name, picture) in [("antes", before), ("despues", after)] {
            let attachment = XCTAttachment(screenshot: picture)
            attachment.name = "portada-\(game)-\(name)"
            attachment.lifetime = .keepAlways
            add(attachment)
        }
        XCTFail("\(game): la portada no ha quedado como estaba (\(changes) cuadros)")
    }

    // MARK: - Hands

    /// - Parameters:
    ///   - above: the part of the screen, from the top, where no finger lands.
    ///   - often: what to look at every few seconds.
    @MainActor
    private func hands(on app: XCUIApplication, for seconds: Double, in place: String, above: Double = 0.07, often: () -> Void = {}) {
        let seed = Self.seeds[place] ?? .random(in: 1...999_999)
        // Before anything else: if the test is cut short, they can still be brought back.
        print("☞ \(place): semilla \(seed)")
        var luck = Luck(state: seed)
        let screen = app.windows.firstMatch.frame.size
        guard screen.height > 0 else { return XCTFail("\(place): no hay pantalla") }
        let end = Date.now.addingTimeInterval(seconds)
        var bursts = 0, quick = 0, before = ""
        while Date.now < end {
            let touches = Touch.burst(on: screen, above: above, luck: &luck), story = touches.map(\.story).joined(separator: ", ")
            defer { before = story }
            // One without a pause between one finger and the next, and one with those that people make.
            if atOnce(touches, squeezed: bursts.isMultiple(of: 2)) { quick += 1 } else { oneByOne(touches, on: app) }
            bursts += 1
            switch app.state {
            case .runningForeground: break
            case .notRunning:
                return XCTFail("\(place): se ha cerrado en la tanda \(bursts) (semilla \(seed)), después de \(story). Antes: \(before)")
            default:
                // A link has taken them to another app.
                app.activate()
                rest(1)
            }
            if bursts.isMultiple(of: 4) { often() }
        }
        // With all of them gone, everything has to find its place.
        rest(3)
        XCTAssertTrue(app.windows.firstMatch.waitForExistence(timeout: 15), "\(place): no contesta")
        let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
        picture.name = "mano-\(place)"
        picture.lifetime = .keepAlways
        add(picture)
        print("✔ \(place): \(bursts) tandas de 10 dedos, \(quick) de un tirón (semilla \(seed))")
    }
}

/// More fingers land while what the first one has opened or closed is still on its way. iOS closed the app when a game still growing out of its
/// tile, or shrinking back into it, had to make room for others: see `HomeRoute`. To see that a rush still closes an app without the fix, there
/// is «sin» in `.github/workflows/pruebas.yml`.
final class QuickHandsTests: Walk {
    private enum Rush: String, CaseIterable {
        case twoTiles = "dos fichas seguidas"
        case threeTiles = "tres fichas seguidas"
        case sixTiles = "seis fichas seguidas"
        case tileAfterCross = "la cruz y otra ficha"
        case tilesAfterCross = "la cruz y dos fichas"
        case sameAfterCross = "la cruz y la misma ficha"
        case tileAfterSwipe = "cerrar con el dedo y otra ficha"
        case tilesAfterSwipe = "cerrar con el dedo y dos fichas"
        case tileAndSideways = "cerrar con el dedo, otra ficha y el dedo hacia un lado"
        case crossAtOnce = "la cruz, con el juego a medio abrir"
        case swipeAtOnce = "cerrar con el dedo, con el juego a medio abrir"
        case rulesAndCross = "la interrogación y la cruz"
        case sheetAndTile = "Ajustes y una ficha"
        case tileAndSheet = "una ficha y Ajustes"
        case tileAfterSheet = "cerrar Ajustes y una ficha"
        case tilesAtOnce = "dos fichas a la vez"
        case fourAtOnce = "cuatro fichas a la vez"
        case pairAfterPair = "dos fichas a la vez, y otras dos"
        case sameTwice = "la misma ficha dos veces"

        /// Several hands, with their fingers on the screen at the same time.
        static let atOnce: [Rush] = [.tilesAtOnce, .fourAtOnce, .pairAfterPair, .sameTwice]

        /// What has to be open before.
        var startsInGame: Bool {
            [.tileAfterCross, .tilesAfterCross, .sameAfterCross, .tileAfterSwipe, .tilesAfterSwipe, .tileAndSideways, .rulesAndCross].contains(self)
        }
    }

    /// What a group does all night: one game after another, without waiting for the last one to have gone.
    @MainActor
    func testOneGameAfterAnother() {
        rush([.threeTiles, .sixTiles, .tileAfterCross, .tilesAfterSwipe], after: [nil, 0.3])
    }

    /// Everything that can be hurried, at every moment of it. Only when it is asked for by its name.
    @MainActor
    func testEveryRush() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["ASKED"] == "1", "Solo cuando se pide")
        rush(Rush.allCases.filter { !Rush.atOnce.contains($0) }, after: [nil, 0.25, 0.35, 0.45, 0.6, 0.8, 1])
    }

    /// Two people who touch the screen at the same time, each with their game.
    @MainActor
    func testHandsAtOnce() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["ASKED"] == "1", "Solo cuando se pide")
        rush(Rush.atOnce, after: [0, 0.01, 0.02, 0.03, 0.045, 0.06, 0.1])
    }

    /// A game is closed, another tile is touched as it goes and what opens is closed on its way in. iOS took it for closed and left its screen up,
    /// empty: the home was there and nothing in it answered (`HomeRoute.clearTheWay`). Among them, the very fingers of the random hands that found
    /// it. After each go, the gear has to open Ajustes.
    @MainActor
    func testTwoHandsOnTheWayOut() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["ASKED"] == "1", "Solo cuando se pide")
        Self.stopWaitingForStillness()
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-film"]
        let tile = app.buttons["game.normal.neverHave"], gear = app.buttons["home.settings"], cross = app.buttons["game.close"]
        func startAgain() {
            launch(app)
            _ = tile.waitForExistence(timeout: 30)
            rest(2)
        }
        startAgain()
        guard tile.exists else { return XCTFail("Falta la portada") }
        let screen = app.windows.firstMatch.frame.size, home = tile.frame
        func open() {
            for _ in 0..<3 where !cross.exists {
                // They may have moved the home, or gone somewhere else.
                if !tile.exists || tile.frame != home { startAgain() }
                touch([Touch(from: CGPoint(x: home.midX, y: home.midY), lands: 0.02, waits: 0.05)], on: app)
                rest(1.4)
            }
        }
        open()
        guard cross.exists else { return XCTFail("No se abre el juego") }
        let left = CGPoint(x: cross.frame.midX, y: cross.frame.midY)
        func tap(_ place: CGPoint, _ time: Double) -> Touch { Touch(from: place, lands: time, waits: 0.05) }
        func aside(_ time: Double) -> Touch {
            Touch(from: CGPoint(x: screen.width * 0.3, y: screen.height * 0.48), to: CGPoint(x: screen.width * 0.7, y: screen.height * 0.49),
                  lands: time, waits: 0.02, travels: 0.2)
        }
        let first = CGPoint(x: home.midX, y: home.midY), second = CGPoint(x: screen.width - home.midX, y: home.midY)
        /// The bursts of a seed, as `MonkeyTests` sends them.
        func seeded(_ seed: UInt64, _ bursts: ClosedRange<Int>) -> [(touches: [Touch], squeezed: Bool)] {
            var luck = Luck(state: seed)
            return (1...bursts.upperBound).map { (Touch.burst(on: screen, above: 0.13, luck: &luck), !$0.isMultiple(of: 2)) }.suffix(bursts.count)
        }
        var ways: [(name: String, bursts: [(touches: [Touch], squeezed: Bool)])] = []
        for delay in [0.1, 0.2, 0.3, 0.4, 0.5, 0.65, 0.85] {
            let start = [tap(left, 0.02), tap(second, 0.5)], next = 0.5 + delay
            ways.append(("cruz, ficha y cruz a los \(delay) s", [(start + [tap(left, next)], false)]))
            ways.append(("cruz, ficha y un dedo hacia un lado a los \(delay) s", [(start + [aside(next)], false)]))
            ways.append(("cruz, ficha, cruz a los \(delay) s y otra ficha", [(start + [tap(left, next), tap(first, next + 0.04)], false)]))
        }
        for _ in 0..<3 {
            ways.append(("927461", seeded(927_461, 1...2)))
            ways.append(("581268", seeded(581_268, 15...16)))
        }
        var stuck: [String: Int] = [:], goes = 0
        for _ in 0..<2 {
            for way in ways {
                open()
                for burst in way.bursts { touch(burst.touches, squeezed: burst.squeezed, on: app) }
                rest(2.6)
                goes += 1
                let rules = app.buttons["rules.close"], done = app.buttons["Listo"]
                if rules.exists { rules.tap(); rest(1.2) }
                // It may well be open still: only the home is being looked at.
                guard !cross.exists else { continue }
                // The gear goes away with the list, and they may have moved it.
                for _ in 0..<3 where !done.exists && gear.frame.minY < 40 { app.swipeDown(velocity: .fast); rest(1) }
                if !done.exists { touch([tap(CGPoint(x: gear.frame.midX, y: gear.frame.midY), 0.02)], on: app) }
                if done.waitForExistence(timeout: 4) {
                    done.tap()
                    rest(1.4)
                } else {
                    print("⛔︎ no contesta: \(way.name), con el engranaje en \(gear.frame)")
                    let picture = XCTAttachment(screenshot: XCUIScreen.main.screenshot())
                    picture.name = "sorda-\(goes)"
                    picture.lifetime = .keepAlways
                    add(picture)
                    stuck[way.name, default: 0] += 1
                    startAgain()
                }
            }
        }
        print("✔ dos manos al cerrar: \(goes) veces, \(stuck.values.reduce(0, +)) sin respuesta")
        XCTAssertEqual(stuck, [:], "La portada no contesta")
    }

    /// - Parameter delays: how long after each finger the next one lands; without a number, as soon as the last one has lifted.
    @MainActor
    private func rush(_ rushes: [Rush], after delays: [Double?]) {
        Self.stopWaitingForStillness()
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-film"]
        launch(app)
        func middle(_ id: String) -> CGPoint? {
            let button = app.buttons[id].firstMatch
            guard button.waitForExistence(timeout: 30) else { XCTFail("Falta \(id)"); return nil }
            return CGPoint(x: button.frame.midX, y: button.frame.midY)
        }
        rest(2)
        let tiles = ["neverHave", "mostLikely", "truthOrDrink", "impostor"].compactMap { middle("game.normal.\($0)") }
        guard tiles.count == 4, let gear = middle("home.settings") else { return }
        /// What the second of them says once it is open.
        let second = "¿Quién es más probable?"
        // A simulator that has just been switched on can take ten seconds over the first picture of the app, and it never hears of a finger that has
        // come and gone meanwhile.
        for _ in 0..<3 where !app.buttons["game.close"].exists {
            touch([Touch(from: tiles[0], lands: 0.02, waits: 0.05)], on: app)
            rest(1.5)
        }
        guard let cross = middle("game.close") else { return }
        let screen = app.windows.firstMatch.frame.size
        let rules = CGPoint(x: screen.width - cross.x, y: cross.y)
        /// Down, as whoever closes what is open with the finger. A short flick: iOS takes no notice of one that covers half the screen in less
        /// than a quarter of a second (some 1,900 points a second or more), and the game would stay open.
        func swipe(_ time: Double) -> Touch {
            Touch(from: CGPoint(x: screen.width / 2, y: screen.height * 0.3), to: CGPoint(x: screen.width / 2, y: screen.height * 0.5),
                  lands: time, waits: 0.02, travels: 0.2)
        }
        func sideways(_ time: Double) -> Touch {
            Touch(from: CGPoint(x: screen.width * 0.2, y: screen.height * 0.35), to: CGPoint(x: screen.width * 0.85, y: screen.height * 0.38),
                  lands: time, waits: 0.02, travels: 0.16)
        }
        func tap(_ place: CGPoint, _ time: Double, stays: Double = 0.05) -> Touch { Touch(from: place, lands: time, waits: stays) }
        /// The other tiles, one after another.
        func others(_ count: Int, from time: Double, each delay: Double) -> [Touch] {
            (0..<count).map { tap(tiles[1 + $0 % 3], time + Double($0) * (0.05 + delay)) }
        }
        /// Back to the home, whatever is open.
        func goHome() {
            for _ in 0..<3 {
                if app.buttons["game.close"].exists { touch([tap(cross, 0.02)], on: app) }
                else if app.buttons["home.settings"].isHittable { return }
                else { touch([swipe(0.02)], on: app) }
                rest(1.2)
            }
        }
        /// What they have left open.
        func open() -> String {
            let title = app.descendants(matching: .any)["game.title"].firstMatch
            return title.exists ? title.label : app.buttons["home.settings"].isHittable ? "portada" : "una hoja"
        }
        var closed: [String] = [], forgotten: [String] = []
        for rush in rushes {
            var story: [String] = []
            for asked in delays {
                let delay = asked ?? 0.02, moment = asked.map { "\($0) s" } ?? "de un tirón"
                goHome()
                if rush.startsInGame {
                    touch([tap(tiles[0], 0.02)], on: app)
                    rest(1.4)
                }
                let next = 0.07 + delay, lifted = 0.2 + delay
                let fingers: [Touch] = switch rush {
                case .twoTiles: [tap(tiles[0], 0.02)] + others(1, from: next, each: delay)
                case .threeTiles: [tap(tiles[0], 0.02)] + others(2, from: next, each: delay)
                case .sixTiles: [tap(tiles[0], 0.02)] + others(5, from: next, each: delay)
                case .tileAfterCross: [tap(cross, 0.02)] + others(1, from: next, each: delay)
                case .tilesAfterCross: [tap(cross, 0.02)] + others(2, from: next, each: delay)
                case .sameAfterCross: [tap(cross, 0.02), tap(tiles[0], next)]
                case .tileAfterSwipe: [swipe(0.02)] + others(1, from: lifted, each: delay)
                case .tilesAfterSwipe: [swipe(0.02)] + others(3, from: lifted, each: delay)
                case .tileAndSideways: [swipe(0.02)] + others(1, from: lifted, each: delay) + [sideways(lifted + 0.05 + delay)]
                case .crossAtOnce: [tap(tiles[0], 0.02), tap(cross, next)]
                case .swipeAtOnce: [tap(tiles[0], 0.02), swipe(next)]
                case .rulesAndCross: [tap(rules, 0.02), tap(cross, next)]
                case .sheetAndTile: [tap(gear, 0.02), tap(tiles[0], next)]
                case .tileAndSheet: [tap(tiles[0], 0.02), tap(gear, next)]
                case .tileAfterSheet: [tap(gear, 0.02), swipe(1.4), tap(tiles[0], 1.58 + delay)]
                // Each stays until the next one is there: that is what makes them share the screen.
                case .tilesAtOnce: [tap(tiles[0], 0.02, stays: 0.05 + delay), tap(tiles[1], 0.02 + delay)]
                case .fourAtOnce: tiles.enumerated().map { tap($1, 0.02 + Double($0) * delay, stays: 0.05 + delay) }
                case .pairAfterPair: tiles.enumerated().map { tap($1, 0.02 + Double($0 % 2) * delay + ($0 < 2 ? 0 : 0.6), stays: 0.05 + delay) }
                case .sameTwice: [tap(tiles[0], 0.02), tap(tiles[0], next)]
                }
                touch(fingers, squeezed: asked == nil, on: app)
                rest(1.6)
                if app.state == .runningForeground {
                    var left = open()
                    // Whoever closes a game and goes for another one a moment later has to find it open: it only waits for the first one to go.
                    if rush == .tileAfterCross, asked != nil {
                        for _ in 0..<6 where left == "portada" { rest(1); left = open() }
                        if left != second { forgotten.append("\(rush.rawValue), \(moment): \(left)") }
                    }
                    story.append("\(moment) → \(left)")
                } else {
                    story.append("\(moment) → SE HA CERRADO")
                    closed.append("\(rush.rawValue), \(moment)")
                    launch(app)
                    _ = app.buttons["home.settings"].waitForExistence(timeout: 30)
                    rest(1.5)
                }
            }
            print("✔ \(rush.rawValue): \(story.joined(separator: ", "))")
        }
        goHome()
        XCTAssertTrue(app.buttons["home.settings"].isHittable, "No se vuelve a la portada")
        XCTAssertEqual(closed, [], "Se ha cerrado")
        XCTAssertEqual(forgotten, [], "No se ha abierto el juego que se ha tocado")
    }

    @MainActor
    private func touch(_ touches: [Touch], squeezed: Bool = false, on app: XCUIApplication) {
        if !atOnce(touches, squeezed: squeezed) { oneByOne(touches, on: app) }
    }
}

extension Walk {
    /// Quick taps, each at its place and so many seconds after the one before, without looking at the screen in between.
    @MainActor
    func quickly(_ taps: [(place: CGPoint, later: Double)], on app: XCUIApplication) {
        var time = 0.02
        let touches = taps.map { tap in
            time += tap.later
            return Touch(from: tap.place, lands: time, waits: 0.05)
        }
        if !atOnce(touches) { oneByOne(touches, on: app) }
    }
}

fileprivate extension Walk {
    /// With the public way of touching the screen: XCTest has a look at the whole of it before each finger.
    @MainActor
    func oneByOne(_ touches: [Touch], on app: XCUIApplication) {
        let corner = app.coordinate(withNormalizedOffset: CGVector(dx: 0, dy: 0))
        for touch in touches where app.state == .runningForeground {
            let from = corner.withOffset(CGVector(dx: touch.from.x, dy: touch.from.y))
            if let to = touch.to {
                from.press(forDuration: max(touch.waits, 0.05), thenDragTo: corner.withOffset(CGVector(dx: to.x, dy: to.y)))
            } else {
                from.tap()
            }
        }
    }

    /// All of them as they come, some before the others have lifted: what the taps of XCTest end up in, which it does not offer to anybody. Should
    /// it change, they would go one by one.
    ///
    /// Whoever plays them back skips every moment with no finger on the screen: sent together, each one lands as the last one lifts, however long
    /// after it had to come. So only those that share the screen go together, and what comes after a pause is sent at its time. Never less than a
    /// quarter of a second after the last one has lifted: until then nobody takes any notice.
    /// - Parameter squeezed: all of them together, without a pause. Nobody is that quick, but nothing else asks so much of the app.
    @MainActor
    func atOnce(_ touches: [Touch], squeezed: Bool = false) -> Bool {
        let start = ProcessInfo.processInfo.systemUptime
        for group in squeezed ? [touches] : Touch.sharing(touches) {
            let first = group.map(\.lands).min() ?? 0
            rest(max(0, start + first - ProcessInfo.processInfo.systemUptime))
            guard play(group, from: first) else { return false }
        }
        return true
    }

    /// Each that lands after the first one touches its place for an instant at the start, too: XCTest's own doing.
    /// - Parameter first: when the first one lands, which is now.
    @MainActor
    private func play(_ touches: [Touch], from first: Double) -> Bool {
        #if canImport(ObjectiveC)
        let device: NSObject = XCUIDevice.shared
        guard device.responds(to: NSSelectorFromString("eventSynthesizer")),
              let synthesizer = device.value(forKey: "eventSynthesizer") as AnyObject?,
              let send = Runtime.method("synthesizeEvent:completion:", of: synthesizer),
              let blank = Runtime.blank("XCSynthesizedEventRecord"),
              let name = Runtime.method("initWithName:interfaceOrientation:", of: blank),
              let add = Runtime.method("addPointerEventPath:", of: blank) else { return false }
        typealias Name = @convention(c) (AnyObject, Selector, NSString, Int) -> Unmanaged<AnyObject>
        typealias Add = @convention(c) (AnyObject, Selector, AnyObject) -> Void
        typealias Send = @convention(c) (AnyObject, Selector, AnyObject, @escaping @convention(block) (Bool, NSError?) -> Void) -> Void
        let record = unsafeBitCast(name.code, to: Name.self)(blank, name.selector, "manos" as NSString, 1).takeRetainedValue()
        for touch in touches {
            guard let path = touch.path(from: first) else { return false }
            unsafeBitCast(add.code, to: Add.self)(record, add.selector, path)
        }
        let done = expectation(description: "Los dedos se han ido")
        unsafeBitCast(send.code, to: Send.self)(synthesizer, send.selector, record, Runtime.whenOver(done))
        wait(for: [done], timeout: 30)
        return true
        #else
        return false
        #endif
    }
}

#if canImport(ObjectiveC)
/// What is needed to talk to the parts of XCTest that Swift does not know about.
private enum Runtime {
    static func method(_ name: String, of object: AnyObject) -> (code: IMP, selector: Selector)? {
        let selector = NSSelectorFromString(name)
        guard let method = class_getInstanceMethod(object_getClass(object), selector) else { return nil }
        return (method_getImplementation(method), selector)
    }

    /// An object that still has to be told what it is: its `init` comes next.
    static func blank(_ name: String) -> AnyObject? {
        let selector = NSSelectorFromString("alloc")
        guard let type: AnyClass = NSClassFromString(name), let method = class_getClassMethod(type, selector) else { return nil }
        typealias Alloc = @convention(c) (AnyClass, Selector) -> Unmanaged<AnyObject>
        return unsafeBitCast(method_getImplementation(method), to: Alloc.self)(type, selector).takeUnretainedValue()
    }

    /// XCTest says that it is over from a thread of its own.
    static func whenOver(_ done: XCTestExpectation) -> @convention(block) (Bool, NSError?) -> Void {
        { _, _ in done.fulfill() }
    }
}
#endif

/// A finger: where it lands and when, where it goes, if anywhere, and when it lifts.
private struct Touch {
    let from: CGPoint
    var to: CGPoint?
    let lands: Double
    /// How long it stays put before it goes, or before it lifts.
    let waits: Double
    /// How long it takes to get there.
    var travels = 0.0

    var lifts: Double { lands + waits + travels }

    var story: String {
        let start = "\(Int(from.x)),\(Int(from.y))", time = (lands * 100).rounded() / 100
        return (to.map { "\(start)→\(Int($0.x)),\(Int($0.y))" } ?? start) + " (\(time) s)"
    }

    /// Ten of them in some three seconds.
    static func burst(on screen: CGSize, above: Double, luck: inout Luck) -> [Touch] {
        var time = 0.02
        return (0..<10).map { _ in
            func anywhere(from top: Double, to bottom: Double, _ luck: inout Luck) -> CGPoint {
                CGPoint(x: screen.width * luck.number(0.05, 0.95), y: screen.height * luck.number(top, bottom))
            }
            // Below that, a finger on its way up leaves the app.
            let lowest = 0.93
            let kind = luck.number(0, 100), place = anywhere(from: above, to: lowest, &luck)
            var touch: Touch
            switch kind {
            case ..<44:
                touch = Touch(from: place, lands: time, waits: luck.number(0.02, 0.12))
            case ..<74:
                // Where the big buttons are.
                touch = Touch(from: anywhere(from: 0.76, to: lowest, &luck), lands: time, waits: luck.number(0.02, 0.12))
            case ..<79:
                // The corners, with what closes and what explains.
                let left = luck.number(0, 1) < 0.5
                touch = Touch(from: CGPoint(x: screen.width * (left ? 0.09 : 0.91), y: screen.height * max(above, 0.085)), lands: time, waits: 0.05)
            case ..<93:
                touch = Touch(from: place, to: anywhere(from: above, to: lowest, &luck), lands: time, waits: 0.02, travels: luck.number(0.08, 0.35))
            default:
                // One that holds before it goes: it lifts tiles and lenses.
                touch = Touch(from: place, to: anywhere(from: above, to: lowest, &luck), lands: time, waits: luck.number(0.5, 0.8),
                              travels: luck.number(0.2, 0.6))
            }
            // Now and then, with another hand still there.
            time = luck.number(0, 1) < 0.2 ? time + 0.04 : touch.lifts + luck.number(0.03, 0.4)
            return touch
        }
    }

    /// Those that are on the screen together, or one after another without a gap, in the order they land.
    static func sharing(_ touches: [Touch]) -> [[Touch]] {
        var groups: [[Touch]] = [], gone = 0.0
        for touch in touches.sorted(by: { $0.lands < $1.lands }) {
            if !groups.isEmpty, touch.lands < gone { groups[groups.count - 1].append(touch) } else { groups.append([touch]) }
            gone = max(gone, touch.lifts)
        }
        return groups
    }

    #if canImport(ObjectiveC)
    /// The same, as XCTest writes it down.
    /// - Parameter first: when the first of those that go with it lands.
    func path(from first: Double) -> AnyObject? {
        guard let blank = Runtime.blank("XCPointerEventPath"),
              let land = Runtime.method("initForTouchAtPoint:offset:", of: blank),
              let move = Runtime.method("moveToPoint:atOffset:", of: blank),
              let lift = Runtime.method("liftUpAtOffset:", of: blank) else { return nil }
        typealias Land = @convention(c) (AnyObject, Selector, CGPoint, Double) -> Unmanaged<AnyObject>
        typealias Move = @convention(c) (AnyObject, Selector, CGPoint, Double) -> Void
        typealias Lift = @convention(c) (AnyObject, Selector, Double) -> Void
        let finger = unsafeBitCast(land.code, to: Land.self)(blank, land.selector, from, lands - first).takeRetainedValue()
        /// Worked out the same way for the last move and for the lift: a hair's breadth before it, XCTest refuses the whole finger.
        func moment(_ share: Double) -> Double { lands - first + waits + travels * share }
        if let to {
            // From where it has landed at the end of its wait: without that, it would already be on its way, little by little.
            for step in 0...8 {
                let share = Double(step) / 8
                let point = CGPoint(x: from.x + (to.x - from.x) * share, y: from.y + (to.y - from.y) * share)
                unsafeBitCast(move.code, to: Move.self)(finger, move.selector, point, moment(share))
            }
        }
        unsafeBitCast(lift.code, to: Lift.self)(finger, lift.selector, moment(1))
        return finger
    }
    #endif
}

/// Chance that can be repeated: the same number to start with gives the same fingers.
private struct Luck {
    var state: UInt64

    mutating func number(_ low: Double, _ high: Double) -> Double {
        state &+= 0x9E37_79B9_7F4A_7C15
        var mixed = state
        mixed = (mixed ^ (mixed >> 30)) &* 0xBF58_476D_1CE4_E5B9
        mixed = (mixed ^ (mixed >> 27)) &* 0x94D0_49BB_1331_11EB
        mixed ^= mixed >> 31
        return low + (high - low) * Double(mixed >> 11) / 9_007_199_254_740_992
    }
}
