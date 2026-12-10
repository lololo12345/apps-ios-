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

        tap("home.connect", app)
        waitFor("connect.status", app)
        snapshot("20b-conectar-pantalla", app)
        tap("connect.close", app)
        waitFor("home.preview", app)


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
    func testAddAnyWebApp() {
        XCUIDevice.shared.orientation = .portrait
        let app = launch(["-appearance", "dark", "-addApp"])
        waitFor("add.name", app)
        snapshot("20c-anadir-app", app)
        tap("add.cancel", app)
        waitFor("home.preview", app)
    }

    @MainActor
    func testPhoneApps() {
        XCUIDevice.shared.orientation = .portrait
        let app = launch(["-appearance", "dark", "-phoneApps"])
        waitFor("phone.pointer", app)
        snapshot("20d-apps-del-iphone", app)
        tap("phone.close", app)
        waitFor("home.preview", app)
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
        tap("launcher.page.1", app)
        waitFor("launcher.web.whatsapp", app)
        snapshot("07b-lanzador-internet", app, settle: 1)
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
        tap("settings.pane.appearance", app)
        waitFor("settings.accent.pink", app)
        tap("settings.accent.pink", app)
        snapshot("15b-ajustes-apariencia", app)
        tap("settings.pane.glass", app)
        waitFor("settings.glass.invisible", app)
        tap("settings.glass.invisible", app)
        snapshot("15f-cristal-invisible", app)
        tap("settings.glass.heavy", app)
        tap("settings.glassBlur", app)
        snapshot("15g-cristal-sin-desenfoque", app)
        tap("settings.glassBlur", app)
        tap("settings.glass.standard", app)
        tap("settings.pane.hotCorners", app)
        waitFor("settings.corner.topLeft.launcher", app)
        tap("settings.corner.topLeft.launcher", app)
        snapshot("15c-ajustes-esquinas", app)
        tap("settings.pane.menuBar", app)
        waitFor("settings.clock24", app)
        snapshot("15d-ajustes-barra", app)
        tap("settings.pane.icons", app)
        waitFor("settings.icon.settings", app)
        tap("settings.icon.calculator", app)
        waitFor("settings.icon.phone", app)
        snapshot("15e-ajustes-iconos", app)
    }

    @MainActor
    func testSceneDocuments() {
        let app = desktop("docs")
        waitFor("window.textEdit", app)
        waitFor("window.sheet", app)
        snapshot("21-editor-y-hoja", app, settle: 1.2)
    }

    @MainActor
    func testSceneMapsAndRadio() {
        let app = desktop("media")
        waitFor("window.maps", app)
        waitFor("window.radio", app)
        snapshot("22-mapas-y-radio", app, settle: 2)
    }

    @MainActor
    func testScenePeople() {
        let app = desktop("people")
        waitFor("window.contacts", app)
        waitFor("window.recorder", app)
        snapshot("23-contactos-y-grabadora", app, settle: 1)
    }

    @MainActor
    func testSceneNightShift() {
        let app = desktop("nightshift")
        waitFor("window.notes", app)
        snapshot("24-luz-nocturna", app, settle: 1)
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
