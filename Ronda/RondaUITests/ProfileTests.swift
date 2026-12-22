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
        tap("age.adult", app, then: 2)
        measure()
        for _ in 0..<4 {
            for _ in 0..<4 { tap("tutorial.next", app, then: 1) }
            for _ in 0..<4 {
                app.swipeRight(velocity: .fast)
                rest(0.9)
            }
        }
    }

    @MainActor
    private func open(_ flag: String = "-revealAnswers") -> XCUIApplication {
        Self.stopWaitingForStillness()
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-film", flag]
        app.launch()
        // The home comes to rest.
        rest(3)
        return app
    }

    /// What has to be measured starts now: `profile.yml` waits for this file (the simulator shares the disk of the Mac), so the
    /// time it took to open the app is left out.
    @MainActor
    private func measure() {
        FileManager.default.createFile(atPath: "/tmp/perfil-listo", contents: nil)
        rest(1.5)
    }
}
