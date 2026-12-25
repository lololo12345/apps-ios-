import UIKit
import XCTest

final class RondaUITests: WatchedTestCase {
    /// `LIVE=1` (`pruebas.yml`, «vivo»): with everything moving, as on an iPhone. The rest of the time the app keeps still, so that no picture
    /// catches anything half-way; but once each thing has arrived, it has to look the same.
    private static let isLive = ProcessInfo.processInfo.environment["LIVE"] == "1"
    /// As long as La Bomba can take to go off (`BombFuse.durationRange`), and a little more. When everything keeps still, it is in no time.
    private static let fuse: TimeInterval = isLive ? 48 : 10
    /// `LETTERS=AccessibilityL` («letra»): everything takes up more, and less of it fits on the screen at once.
    private static let hasLargeLetters = !(ProcessInfo.processInfo.environment["LETTERS"] ?? "").isEmpty

    override func setUp() {
        // There, what counts is the pictures.
        continueAfterFailure = Self.isLive
    }

    /// `LOOK=light` (`pruebas.yml`, «claro») takes by day every picture that is not of the looks themselves: the CI takes nearly all of them at
    /// night, and what reads well there can be lost on white. `LETTERS=AccessibilityL` («letra») takes them with the letters of that size.
    @MainActor
    private func launch(_ extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication(), asked = ProcessInfo.processInfo.environment, letters = "-UIPreferredContentSizeCategoryName"
        app.launchArguments = ["-uiTesting"] + extra
        if Self.isLive {
            app.launchArguments.append("-film")
            Walk.stopWaitingForStillness(pause: 0.7)
        }
        if let look = asked["LOOK"], !look.isEmpty, !extra.contains("-appearance") {
            app.launchArguments += ["-appearance", look]
        }
        if let size = asked["LETTERS"], !size.isEmpty, !extra.contains(letters) {
            app.launchArguments += [letters, "UICTContentSizeCategory" + size]
        }
        app.launch()
        // `PHONE=opaco negrita` («iphone»): with some of the iPhone's own settings on. Whether it really has them.
        if let phone = asked["PHONE"], !phone.isEmpty {
            print("⚙︎ \(phone): opaco \(UIAccessibility.isReduceTransparencyEnabled), negrita \(UIAccessibility.isBoldTextEnabled),"
                + " contraste \(UIAccessibility.isDarkerSystemColorsEnabled), quieto \(UIAccessibility.isReduceMotionEnabled)")
        }
        return app
    }

    @MainActor
    private func snapshot(_ name: String, _ app: XCUIApplication, settled: Bool = false) {
        // A name just tapped sinks and comes back: with nothing else moving on screen, it must end level with its neighbours.
        if settled || Self.isLive { Thread.sleep(forTimeInterval: Self.isLive ? 1.3 : 1) }
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = name
        attachment.lifetime = .keepAlways
        add(attachment)
        if ProcessInfo.processInfo.environment["AUDIT"] == "1" { audit(name, app) }
    }

    /// `AUDIT=1` (`pruebas.yml`, «repaso»): what iOS itself finds wrong in each of these screens (words that are cut or do not grow, things too
    /// small for a finger, hard to read or without a name). It is written down and nothing else: some of it is on purpose.
    @MainActor
    private func audit(_ name: String, _ app: XCUIApplication) {
        do {
            try app.performAccessibilityAudit { issue in
                var who = ""
                if let element = issue.element, element.exists {
                    let place = element.frame
                    who = "\(element.identifier) «\(element.label)» en \(Int(place.minX)),\(Int(place.minY)) de \(Int(place.width))×\(Int(place.height))"
                }
                print("✎ \(name) | \(issue.auditType.rawValue) | \(issue.compactDescription) | \(who)")
                return true
            }
        } catch {
            print("✎ \(name) | sin repasar: \(error)")
        }
    }

    /// Opens a game from its tile and makes sure that it is that one.
    @MainActor
    private func open(_ id: String, in app: XCUIApplication) {
        let tile = app.buttons[id]
        XCTAssertTrue(tile.waitForExistence(timeout: 8), "Missing \(id)")
        bringIntoView(tile, in: app)
        let name = tile.label
        tile.tap()
        // On a cold simulator the first tap after launch is sometimes lost: one more try before failing.
        if !app.buttons["game.close"].waitForExistence(timeout: 5), tile.exists, tile.isHittable {
            tile.tap()
        }
        XCTAssertTrue(app.buttons["game.close"].waitForExistence(timeout: 5), "\(id) did not open")
        let title = app.descendants(matching: .any)["game.title"].firstMatch
        XCTAssertTrue(title.waitForExistence(timeout: 5), "\(id) has no title")
        let opened = title.label.replacingOccurrences(of: ", modo Hot", with: "")
        if !name.hasPrefix(opened) { snapshot("zz-wrong-game-\(id)", app) }
        XCTAssertTrue(name.hasPrefix(opened), "A tap on «\(name)» opened \(opened)")
    }

