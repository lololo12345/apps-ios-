import XCTest

final class BastionUITests: UITestCase {
    override func setUp() {
        super.setUp()
        XCUIDevice.shared.orientation = .landscapeLeft
    }

    /// Mission or bridge celebrations cover the screen: close them before tapping the HUD.
    @MainActor
    private func dismissCelebration(_ app: XCUIApplication) {
        let ok = element("celebration.ok", app)
        if ok.waitForExistence(timeout: 1.2) {
            ok.tap()
            _ = waitToDisappear(ok, timeout: 3)
        }
    }

    @MainActor
    private func openPanel(_ button: String, _ app: XCUIApplication) {
        dismissCelebration(app)
        tap(button, app)
        waitFor("panel.close", app)
    }

    @MainActor
    private func closePanel(_ app: XCUIApplication) {
        dismissCelebration(app)
        tap("panel.close", app)
        _ = waitToDisappear(element("panel.close", app), timeout: 3)
    }

    /// First launch: title, character creator, how to play, and the world. Then the joystick must really move the hero.
    @MainActor
    func testFirstLaunchAndWalking() {
        let app = launch()
        waitFor("title.play", app, timeout: 40)
        snapshot("01-title", app, settle: 1.5)
        tap("title.play", app)
        waitFor("creator.start", app, timeout: 10)
        let woman = app.segmentedControls.buttons["Mujer"]
        if woman.waitForExistence(timeout: 3) { woman.tap() }
        tap("creator.hair.0", app)
        tap("creator.outfit.2", app)
        snapshot("02-creator", app, settle: 1.5)
        tap("creator.start", app)
        waitFor("tutorial.start", app)
        snapshot("03-tutorial", app, settle: 1)
        tap("tutorial.start", app)
        waitFor("hud.quest", app, timeout: 10)
        snapshot("04-world", app, settle: 2)

        // Drag the joystick to the right for a couple of seconds: the hero has to walk east.
        let position = element("debug.position", app)
        XCTAssertTrue(position.waitForExistence(timeout: 5))
        let before = position.label
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.18, dy: 0.7))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.3, dy: 0.7))
        from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: 2.5)
        let after = position.label
        XCTAssertNotEqual(before, after, "The joystick did not move the hero")
        let x0 = Double(before.split(separator: " ").first ?? "0") ?? 0
        let x1 = Double(after.split(separator: " ").first ?? "0") ?? 0
        XCTAssertGreaterThan(x1, x0 + 1, "Dragging right should walk east")
        snapshot("05-walked", app, settle: 1)
    }

    /// The village with a full storehouse: every panel.
    @MainActor
    func testVillagePanels() {
        let app = launch(["-skipTitle", "-seed", "rich"])
        waitFor("hud.market", app, timeout: 40)
        dismissCelebration(app)
        snapshot("06-village", app, settle: 2)

        openPanel("hud.market", app)
        snapshot("07-market", app)
        tap("sellAll.wood", app)
        closePanel(app)

        openPanel("hud.workshop", app)
        snapshot("08-workshop", app)
        tap("build.kitchen", app)
        closePanel(app)

        openPanel("hud.upgrades", app)
        snapshot("09-gear", app)
        tap("upgrade.backpack", app)
        closePanel(app)

    }

    /// The village panel, the journal and the settings.
    @MainActor
    func testVillageAndJournal() {
        let app = launch(["-skipTitle", "-seed", "rich"])
        waitFor("hud.village", app, timeout: 40)
        dismissCelebration(app)
        openPanel("hud.village", app)
        snapshot("10-aldea", app)
        tap("village.hire", app)
        dismissCelebration(app)
        if element("panel.close", app).exists { closePanel(app) }

        openPanel("hud.journal", app)
        snapshot("11-journal", app)
        closePanel(app)

        openPanel("hud.settings", app)
        snapshot("12-settings", app)
        closePanel(app)
    }

    /// Villagers at work around a bigger village.
    @MainActor
    func testVillagersAtWork() {
        let app = launch(["-skipTitle", "-seed", "village"])
        waitFor("hud.quest", app, timeout: 40)
        dismissCelebration(app)
        snapshot("13-villagers", app, settle: 5)
    }

    /// At the river bank: fishing.
    @MainActor
    func testFishing() {
        let app = launch(["-skipTitle", "-seed", "river", "-revealAnswers"])
        waitFor("hud.fish", app, timeout: 40)
        dismissCelebration(app)
        snapshot("14-river", app, settle: 1.5)
        tap("hud.fish", app)
        waitFor("fishing.pull", app)
        snapshot("15-fishing", app, settle: 1)
        tap("fishing.pull", app)
        _ = waitToDisappear(element("fishing.pull", app), timeout: 3)
        snapshot("16-caught", app, settle: 0.6)
    }

    /// At the river: pay the bridge and watch it being built.
    @MainActor
    func testBridge() {
        let app = launch(["-skipTitle", "-seed", "bridge"])
        waitFor("hud.bridge", app, timeout: 40)
        dismissCelebration(app)
        openPanel("hud.bridge", app)
        snapshot("17-bridge-panel", app)
        tap("bridge.contribute", app)
        waitFor("celebration", app)
        dismissCelebration(app)
        snapshot("18-bridge", app, settle: 2.5)
    }

    /// The Old Forest, with its animals.
    @MainActor
    func testForest() {
        let app = launch(["-skipTitle", "-seed", "forest"])
        waitFor("hud.quest", app, timeout: 40)
        dismissCelebration(app)
        snapshot("19-forest", app, settle: 4)
    }

    /// Nightfall: bandits attack the campfire and the towers shoot.
    @MainActor
    func testNightRaid() {
        let app = launch(["-skipTitle", "-seed", "night"])
        waitFor("hud.raid", app, timeout: 45)
        dismissCelebration(app)
        snapshot("20-night", app, settle: 6)
    }

    /// The bear that guards the second river.
    @MainActor
    func testBoss() {
        let app = launch(["-skipTitle", "-seed", "boss"])
        waitFor("hud.boss", app, timeout: 45)
        dismissCelebration(app)
        snapshot("21-boss", app, settle: 1.5)
        tap("hud.heavy", app)
        snapshot("22-heavy", app, settle: 0.4)
    }
}
