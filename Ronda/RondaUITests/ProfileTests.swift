import XCTest

/// Not a check: each test repeats one thing over and over while `.github/workflows/profile.yml` takes samples of the app, built like the
/// real one (Release), to find with data what makes a change of screen heavy. Skipped in every other run.
///
/// Every scene gives the sign to start measuring (`measure`), moves for some 40 seconds and never waits for the app to stand
/// still.
final class ProfileTests: Walk {
    override func setUpWithError() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["PROFILE"] == "1", "Solo cuando se mide")
        try super.setUpWithError()
    }

    /// Nobody touches anything: what it costs to keep the home screen alive.
    @MainActor
    func testRest() {
        _ = open()
        measure()
        rest(34)
    }

    /// The list of games, up and down.
    @MainActor
    func testScroll() {
        let app = open()
        measure()
        for _ in 0..<9 {
            app.swipeUp(velocity: .fast)
            rest(0.9)
            app.swipeDown(velocity: .fast)
            rest(0.9)
        }
    }

    /// A tile carried from one place to another and back, with the others making room.
    @MainActor
    func testMovingTiles() {
        let app = open()
        let one = app.buttons["game.normal.neverHave"], other = app.buttons["game.normal.truthOrDrink"]
        guard one.waitForExistence(timeout: 6), other.waitForExistence(timeout: 3) else { return XCTFail("Faltan las fichas") }
        let up = one.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)), down = other.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        measure()
        for _ in 0..<5 {
            up.press(forDuration: 0.7, thenDragTo: down, withVelocity: .slow, thenHoldForDuration: 0.4)
            rest(0.8)
            down.press(forDuration: 0.7, thenDragTo: up, withVelocity: .slow, thenHoldForDuration: 0.4)
            rest(0.8)
        }
    }

    /// A tile held at the bottom edge of the screen and then at the top, with the whole list going by under it.
    @MainActor
    func testMovingPastTheEdge() {
        let app = open()
        let tile = app.buttons["game.normal.neverHave"]
        guard tile.waitForExistence(timeout: 6) else { return XCTFail("Falta la ficha") }
        measure()
        for height in [0.95, 0.1, 0.95, 0.1] {
            tile.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
                .press(forDuration: 0.7, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: height)), withVelocity: .default,
                       thenHoldForDuration: 3)
            rest(0.8)
        }
    }

    /// Into a game and back.
    @MainActor
    func testOpenAndClose() {
        let app = open()
        measure()
        for _ in 0..<9 {
            tap("game.normal.neverHave", app, then: 1.2)
            tap("game.close", app, then: 1.2)
        }
    }

    /// One card after another.
    @MainActor
    func testCards() {
        let app = open()
        tap("game.normal.neverHave", app)
        measure()
        for _ in 0..<26 { tap("prompt.next", app, then: 0.8) }
    }

    /// Normal ⇄ Hot, and Suave ⇄ Fiesta.
    @MainActor
    func testSections() {
        let app = open()
        tap("mode.hot", app)
        tap("hot.accept", app)
        measure()
        for _ in 0..<7 {
            tap("mode.normal", app, then: 1.2)
            tap("mode.hot", app, then: 1.2)
        }
        tap("mode.normal", app, then: 1.2)
        for _ in 0..<3 {
            tap("intensity.soft", app, then: 0.8)
            tap("intensity.party", app, then: 0.8)
        }
    }

    /// The sheets over the home: Ajustes, Marcador and Jugadores.
    @MainActor
    func testSheets() {
        let app = open()
        measure()
        for _ in 0..<4 {
            tap("home.settings", app, then: 1.2)
            tap("Listo", app, then: 1)
            tap("home.scoreboard", app, then: 1.2)
            tap("Cerrar", app, then: 1)
            tap("home.players", app, then: 1.2)
            tap("Listo", app, then: 1)
        }
    }

    /// Every game for the first time: its cards are read then.
    @MainActor
    func testEveryGame() {
        let app = open()
        measure()
        for game in ["neverHave", "mostLikely", "truthOrDrink", "impostor", "jury", "confessions", "forehead", "thermometer"] {
            play("game.normal.\(game)", in: app) {}
        }
    }

    /// The wheel, one spin after another: the longest animation of the app.
    @MainActor
    func testRoulette() {
        let app = open()
        play("game.normal.roulette", in: app) {
            measure()
            for _ in 0..<8 { tap("roulette.spin", app, then: 4) }
        }
    }

    /// Cards turned over, one after another.
    @MainActor
    func testFlips() {
        let app = open()
        play("game.normal.circle", in: app) {
            measure()
            for _ in 0..<24 { tap("circle.draw", app, then: 0.9) }
        }
    }

    /// The fuse of the bomb, burning until it goes off.
    @MainActor
    func testBomb() {
        let app = open()
        play("game.normal.bomb", in: app) {
            measure()
            tap("bomb.start", app, then: 32)
        }
    }

    /// The first evening, from the list of names to the home: it happens only once, and it is the first time the group sees Ronda.
    @MainActor
    func testFirstHome() {
        let app = open("-freshInstall")
        firstRun(app) { measure() }
        // The samples have to be over before the scene is.
        rest(45)
    }

    /// The pages that explain the app: forward with the button, and back with the finger.
    @MainActor
    func testTutorial() {
        let app = open("-freshInstall")
        tap("age.adult", app, then: 2, patience: 40)
        measure()
        for _ in 0..<4 {
            for _ in 0..<4 { tap("tutorial.next", app, then: 1) }
            for _ in 0..<4 {
                app.swipeRight(velocity: .fast)
                rest(0.9)
            }
        }
    }

    // MARK: - One screen at a time

    /// Ajustes, over and over: with the other sheets in between (`testSheets`) nobody can tell whose the work is.
    @MainActor
    func testSettingsAgain() { openAgain("home.settings", close: "Listo") }

    @MainActor
    func testPlayersAgain() { openAgain("home.players", close: "Listo") }

    @MainActor
    func testScoreAgain() { openAgain("home.scoreboard", close: "Cerrar") }

    /// Ajustes → Apariencia: Claro ⇄ Oscuro.
    @MainActor
    func testLightAndDark() {
        let app = open()
        tap("home.settings", app, then: 2)
        measure()
        for _ in 0..<12 {
            tap("appearance.light", app, then: 1.6)
            tap("appearance.dark", app, then: 1.6)
        }
    }

    /// The first time a screen opens it has things to find and to make that never have to be made again: each one on its own.
    @MainActor
    func testFirstSettings() { openOnce("home.settings") }

    @MainActor
    func testFirstPlayers() { openOnce("home.players") }

    @MainActor
    func testFirstCustomCards() {
        let app = open()
        tap("home.settings", app, then: 2)
        reach("settings.customCards", app)
        openOnce("settings.customCards", in: app)
    }

    /// Everything the home leads to, each thing opened for the first time and then once more. The home has been left alone beforehand for as
    /// long as it takes to rehearse it all (`Rehearsal`): the first time should be no slower than the second.
    @MainActor
    func testFirstTimes() { openEverything(afterResting: 12) }

    /// The same for somebody in a hurry, who touches the first thing as soon as the home is there.
    @MainActor
    func testFirstTimesInAHurry() { openEverything(afterResting: 0) }

    @MainActor
    private func openEverything(afterResting seconds: Double) {
        let app = open()
        rest(seconds)
        measure()
        for (id, close) in [("home.settings", "Listo"), ("home.players", "Listo"), ("home.scoreboard", "Cerrar"), ("game.normal.neverHave", "game.close"),
                            ("game.normal.mostLikely", "game.close"), ("game.normal.truthOrDrink", "game.close"), ("game.normal.bomb", "game.close")] {
            for _ in 0..<2 {
                tap(id, app, then: 1.4)
                tap(close, app, then: 1.2)
            }
        }
    }

    @MainActor
    private func openAgain(_ id: String, close: String) {
        let app = open()
        // The first time is another story.
        tap(id, app, then: 1.5)
        tap(close, app, then: 1)
        measure()
        for _ in 0..<14 {
            tap(id, app, then: 1.2)
            tap(close, app, then: 1)
        }
    }

    @MainActor
    private func openOnce(_ id: String, in running: XCUIApplication? = nil) {
        let app = running ?? open()
        let button = app.buttons[id].firstMatch
        guard button.waitForExistence(timeout: 6) else { return XCTFail("Falta \(id)") }
        // Looked up beforehand: a tap on the button itself would look for it again with the samples already running.
        let place = button.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        measure(for: 9)
        rest(2)
        place.tap()
        // The samples have to be over before the scene is.
        rest(45)
    }

    @MainActor
    private func open(_ flag: String = "-revealAnswers") -> XCUIApplication {
        Self.stopWaitingForStillness()
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-film", flag]
        launch(app)
        // The home comes to rest.
        rest(3)
        return app
    }

    /// What has to be measured starts now: `profile.yml` waits for this file (the simulator shares the disk of the Mac), so the
    /// time it took to open the app is left out. In it, for how many seconds, if it is something that happens only once.
    @MainActor
    private func measure(for seconds: Int? = nil) {
        FileManager.default.createFile(atPath: "/tmp/perfil-listo", contents: seconds.map { Data("\($0)".utf8) })
        rest(1.5)
    }
}
