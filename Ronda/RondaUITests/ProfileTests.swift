import XCTest

/// Not a check: each test repeats one thing over and over while `.github/workflows/profile.yml` takes samples of the app, built like the
/// real one (Release), to find with data what makes a change of screen heavy. Skipped in every other run.
///
/// Every scene moves for some 40 seconds and never waits for the app to stand still.
final class ProfileTests: Walk {
    override func setUpWithError() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["PROFILE"] == "1", "Solo cuando se mide")
        try super.setUpWithError()
    }

    /// Nobody touches anything: what it costs to keep the home screen alive.
    @MainActor
    func testRest() {
        _ = open()
        rest(34)
    }

    /// The list of games, up and down.
    @MainActor
    func testScroll() {
        let app = open()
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
        for _ in 0..<26 { tap("prompt.next", app, then: 0.8) }
    }

    /// Normal ⇄ Hot, and Suave ⇄ Fiesta.
    @MainActor
    func testSections() {
        let app = open()
        tap("mode.hot", app)
        tap("hot.accept", app)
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
        for game in ["neverHave", "mostLikely", "truthOrDrink", "impostor", "jury", "confessions", "forehead", "thermometer"] {
            play("game.normal.\(game)", in: app) {}
        }
    }

    @MainActor
    private func open() -> XCUIApplication {
        Self.stopWaitingForStillness()
        let app = XCUIApplication()
        app.launchArguments = ["-uiTesting", "-film", "-revealAnswers"]
        app.launch()
        // The time it takes to start measuring.
        rest(5)
        return app
    }
}
