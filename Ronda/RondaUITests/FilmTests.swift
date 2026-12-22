import XCTest

/// Not a check but a walk through the app, moving like the real one, to be recorded on video (`.github/workflows/film.yml`).
/// It is how the transitions are looked at frame by frame without an iPhone at hand. Skipped in every other run.
final class FilmTests: Walk {
    override func setUpWithError() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["FILM"] == "1", "Solo cuando se graba")
        try super.setUpWithError()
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
}
