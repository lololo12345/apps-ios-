import XCTest

final class CotoUITests: UITestCase {
    /// Mission or achievement cards cover the screen: close them before tapping the HUD.
    @MainActor
    private func dismissCelebration(_ app: XCUIApplication) {
        // One query for both cards: every query is a full snapshot of the app, slow on the GPU-less CI simulator.
        let ok = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier IN %@", ["celebration.ok", "offline.ok"])).firstMatch
        if ok.waitForExistence(timeout: 1) {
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

    @MainActor
    private func position(_ app: XCUIApplication) -> (x: Double, y: Double) {
        let parts = element("debug.position", app).label.split(separator: " ").compactMap { Double($0) }
        return (parts.first ?? 0, parts.count > 1 ? parts[1] : 0)
    }

    /// Holds the joystick in one direction (dx, dy in screen fractions) for a while.
    @MainActor
    private func walk(_ app: XCUIApplication, dx: Double, dy: Double, seconds: TimeInterval) {
        let from = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.72))
        let to = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5 + dx, dy: 0.72 + dy))
        from.press(forDuration: 0.05, thenDragTo: to, withVelocity: .slow, thenHoldForDuration: seconds)
    }

    /// First launch: title, character creator, how to play and the world. The joystick must really move the hunter.
    @MainActor
    func testFirstLaunchAndWalking() {
        let app = launch()
        waitFor("title.play", app, timeout: 45)
        snapshot("01-title", app, settle: 1.5)
        tap("title.play", app)
        waitFor("creator.start", app, timeout: 10)
        tap("creator.outfit.1", app)
        tap("creator.hat.2", app)
        snapshot("02-creator", app, settle: 1.5)
        tap("creator.start", app)
        waitFor("tutorial.start", app)
        snapshot("03-tutorial", app, settle: 1)
        tap("tutorial.start", app)
        waitFor("hud.quest", app, timeout: 10)
        dismissCelebration(app)
        snapshot("04-town", app, settle: 2)

        XCTAssertTrue(element("debug.position", app).waitForExistence(timeout: 5))
        let before = position(app)
        walk(app, dx: 0, dy: -0.1, seconds: 2.5)
        let after = position(app)
        XCTAssertGreaterThan(after.y, before.y + 1, "Dragging up should walk north (from \(before) to \(after))")
        snapshot("05-walked", app, settle: 1)
    }

    /// In the meadow: walking into the animals, the hunter shoots by himself.
    @MainActor
    func testHunting() {
        let app = launch(["-skipTitle", "-seed", "hunt"])
        waitFor("hud.quest", app, timeout: 45)
        dismissCelebration(app)
        walk(app, dx: 0, dy: -0.1, seconds: 2)
        snapshot("06-meadow", app, settle: 2.5)
        walk(app, dx: 0.08, dy: -0.04, seconds: 1.5)
        snapshot("07-hunting", app, settle: 2)
    }

    /// Behind the asador's counter with a full backpack: unload, serve the queue, collect the money. Then the panels.
    @MainActor
    func testTownAndPanels() {
        let app = launch(["-skipTitle", "-seed", "town", "-appearance", "light"])
        waitFor("hud.quest", app, timeout: 45)
        dismissCelebration(app)
        Thread.sleep(forTimeInterval: 6)
        dismissCelebration(app)
        snapshot("08-business", app, settle: 1)

        openPanel("hud.business", app)
        snapshot("09-business-panel", app)
        closePanel(app)
        openPanel("hud.gear", app)
        snapshot("10-gear", app)
        closePanel(app)
        openPanel("hud.team", app)
        snapshot("11-team", app)
        closePanel(app)
        openPanel("hud.orders", app)
        snapshot("12-orders", app)
        closePanel(app)
        openPanel("hud.map", app)
        snapshot("13-map", app)
        closePanel(app)
        openPanel("hud.medals", app)
        snapshot("14-medals", app)
        closePanel(app)
        openPanel("hud.settings", app)
        snapshot("15-settings", app)
        closePanel(app)
        // The coin store (purchases are off: buying explains it).
        openPanel("hud.shop", app)
        snapshot("20-shop", app)
        tap("shop.buy.coto.coins.cart", app)
        let ok = app.alerts.buttons["Vale"]
        XCTAssertTrue(ok.waitForExistence(timeout: 5))
        snapshot("21-shop-soon", app)
        ok.tap()
        closePanel(app)
    }

    /// On the pier: fishing by standing still.
    @MainActor
    func testRiver() {
        let app = launch(["-skipTitle", "-seed", "river", "-appearance", "dark"])
        waitFor("hud.activity", app, timeout: 45)
        dismissCelebration(app)
        Thread.sleep(forTimeInterval: 4)
        dismissCelebration(app)
        snapshot("16-river", app, settle: 1)
        openPanel("hud.business", app)
        snapshot("17-business-dark", app)
        closePanel(app)
    }

    /// The Giant Bear at the back of the forest.
    @MainActor
    func testBoss() {
        let app = launch(["-skipTitle", "-seed", "boss"])
        waitFor("hud.boss", app, timeout: 50)
        dismissCelebration(app)
        snapshot("18-boss", app, settle: 2)
    }

    /// The last zone: snow, reindeer and bears.
    @MainActor
    func testSnow() {
        let app = launch(["-skipTitle", "-seed", "snow"])
        waitFor("hud.quest", app, timeout: 45)
        dismissCelebration(app)
        walk(app, dx: 0, dy: -0.08, seconds: 1.5)
        snapshot("19-snow", app, settle: 2)
    }
}
