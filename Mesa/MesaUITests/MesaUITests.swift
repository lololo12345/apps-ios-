import XCTest

/// The desktop is shown in the iPhone preview (`-preview`), in landscape, with ready-made scenes
/// (`-deskScene …`) for the screenshots. The simulator has no external monitor, so the monitor scene itself
/// is not tested here.
final class MesaUITests: UITestCase {
    override func tearDown() {
        XCUIDevice.shared.orientation = .portrait
        super.tearDown()
    }

    @MainActor
    private func desktop(_ scene: String? = nil, extra: [String] = []) -> XCUIApplication {
        XCUIDevice.shared.orientation = .landscapeLeft
        var args = ["-preview", "-appearance", "dark"] + extra
        if let scene { args += ["-deskScene", scene] }
        let app = launch(args)
        waitFor("desktop", app, timeout: 10)
        return app
    }

    // MARK: iPhone (controller)

    @MainActor
    func testPhoneTabs() {
        XCUIDevice.shared.orientation = .portrait
        let app = launch(["-appearance", "dark"])
        waitFor("home.preview", app)
        snapshot("20-inicio", app)

        tab("Trackpad", app)
        waitFor("trackpad.surface", app)
        snapshot("21-trackpad", app)

        tab("Teclado", app)
        waitFor("keyboard.target", app)
        snapshot("22-teclado", app)

        tab("Mando", app)
        waitFor("remote.play", app)
        snapshot("23-mando", app)

        tab("Ajustes", app)
        waitFor("hapticsToggle", app)
        snapshot("25-ajustes", app)

        tap("appearance.light", app)
        tab("Inicio", app)
        waitFor("home.preview", app)
        snapshot("26-inicio-claro", app)
    }

    @MainActor
    func testRemotePresenter() {
        XCUIDevice.shared.orientation = .portrait
        let app = launch(["-appearance", "dark", "-tab", "remote", "-remote", "Presentar"])
        waitFor("remote.slideNext", app)
        tap("remote.slideNext", app)
        XCTAssertTrue(text(containing: "Diapositiva 2 de", app).waitForExistence(timeout: 4))
        snapshot("24-mando-presentar", app)
    }

    // MARK: Desktop

    @MainActor
    func testOpenMoveAndCloseWindows() {
        let app = desktop()
        waitFor("dock", app)
        snapshot("01-escritorio", app)

        tap("dock.notes", app)
        waitFor("window.notes", app)
        // The calculator is not in the Dock: open it from «Todas las apps».
        tap("dock.launcher", app)
        tap("launcher.calculator", app)
        waitFor("window.calculator", app)
        // Type with the calculator keys.
        tap("calc.key.7", app)
        tap("calc.key.×", app)
        tap("calc.key.6", app)
        tap("calc.key.=", app)
        XCTAssertTrue(text(containing: "42", app).waitForExistence(timeout: 4))

        tap("light.close.calculator", app)
        XCTAssertTrue(waitToDisappear(element("window.calculator", app)))
        tap("light.min.notes", app)
        XCTAssertTrue(waitToDisappear(element("window.notes", app)))
    }

    @MainActor
    func testLauncherOpensApps() {
        let app = desktop()
        tap("dock.launcher", app)
        waitFor("launcher.weather", app)
        snapshot("05-lanzador-vacio", app, settle: 0.8)
        tap("launcher.weather", app)
        waitFor("window.weather", app)
    }

    @MainActor
    func testSceneWork() {
        let app = desktop("work")
        waitFor("window.notes", app)
        waitFor("window.calendar", app)
        snapshot("02-trabajo", app, settle: 1)
    }

    @MainActor
    func testSceneApps() {
        let app = desktop("apps")
        waitFor("window.weather", app)
        snapshot("03-apps", app, settle: 1)
    }

    @MainActor
    func testSceneGames() {
        let app = desktop("games")
        waitFor("window.solitaire", app)
        snapshot("04-juegos", app, settle: 1)
        // A first click on the minefield always opens a safe area.
        tap("mines.4.4", app)
        snapshot("04b-buscaminas", app)
    }

    @MainActor
    func testSceneTools() {
        let app = desktop("tools")
        waitFor("window.terminal", app)
        snapshot("06-herramientas", app, settle: 1.2)
    }

    @MainActor
    func testSceneLauncher() {
        let app = desktop("launcher")
        waitFor("launcher.notes", app)
        snapshot("07-lanzador", app, settle: 1)
    }

    @MainActor
    func testSceneMissionControl() {
        let app = desktop("mission")
        waitFor("space.add", app)
        snapshot("08-mission-control", app, settle: 1)
        tap("space.add", app)
        waitFor("space.1", app)
    }

    @MainActor
    func testSceneControlCenter() {
        let app = desktop("control")
        waitFor("cc.focus", app)
        snapshot("09-centro-de-control", app, settle: 1)
    }

    @MainActor
    func testSceneNotifications() {
        let app = desktop("notifications")
        XCTAssertTrue(text(containing: "Reunión en 10 minutos", app).waitForExistence(timeout: 6))
        snapshot("10-notificaciones", app, settle: 1)
    }

    @MainActor
    func testSceneSpotlight() {
        let app = desktop("spotlight")
        waitFor("spotlight.result.0", app)
        snapshot("11-spotlight", app, settle: 1)
    }

    @MainActor
    func testSceneSlides() {
        let app = desktop("slides")
        waitFor("window.slides", app)
        snapshot("12-presentaciones", app, settle: 1)
    }

    @MainActor
    func testSceneFiles() {
        let app = desktop("files")
        waitFor("window.files", app)
        snapshot("13-archivos-fotos", app, settle: 1.2)
    }

    @MainActor
    func testSceneSettings() {
        let app = desktop("settings")
        waitFor("window.settings", app)
        snapshot("14-ajustes-escritorio", app, settle: 1)
        tap("settings.pane.dock", app)
        waitFor("settings.pin.notes", app)
        snapshot("15-ajustes-dock", app)
    }

    @MainActor
    func testSceneMenu() {
        let app = desktop("menu")
        waitFor("window.notes", app)
        snapshot("16-menu", app, settle: 1)
    }

    @MainActor
    func testLightDesktop() {
        let app = desktop("work", extra: ["-deskTheme", "light"])
        waitFor("window.notes", app)
        snapshot("17-escritorio-claro", app, settle: 1)
    }

    @MainActor
    func testLockScreen() {
        let app = desktop("lock")
        waitFor("lockscreen", app)
        snapshot("18-bloqueo", app, settle: 1)
    }
}