    /// Moves the list of games up (or down, if less than zero) by a slow finger that stops before it lets go: letting go on the move, the list
    /// flew on, and on a small iPhone it went right past the tile, up and down, every time. It drags from between the two columns.
    @MainActor
    private func slide(by distance: CGFloat, in app: XCUIApplication) {
        let finger = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: distance > 0 ? 0.85 : 0.3))
        finger.press(forDuration: 0.05, thenDragTo: finger.withOffset(CGVector(dx: 0, dy: -distance)), withVelocity: .slow, thenHoldForDuration: 0.3)
    }

    /// The whole tile on screen and the list at rest: at an edge, or while it glides, a tap can land on its neighbour.
    @MainActor
    private func bringIntoView(_ tile: XCUIElement, in app: XCUIApplication) {
        let screen = app.windows.firstMatch.frame
        // The previous game finishes shrinking back into its tile.
        Thread.sleep(forTimeInterval: 0.5)
        let top: CGFloat = 110, bottom = screen.maxY - 40
        for _ in 0..<10 {
            var place = tile.frame
            for _ in 0..<12 {
                Thread.sleep(forTimeInterval: 0.3)
                let now = tile.frame
                if now == place { break }
                place = now
            }
            if place.minY > top && place.maxY < bottom { return }
            // As far as it takes and no more.
            slide(by: min(max(place.midY - (top + bottom) / 2, -screen.height / 2), screen.height / 2), in: app)
        }
        snapshot("zz-out-of-reach", app)
        XCTFail("Cannot reach \(tile.label): it stays at \(tile.frame)")
    }

    /// However much there is in between, the title of the game stays under the clock and its last button within the screen.
    @MainActor
    private func checkFits(_ lastButton: String, _ app: XCUIApplication) {
        let screen = app.windows.firstMatch.frame
        XCTAssertGreaterThan(app.buttons["game.close"].frame.minY, screen.height < 700 ? 20 : 48, "The title is behind the clock")
        XCTAssertLessThan(app.buttons[lastButton].frame.maxY, screen.maxY, "\(lastButton) is off the screen")
    }

    /// Into Hot with the picker of the home, wherever the list is.
    @MainActor
    private func enterHot(_ app: XCUIApplication) {
        let picker = app.buttons["mode.hot"]
        XCTAssertTrue(picker.waitForExistence(timeout: 8))
        bringIntoView(picker, in: app)
        picker.tap()
        let entered = app.buttons["hot.accept"].waitForExistence(timeout: 5)
        if !entered { snapshot("zz-hot-not-entered", app) }
        XCTAssertTrue(entered, "A tap on Hot, and the home is still in \(picker.isSelected ? "Hot" : "Normal")")
    }

    /// With big letters its button starts off the screen. Left to XCTest, the list is still being brought up as the tap lands, and all the tap
    /// does is stop it.
    @MainActor
    private func acceptHot(_ app: XCUIApplication) {
        let accept = app.buttons["hot.accept"]
        bringIntoView(accept, in: app)
        accept.tap()
    }

    @MainActor
    private func close(_ app: XCUIApplication) {
        let button = app.buttons["game.close"]
        button.tap()
        // The home screen is always there, underneath: what says that a game has closed is its own button going away.
        XCTAssertTrue(button.waitForNonExistence(timeout: 8), "The game did not close")
    }

    @MainActor
    func testNormalGames() {
        let app = launch()
        XCTAssertTrue(app.buttons["game.normal.neverHave"].waitForExistence(timeout: 8))
        snapshot("01-home-normal", app)

        // Yo nunca: mark two players, next card.
        open("game.normal.neverHave", in: app)
        app.buttons["pick.Ana"].tap()
        app.buttons["pick.Leo"].tap()
        snapshot("02-never", app, settled: true)
        app.buttons["prompt.next"].tap()
        close(app)

        // ¿Quién es más probable?: countdown then pick.
        open("game.normal.mostLikely", in: app)
        app.buttons["prompt.point"].tap()
        XCTAssertTrue(app.buttons["pick.Sara"].waitForExistence(timeout: 6))
        app.buttons["pick.Sara"].tap()
        snapshot("03-most-likely", app, settled: true)
        app.buttons["prompt.next"].tap()
        close(app)

        // Verdad o trago.
        open("game.normal.truthOrDrink", in: app)
        snapshot("04-truth", app)
        app.buttons["prompt.pass"].tap()
        close(app)

        // Mayor o menor.
        open("game.normal.higherLower", in: app)
        app.buttons["hl.higher"].tap()
        snapshot("05-higher-lower", app)
        close(app)

        // El Círculo.
        open("game.normal.circle", in: app)
        app.buttons["circle.draw"].tap()
        XCTAssertTrue(app.otherElements["circle.rule"].waitForExistence(timeout: 3) || app.staticTexts.count > 0)
        snapshot("06-circle", app)
        close(app)

        // La Ruleta: spin and wait for the result.
        open("game.normal.roulette", in: app)
        app.buttons["roulette.spin"].tap()
        sleep(4)
        snapshot("07-roulette", app)
        close(app)

        // La Bomba: the category, and who was holding it as it went off.
        open("game.normal.bomb", in: app)
        snapshot("08-bomb", app)
        app.buttons["bomb.start"].tap()
        XCTAssertTrue(app.buttons["bomb.next"].waitForExistence(timeout: Self.fuse))
        snapshot("08b-bomb-exploded", app, settled: true)
        checkFits("bomb.next", app)
        close(app)

        // Duelos: choose two players and see the arena.
        open("game.normal.duels", in: app)
        app.buttons["pick.Ana"].tap()
        app.buttons["pick.Dani"].tap()
        app.buttons["duel.kind.taps"].tap()
        snapshot("09-duels-setup", app)
        app.buttons["duel.start"].tap()
        sleep(3)
        snapshot("10-duel-arena", app)
        // One touch below, and that half wins.
        app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.8)).tap()
        sleep(6)
        XCTAssertTrue(app.buttons["duel.back"].waitForExistence(timeout: 5))
        snapshot("10b-duel-end", app, settled: true)
        app.buttons["duel.back"].tap()
        close(app)

        // Scoreboard reflects the sips given during the session.
        app.buttons["home.scoreboard"].tap()
        XCTAssertTrue(app.navigationBars["Marcador"].waitForExistence(timeout: 5))
        snapshot("11-scoreboard", app)
    }

    @MainActor
    func testNewGames() {
        // With confetti, to see it in «¡Acertado!» (19).
        let app = launch(["-revealAnswers", "-showConfetti"])
        XCTAssertTrue(app.buttons["game.normal.wouldRather"].waitForExistence(timeout: 8))

        // ¿Qué prefieres?: vote, then mark the minority.
        open("game.normal.wouldRather", in: app)
        snapshot("12-would-rather", app)
        app.buttons["rather.vote"].tap()
        XCTAssertTrue(app.buttons["pick.Ana"].waitForExistence(timeout: 6))
        app.buttons["pick.Ana"].tap()
        snapshot("13-would-rather-vote", app)
        checkFits("rather.next", app)
        app.buttons["rather.next"].tap()
        close(app)

        // Paranoia: read in secret, name someone, reveal.
        open("game.normal.paranoia", in: app)
        snapshot("14-paranoia-handover", app)
        app.buttons["paranoia.read"].tap()
        XCTAssertTrue(app.buttons["paranoia.said"].waitForExistence(timeout: 4))
        snapshot("15-paranoia-secret", app)
        app.buttons["paranoia.said"].tap()
        XCTAssertTrue(app.buttons["pick.Leo"].waitForExistence(timeout: 4))
        app.buttons["pick.Leo"].tap()
        app.buttons["paranoia.reveal"].tap()
        XCTAssertTrue(app.buttons["paranoia.next"].waitForExistence(timeout: 4))
        snapshot("16-paranoia-reveal", app)
        close(app)

        // Mímica: the word, the clock, a guess.
        open("game.normal.charades", in: app)
        snapshot("17-charades-ready", app)
        app.buttons["charades.start"].tap()
        sleep(2)
        snapshot("18-charades-acting", app)
        app.buttons["charades.guessed"].tap()
        XCTAssertTrue(app.buttons["charades.next"].waitForExistence(timeout: 4))
        snapshot("19-charades-guessed", app)
        close(app)

        // The Hot versions of the new games.
        enterHot(app)
        acceptHot(app)
        open("game.hot.wouldRather", in: app)
        snapshot("24-would-rather-hot", app)
        close(app)
        open("game.hot.paranoia", in: app)
        app.buttons["paranoia.read"].tap()
        XCTAssertTrue(app.buttons["paranoia.said"].waitForExistence(timeout: 4))
        snapshot("25-paranoia-hot", app)
        close(app)
        open("game.hot.charades", in: app)
        snapshot("26-charades-hot", app)
        close(app)
    }

    @MainActor
    func testImpostorForeheadAndThermometer() {
        let app = launch(["-revealAnswers", "-round", "30"])
        XCTAssertTrue(app.buttons["game.normal.impostor"].waitForExistence(timeout: 8))

        // El Impostor: four players see their role, clues, vote, result.
        open("game.normal.impostor", in: app)
        snapshot("40-impostor-role", app)
        for _ in 0..<4 {
            XCTAssertTrue(app.buttons["impostor.seen"].waitForExistence(timeout: 4))
            app.buttons["impostor.seen"].tap()
        }
        XCTAssertTrue(app.buttons["impostor.vote"].waitForExistence(timeout: 4))
        snapshot("41-impostor-clues", app, settled: true)
        app.buttons["impostor.vote"].tap()
        XCTAssertTrue(app.buttons["pick.Ana"].waitForExistence(timeout: 4))
        app.buttons["pick.Ana"].tap()
        app.buttons["impostor.accuse"].tap()
        if app.buttons["impostor.missed"].waitForExistence(timeout: 3) {
            app.buttons["impostor.missed"].tap()
        }
        XCTAssertTrue(app.buttons["impostor.next"].waitForExistence(timeout: 4))
        snapshot("42-impostor-result", app)
        close(app)

        // En la frente: the rules, then half a minute of words (answered with the buttons), and how it went.
        open("game.normal.forehead", in: app)
        snapshot("43-forehead-ready", app)
        app.buttons["forehead.start"].tap()
        XCTAssertTrue(app.buttons["forehead.correct"].waitForExistence(timeout: 6))
        app.buttons["forehead.correct"].tap()
        sleep(1)
        app.buttons["forehead.pass"].tap()
        sleep(1)
        app.buttons["forehead.correct"].tap()
        sleep(1)
        snapshot("44-forehead-playing", app)
        XCTAssertTrue(app.buttons["forehead.next"].waitForExistence(timeout: 40))
        // The result stays there until somebody touches something. The app closed by itself a moment after it came in.
        sleep(3)
        snapshot("44b-forehead-result", app)
        app.buttons["forehead.next"].tap()
        XCTAssertTrue(app.buttons["forehead.start"].waitForExistence(timeout: 4))
        close(app)

        // Termómetro: the secret point, the guess, the reveal.
        open("game.normal.thermometer", in: app)
        snapshot("45-thermometer-handover", app)
        app.buttons["thermo.peek"].tap()
        XCTAssertTrue(app.buttons["thermo.clue"].waitForExistence(timeout: 4))
        snapshot("46-thermometer-target", app)
        app.buttons["thermo.clue"].tap()
        XCTAssertTrue(app.buttons["thermo.lock"].waitForExistence(timeout: 4))
        let dial = app.descendants(matching: .any)["thermo.dial"]
        if dial.waitForExistence(timeout: 2) {
            dial.coordinate(withNormalizedOffset: CGVector(dx: 0.78, dy: 0.35)).tap()
        }
        snapshot("47-thermometer-guess", app)
        app.buttons["thermo.lock"].tap()
        XCTAssertTrue(app.buttons["thermo.next"].waitForExistence(timeout: 4))
        snapshot("48-thermometer-reveal", app)
        close(app)

        // Hot versions.
        enterHot(app)
        acceptHot(app)
        open("game.hot.impostor", in: app)
        snapshot("49-impostor-hot", app)
        close(app)
        open("game.hot.thermometer", in: app)
        app.buttons["thermo.peek"].tap()
        XCTAssertTrue(app.buttons["thermo.clue"].waitForExistence(timeout: 4))
        snapshot("50-thermometer-hot", app)
        close(app)
        open("game.hot.forehead", in: app)
        snapshot("51-forehead-hot", app)
        close(app)
    }

    /// iOS closes a screen that has grown out of a tile with a swipe down or a pinch. With a round at stake, a hand brushing
    /// the screen as the phone goes round the table must not end it.
    @MainActor
    func testABrushNeverEndsARound() {
        let app = launch(["-revealAnswers"])
        XCTAssertTrue(app.buttons["game.normal.impostor"].waitForExistence(timeout: 8))
        open("game.normal.impostor", in: app)
        app.buttons["impostor.seen"].tap()
        XCTAssertTrue(app.buttons["impostor.seen"].waitForExistence(timeout: 4))
        app.swipeDown(velocity: .fast)
        XCTAssertTrue(app.buttons["impostor.seen"].waitForExistence(timeout: 4), "A swipe down closed the round")
        app.pinch(withScale: 0.4, velocity: -2)
        XCTAssertTrue(app.buttons["impostor.seen"].waitForExistence(timeout: 4), "A pinch closed the round")
        XCTAssertFalse(app.buttons["game.normal.impostor"].isHittable)
        close(app)
        // Everybody's fingers slide on El Dedo.
        open("game.normal.finger", in: app)
        app.swipeDown(velocity: .fast)
        app.pinch(withScale: 0.4, velocity: -2)
        XCTAssertTrue(app.buttons["game.close"].waitForExistence(timeout: 4), "Fingers closed El Dedo")
        close(app)
    }

    @MainActor
    func testJuryFingerAndConfessions() {
        let app = launch(["-revealAnswers"])
        XCTAssertTrue(app.buttons["game.normal.jury"].waitForExistence(timeout: 8))

        // Jurado secreto: four secret votes, then the results.
        open("game.normal.jury", in: app)
        snapshot("52-jury-question", app)
        app.buttons["jury.start"].tap()
        for voter in ["Ana", "Leo", "Sara", "Dani"] {
            XCTAssertTrue(app.buttons["jury.open"].waitForExistence(timeout: 4))
            app.buttons["jury.open"].tap()
            let choice = voter == "Leo" ? "pick.Ana" : "pick.Leo"
            XCTAssertTrue(app.buttons[choice].waitForExistence(timeout: 4))
            if voter == "Leo" { snapshot("53-jury-ballot", app) }
            app.buttons[choice].tap()
            app.buttons["jury.cast"].tap()
        }
        XCTAssertTrue(app.buttons["jury.next"].waitForExistence(timeout: 4))
        sleep(1)
        snapshot("54-jury-results", app)
        close(app)

        // El Dedo: four simulated fingers, then the phone picks one.
        open("game.normal.finger", in: app)
        snapshot("55-finger-empty", app)
        app.buttons["finger.simulate"].tap()
        sleep(1)
        snapshot("56-finger-waiting", app)
        XCTAssertTrue(app.buttons["finger.again"].waitForExistence(timeout: 6))
        snapshot("57-finger-chosen", app, settled: true)
        app.buttons["finger.again"].tap()
        app.buttons["finger.mode.teams"].tap()
        app.buttons["finger.simulate"].tap()
        XCTAssertTrue(app.buttons["finger.again"].waitForExistence(timeout: 6))
        snapshot("58-finger-teams", app)
        close(app)

        // Confesiones: everyone writes, then the table guesses.
        open("game.normal.confessions", in: app)
        snapshot("59-confessions-prompt", app)
        app.buttons["confess.start"].tap()
        let answers = ["Me dormí en un concierto", "Lloré con un anuncio", "Fingí estar enfermo", "Me caí en una boda"]
        for (index, answer) in answers.enumerated() {
            XCTAssertTrue(app.buttons["confess.open"].waitForExistence(timeout: 4))
            app.buttons["confess.open"].tap()
            let field = app.textFields["confess.field"]
            XCTAssertTrue(field.waitForExistence(timeout: 4))
            field.tap()
            field.typeText(answer)
            if index == 0 { snapshot("60-confessions-writing", app) }
            app.buttons["confess.send"].tap()
        }
        XCTAssertTrue(app.buttons["confess.reveal"].waitForExistence(timeout: 4))
        snapshot("61-confessions-reading", app)
        app.buttons["pick.Sara"].tap()
        app.buttons["confess.reveal"].tap()
        XCTAssertTrue(app.buttons["confess.next"].waitForExistence(timeout: 4))
        snapshot("62-confessions-revealed", app)
        close(app)

        // Hot versions.
        enterHot(app)
        acceptHot(app)
        open("game.hot.jury", in: app)
        snapshot("63-jury-hot", app)
        close(app)
        open("game.hot.confessions", in: app)
        snapshot("64-confessions-hot", app)
        close(app)
    }

    @MainActor
    func testHotSection() {
        let app = launch()
        XCTAssertTrue(app.buttons["mode.hot"].waitForExistence(timeout: 8))
        enterHot(app)
        snapshot("20-hot-consent", app)
        acceptHot(app)
        XCTAssertTrue(app.buttons["game.hot.dares"].waitForExistence(timeout: 5))
        snapshot("21-home-hot", app)

        open("game.hot.dares", in: app)
        snapshot("22-dares", app)
        app.buttons["prompt.done"].tap()
        close(app)

        open("game.hot.neverHave", in: app)
        snapshot("23-never-hot", app)
        close(app)
    }

    /// Mezcla: it asks first, and then the cards of Hot come among those of Fiesta, with their flame and their price.
    @MainActor
    func testMixingFiestaAndHot() {
        let app = launch()
        let mix = app.buttons["intensity.mix"], party = app.buttons["intensity.party"], accept = app.buttons["mixing.accept"]
        XCTAssertTrue(mix.waitForExistence(timeout: 8))
        mix.tap()
        XCTAssertTrue(accept.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.8)
        snapshot("22b-mixing-asks", app)
        // Closed without a yes, everything is as it was.
        app.buttons["mixing.close"].tap()
        XCTAssertTrue(accept.waitForNonExistence(timeout: 5))
        wait(for: [expectation(for: NSPredicate(format: "isSelected == true"), evaluatedWith: party)], timeout: 5)
        XCTAssertFalse(app.buttons["game.normal.dares"].exists)

        mix.tap()
        XCTAssertTrue(accept.waitForExistence(timeout: 5))
        bringIntoView(accept, in: app)
        accept.tap()
        XCTAssertTrue(app.buttons["game.normal.dares"].waitForExistence(timeout: 5))
        XCTAssertTrue(accept.waitForNonExistence(timeout: 5) && mix.isSelected)
        Thread.sleep(forTimeInterval: 0.8)
        snapshot("22c-mixing-home", app)

        // The first one is always of Fiesta here, and the second of Hot.
        let seal = app.descendants(matching: .any)["card.hot"]
        app.buttons["game.normal.neverHave"].tap()
        XCTAssertTrue(app.buttons["prompt.next"].waitForExistence(timeout: 5))
        XCTAssertFalse(seal.exists)
        app.buttons["prompt.next"].tap()
        XCTAssertTrue(seal.waitForExistence(timeout: 3))
        Thread.sleep(forTimeInterval: 0.6)
        snapshot("22d-mixing-never", app)
        app.buttons["game.help"].tap()
        XCTAssertTrue(app.buttons["rules.close"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.6)
        snapshot("22e-mixing-rules", app)
        app.buttons["rules.close"].tap()
        XCTAssertTrue(app.buttons["rules.close"].waitForNonExistence(timeout: 5))
        close(app)

        // A truth of Hot costs 3, and one of Fiesta 2.
        app.buttons["game.normal.truthOrDrink"].tap()
        XCTAssertTrue(app.buttons["Pasa: bebe 2"].waitForExistence(timeout: 5))
        app.buttons["prompt.done"].tap()
        XCTAssertTrue(app.buttons["Pasa: bebe 3"].waitForExistence(timeout: 3))
        Thread.sleep(forTimeInterval: 0.6)
        snapshot("22f-mixing-truth", app)
        close(app)

        for (game, skip, name) in [("wouldRather", "rather.skip", "22g-mixing-rather"), ("jury", "jury.skip", "22h-mixing-jury"),
                                   ("confessions", "confess.skip", "22i-mixing-confessions")] {
            let tile = app.buttons["game.normal.\(game)"]
            bringIntoView(tile, in: app)
            tile.tap()
            XCTAssertTrue(app.buttons[skip].waitForExistence(timeout: 5), game)
            app.buttons[skip].tap()
            Thread.sleep(forTimeInterval: 1)
            snapshot(name, app)
            close(app)
        }
        app.terminate()

        let light = launch(["-appearance", "light"])
        XCTAssertTrue(light.buttons["intensity.mix"].waitForExistence(timeout: 8))
        light.buttons["intensity.mix"].tap()
        XCTAssertTrue(light.buttons["mixing.accept"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.8)
        snapshot("22j-mixing-asks-light", light)
        light.buttons["mixing.accept"].tap()
        XCTAssertTrue(light.buttons["mixing.accept"].waitForNonExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        snapshot("22k-mixing-home-light", light)
        let dares = light.buttons["game.normal.dares"]
        bringIntoView(dares, in: light)
        dares.tap()
        XCTAssertTrue(light.buttons["prompt.done"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.6)
        snapshot("22l-mixing-dares-light", light)
    }

    /// A dare that says itself what passing costs («…(o bebe 5).») is played at that price: the badge and the button say it, the card no longer does, and
    /// it is what the scoreboard gets.
    @MainActor
    func testADareCostsWhatItSays() {
        let app = launch(["-cardsWith", "(o bebe "])
        enterHot(app)
        acceptHot(app)
        open("game.hot.dares", in: app)
        let pass = app.buttons["prompt.pass"], card = app.descendants(matching: .any)["prompt.card"].firstMatch
        var total = 0, prices: Set<Int> = []
        for round in 1...6 {
            XCTAssertTrue(pass.waitForExistence(timeout: 5))
            let price = Int(pass.label.filter(\.isNumber)) ?? 0
            // With the biggest letters it says less: «Si pasas: 5 sorbos».
            let words = NSPredicate(format: "label BEGINSWITH 'Si pasas' AND label ENDSWITH %@", " \(price) sorbos")
            let badge = app.descendants(matching: .any).matching(words).firstMatch
            XCTAssertTrue(badge.waitForExistence(timeout: 5), "The button says «\(pass.label)» and the badge doesn't")
            XCTAssertFalse(card.label.contains("bebe \(price)"), "The card still says it: \(card.label)")
            if round == 1 { snapshot("22b-dares-price", app) }
            total += price
            prices.insert(price)
            pass.tap()
            Thread.sleep(forTimeInterval: 0.8)
        }
        XCTAssertNotEqual(prices, [3], "Every one of them cost what a dare always does")
        close(app)
        let counter = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "\(total), Sorbos")).firstMatch
        XCTAssertTrue(counter.waitForExistence(timeout: 5), "The scoreboard has not got \(total)")
    }

    /// The «?» of a game: a sheet no taller than what it says, all of it in sight, and a cross to close it.
    @MainActor
    func testTheRulesOnTheirSheet() {
        let app = launch()
        let screen = app.windows.firstMatch.frame
        for (game, picture) in [("neverHave", "23b-rules"), ("impostor", "23c-rules-long")] {
            open("game.normal.\(game)", in: app)
            app.buttons["game.help"].tap()
            let cross = app.buttons["rules.close"], last = app.staticTexts["Siempre puedes pasar: nadie está obligado a nada."]
            XCTAssertTrue(cross.waitForExistence(timeout: 5))
            snapshot(picture, app, settled: true)
            // With very large letters the longest ones do not fit, and scroll.
            if !Self.hasLargeLetters {
                XCTAssertTrue(last.isHittable, "\(game): the last line cannot be seen")
                XCTAssertLessThan(screen.maxY - last.frame.maxY, 100, "\(game): there is an empty stretch under the last line")
            }
            cross.tap()
            XCTAssertTrue(cross.waitForNonExistence(timeout: 5), "\(game): the cross does not close the rules")
            close(app)
        }
    }

    @MainActor
    func testSettingsAndSoberMode() {
        let app = launch()
        XCTAssertTrue(app.buttons["home.settings"].waitForExistence(timeout: 8))
        app.buttons["home.settings"].tap()
        XCTAssertTrue(app.switches["settings.sober"].waitForExistence(timeout: 5))
        snapshot("30-settings", app)
        // The switch itself, wherever it is reported: inside the row, or as the row (then its right edge).
        let sober = app.switches["settings.sober"]
        let knob = sober.switches.firstMatch
        if knob.exists {
            knob.tap()
        } else {
            sober.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.5)).tap()
        }

        // Switch to light mode: the rest of this run (game, home, players) is in light.
        XCTAssertTrue(app.buttons["appearance.light"].waitForExistence(timeout: 5))
        app.buttons["appearance.light"].tap()
        // Liquid Glass takes a moment to adapt to the new appearance.
        Thread.sleep(forTimeInterval: 1.5)
        snapshot("33-settings-light", app)
        // Pulled down a little and let go, the sheet comes back up, whole: everything after this still finds what lies further down.
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1))
        edge.press(forDuration: 0.05, thenDragTo: edge.withOffset(CGVector(dx: 0, dy: 70)), withVelocity: .slow, thenHoldForDuration: 0.3)
        Thread.sleep(forTimeInterval: 0.8)
        XCTAssertTrue(app.switches["settings.sober"].isHittable, "The sheet has not come back")
        // The new options further down: penalties, turns, times, screen.
        app.swipeUp()
        Thread.sleep(forTimeInterval: 0.5)
        snapshot("35-settings-options", app)
        app.swipeUp()
        Thread.sleep(forTimeInterval: 0.5)
        snapshot("36-settings-more", app)
        // The two screens inside Ajustes, on their glass panes too.
        for (row, name) in [("settings.visibleGames", "37-visible-games"), ("settings.customCards", "38-custom-cards")] {
            let link = app.buttons[row]
            guard link.waitForExistence(timeout: 3), link.isHittable else { continue }
            link.tap()
            Thread.sleep(forTimeInterval: 0.8)
            snapshot(name, app)
            let back = app.navigationBars.buttons.element(boundBy: 0)
            if back.waitForExistence(timeout: 3) { back.tap() }
            Thread.sleep(forTimeInterval: 0.6)
        }
        // Invítame a un café: under -uiTesting a tip is thanked straight away (no App Store in a test run).
        let coffee = app.buttons["tip.cafe"]
        var swipes = 0
        while !(coffee.exists && coffee.isHittable) && swipes < 8 {
            app.swipeUp(velocity: .slow)
            Thread.sleep(forTimeInterval: 0.6)
            swipes += 1
        }
        XCTAssertTrue(coffee.waitForExistence(timeout: 3))
        coffee.tap()
        XCTAssertTrue(app.descendants(matching: .any)["tips.thanks"].waitForExistence(timeout: 3))
        app.swipeUp(velocity: .slow)
        Thread.sleep(forTimeInterval: 0.8)
        snapshot("39-tips-thanks", app)
        app.buttons["Listo"].tap()

        XCTAssertTrue(app.buttons["home.settings"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.5)
        snapshot("34-home-light", app)

        open("game.normal.truthOrDrink", in: app)
        snapshot("31-truth-sober", app)
        close(app)

        app.buttons["home.players"].tap()
        XCTAssertTrue(app.textFields["players.field"].waitForExistence(timeout: 5))
        snapshot("32-players", app)
    }

    /// Ajustes → Pantalla (pantalla completa, luz tenue, animaciones, ahorro automático) and
    /// Restablecer ajustes. `-lowPower` stands in for the iPhone's Low Power Mode.
    @MainActor
    func testScreenSettingsAndReset() {
        let app = launch(["-lowPower"])
        XCTAssertTrue(app.buttons["home.settings"].waitForExistence(timeout: 8))
        app.buttons["home.settings"].tap()

        let off = app.buttons["motion.off"]
        XCTAssertTrue(off.waitForExistence(timeout: 5))
        reveal(off, in: app)
        flip("settings.fullScreen", in: app)
        flip("settings.dimLights", in: app)
        off.tap()
        wait(for: [expectation(for: NSPredicate(format: "isSelected == true"), evaluatedWith: off)], timeout: 3)
        Thread.sleep(forTimeInterval: 0.5)
        snapshot("69-settings-screen", app)
        app.buttons["Listo"].tap()

        // Luz tenue and Pantalla completa in a game: no status bar, softer lights.
        XCTAssertTrue(app.buttons["home.settings"].waitForExistence(timeout: 5))
        snapshot("70-home-dim", app)
        open("game.normal.neverHave", in: app)
        snapshot("71-game-fullscreen-dim", app)
        close(app)

        // Restablecer ajustes puts everything back after a confirmation.
        app.buttons["home.settings"].tap()
        let reset = app.buttons["settings.reset"]
        XCTAssertTrue(reset.waitForExistence(timeout: 5))
        reveal(reset, in: app)
        XCTAssertTrue(reset.isEnabled)
        reset.tap()
        let confirm = app.buttons["Restablecer"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 3))
        confirm.tap()
        wait(for: [expectation(for: NSPredicate(format: "isEnabled == false"), evaluatedWith: reset)], timeout: 5)
        wait(for: [expectation(for: NSPredicate(format: "isSelected == true"), evaluatedWith: app.buttons["motion.normal"])],
             timeout: 5)
        Thread.sleep(forTimeInterval: 0.5)
        snapshot("72-settings-reset", app)
    }

    /// Ajustes → Pantalla → Efectos ligeros: the panes are painted instead of glass, and everything still reads, in the
    /// dark and in the light.
    @MainActor
    func testPaintedPanes() {
        for appearance in ["dark", "light"] {
            let app = launch(["-appearance", appearance])
            XCTAssertTrue(app.buttons["home.settings"].waitForExistence(timeout: 8))
            app.buttons["home.settings"].tap()
            let light = app.switches["settings.lightEffects"]
            reveal(light, in: app)
            flip("settings.lightEffects", in: app)
            Thread.sleep(forTimeInterval: 0.6)
            snapshot("72a-painted-settings-\(appearance)", app)
            app.buttons["Listo"].tap()
            XCTAssertTrue(app.buttons["home.settings"].waitForExistence(timeout: 5))
            Thread.sleep(forTimeInterval: 0.6)
            snapshot("72b-painted-home-\(appearance)", app)
            open("game.normal.neverHave", in: app)
            app.buttons["pick.Ana"].tap()
            Thread.sleep(forTimeInterval: 0.4)
            snapshot("72c-painted-card-\(appearance)", app)
            close(app)
            app.terminate()
        }
    }

    /// Held near the bottom of the screen, the list goes on under a tile until its end, and the first game becomes the last one; held near the
    /// top, it goes all the way back.
    @MainActor
    func testReorderPastTheEdge() {
        let app = launch()
        let never = app.buttons["game.normal.neverHave"], truth = app.buttons["game.normal.truthOrDrink"], roulette = app.buttons["game.normal.roulette"]
        XCTAssertTrue(never.waitForExistence(timeout: 8) && truth.waitForExistence(timeout: 3))
        Thread.sleep(forTimeInterval: 1.2)
        // A small iPhone shows less of the list, and there these heights are further from the edges, where it goes slower. With very large letters
        // there is much more of it to go through.
        let time: TimeInterval = app.windows.firstMatch.frame.height < 700 || Self.hasLargeLetters ? 9 : 4
        func carry(to height: CGFloat) {
            never.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                .press(forDuration: 1.2, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: height)), withVelocity: .default,
                       thenHoldForDuration: time)
            XCTAssertTrue(never.waitForExistence(timeout: 5), "The tile did not come back")
            Thread.sleep(forTimeInterval: 1.2)
        }
        let first = never.frame
        carry(to: 0.95)
        XCTAssertTrue(roulette.exists)
        snapshot("68c-home-carried-down", app)
        XCTAssertGreaterThan(never.frame.minY, roulette.frame.minY - 4, "Yo nunca did not reach the last place")
        XCTAssertLessThan(truth.frame.maxY, 0, "The list did not go down")
        carry(to: 0.1)
        snapshot("68d-home-carried-up", app)
        XCTAssertLessThan(never.frame.minY, truth.frame.minY, "Yo nunca did not come back to the first place")
        XCTAssertEqual(never.frame.minX, first.minX, accuracy: 4)
    }

    /// A game held and dragged onto another one takes its place on the home screen, and stays there. Ajustes → Juegos visibles shows the same
    /// order, its rows can be moved the same way and «Orden original» puts the app's own back.
    @MainActor
    func testReorderGames() {
        let app = launch()
        let never = app.buttons["game.normal.neverHave"]
        let truth = app.buttons["game.normal.truthOrDrink"]
        XCTAssertTrue(never.waitForExistence(timeout: 8) && truth.waitForExistence(timeout: 3))
        // The tiles finish coming in before one is picked up.
        Thread.sleep(forTimeInterval: 1.2)
        // With big letters the second row starts at the very edge of the screen, and a finger that goes up from there means «home» to iOS.
        let below = truth.frame.maxY - (app.windows.firstMatch.frame.maxY - 60)
        if below > 0 {
            slide(by: below, in: app)
            Thread.sleep(forTimeInterval: 0.8)
        }
        let first = never.frame
        XCTAssertLessThan(first.minY, truth.frame.minY)
        truth.press(forDuration: 1.2, thenDragTo: never, withVelocity: .slow, thenHoldForDuration: 1.0)
        // Verdad o trago takes the first place (top left) and Yo nunca makes room. While it is in the air its place is empty, for the tests too.
        XCTAssertTrue(truth.waitForExistence(timeout: 5), "The tile did not come back")
        XCTAssertFalse(app.buttons["game.close"].exists, "Letting go of the tile opened its game")
        var tries = 0
        while abs(truth.frame.minY - first.minY) > 4 && tries < 25 {
            Thread.sleep(forTimeInterval: 0.2)
            tries += 1
        }
        if abs(truth.frame.minY - first.minY) > 4 { snapshot("zz-reorder-not-taken", app) }
        XCTAssertEqual(truth.frame.minY, first.minY, accuracy: 4)
        XCTAssertEqual(truth.frame.minX, first.minX, accuracy: 4)
        XCTAssertLessThan(never.frame.minY, first.minY + 4)
        Thread.sleep(forTimeInterval: 0.6)
        snapshot("68a-home-reordered", app)

        // The same order in Ajustes → Juegos visibles, until «Orden original».
        app.buttons["home.settings"].tap()
        let visible = app.buttons["settings.visibleGames"]
        XCTAssertTrue(visible.waitForExistence(timeout: 5))
        reveal(visible, in: app)
        visible.tap()
        let neverRow = app.switches["visible.neverHave"]
        let truthRow = app.switches["visible.truthOrDrink"]
        XCTAssertTrue(neverRow.waitForExistence(timeout: 5) && truthRow.waitForExistence(timeout: 3))
        XCTAssertLessThan(truthRow.frame.minY, neverRow.frame.minY)
        Thread.sleep(forTimeInterval: 0.5)
        snapshot("68b-visible-order", app)
        // A row goes where the finger takes it too: down here, which is also how a sheet is closed, and neither the sheet nor its list move.
        let daresRow = app.switches["visible.dares"]
        let top = truthRow.frame.minY, isShown = truthRow.value as? String
        // By its name: pressed as a whole, a switch is pressed on the switch itself, which keeps its finger to be slid.
        let name = CGVector(dx: 0.3, dy: 0.5)
        truthRow.coordinate(withNormalizedOffset: name)
            .press(forDuration: 1.2, thenDragTo: daresRow.coordinate(withNormalizedOffset: name), withVelocity: .slow, thenHoldForDuration: 0.6)
        XCTAssertTrue(truthRow.waitForExistence(timeout: 5), "The row did not come back")
        Thread.sleep(forTimeInterval: 0.6)
        if truthRow.frame.minY <= daresRow.frame.minY { snapshot("zz-row-not-moved", app) }
        XCTAssertEqual(neverRow.frame.minY, top, accuracy: 2)
        XCTAssertGreaterThan(truthRow.frame.minY, daresRow.frame.minY)
        XCTAssertLessThan(truthRow.frame.minY, app.switches["visible.impostor"].frame.minY)
        // Its switch stays as it was.
        XCTAssertEqual(truthRow.value as? String, isShown)
        let reset = app.buttons["visible.resetOrder"]
        reveal(reset, in: app)
        XCTAssertTrue(reset.isEnabled)
        reset.tap()
        wait(for: [expectation(for: NSPredicate(format: "isEnabled == false"), evaluatedWith: reset)], timeout: 5)
        XCTAssertLessThan(neverRow.frame.minY, truthRow.frame.minY)
        let back = app.navigationBars.buttons.element(boundBy: 0)
        if back.waitForExistence(timeout: 3) { back.tap() }
        XCTAssertTrue(app.buttons["Listo"].waitForExistence(timeout: 5))
        app.buttons["Listo"].tap()
        XCTAssertTrue(never.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.8)
        XCTAssertLessThan(never.frame.minY, truth.frame.minY)

        // Held at the bottom of the screen, the list goes on under it: the first game reaches places that were out of sight.
        let far = app.buttons["game.normal.forehead"]
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.95))
        never.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            .press(forDuration: 1.2, thenDragTo: edge, withVelocity: .slow, thenHoldForDuration: 3)
        XCTAssertTrue(never.waitForExistence(timeout: 5) && far.waitForExistence(timeout: 3))
        Thread.sleep(forTimeInterval: 0.6)
        snapshot("68c-home-carried-far", app)
        XCTAssertGreaterThan(never.frame.minY, far.frame.minY, "The list did not go on")
        XCTAssertTrue(app.windows.firstMatch.frame.contains(CGPoint(x: never.frame.midX, y: never.frame.midY)), "It isn't where it was let go")
    }

    /// The glass lens follows the finger: dragged from one option to another, it settles there (on the home screen
    /// and inside the scrolling Ajustes sheet). Then Mis cartas takes a whole pasted list and splits it into cards.
    @MainActor
    func testDragLensAndPasteList() {
        let app = launch()
        let soft = app.buttons["intensity.soft"]
        let party = app.buttons["intensity.party"]
        XCTAssertTrue(party.waitForExistence(timeout: 8))
        // The first test of the run opens the app on a cold simulator: the home finishes coming in before the drag.
        Thread.sleep(forTimeInterval: 1.5)
        let (from, to) = party.isSelected ? (party, soft) : (soft, party)
        drag(from, to: to)
        drag(to, to: from)

        app.buttons["home.settings"].tap()
        let dark = app.buttons["appearance.dark"]
        let system = app.buttons["appearance.system"]
        XCTAssertTrue(dark.waitForExistence(timeout: 5))
        drag(dark, to: system)
        drag(system, to: dark)

        let cards = app.buttons["settings.customCards"]
        reveal(cards, in: app)
        cards.tap()
        let paste = app.buttons["custom.paste"]
        XCTAssertTrue(paste.waitForExistence(timeout: 5))
        paste.tap()
        let editor = app.textViews["paste.text"]
        XCTAssertTrue(editor.waitForExistence(timeout: 5))
        editor.tap()
        // A list as it comes from a chat: a title, numbers, one card twice and a goodbye.
        // One line after another: all at once, a slow Mac hands over so many letters together that the app takes them for a pasted list and puts the
        // keyboard away.
        let lines = ["Aqui tienes unas preguntas:\n", "1. Yo nunca he ido a Ibiza\n", "2. Yo nunca he mentido a mi madre\n",
                     "3. He bailado encima de una mesa\n", "4) Yo nunca he ido a Ibiza?\n", "A beber!"]
        for line in lines { editor.typeText(line) }
        // The simulator's keyboard loses a letter now and then, the first time it comes up: with other words, other cards.
        XCTAssertEqual(editor.value as? String, lines.joined(), "Not what was typed")
        let add = app.buttons["paste.add"]
        wait(for: [expectation(for: NSPredicate(format: "label == %@", "Añadir 3"), evaluatedWith: add)], timeout: 5)
        // The simulator's first keyboard shows a tip instead of the keys (and of the bar above them): close it.
        let tip = app.buttons["Continue"]
        if tip.waitForExistence(timeout: 1) { tip.tap() }
        // The keyboard's own button puts it away, so the preview of the new cards shows.
        let hideKeyboard = app.buttons["paste.hideKeyboard"]
        if hideKeyboard.waitForExistence(timeout: 2) { hideKeyboard.tap() }
        XCTAssertTrue(app.descendants(matching: .any)["paste.preview"].waitForExistence(timeout: 3))
        Thread.sleep(forTimeInterval: 0.6)
        snapshot("73-paste-list", app)
        add.tap()
        XCTAssertTrue(app.staticTexts["Añadidas 3 cartas. 1 repetida se ha quitado."].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.5)
        snapshot("74-custom-pasted", app)
    }

    /// Presses an option's lens, slides it onto another and lets go there.
    @MainActor
    private func drag(_ from: XCUIElement, to target: XCUIElement) {
        from.press(forDuration: 0.25, thenDragTo: target)
        // From dark to light everything on the screen is painted again: only to ask about the option, the simulator has taken over two seconds.
        wait(for: [expectation(for: NSPredicate(format: "isSelected == true"), evaluatedWith: target)], timeout: 10)
        Thread.sleep(forTimeInterval: 0.4)
    }

    /// Scrolls Ajustes until the element can be tapped.
    @MainActor
    private func reveal(_ element: XCUIElement, in app: XCUIApplication) {
        var swipes = 0
        while !(element.exists && element.isHittable) && swipes < 10 {
            app.swipeUp(velocity: .slow)
            Thread.sleep(forTimeInterval: 0.6)
            swipes += 1
        }
        XCTAssertTrue(element.isHittable, "Cannot reach \(element)")
        // Let the scroll come to rest: a tap while it glides lands on the neighbour row.
        Thread.sleep(forTimeInterval: 0.4)
    }

    /// Flips a settings switch: the switch itself, wherever it is reported (inside the row, or as the row).
    @MainActor
    private func flip(_ id: String, in app: XCUIApplication) {
        let row = app.switches[id]
        XCTAssertTrue(row.waitForExistence(timeout: 3), "Missing \(id)")
        let knob = row.switches.firstMatch
        if knob.exists {
            knob.tap()
        } else {
            row.coordinate(withNormalizedOffset: CGVector(dx: 0.94, dy: 0.5)).tap()
        }
    }

    /// Opens Ajustes and scrolls until the four tips are on screen (disabled buttons included).
    @MainActor
    private func openTips(_ app: XCUIApplication) {
        XCTAssertTrue(app.buttons["home.settings"].waitForExistence(timeout: 8))
        app.buttons["home.settings"].tap()
        XCTAssertTrue(app.switches["settings.sober"].waitForExistence(timeout: 5))
        let last = app.buttons["tip.crack"]
        let screen = app.windows.firstMatch.frame
        var swipes = 0
        while !(last.exists && screen.contains(last.frame)) && swipes < 10 {
            app.swipeUp(velocity: .slow)
            Thread.sleep(forTimeInterval: 0.6)
            swipes += 1
        }
        XCTAssertTrue(last.exists)
        Thread.sleep(forTimeInterval: 0.6)
    }

    @MainActor
    func testTipsWithoutStore() {
        // What a copy installed outside the App Store shows: reference prices on clear glass.
        let app = launch(["-tips", "unavailable"])
        openTips(app)
        XCTAssertFalse(app.buttons["tips.retry"].exists)
        snapshot("65-tips-unavailable", app)
        // A tap never does nothing: it says why Apple can't charge here.
        app.buttons["tip.cafe"].tap()
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 5))
        XCTAssertTrue(alert.staticTexts["Ahora no se puede invitar"].exists)
        snapshot("75-tips-why", app)
        // The button and its label both carry the identifier: the first of them.
        alert.buttons["Vale"].firstMatch.tap()
        let closed = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: alert)
        wait(for: [closed], timeout: 8)
        XCTAssertFalse(app.descendants(matching: .any)["tips.thanks"].exists)
        app.terminate()

        // No connection: «Volver a intentarlo» is there, and tapping a tip asks the App Store again and buys it.
        let offline = launch(["-tips", "offline"])
        openTips(offline)
        let retry = offline.buttons["tips.retry"]
        XCTAssertTrue(retry.waitForExistence(timeout: 3))
        snapshot("66-tips-offline", offline)
        offline.buttons["tip.cafe"].tap()
        XCTAssertTrue(offline.descendants(matching: .any)["tips.thanks"].waitForExistence(timeout: 5))
        // The retry row fades out: waited for, not checked on the spot.
        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: retry)
        wait(for: [gone], timeout: 5)
        letTheConfettiLand()
        let tiles = tipTiles(offline)
        bringIntoView(tiles[2], in: offline)
        let before = tiles.map(light)
        // A second tip: the thank-you row counts it.
        tiles[2].tap()
        letTheConfettiLand()
        snapshot("67-tips-twice", offline)
        checkLight(of: tiles, before)
    }

    /// One invitation after another, with somebody who takes their time to look at Apple's sheet. Meanwhile the rest of the menu waits, a little
    /// faded, and then it is as bright as before: once, the one that had been tapped first stayed faded for good.
    @MainActor
    func testTipsOneAfterAnother() {
        let app = launch(["-tips", "slow"])
        openTips(app)
        let tiles = tipTiles(app)
        // With everything in motion («vivo») it was one in three that left a tile behind: there, many more.
        let taps = Self.isLive ? [0, 2, 1, 3, 0, 2, 1, 3] : [0, 2]
        for (step, tapped) in taps.enumerated() {
            // All of it in sight before it is tapped: otherwise iOS moves the list to reach it, and what shows of the others is another part of them.
            bringIntoView(tiles[tapped], in: app)
            let before = tiles.map(light)
            tiles[tapped].tap()
            if step < 2 { snapshot("67a-tips-waiting-\(step + 1)", app) }
            let answered = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: tiles[1])
            wait(for: [answered], timeout: 20)
            letTheConfettiLand()
            if step < 2 { snapshot("67b-tips-given-\(step + 1)", app) }
            checkLight(of: tiles, before)
        }
    }

    @MainActor
    private func tipTiles(_ app: XCUIApplication) -> [XCUIElement] {
        ["cafe", "churros", "ronda", "crack"].map { app.buttons["tip.\($0)"].firstMatch }
    }

    @MainActor
    private func letTheConfettiLand() { Thread.sleep(forTimeInterval: Self.isLive ? 3 : 0.8) }

    /// How much light there is in what an element shows right now, on average: from 0 to 1.
    @MainActor
    private func light(of element: XCUIElement) -> Double { Look(element.screenshot().image)?.light ?? 0 }

    @MainActor
    private func checkLight(of elements: [XCUIElement], _ before: [Double]) {
        // With very large letters they don't all fit on the screen: one that couldn't be seen before has nothing to be compared with.
        let seen = zip(elements, before).filter { $0.1 > 0.02 }
        XCTAssertGreaterThanOrEqual(seen.count, Self.hasLargeLetters ? 1 : elements.count)
        for (element, was) in seen {
            let now = light(of: element)
            print("☀︎ \(element.label): \((was * 1000).rounded() / 1000) → \((now * 1000).rounded() / 1000)")
            XCTAssertEqual(now, was, accuracy: 0.02, "«\(element.label)» does not look as bright as before")
        }
    }

    /// The lens as it looks while dragged: a bubble of clear glass, bigger than the track, under the option.
    @MainActor
    func testLiftedLens() {
        let app = launch(["-liftLens"])
        XCTAssertTrue(app.buttons["mode.normal"].waitForExistence(timeout: 8))
        Thread.sleep(forTimeInterval: 0.5)
        snapshot("76-lens-lifted", app)
        app.buttons["home.settings"].tap()
        XCTAssertTrue(app.buttons["appearance.dark"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.6)
        snapshot("77-lens-lifted-settings", app)
        app.terminate()

        let light = launch(["-liftLens", "-appearance", "light"])
        XCTAssertTrue(light.buttons["mode.normal"].waitForExistence(timeout: 8))
        Thread.sleep(forTimeInterval: 0.5)
        snapshot("78-lens-lifted-light", light)
    }

    @MainActor
    func testFirstRunFlow() {
        let app = launch(["-freshInstall"])
        XCTAssertTrue(app.buttons["age.adult"].waitForExistence(timeout: 8))
        snapshot("00-age-gate", app)
        app.buttons["age.adult"].tap()

        // Cómo se juega: a swipe and «Siguiente» both turn the page; the last button goes on to the players.
        let dots = app.descendants(matching: .any)["tutorial.dots"]
        XCTAssertTrue(dots.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.6)
        snapshot("79-tutorial-1", app)
        app.swipeLeft()
        onPage(2, dots)
        snapshot("80-tutorial-2", app)
        for (page, name) in [(3, "81-tutorial-3"), (4, "82-tutorial-4"), (5, "83-tutorial-5")] {
            app.buttons["tutorial.next"].tap()
            onPage(page, dots)
            snapshot(name, app)
        }
        app.buttons["tutorial.start"].tap()

        // Return seats each player and the field waits for the next one. A name that is already there stays, to be fixed.
        let field = app.textFields["players.field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        field.tap()
        for name in ["Ana", "Leo", "Sara", "Dani"] { field.typeText(name + "\n") }
        // With big letters what comes after it goes on a line of its own.
        let count = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "4 jugadores")).firstMatch
        XCTAssertTrue(count.waitForExistence(timeout: 4))
        Thread.sleep(forTimeInterval: 0.6)
        // The last one to sit down can be seen, whatever the keyboard takes up: under the field and above the button.
        let last = app.staticTexts["Dani"]
        XCTAssertTrue(last.exists)
        XCTAssertGreaterThan(last.frame.minY, field.frame.maxY)
        XCTAssertLessThan(last.frame.maxY, app.buttons["players.start"].frame.minY)
        snapshot("85-players-keyboard", app)
        field.typeText("Ana\n")
        XCTAssertTrue(app.staticTexts["Ese nombre ya está o no es válido."].waitForExistence(timeout: 4))
        snapshot("85-players-return", app)
        XCTAssertTrue(app.buttons["players.start"].isEnabled)
        app.buttons["players.start"].tap()
        XCTAssertTrue(app.buttons["home.settings"].waitForExistence(timeout: 8))
    }

    /// The welcome pages in light mode, for someone under 18 (points, no Hot), and again from Ajustes.
    @MainActor
    func testTutorialLightMinorAndFromSettings() {
        let app = launch(["-freshInstall", "-appearance", "light"])
        XCTAssertTrue(app.buttons["age.minor"].waitForExistence(timeout: 8))
        app.buttons["age.minor"].tap()
        let dots = app.descendants(matching: .any)["tutorial.dots"]
        XCTAssertTrue(dots.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.6)
        snapshot("84-tutorial-light-1", app)
        for page in 2...5 {
            app.buttons["tutorial.next"].tap()
            onPage(page, dots)
            if page == 3 { snapshot("85-tutorial-light-minor-3", app) }
            if page == 4 { snapshot("86-tutorial-light-minor-4", app) }
        }
        app.buttons["tutorial.start"].tap()
        let field = app.textFields["players.field"]
        XCTAssertTrue(field.waitForExistence(timeout: 5))
        // The home of somebody under 18: nothing to choose in Normal (Fiesta is for adults), and Hot is locked.
        field.tap()
        for name in ["Ana", "Leo", "Sara"] { field.typeText(name + "\n") }
        app.buttons["players.start"].tap()
        XCTAssertTrue(app.buttons["mode.hot"].waitForExistence(timeout: 8))
        XCTAssertTrue(app.buttons["game.normal.neverHave"].waitForExistence(timeout: 8))
        XCTAssertFalse(app.buttons["intensity.party"].exists)
        snapshot("86-home-light-minor", app)
        app.buttons["mode.hot"].tap()
        XCTAssertTrue(app.staticTexts["El apartado Hot es solo para mayores de edad."].waitForExistence(timeout: 5))
        snapshot("86-hot-light-locked", app)
        app.terminate()

        // Ajustes → Ayuda → Cómo se juega opens the same pages; «Cerrar» goes back to Ajustes.
        let again = launch()
        XCTAssertTrue(again.buttons["home.settings"].waitForExistence(timeout: 8))
        again.buttons["home.settings"].tap()
        let row = again.buttons["settings.tutorial"]
        XCTAssertTrue(row.waitForExistence(timeout: 5))
        reveal(row, in: again)
        row.tap()
        let skip = again.buttons["tutorial.skip"]
        XCTAssertTrue(skip.waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.6)
        snapshot("87-tutorial-from-settings", again)
        skip.tap()
        XCTAssertTrue(again.buttons["settings.tutorial"].waitForExistence(timeout: 5))
    }

    /// With only two players, the games that need three stay on the home screen, faded and locked.
    @MainActor
    func testTwoPlayersHome() {
        let app = launch(["-twoPlayers"])
        let locked = app.buttons["game.normal.mostLikely"]
        XCTAssertTrue(locked.waitForExistence(timeout: 8))
        XCTAssertFalse(locked.isEnabled)
        XCTAssertTrue(app.buttons["game.normal.neverHave"].isEnabled)
        Thread.sleep(forTimeInterval: 0.6)
        snapshot("99-two-players", app)

        // The list down a little, and into Hot: its warning is shorter than the screen, and nothing above it may jump.
        let picker = app.buttons["mode.hot"]
        let atTheTop = picker.frame.minY
        let finger = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.7))
        finger.press(forDuration: 0.05, thenDragTo: finger.withOffset(CGVector(dx: 0, dy: -80)), withVelocity: .slow, thenHoldForDuration: 0.3)
        Thread.sleep(forTimeInterval: 0.6)
        let place = picker.frame.minY
        XCTAssertLessThan(place, atTheTop - 30, "The list has not moved")
        picker.tap()
        XCTAssertTrue(app.buttons["hot.accept"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 1)
        snapshot("100-hot-from-below", app)
        XCTAssertEqual(picker.frame.minY, place, accuracy: 1, "The header has jumped")
        app.buttons["mode.normal"].tap()
        Thread.sleep(forTimeInterval: 0.8)

        // What goes up behind the clock melts into the night.
        app.swipeUp(velocity: .slow)
        Thread.sleep(forTimeInterval: 0.8)
        snapshot("100-home-scrolled", app)
        app.terminate()

        let light = launch(["-twoPlayers", "-appearance", "light"])
        XCTAssertTrue(light.buttons["game.normal.mostLikely"].waitForExistence(timeout: 8))
        Thread.sleep(forTimeInterval: 0.6)
        snapshot("99-two-players-light", light)
        light.swipeUp(velocity: .slow)
        Thread.sleep(forTimeInterval: 0.8)
        snapshot("100-home-scrolled-light", light)
    }

    /// Eight players with names as long as the app allows (16 letters), the longest cards of each game and the largest text size before the
    /// accessibility ones: nothing may be cut or overlap.
    @MainActor
    func testLongNamesAndLargeText() {
        let app = launch(["-longNames", "-longCards", "-revealAnswers", "-round", "30",
                          "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"])
        XCTAssertTrue(app.buttons["game.normal.neverHave"].waitForExistence(timeout: 8))
        Thread.sleep(forTimeInterval: 0.6)
        snapshot("88-long-home", app)

        // Big text makes the tiles taller: each game is checked to be the one asked for.
        open("game.normal.neverHave", in: app)
        app.buttons["pick.Maximiliano José"].tap()
        app.buttons["pick.Guadalupe Sofía"].tap()
        snapshot("89-long-never", app, settled: true)
        app.buttons["prompt.next"].tap()
        close(app)

        open("game.normal.truthOrDrink", in: app)
        snapshot("90-long-truth", app)
        app.buttons["prompt.pass"].tap()
        close(app)

        open("game.normal.paranoia", in: app)
        snapshot("91-long-paranoia", app)
        close(app)

        open("game.normal.duels", in: app)
        app.buttons["pick.Maximiliano José"].tap()
        app.buttons["pick.Guadalupe Sofía"].tap()
        snapshot("92-long-duels", app, settled: true)
        close(app)

        // The screens with the most on them: the names, a question and all that goes with it.
        open("game.normal.wouldRather", in: app)
        app.buttons["rather.vote"].tap()
        XCTAssertTrue(app.buttons["rather.next"].waitForExistence(timeout: 8))
        snapshot("92b-long-would-rather", app, settled: true)
        checkFits("rather.next", app)
        // What is at stake chooses its room first. The sign under it had taken twice what it needs, and the two options were cut. What iOS says that
        // they measure ends with their glow, some fifty points under them: the question comes 26 later, and it was 76 with the mistake.
        let options = app.descendants(matching: .any)["rather.card"].frame, question = app.staticTexts["¿Quién ha quedado en minoría?"].frame
        print("✔ ¿Qué prefieres?: las opciones en \(options) y la pregunta en \(question)")
        XCTAssertTrue(question.minY - options.maxY < 50 || options.height > 390,
                      "\(options.height) for the two options, and \(question.minY - options.maxY) for the sign under them")
        close(app)

        open("game.normal.jury", in: app)
        app.buttons["jury.start"].tap()
        XCTAssertTrue(app.buttons["jury.open"].waitForExistence(timeout: 5))
        app.buttons["jury.open"].tap()
        XCTAssertTrue(app.buttons["jury.cast"].waitForExistence(timeout: 5))
        snapshot("92c-long-jury", app, settled: true)
        checkFits("jury.cast", app)
        close(app)

        open("game.normal.bomb", in: app)
        let category = app.staticTexts["bomb.category"]
        XCTAssertTrue(category.waitForExistence(timeout: 5))
        let whole = category.frame.height
        app.buttons["bomb.start"].tap()
        XCTAssertTrue(app.buttons["bomb.next"].waitForExistence(timeout: Self.fuse))
        snapshot("92d-long-bomb", app, settled: true)
        checkFits("bomb.next", app)
        // On as many lines as before, a little smaller at most: with all the names under it, it ended in «…» on a single one.
        XCTAssertGreaterThan(category.frame.height, whole * 0.6, "The names have cut the category")
        close(app)

        open("game.normal.roulette", in: app)
        app.buttons["roulette.spin"].tap()
        sleep(4)
        snapshot("93-long-roulette", app)
        close(app)

        open("game.normal.impostor", in: app)
        snapshot("94-long-impostor", app)
        close(app)

        // The longest words of all, in huge letters: each one whole on its line.
        open("game.normal.charades", in: app)
        snapshot("94b-long-charades", app)
        close(app)

        open("game.normal.forehead", in: app)
        app.buttons["forehead.start"].tap()
        XCTAssertTrue(app.buttons["forehead.correct"].waitForExistence(timeout: 6))
        snapshot("94c-long-forehead", app)
        for answer in ["correct", "correct", "pass", "correct", "pass"] {
            app.buttons["forehead.\(answer)"].tap()
            sleep(1)
        }
        XCTAssertTrue(app.buttons["forehead.next"].waitForExistence(timeout: 40))
        snapshot("94d-long-forehead-result", app, settled: true)
        checkFits("forehead.next", app)
        close(app)

        app.buttons["home.scoreboard"].tap()
        XCTAssertTrue(app.navigationBars["Marcador"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.6)
        snapshot("95-long-scoreboard", app)
        app.buttons["Cerrar"].tap()

        XCTAssertTrue(app.buttons["home.settings"].waitForExistence(timeout: 5))
        app.buttons["home.settings"].tap()
        XCTAssertTrue(app.switches["settings.sober"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.6)
        snapshot("96-long-settings", app)
        app.swipeUp()
        Thread.sleep(forTimeInterval: 0.6)
        snapshot("97-long-settings-more", app)
        app.buttons["Listo"].tap()

        XCTAssertTrue(app.buttons["home.players"].waitForExistence(timeout: 5))
        app.buttons["home.players"].tap()
        XCTAssertTrue(app.textFields["players.field"].waitForExistence(timeout: 5))
        Thread.sleep(forTimeInterval: 0.6)
        snapshot("98-long-players", app)
    }

    /// Waits until the page dots say `page` of 5, then for the slide to settle.
    @MainActor
    private func onPage(_ page: Int, _ dots: XCUIElement) {
        wait(for: [expectation(for: NSPredicate(format: "value == %@", "\(page) de 5"), evaluatedWith: dots)], timeout: 5)
        Thread.sleep(forTimeInterval: 0.8)
    }
}
