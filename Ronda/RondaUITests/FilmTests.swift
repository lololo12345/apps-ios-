import XCTest

/// Not a check but a walk through the app, moving like the real one, to be recorded on video (`.github/workflows/film.yml`).
/// It is how the transitions are looked at frame by frame without an iPhone at hand. Skipped in every other run.
final class FilmTests: Walk {
    override func setUpWithError() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["FILM"] == "1", "Solo cuando se graba")
        try super.setUpWithError()
    }

    /// Somebody in a hurry: the next game before the last one has gone, the same one again, and one as the settings go down.
    @MainActor
    func testRush() {
        Self.stopWaitingForStillness()
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-film"]
        launch(app)
        rest(4)
        let first = middle("game.normal.neverHave", app), other = middle("game.normal.impostor", app), gear = middle("home.settings", app)
        quickly([(first, 0)], on: app)
        rest(2.5)
        let cross = middle("game.close", app)
        quickly([(cross, 0), (other, 0.2)], on: app)
        rest(3)
        quickly([(cross, 0), (other, 0.35)], on: app)
        rest(3)
        quickly([(cross, 0)], on: app)
        rest(2)
        quickly([(gear, 0)], on: app)
        rest(3)
        let done = middle("Listo", app)
        quickly([(done, 0), (first, 0.25)], on: app)
        rest(3)
        quickly([(cross, 0)], on: app)
        rest(2)
    }

    /// Where a button is, to touch it later without looking for it: while XCTest looks, the app stands still.
    @MainActor
    private func middle(_ id: String, _ app: XCUIApplication) -> CGPoint {
        let button = app.buttons[id].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 20), "Falta \(id)")
        return CGPoint(x: button.frame.midX, y: button.frame.midY)
    }

    /// From night to day and back, more than once: the first time the simulator has its drawing to get ready. And home right after the last
    /// change, to see how the glass up there has taken it.
    @MainActor
    func testFilmTheLight() {
        Self.stopWaitingForStillness()
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-film"]
        launch(app)
        rest(3)
        tap("home.settings", app, then: 2.5, patience: 30)
        let light = middle("appearance.light", app), dark = middle("appearance.dark", app), done = middle("Listo", app)
        for place in [light, dark, light, dark] {
            quickly([(place, 0)], on: app)
            rest(3)
        }
        quickly([(light, 0), (done, 1.5)], on: app)
        rest(3)
    }

    @MainActor
    func testFilm() {
        Self.stopWaitingForStillness()
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-film", "-freshInstall"]
        launch(app)
        rest(2.5)
        firstRun(app)
        app.terminate()

        app.launchArguments = ["-uiTesting", "-film", "-revealAnswers"]
        launch(app)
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
            // The needle swings over to the finger, and from there it goes with it.
            let dial = app.descendants(matching: .any)["thermo.dial"].firstMatch
            if dial.exists {
                dial.coordinate(withNormalizedOffset: CGVector(dx: 0.82, dy: 0.5)).tap()
                rest(0.8)
                dial.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5))
                    .press(forDuration: 0.05, thenDragTo: dial.coordinate(withNormalizedOffset: CGVector(dx: 0.62, dy: 0.2)),
                           withVelocity: .slow, thenHoldForDuration: 0)
                rest(0.8)
            }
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

    /// A tile carried to the place of another one, to the bottom edge of the screen, where the list goes on under it, and all the way back.
    @MainActor
    func testFilmTheTiles() {
        Self.stopWaitingForStillness()
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-film"]
        launch(app)
        rest(3)
        let never = app.buttons["game.normal.neverHave"], truth = app.buttons["game.normal.truthOrDrink"]
        guard never.waitForExistence(timeout: 6), truth.exists else { return XCTFail("Faltan las fichas") }
        truth.press(forDuration: 1, thenDragTo: never, withVelocity: .slow, thenHoldForDuration: 0.8)
        rest(1.5)
        truth.press(forDuration: 0.8, thenDragTo: never, withVelocity: .default, thenHoldForDuration: 0.4)
        rest(1.5)
        for height in [0.95, 0.1] {
            truth.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                .press(forDuration: 0.8, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: height)), withVelocity: .default,
                       thenHoldForDuration: 3)
            rest(1.5)
        }

        // The rows of Ajustes → Juegos visibles.
        tap("home.settings", app, then: 1.2)
        reach("settings.visibleGames", app)
        tap("settings.visibleGames", app)
        let row = app.switches["visible.truthOrDrink"], other = app.switches["visible.dares"]
        guard row.waitForExistence(timeout: 6), other.exists else { return XCTFail("Faltan las filas") }
        // By its name: the middle of the row is, for a finger, its switch.
        func name(_ row: XCUIElement) -> XCUICoordinate { row.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.5)) }
        name(row).press(forDuration: 1, thenDragTo: name(other), withVelocity: .slow, thenHoldForDuration: 0.8)
        rest(1.5)
        name(row).press(forDuration: 0.8, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.35, dy: 0.95)), withVelocity: .default,
                        thenHoldForDuration: 2)
        rest(1.5)
    }

    /// What the first walk leaves out: Mis cartas, and the rest of the games from start to end.
    @MainActor
    func testFilmTheRest() {
        Self.stopWaitingForStillness()
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-film", "-revealAnswers"]
        launch(app)
        rest(3)

        // Ajustes: the shortest rounds and fuse, and Mis cartas.
        tap("home.settings", app, then: 1.2)
        for id in ["roundLength.30", "fuse.short"] {
            reach(id, app)
            tap(id, app, then: 0.7)
        }
        reach("settings.customCards", app)
        tap("settings.customCards", app)
        tap("custom.mode.hot", app, then: 0.9)
        tap("custom.mode.normal", app, then: 0.9)
        let card = app.textFields["custom.field"]
        if card.waitForExistence(timeout: 4) {
            card.tap()
            rest(0.8)
            // The second time it is already there: the field says so.
            for _ in 0..<2 {
                card.typeText("He bailado encima de una mesa\n")
                rest(1.2)
            }
        }
        tap("custom.paste", app, then: 1.6)
        tap("paste.cancel", app)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        rest(1.2)
        tap("Listo", app)

        play("game.normal.mostLikely", in: app) {
            tap("prompt.point", app, then: 3.4)
            tap("pick.Leo", app, then: 0.5)
            tap("prompt.next", app)
        }
        play("game.normal.truthOrDrink", in: app) {
            tap("prompt.done", app)
            tap("prompt.pass", app)
        }
        play("game.normal.jury", in: app) {
            tap("jury.skip", app)
            tap("jury.start", app)
            for _ in 0..<4 {
                tap("jury.open", app, then: 1)
                // Everybody votes for Leo, but Leo.
                tap(app.buttons["pick.Leo"].exists ? "pick.Leo" : "pick.Ana", app, then: 0.4)
                tap("jury.cast", app, then: 1)
            }
            rest(1.5)
            tap("jury.next", app)
        }
        play("game.normal.confessions", in: app) {
            tap("confess.start", app)
            for answer in ["En un ascensor", "", "Un karaoke", ""] {
                tap("confess.open", app)
                if answer.isEmpty {
                    tap("confess.pass", app)
                } else {
                    app.textFields["confess.field"].typeText(answer)
                    rest(0.4)
                    tap("confess.send", app)
                }
            }
            tap("pick.Ana", app, then: 0.5)
            tap("confess.reveal", app, then: 2)
            tap("confess.next", app)
        }
        play("game.normal.forehead", in: app) {
            tap("forehead.start", app, then: 3.6)
            tap("forehead.correct", app, then: 1.2)
            tap("forehead.pass", app, then: 1.2)
            tap("forehead.correct", app, then: 1.2)
            // The end of a round of 30 seconds.
            guard app.buttons["forehead.next"].waitForExistence(timeout: 35) else { return XCTFail("Falta forehead.next") }
            rest(1.5)
            tap("forehead.next", app)
        }
        play("game.normal.bomb", in: app) {
            // A category of two lines, which leaves less room for all that is under it.
            let category = app.staticTexts["bomb.category"]
            for _ in 0..<15 where category.frame.height < 50 { tap("bomb.skip", app, then: 0.6) }
            tap("bomb.start", app)
            // Anything between 8 and 20 seconds.
            guard app.buttons["pick.Ana"].waitForExistence(timeout: 26) else { return XCTFail("La bomba no explota") }
            rest(1.5)
            tap("pick.Ana", app, then: 0.6)
            tap("bomb.next", app)
        }
        play("game.normal.paranoia", in: app) {
            tap("paranoia.read", app)
            tap("paranoia.said", app)
            tap("pick.Leo", app, then: 0.5)
            tap("paranoia.reveal", app, then: 2)
            tap("paranoia.next", app)
        }
        play("game.normal.duels", in: app) {
            tap("pick.Ana", app, then: 0.4)
            tap("pick.Leo", app, then: 0.4)
            tap("duel.kind.taps", app, then: 0.8)
            tap("duel.start", app, then: 3)
            let bottom = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.75))
            for _ in 0..<5 { bottom.tap() }
            guard app.buttons["duel.back"].waitForExistence(timeout: 8) else { return XCTFail("Falta duel.back") }
            rest(1.5)
            tap("duel.back", app)
        }
        rest(1)
    }

    /// «En la frente» to the end of its round, three times: nothing else has so much leaving and coming in by itself, with nobody touching
    /// anything. The app closed by itself there once.
    @MainActor
    func testFilmTheForehead() {
        Self.stopWaitingForStillness()
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-film", "-revealAnswers"]
        launch(app)
        rest(3)
        // Of 30 seconds, not 60.
        tap("home.settings", app, then: 1.2)
        reach("roundLength.30", app)
        tap("roundLength.30", app, then: 0.7)
        tap("Listo", app)
        play("game.normal.forehead", in: app) {
            for _ in 0..<3 {
                tap("forehead.start", app, then: 3.6)
                tap("forehead.correct", app, then: 1.2)
                tap("forehead.pass", app, then: 1.2)
                tap("forehead.correct", app, then: 1.2)
                guard app.buttons["forehead.next"].waitForExistence(timeout: 35) else { return XCTFail("Falta forehead.next") }
                rest(2)
                tap("forehead.next", app)
            }
        }
    }

    /// The iPhone saving battery: no glows and nothing that moves by itself, but every change of screen as smooth as ever. With the
    /// rest of the screen still, whatever moved last must end exactly in its place. Then the same with Efectos ligeros, whose
    /// panes are painted instead of glass.
    @MainActor
    func testFilmSavingBattery() {
        Self.stopWaitingForStillness()
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-film", "-revealAnswers", "-lowPower"]
        launch(app)
        rest(3)
        for painted in [false, true] {
            if painted {
                tap("home.settings", app, then: 1.2)
                let light = app.switches["settings.lightEffects"].firstMatch
                for _ in 0..<8 {
                    if light.exists, light.frame.maxY < app.windows.firstMatch.frame.maxY - 80 { break }
                    app.swipeUp(velocity: .slow)
                    rest(0.8)
                }
                // On the switch itself, at the end of its row.
                light.coordinate(withNormalizedOffset: CGVector(dx: 0.92, dy: 0.5)).tap()
                rest(1.5)
                tap("Listo", app)
            }
            play("game.normal.neverHave", in: app) {
                tap("pick.Leo", app, then: 2)
                tap("prompt.next", app)
                tap("prompt.next", app)
            }
            tap("mode.hot", app, then: 2)
            if app.buttons["hot.accept"].exists { tap("hot.accept", app, then: 2) }
            tap("mode.normal", app, then: 2)
            play("game.normal.wouldRather", in: app) {
                tap("rather.vote", app, then: 3)
                tap("pick.Ana", app, then: 1.5)
                tap("rather.next", app)
            }
            play("game.normal.roulette", in: app) {
                tap("roulette.spin", app, then: 5)
            }
            tap("home.scoreboard", app, then: 2)
            tap("Cerrar", app)
        }
        rest(1)
    }

    /// The gestures iOS puts on a screen that has grown out of a tile, a swipe down and a pinch: what they look like in a game with
    /// nothing at stake, and that they do nothing in the middle of a round. The log says what each one did.
    @MainActor
    func testFilmGestures() {
        Self.stopWaitingForStillness()
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-film", "-revealAnswers"]
        launch(app)
        rest(3)
        func tell(_ gesture: String, _ game: String) {
            rest(1.6)
            print("GESTO \(gesture) en \(game): \(app.buttons["game.close"].exists ? "sigue abierto" : "se ha cerrado")")
        }
        func reopen(_ id: String) {
            if !app.buttons["game.close"].exists { tap(id, app, then: 1.6) }
        }
        reopen("game.normal.neverHave")
        app.swipeDown(velocity: .slow)
        tell("deslizar despacio", "Yo nunca")
        reopen("game.normal.neverHave")
        app.swipeDown(velocity: .fast)
        tell("deslizar deprisa", "Yo nunca")
        reopen("game.normal.neverHave")
        app.pinch(withScale: 0.4, velocity: -1.5)
        tell("pellizcar", "Yo nunca")
        if app.buttons["game.close"].exists { tap("game.close", app, then: 1.6) }
        reopen("game.normal.impostor")
        tap("impostor.seen", app)
        app.swipeDown(velocity: .fast)
        tell("deslizar deprisa", "El Impostor a medias")
        app.pinch(withScale: 0.4, velocity: -1.5)
        tell("pellizcar", "El Impostor a medias")
        if app.buttons["game.close"].exists { tap("game.close", app, then: 1.6) }
    }

    /// A hand in a hurry: another tile, or the same one, tapped while the last game is still shrinking into its own. The log says
    /// what opened, if anything.
    @MainActor
    func testFilmTaps() {
        Self.stopWaitingForStillness()
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-film", "-revealAnswers"]
        launch(app)
        rest(3)
        let title = app.descendants(matching: .any)["game.title"].firstMatch
        let screen = app.windows.firstMatch
        func middle(_ id: String) -> XCUICoordinate {
            let frame = app.buttons[id].frame
            return screen.coordinate(withNormalizedOffset: CGVector(dx: frame.midX / screen.frame.width, dy: frame.midY / screen.frame.height))
        }
        for id in ["game.normal.mostLikely", "game.normal.neverHave"] {
            let place = middle(id)
            for wait in [0.0, 0.12, 0.25, 0.4, 0.6, 0.9] {
                tap("game.normal.neverHave", app, then: 1.5)
                app.buttons["game.close"].firstMatch.tap()
                rest(wait)
                place.tap()
                rest(1.8)
                print("TOQUE en \(id) a los \(wait) s de cerrar Yo nunca: \(title.exists ? title.label : "nada abierto")")
                if title.exists { tap("game.close", app, then: 1.8) }
            }
        }
    }
}
