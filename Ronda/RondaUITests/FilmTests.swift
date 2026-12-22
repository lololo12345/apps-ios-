import XCTest

/// Not a check but a walk through the app, moving like the real one, to be recorded on video (`.github/workflows/film.yml`).
/// It is how the transitions are looked at frame by frame without an iPhone at hand. Skipped in every other run.
final class FilmTests: XCTestCase {
    override func setUpWithError() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["FILM"] == "1", "Solo cuando se graba")
        continueAfterFailure = true
    }

    @MainActor
    func testFilm() {
        Self.stopWaitingForStillness()
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-film", "-freshInstall"]
        app.launch()
        rest(2.5)
        firstRun(app)
        app.terminate()

        app.launchArguments = ["-uiTesting", "-film", "-revealAnswers"]
        app.launch()
        // The entrance, and the icons saying hello.
        rest(4)

        // The list, slowly: the tiles at both edges of the screen.
        app.swipeUp(velocity: .slow)
        rest(1)
        app.swipeDown(velocity: .slow)
        rest(1.5)

        play("game.normal.neverHave", in: app) {
            tap("pick.Ana", app, then: 0.5)
            tap("prompt.next", app)
            tap("prompt.next", app)
        }
        play("game.normal.impostor", in: app) {
            for _ in 0..<4 { tap("impostor.seen", app, then: 0.9) }
            tap("impostor.vote", app)
            tap("pick.Leo", app, then: 0.4)
            tap("impostor.accuse", app, then: 2)
            if app.buttons["impostor.missed"].exists { tap("impostor.missed", app, then: 2) }
            // The card that leaves must keep its own word.
            tap("impostor.next", app, then: 2)
        }

        tap("mode.hot", app)
        tap("hot.accept", app, then: 2.5)
        tap("mode.normal", app, then: 2)
        tap("intensity.soft", app, then: 1)
        tap("intensity.party", app, then: 1)

        tap("home.settings", app, then: 2)
        tap("appearance.light", app, then: 1.5)
        tap("appearance.dark", app, then: 1.5)
        app.swipeUp(velocity: .slow)
        rest(1)
        tap("Listo", app)
        tap("home.scoreboard", app, then: 2.5)
        tap("Cerrar", app)

        play("game.normal.thermometer", in: app) {
            tap("thermo.skip", app)
            tap("thermo.peek", app, then: 2)
            tap("thermo.clue", app)
            tap("thermo.lock", app, then: 2)
            tap("thermo.next", app, then: 1.5)
        }
        play("game.normal.finger", in: app) {
            tap("finger.simulate", app, then: 4.5)
            tap("finger.again", app)
        }
        play("game.normal.wouldRather", in: app) {
            tap("rather.skip", app)
            tap("rather.vote", app, then: 3)
            tap("rather.next", app)
        }
        play("game.normal.charades", in: app) {
            tap("charades.skip", app)
            tap("charades.start", app, then: 2)
            tap("charades.guessed", app, then: 2.5)
            tap("charades.next", app)
        }
        play("game.normal.circle", in: app) {
            for _ in 0..<3 { tap("circle.draw", app) }
        }
        play("game.normal.higherLower", in: app) {
            for _ in 0..<3 { tap("hl.higher", app) }
        }
        play("game.normal.roulette", in: app) {
            tap("roulette.spin", app, then: 6)
        }
        play("game.normal.duels", in: app) {
            tap("duel.kind.taps", app, then: 0.8)
            tap("duel.kind.reflex", app, then: 0.8)
        }
        rest(1)
    }

    /// The first time the app opens: the age question, the pages that explain it and the players' names.
    @MainActor
    private func firstRun(_ app: XCUIApplication) {
        tap("age.adult", app, then: 2)
        app.swipeLeft()
        rest(2)
        for _ in 0..<3 { tap("tutorial.next", app, then: 2) }
        tap("tutorial.start", app, then: 1.5)
        let field = app.textFields["players.field"]
        guard field.waitForExistence(timeout: 6) else { return XCTFail("Falta players.field") }
        field.tap()
        rest(0.8)
        for name in ["Ana", "Leo", "Sara"] {
            field.typeText(name + "\n")
            rest(0.8)
        }
        // Long enough to see the home screen settle after its first entrance.
        tap("players.start", app, then: 7)
    }

    // MARK: - Hands

    @MainActor
    private func rest(_ seconds: Double) { Thread.sleep(forTimeInterval: seconds) }

    @MainActor
    private func tap(_ id: String, _ app: XCUIApplication, then seconds: Double = 1.4) {
        let button = app.buttons[id].firstMatch
        guard button.waitForExistence(timeout: 6) else { return XCTFail("Falta \(id)") }
        button.tap()
        rest(seconds)
    }

    /// Opens a game from its tile, plays it and goes back home.
    @MainActor
    private func play(_ id: String, in app: XCUIApplication, _ steps: () -> Void) {
        let tile = app.buttons[id]
        let screen = app.windows.firstMatch.frame
        var swipes = 0
        while !(tile.exists && tile.frame.minY > 110 && tile.frame.maxY < screen.maxY - 40) && swipes < 10 {
            // Down the list; past the end, back up from the start.
            if swipes < 6 { app.swipeUp(velocity: .slow) } else { app.swipeDown(velocity: .fast) }
            rest(0.8)
            swipes += 1
        }
        guard tile.exists else { return XCTFail("Falta \(id)") }
        // A tap on a list that is still gliding only stops it, as in any app: first it comes to rest.
        var place = tile.frame
        for _ in 0..<10 {
            rest(0.4)
            let now = tile.frame
            if now == place { break }
            place = now
        }
        tile.tap()
        rest(1.6)
        steps()
        tap("game.close", app, then: 1.6)
    }

    /// XCUITest waits for the app to stand still around every tap, and here everything must be seen moving: the wait is
    /// taken away (from the test runner, never from the app).
    @MainActor
    private static func stopWaitingForStillness() {
        #if canImport(ObjectiveC)
        guard let type = NSClassFromString("XCUIApplicationProcess") else { return }
        let atOnce: @convention(block) (AnyObject, Bool, Bool) -> Bool = { _, _, _ in true }
        for name in ["waitForQuiescenceIncludingAnimationsIdle:isPreEvent:", "waitForQuiescenceIncludingAnimationsIdle:"] {
            guard let method = class_getInstanceMethod(type, NSSelectorFromString(name)) else { continue }
            method_setImplementation(method, imp_implementationWithBlock(atOnce))
        }
        #endif
    }
}
