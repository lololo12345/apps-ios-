import Foundation
import Testing
@testable import Mesa

@Suite("Ventanas")
struct WindowTests {
    private func manager() -> WindowManager {
        var w = WindowManager()
        w.area = DRect(x: 0, y: 30, width: 1280, height: 620)
        return w
    }

    @Test func openingCascadesAndFocuses() {
        var w = manager()
        let a = w.open(.notes)
        let b = w.open(.notes)
        #expect(w.window(a)!.frame.origin != w.window(b)!.frame.origin)
        #expect(w.focused?.id == b)
        w.focus(a)
        #expect(w.focused?.id == a)
        #expect(w.visible.count == 2)
    }

    @Test func singleWindowAppsReuseTheirWindow() {
        var w = manager()
        let a = w.open(.settings)
        let b = w.open(.settings)
        #expect(a == b)
        #expect(w.windows.count == 1)
    }

    @Test func snappingAndMaximising() {
        var w = manager()
        let id = w.open(.browser)
        let original = w.window(id)!.frame
        w.snap(id, to: .left)
        let left = w.window(id)!.frame
        #expect(left.minX < 10 && abs(left.width - 632) < 1)
        w.toggleZoom(id)
        #expect(w.window(id)!.zoomed)
        #expect(w.window(id)!.frame.width == 1280)
        w.toggleZoom(id)
        #expect(!w.window(id)!.zoomed)
        #expect(w.window(id)!.frame == original)
    }

    @Test func draggingAMaximisedWindowKeepsItUnderThePointer() {
        var w = manager()
        let id = w.open(.browser)
        let original = w.window(id)!.frame
        w.toggleZoom(id)
        let grab = DPoint(x: 1000, y: 45)
        w.move(id, by: DPoint(x: 0, y: 10), grab: grab)
        let f = w.window(id)!.frame
        #expect(!w.window(id)!.zoomed)
        #expect(f.width == original.width && f.height == original.height)
        #expect(f.minX < grab.x && grab.x < f.maxX)
        #expect(f.minY <= grab.y + 10 && grab.y + 10 - f.minY < 46)

        // Full screen comes back at the window's own frame, not somewhere new.
        let before = w.window(id)!.frame
        w.toggleFullScreen(id)
        w.move(id, by: DPoint(x: 0, y: 0))
        #expect(!w.window(id)!.fullScreen)
        #expect(w.window(id)!.frame.width == before.width)

        // A size set by hand is kept when the window is dragged later.
        w.snap(id, to: .left)
        w.resize(id, edge: .rightEdge, by: DPoint(x: -100, y: 0))
        let resized = w.window(id)!.frame
        w.move(id, by: DPoint(x: 5, y: 5))
        #expect(w.window(id)!.frame.width == resized.width)
    }

    @Test func snapZonesFromThePointer() {
        let screen = DSize(width: 1280, height: 720)
        #expect(SnapZone.zone(for: DPoint(x: 2, y: 360), screen: screen) == .left)
        #expect(SnapZone.zone(for: DPoint(x: 1278, y: 360), screen: screen) == .right)
        #expect(SnapZone.zone(for: DPoint(x: 640, y: 10), screen: screen) == .maximize)
        #expect(SnapZone.zone(for: DPoint(x: 2, y: 40), screen: screen) == .topLeft)
        #expect(SnapZone.zone(for: DPoint(x: 640, y: 360), screen: screen) == nil)
    }

    @Test func resizeKeepsMinimumSize() {
        var w = manager()
        let id = w.open(.calculator)
        w.resize(id, edge: .bottomRight, by: DPoint(x: -900, y: -900))
        let f = w.window(id)!.frame
        #expect(f.width == AppID.calculator.minimumSize.width)
        #expect(f.height == AppID.calculator.minimumSize.height)
    }

    @Test func minimiseRestoreAndShowDesktop() {
        var w = manager()
        let a = w.open(.notes)
        w.minimize(a)
        #expect(w.visible.isEmpty)
        #expect(w.minimized.count == 1)
        w.activate(.notes)
        #expect(w.visible.count == 1)
        w.toggleShowDesktop()
        #expect(w.visible.isEmpty)
        w.toggleShowDesktop()
        #expect(w.visible.count == 1)
    }

    @Test func spacesKeepWindowsApart() {
        var w = manager()
        let a = w.open(.notes)
        w.nextSpace()
        #expect(w.space == 1)
        #expect(w.visible.isEmpty)
        let b = w.open(.browser)
        w.moveWindow(b, toSpace: 0)
        w.goToSpace(0)
        #expect(Set(w.visible.map(\.id)) == [a, b])
        w.removeSpace(2)
        #expect(w.spaceCount == 2)
    }

    @Test func switcherOrderIsMostRecentFirst() {
        var w = manager()
        w.open(.notes)
        w.open(.browser)
        w.open(.terminal)
        #expect(w.switcherApps == [.terminal, .browser, .notes])
        #expect(w.switchTarget(steps: 1) == .browser)
        w.quit(.browser)
        #expect(w.switcherApps == [.terminal, .notes])
    }

    @Test func tilingFillsTheArea() {
        for layout in TileLayout.allCases {
            for count in 1...6 {
                let area = DRect(x: 0, y: 0, width: 1200, height: 600)
                let frames = layout.frames(count: count, in: area, gap: 0)
                #expect(frames.count == count)
                let total = frames.reduce(0) { $0 + $1.area }
                #expect(total <= area.area + 1)
                #expect(frames.allSatisfy { area.insetBy(-0.5).contains($0.origin) })
            }
        }
    }

    @Test func overviewFitsEveryWindow() {
        var w = manager()
        for app in [AppID.notes, .browser, .terminal, .photos, .files] { w.open(app) }
        let box = DRect(x: 0, y: 0, width: 1280, height: 720)
        let frames = w.overviewFrames(in: box)
        #expect(frames.count == 5)
        #expect(frames.allSatisfy { box.contains($0.1.origin) && $0.1.maxX <= box.maxX && $0.1.maxY <= box.maxY })
    }

    @Test func hitTestingPicksTopmostSmallest() {
        let targets = [
            HitTarget(id: "window", frame: DRect(x: 0, y: 0, width: 500, height: 400), layer: 1),
            HitTarget(id: "button", frame: DRect(x: 10, y: 10, width: 40, height: 20), layer: 1),
            HitTarget(id: "front", frame: DRect(x: 300, y: 300, width: 300, height: 300), layer: 2),
        ]
        #expect(HitResolver.top(at: DPoint(x: 20, y: 20), in: targets)?.id == "button")
        #expect(HitResolver.top(at: DPoint(x: 350, y: 350), in: targets)?.id == "front")
        #expect(HitResolver.top(at: DPoint(x: 100, y: 100), in: targets)?.id == "window")
        #expect(HitResolver.top(at: DPoint(x: 900, y: 900), in: targets) == nil)
    }

    @Test func sessionSurvivesEncoding() throws {
        var snapshot = DeskSnapshot()
        snapshot.windows.area = DRect(x: 0, y: 30, width: 1280, height: 620)
        snapshot.windows.open(.notes)
        snapshot.settings.wallpaper = 3
        let data = try #require(DeskSnapshot.encode(snapshot))
        let back = try #require(DeskSnapshot.decode(data))
        #expect(back.windows.windows.count == 1)
        #expect(back.settings.wallpaper == 3)
    }
}

@Suite("Entrada")
struct InputTests {
    @Test func gestures() {
        #expect(GestureKind.classify(fingers: 1, movement: .zero, duration: 0.1) == .click)
        #expect(GestureKind.classify(fingers: 1, movement: .zero, duration: 0.1, tapCount: 2) == .doubleClick)
        #expect(GestureKind.classify(fingers: 2, movement: .zero, duration: 0.1) == .rightClick)
        #expect(GestureKind.classify(fingers: 3, movement: DPoint(x: 0, y: -120), duration: 0.3) == .swipeUp)
        #expect(GestureKind.classify(fingers: 3, movement: DPoint(x: 150, y: 10), duration: 0.3) == .swipeRight)
        #expect(GestureKind.classify(fingers: 1, movement: DPoint(x: 80, y: 0), duration: 0.5) == .none)
    }

    @Test func pointerAccelerates() {
        let pad = TrackpadMath()
        let slow = pad.pointerDelta(DPoint(x: 2, y: 0), dt: 1.0 / 60)
        let fast = pad.pointerDelta(DPoint(x: 40, y: 0), dt: 1.0 / 60)
        #expect(fast.x / 40 > slow.x / 2)
        #expect(TrackpadMath.clamp(DPoint(x: -5, y: 9999), to: DSize(width: 100, height: 100)) == DPoint(x: 0, y: 99))
    }

    @Test func shortcutsAreUniqueAndFound() {
        let combos = Shortcuts.all.map(\.combo)
        #expect(Set(combos).count == combos.count)
        #expect(Shortcuts.action(for: KeyCombo(.command, .tab)) == .switchApp)
        #expect(Shortcuts.action(for: KeyCombo(.command, "W")) == .closeWindow)
        #expect(Shortcuts.dockIndex(for: KeyCombo(.command, "3")) == 2)
        #expect(KeyCombo([.control, .option], .left).label == "⌃⌥←")
    }
}

@Suite("Calculadora")
struct CalculatorTests {
    @Test func evaluates() throws {
        let e = ExpressionEvaluator()
        #expect(try e.evaluate("2+3×4") == 14)
        #expect(try e.evaluate("(1+2)*3") == 9)
        #expect(try e.evaluate("2^10") == 1024)
        #expect(try e.evaluate("5!") == 120)
        #expect(try e.evaluate("sin(30)") == 0.5)
        #expect(try e.evaluate("√16") == 4)
        #expect(try e.evaluate("3(4+1)") == 15)
        #expect(try e.evaluate("50%") == 0.5)
        #expect(try e.evaluate("-3+5") == 2)
        #expect(throws: ExpressionEvaluator.Failure.divisionByZero) { try e.evaluate("1/0") }
        #expect(throws: ExpressionEvaluator.Failure.self) { try e.evaluate("2++") }
    }

    @Test func formatsInSpanish() {
        #expect(CalcFormat.string(1234567) == "1.234.567")
        #expect(CalcFormat.string(0.1 + 0.2) == "0,3")
        #expect(CalcFormat.string(-0.5) == "-0,5")
        #expect(CalcFormat.string(2.5) == "2,5")
    }

    @Test func keypadFlow() {
        var c = CalculatorState()
        for key in ["1", "2", "+", "3", "="] { c.press(key) }
        #expect(c.history.first?.result == "15")
        c.press("×")
        c.press("2")
        #expect(c.preview == "30")
        c.press("AC")
        #expect(c.input.isEmpty)
    }
}

@Suite("Terminal")
struct TerminalTests {
    @Test func navigatesAndReads() {
        var t = TerminalSession()
        t.input = "cd Documentos"
        _ = t.submit()
        #expect(t.cwd == "/home/mesa/Documentos")
        t.input = "cat ideas.txt"
        _ = t.submit()
        #expect(t.lines.contains("- Escritorio en la tele"))
        t.input = "echo hola > nota.txt"
        _ = t.submit()
        #expect(t.fs.read("/home/mesa/Documentos/nota.txt") == "hola")
    }

    @Test func effects() {
        var t = TerminalSession()
        t.input = "open notas"
        #expect(t.submit() == .open(.notes))
        t.input = "clear"
        #expect(t.submit() == .clear)
        #expect(t.lines.isEmpty)
        t.input = "nada"
        _ = t.submit()
        #expect(t.lines.last?.contains("no encontrado") == true)
        t.input = "cle"
        t.complete()
        #expect(t.input == "clear")
        t.recall(older: true)
        #expect(t.input == "nada")
    }

    @Test func paths() {
        #expect(VirtualFS.resolve("../etc", from: "/home/mesa") == "/home/etc")
        #expect(VirtualFS.resolve("~/Proyectos", from: "/") == "/home/mesa/Proyectos")
        #expect(VirtualFS.resolve("/", from: "/home") == "/")
    }
}

@Suite("Juegos")
struct GameTests {
    @Test func minesweeperFirstClickIsSafe() {
        for seed in 1...30 {
            var m = Minesweeper(difficulty: .medium, seed: UInt64(seed))
            m.reveal(5, 5)
            #expect(m.state == .playing || m.state == .won)
            #expect(m.cells.filter(\.mine).count == m.mineCount)
            #expect(!m.cell(5, 5).mine)
        }
    }

    @Test func minesweeperFlagsAndWin() {
        var m = Minesweeper(difficulty: .easy, seed: 4)
        m.reveal(0, 0)
        for r in 0..<m.rows {
            for c in 0..<m.columns where !m.cell(r, c).mine { m.reveal(r, c) }
        }
        #expect(m.state == .won)
        #expect(m.flagsLeft == 0)
    }

    @Test func game2048Slides() {
        #expect(Game2048.slide([2, 2, 2, 2]).0 == [4, 4, 0, 0])
        #expect(Game2048.slide([4, 0, 4, 8]).0 == [8, 8, 0, 0])
        #expect(Game2048.slide([2, 4, 8, 16]).0 == [2, 4, 8, 16])
        var g = Game2048(seed: 9)
        #expect(g.tiles.filter { $0 > 0 }.count == 2)
        var moved = false
        for d in [Game2048.Direction.left, .right, .up, .down] where g.move(d) { moved = true; break }
        #expect(moved)
        #expect(g.canUndo)
    }

    @Test func solitaireDealsAndRules() {
        let s = Solitaire(seed: 2)
        #expect(s.tableau.map(\.count) == [1, 2, 3, 4, 5, 6, 7])
        #expect(s.stock.count == 24)
        #expect(s.tableau.allSatisfy { $0.last?.faceUp == true })
        let redSeven = PlayingCard(suit: .hearts, rank: 7, faceUp: true)
        let blackEight = PlayingCard(suit: .spades, rank: 8, faceUp: true)
        #expect(Solitaire.canStack(redSeven, onTableau: blackEight))
        #expect(!Solitaire.canStack(blackEight, onTableau: redSeven))
        #expect(Solitaire.canStack(PlayingCard(suit: .clubs, rank: 13), onTableau: nil))
        #expect(Solitaire.canStack(PlayingCard(suit: .clubs, rank: 1), onFoundation: []))
    }

    @Test func solitaireStockCycles() {
        var s = Solitaire(seed: 3)
        for _ in 0..<24 { s.draw() }
        #expect(s.stock.isEmpty && s.waste.count == 24)
        s.draw()
        #expect(s.stock.count == 24 && s.waste.isEmpty)
    }
}

@Suite("Contenido")
struct ContentTests {
    @Test func notesSortPinnedFirst() {
        let sorted = NoteOrder.sorted(Note.samples)
        #expect(sorted.first?.pinned == true)
        #expect(NoteOrder.sorted(Note.samples, query: "café").count == 1)
        #expect(NoteOrder.folders(Note.samples).first == "Notas")
    }

    @Test func browserInput() {
        #expect(BrowserInput.url(for: "apple.com")?.absoluteString == "https://apple.com")
        #expect(BrowserInput.url(for: "https://x.org/a")?.absoluteString == "https://x.org/a")
        #expect(BrowserInput.url(for: "hola mundo")?.host() == "duckduckgo.com")
        #expect(BrowserInput.displayHost(URL(string: "https://www.apple.com/es/")) == "apple.com")
    }

    @Test func spotlight() {
        let calc = Spotlight.results(for: "12*12", notes: [])
        #expect(calc.first?.title == "= 144")
        let apps = Spotlight.results(for: "calcu", notes: [])
        #expect(apps.first?.title == "Calculadora")
        let notes = Spotlight.results(for: "adaptador", notes: Note.samples + [Note(body: "Comprar adaptador")])
        #expect(notes.contains { if case .note = $0.kind { true } else { false } })
    }

    @Test func calendarGrid() {
        var c = MonthGrid.calendar
        c.timeZone = TimeZone(identifier: "Europe/Madrid")!
        let date = c.date(from: DateComponents(year: 2026, month: 6, day: 15))!
        let cells = MonthGrid.days(for: date, calendar: c)
        #expect(cells.count == 42)
        #expect(cells.compactMap { $0 }.count == 30)
        // 1 June 2026 is a Monday: no padding.
        #expect(cells.first! != nil)
    }

    @Test func weatherCodes() {
        #expect(WeatherReport.describe(0).text == "Despejado")
        #expect(WeatherReport.describe(95).symbol == "cloud.bolt.rain.fill")
        #expect(WeatherReport.demo.days.count == 7)
    }

    @Test func weatherDecodes() throws {
        let json = """
        {"current":{"temperature_2m":20.5,"apparent_temperature":19,"weather_code":3,"wind_speed_10m":8,"relative_humidity_2m":50},
         "daily":{"time":["2026-06-10"],"weather_code":[3],"temperature_2m_max":[24],"temperature_2m_min":[12]},
         "hourly":{"time":["2026-06-10T10:00"],"temperature_2m":[19],"weather_code":[2]}}
        """
        let r = try WeatherReport.decode(Data(json.utf8), city: "Madrid")
        #expect(r.temperature == 20.5)
        #expect(r.days.first?.high == 24)
        #expect(r.hours.count == 1)
    }

    @Test func timers() {
        let t0 = Date(timeIntervalSince1970: 0)
        var s = Stopwatch()
        s.start(at: t0)
        s.lap(at: t0.addingTimeInterval(10))
        s.stop(at: t0.addingTimeInterval(15))
        #expect(s.elapsed(at: t0.addingTimeInterval(100)) == 15)
        #expect(s.laps == [10])
        #expect(Stopwatch.format(75.5) == "01:15,50")
        var c = Countdown(duration: 60)
        c.start(at: t0)
        #expect(c.remaining(at: t0.addingTimeInterval(20)) == 40)
        c.pause(at: t0.addingTimeInterval(20))
        #expect(c.remaining(at: t0.addingTimeInterval(500)) == 40)
        var p = Pomodoro()
        for _ in 0..<3 { p.advance(); p.advance() }
        #expect(p.advance() == .longBreak)
    }

    @Test func iconGrid() {
        let area = DRect(x: 0, y: 30, width: 1280, height: 600)
        let spots = IconGrid.arranged(count: 4, in: area)
        #expect(Set(spots.map { "\($0.x),\($0.y)" }).count == 4)
        let snapped = IconGrid.snap(DPoint(x: 10, y: 40), in: area, taken: [])
        #expect(snapped.x == IconGrid.cell.width / 2)
        let taken = IconGrid.snap(DPoint(x: 10, y: 40), in: area, taken: [snapped])
        #expect(taken != snapped)
    }

    @Test func everyAppHasDistinctNameAndSymbol() {
        #expect(Set(AppID.allCases.map(\.name)).count == AppID.allCases.count)
        #expect(Set(AppID.allCases.map(\.symbol)).count == AppID.allCases.count)
        #expect(Set(Wallpaper.presets.map(\.name)).count == Wallpaper.presets.count)
        #expect(Set(WorldCity.catalog.map(\.name)).count == WorldCity.catalog.count)
    }

    @Test func deckNavigation() {
        var d = SlideDeck.sample
        d.previous()
        #expect(d.current == 0)
        for _ in 0..<10 { d.next() }
        #expect(d.current == d.slides.count - 1)
        d.addSlide()
        #expect(d.slides.count == SlideDeck.sample.slides.count + 1)
        d.removeCurrent()
        #expect(d.slides.count == SlideDeck.sample.slides.count)
    }

    @Test func iconFilesMatchTheirApp() {
        #expect(IconSlots.slot(forFileName: "safari.png") == "browser")
        #expect(IconSlots.slot(forFileName: "Finder.PNG") == "files")
        #expect(IconSlots.slot(forFileName: "system settings.png") == "settings")
        #expect(IconSlots.slot(forFileName: "trash (empty).png") == "trash")
        #expect(IconSlots.slot(forFileName: "trash (full) (lq).png") == "trash-full")
        #expect(IconSlots.slot(forFileName: "Calendario.jpg") == "calendar")
        #expect(IconSlots.slot(forFileName: "música.png") == "music")
        #expect(IconSlots.slot(forFileName: "activity_monitor.png") == "monitor")
        #expect(IconSlots.slot(forFileName: "mail.png") == nil)
        // Every slot is reachable by its own id and slots are unique.
        for slot in IconSlots.all { #expect(IconSlots.slot(forFileName: slot.id + ".png") == slot.id) }
        #expect(Set(IconSlots.all.map(\.id)).count == IconSlots.all.count)
    }

    @Test func olderSavedSettingsKeepTheirValues() throws {
        // Saved by a version without hot corners or window shadows: nothing is lost, new options get defaults.
        let json = #"{"settings":{"wallpaper":3,"dockIconSize":64,"theme":"light"},"quickNote":"Hola"}"#
        let snapshot = try #require(DeskSnapshot.decode(Data(json.utf8)))
        #expect(snapshot.settings.wallpaper == 3)
        #expect(snapshot.settings.dockIconSize == 64)
        #expect(snapshot.settings.theme == .light)
        #expect(snapshot.settings.cornerBottomRight == .showDesktop)
        #expect(snapshot.quickNote == "Hola")
        #expect(!snapshot.notes.isEmpty)
        // And a round trip keeps everything.
        var s = DeskSettings()
        s.setAction(.lock, for: .bottomLeft)
        s.accent = .pink
        s.pointerColor = .orange
        s.titleDoubleClick = .minimize
        s.nightShift = true
        s.computerName = "Despacho"
        let back = try JSONDecoder().decode(DeskSettings.self, from: JSONEncoder().encode(s))
        #expect(back == s)
    }

    @Test func newSettingsHaveSensibleDefaults() throws {
        let old = try JSONDecoder().decode(DeskSettings.self, from: Data(#"{"wallpaper":2}"#.utf8))
        #expect(old.accent == .blue)
        #expect(old.clock24h && old.snapToEdges && old.showBanners)
        #expect(!old.nightShift && !old.menuBarAutoHide)
        #expect(old.windowCornerRadius == 22)
        #expect(Set(AccentChoice.allCases.map(\.hex)).count == AccentChoice.allCases.count)
        #expect(Set(PointerColor.allCases.map(\.title)).count == PointerColor.allCases.count)
    }

    @Test func iconPicturesAreRecognisedByMessyNames() {
        let cases: [(String, String?)] = [
            ("Safari.png", "browser"), ("macOS Safari icon 1024.png", "browser"), ("WhatsApp-Tahoe@2x.png", "whatsapp"),
            ("System Settings (Big Sur).png", "settings"), ("SystemSettings.png", "settings"), ("Twitter.png", "x"), ("x.png", "x"),
            ("trash (full) (lq).png", "trash-full"), ("Notas_512x512.png", "notes"), ("Google Maps.png", "googlemaps"),
            ("Maps.png", "maps"), ("Google Docs v2.png", "docs"), ("Voice Memos.png", "recorder"), ("Microsoft Excel.png", "sheet"),
            ("Instagram_logo_2024.png", "instagram"), ("spotify.png", "spotify"), ("Activity Monitor.png", "monitor"),
            ("icon.png", nil), ("vacaciones 2024.png", nil), ("512x512.png", nil),
        ]
        for (file, slot) in cases {
            #expect(IconSlots.slot(forFileName: file) == slot, "\(file)")
        }
        #expect(IconSlots.all.contains { $0.id == "whatsapp" })
        #expect(Set(IconSlots.all.map(\.id)).count == IconSlots.all.count)
    }

    @Test func accessoriesMoveThePointerTheRightWay() throws {
        let up = AccessoryMath.mouseMove(dx: 0, dy: 5, speed: 1)
        #expect(up.y < 0 && up.x == 0)
        let slow = AccessoryMath.mouseMove(dx: 2, dy: 0, speed: 1).x
        let fast = AccessoryMath.mouseMove(dx: 40, dy: 0, speed: 1).x
        #expect(fast / 40 > slow / 2)
        #expect(AccessoryMath.mouseMove(dx: 4, dy: 0, speed: 2).x == 2 * AccessoryMath.mouseMove(dx: 4, dy: 0, speed: 1).x)
        #expect(AccessoryMath.wheel(x: 0, y: 1, natural: true).y == -AccessoryMath.wheel(x: 0, y: 1, natural: false).y)
        let rest = AccessoryMath.stick(x: 0.05, y: -0.08, speed: 1)
        #expect(rest.x == 0 && rest.y == 0)
        let push = AccessoryMath.stick(x: 1, y: 0, speed: 1)
        #expect(push.x > 1000 && push.y == 0)
        #expect(AccessoryMath.stick(x: 0, y: 1, speed: 1).y < 0)
        var s = DeskSettings()
        #expect(s.useAccessories && s.mouseSpeed == 1)
        s.mouseSpeed = 9
        let back = try JSONDecoder().decode(DeskSettings.self, from: JSONEncoder().encode(s))
        #expect(back.mouseSpeed == 4)
    }

    @Test func webAppsCatalogIsClean() {
        let all = WebApp.catalog
        #expect(all.count >= 20)
        #expect(Set(all.map(\.id)).count == all.count)
        #expect(Set(all.map { Spotlight.fold($0.name) }).count == all.count)
        for w in all {
            #expect(w.url.hasPrefix("https://"), "\(w.id)")
            #expect(URL(string: w.url)?.host != nil, "\(w.id)")
            if let scheme = w.scheme { #expect(scheme.hasSuffix("://") && URL(string: scheme) != nil, "\(w.id)") }
            #expect(!w.detail.isEmpty && !w.symbol.isEmpty)
        }
        #expect(WebApp.named("whatsapp")?.name == "WhatsApp")
        #expect(WebApp.matching(Spotlight.fold("Insta")).map(\.id) == ["instagram"])
        let found = Spotlight.results(for: "whats", notes: [])
        #expect(found.contains { $0.kind == .webApp("whatsapp") })
    }

    @Test func anySiteCanBecomeAnApp() throws {
        let bank = try #require(WebApp.custom(name: "Mi banco", address: "mibanco.es", scheme: "mibanco"))
        #expect(bank.url == "https://mibanco.es" && bank.scheme == "mibanco://" && bank.isCustom)
        #expect(bank.name == "Mi banco" && bank.host == "mibanco.es")
        // Same site, same id (it is saved): never a per-launch hash.
        #expect(WebApp.custom(name: "Mi banco", address: "https://mibanco.es", scheme: "")?.id == bank.id)
        #expect(WebApp.custom(name: "", address: "www.ejemplo.com/ruta")?.name == "ejemplo.com")
        #expect(WebApp.custom(name: "X", address: "no vale") == nil)
        #expect(WebApp.custom(name: "X", address: "localhost") == nil)
        #expect(WebApp.custom(name: "X", address: "") == nil)
        #expect(WebApp.named(bank.id, custom: [bank]) == bank)
        #expect(WebApp.matching(Spotlight.fold("banco"), custom: [bank]).map(\.id) == [bank.id])
        #expect(Spotlight.results(for: "banco", notes: [], customWebApps: [bank]).contains { $0.kind == .webApp(bank.id) })
        var s = DeskSettings()
        s.customWebApps = [bank]
        let back = try JSONDecoder().decode(DeskSettings.self, from: JSONEncoder().encode(s))
        #expect(back.customWebApps == [bank])
    }

    @Test func comfortOptionsSurviveAndClamp() throws {
        var s = DeskSettings()
        #expect(s.powerSaving == .auto && s.showFileExtensions && s.wallpaperRotation == .never && s.windowGlass)
        s.windowGlass = false
        #expect(try !JSONDecoder().decode(DeskSettings.self, from: JSONEncoder().encode(s)).windowGlass)
        s.powerSaving = .on; s.showFileExtensions = false; s.scrollSpeed = 2; s.doubleClickSpeed = 0.3; s.wallpaperRotation = .daily
        let back = try JSONDecoder().decode(DeskSettings.self, from: JSONEncoder().encode(s))
        #expect(back.powerSaving == .on && !back.showFileExtensions && back.scrollSpeed == 2 && back.doubleClickSpeed == 0.3 && back.wallpaperRotation == .daily)
        let wild = try JSONDecoder().decode(DeskSettings.self, from: Data(#"{"scrollSpeed": 40, "doubleClickSpeed": 0}"#.utf8))
        #expect(wild.scrollSpeed == 3 && wild.doubleClickSpeed == 0.2)
        #expect(DeskSettings().savesPower(systemLowPower: true))
        #expect(!DeskSettings().savesPower(systemLowPower: false))
        #expect(back.savesPower(systemLowPower: false))
    }

    @Test func fileNamesHideTheirExtension() {
        #expect(DeskSettings.displayName("Gastos.csv", showExtension: false) == "Gastos")
        #expect(DeskSettings.displayName("foto.final.jpg", showExtension: false) == "foto.final")
        #expect(DeskSettings.displayName(".profile", showExtension: false) == ".profile")
        #expect(DeskSettings.displayName("LEEME", showExtension: false) == "LEEME")
        #expect(DeskSettings.displayName("Gastos.csv", showExtension: true) == "Gastos.csv")
    }

    @Test func wallpaperRotationSlots() {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: "Europe/Madrid")!
        let a = cal.date(from: DateComponents(year: 2026, month: 12, day: 9, hour: 10, minute: 5))!
        let b = cal.date(from: DateComponents(year: 2026, month: 12, day: 9, hour: 10, minute: 59))!
        let c = cal.date(from: DateComponents(year: 2026, month: 12, day: 9, hour: 11))!
        let d = cal.date(from: DateComponents(year: 2026, month: 12, day: 10, hour: 0))!
        #expect(WallpaperRotation.never.slot(for: a, calendar: cal) == nil)
        #expect(WallpaperRotation.hourly.slot(for: a, calendar: cal) == WallpaperRotation.hourly.slot(for: b, calendar: cal))
        #expect(WallpaperRotation.hourly.slot(for: b, calendar: cal) != WallpaperRotation.hourly.slot(for: c, calendar: cal))
        #expect(WallpaperRotation.daily.slot(for: a, calendar: cal) == WallpaperRotation.daily.slot(for: c, calendar: cal))
        #expect(WallpaperRotation.daily.slot(for: c, calendar: cal) != WallpaperRotation.daily.slot(for: d, calendar: cal))
        #expect(WallpaperRotation.next(after: 2, count: 3) == 0)
        #expect(WallpaperRotation.next(after: 0, count: 3) == 1)
        #expect(WallpaperRotation.next(after: 5, count: 0) == 0)
    }

    @Test func glassLevelKeepsOldTransparencySwitch() throws {
        #expect(DeskSettings().glassLevel == .standard)
        let reduced = try JSONDecoder().decode(DeskSettings.self, from: Data(#"{"reduceTransparency":true}"#.utf8))
        #expect(reduced.glassLevel == .solid)
        let chosen = try JSONDecoder().decode(DeskSettings.self, from: Data(#"{"reduceTransparency":true,"glassLevel":"clear"}"#.utf8))
        #expect(chosen.glassLevel == .clear)
        var s = DeskSettings()
        s.glassLevel = .frosted
        let back = try JSONDecoder().decode(DeskSettings.self, from: JSONEncoder().encode(s))
        #expect(back.glassLevel == .frosted)
        #expect(Set(GlassLevel.allCases.map(\.title)).count == GlassLevel.allCases.count)
        #expect(GlassLevel.allCases.map(\.veil) == GlassLevel.allCases.map(\.veil).sorted())
        #expect(!GlassLevel.invisible.hasGlass && GlassLevel.invisible.veil == 0)
        #expect(DeskSettings().glassBlur)
        s.glassBlur = false
        #expect(try JSONDecoder().decode(DeskSettings.self, from: JSONEncoder().encode(s)).glassBlur == false)
    }

    @Test func windowSummaryIgnoresDrags() {
        var wm = WindowManager()
        let a = wm.open(.notes)
        _ = wm.open(.calculator)
        let before = WindowSummary(wm)
        #expect(before.focusedApp == .calculator)
        #expect(before.running == [.notes, .calculator])
        wm.move(a, by: DPoint(x: 40, y: 25))
        wm.resize(a, edge: .bottomRight, by: DPoint(x: 30, y: 30))
        let afterDrag = WindowSummary(wm)
        #expect(afterDrag == before)
        wm.minimize(a)
        let afterMinimize = WindowSummary(wm)
        #expect(afterMinimize != before)
        #expect(afterMinimize.minimized.map(\.id) == [a])
        #expect(afterMinimize.recents(pinned: []).isEmpty)
    }

    @Test func windowPlacementAndDockRecents() throws {
        var wm = WindowManager()
        wm.area = DRect(x: 0, y: 30, width: 1280, height: 600)
        let size = DSize(width: 400, height: 300)
        let centred = wm.placedFrame(size: size, placement: .center, pointer: nil)
        #expect(abs(centred.midX - 640) < 0.5)
        let nearCorner = wm.placedFrame(size: size, placement: .pointer, pointer: DPoint(x: 1270, y: 620))
        #expect(nearCorner.maxX <= 1280 && nearCorner.maxY <= 630)
        let a = wm.open(.notes)
        _ = wm.open(.terminal)
        wm.close(a)
        wm.quit(.terminal)
        #expect(wm.dockRecents(pinned: []) == [.terminal, .notes])
        #expect(wm.dockRecents(pinned: [.notes]) == [.terminal])
        _ = wm.open(.terminal)
        #expect(wm.dockRecents(pinned: []) == [.notes])
        // Windows saved before «history» existed still load.
        var old = try #require(try JSONSerialization.jsonObject(with: JSONEncoder().encode(wm)) as? [String: Any])
        old["history"] = nil
        let back = try JSONDecoder().decode(WindowManager.self, from: JSONSerialization.data(withJSONObject: old))
        #expect(back.windows.count == wm.windows.count)
    }

    @Test func sampleBudgetAddsUp() {
        let csv = "Concepto;Enero;Febrero;Marzo;Total\nAlquiler;650;650;650;=SUMA(B2:D2)\nLuz;48,20;52,75;44,10;=SUMA(B3:D3)\n"
            + "Internet;30;30;30;=SUMA(B4:D4)\nComida;210,40;198,90;225,15;=SUMA(B5:D5)\nTransporte;40;35,50;42;=SUMA(B6:D6)\n"
            + "Total;=SUMA(B2:B6);=SUMA(C2:C6);=SUMA(D2:D6);=SUMA(E2:E6)\n;;;;\nMedia al mes;;;;=REDONDEAR(E7/3)"
        let sheet = Sheet.fromCSV(csv)
        #expect(sheet.display(Sheet.Address("E7")!) == "2937")
        #expect(sheet.display(Sheet.Address("B7")!) == "978,6")
        #expect(sheet.display(Sheet.Address("E9")!) == "979")
    }

    @Test func nightShiftSchedule() {
        var s = DeskSettings()
        #expect(!s.nightShiftActive(hour: 23))
        s.nightShift = true
        #expect(s.nightShiftActive(hour: 12))
        s.nightShiftScheduled = true
        #expect(s.nightShiftActive(hour: 23) && s.nightShiftActive(hour: 3))
        #expect(!s.nightShiftActive(hour: 7) && !s.nightShiftActive(hour: 15))
        #expect(NightSchedule.contains(hour: 10, from: 9, to: 17))
        #expect(!NightSchedule.contains(hour: 17, from: 9, to: 17))
    }

    @Test func shakeFindsThePointer() {
        var d = ShakeDetector()
        // Slow, one-way movement is not a shake.
        var early = false
        for i in 0..<20 where d.add(dx: 40, at: Double(i) * 0.05) { early = true }
        #expect(!early)
        var shook = false
        for i in 0..<12 { if d.add(dx: i.isMultiple(of: 2) ? 160 : -160, at: 2 + Double(i) * 0.04) { shook = true } }
        #expect(shook)
    }

    @Test func menuBarClockPattern() {
        #expect(ClockFormat.pattern(weekday: true, date: true, seconds: false, h24: true) == "EEE d MMM  H:mm")
        #expect(ClockFormat.pattern(weekday: false, date: false, seconds: true, h24: true) == "H:mm:ss")
        #expect(ClockFormat.pattern(weekday: true, date: false, seconds: false, h24: false) == "EEE  h:mm a")
    }

    @Test func hotCornersNeedBothEdges() {
        #expect(HotCorner.at(0, 0, width: 1280, height: 720) == .topLeft)
        #expect(HotCorner.at(1279, 1, width: 1280, height: 720) == .topRight)
        #expect(HotCorner.at(1, 719, width: 1280, height: 720) == .bottomLeft)
        #expect(HotCorner.at(1280, 720, width: 1280, height: 720) == .bottomRight)
        #expect(HotCorner.at(0, 300, width: 1280, height: 720) == nil)
        #expect(HotCorner.at(600, 0, width: 1280, height: 720) == nil)
    }

    @Test func textStatsAndUntitledNames() {
        #expect(TextStats.words("Hola  mundo\nque tal") == 4)
        #expect(TextStats.lines("a\nb\nc") == 3)
        #expect(TextStats.lines("") == 0)
        #expect(TextStats.summary("Hola") == "1 palabra · 4 caracteres")
        #expect(DocumentNames.untitled(existing: []) == "Sin título.txt")
        #expect(DocumentNames.untitled(existing: ["Sin título.txt", "Sin título 2.txt"]) == "Sin título 3.txt")
    }

    @Test func viewerZoomStepsAndCycle() {
        #expect(ViewerZoom.zoomIn(1) == 1.25)
        #expect(ViewerZoom.zoomOut(1) == 0.8)
        #expect(ViewerZoom.zoomIn(4) == 4)
        #expect(ViewerZoom.zoomOut(0.25) == 0.25)
        #expect(ViewerZoom.scrolled(1, by: -400) > 1)
        #expect(ViewerZoom.scrolled(4, by: -4000) == 4)
        #expect(ViewerZoom.label(1.25) == "125 %")
        #expect(Cycle.step(["a", "b", "c"], from: "c", by: 1) == "a")
        #expect(Cycle.step(["a", "b", "c"], from: "a", by: -1) == "c")
        #expect(Cycle.step([String](), from: nil, by: 1) == nil)
    }

    @Test func mapPanAndZoom() {
        let a = MapArea(latitude: 40, longitude: -3, latitudeDelta: 2, longitudeDelta: 4)
        // Dragging right by half the width moves the centre west by half the span.
        let p = a.panned(dx: 400, dy: 0, width: 800, height: 600)
        #expect(abs(p.longitude - (-5)) < 0.0001)
        // Dragging down moves north.
        #expect(a.panned(dx: 0, dy: 300, width: 800, height: 600).latitude > a.latitude)
        #expect(a.zoomed(by: 0.5).latitudeDelta == 1)
        #expect(a.zoomed(by: 0.000001).latitudeDelta == 0.002)
        #expect(a.zoomed(by: 1000).longitudeDelta == 300)
        #expect(MapArea(latitude: 0, longitude: 179, latitudeDelta: 1, longitudeDelta: 4).panned(dx: -400, dy: 0, width: 800, height: 600).longitude < 0)
        #expect(Set(MapPlace.favorites.map(\.name)).count == MapPlace.favorites.count)
    }

    @Test func spreadsheetFormulas() {
        var s = Sheet()
        func a(_ n: String) -> Sheet.Address { Sheet.Address(n)! }
        s[a("B2")] = "650"
        s[a("B3")] = "45,30"
        s[a("B4")] = "29,9"
        s[a("B5")] = "=SUMA(B2:B4)"
        #expect(s.display(a("B5")) == "725,2")
        s[a("C1")] = "=PROMEDIO(B2:B4)"
        #expect(s.value(a("C1")) == .number((650 + 45.3 + 29.9) / 3))
        s[a("C2")] = "=MAX(B2:B4) - MIN(B2:B4)"
        #expect(s.display(a("C2")) == "620,1")
        s[a("C3")] = "=REDONDEAR(B3 * 1,21; 2)"
        #expect(s.display(a("C3")) == "54,81")
        s[a("C4")] = "=SI(B2 > 600; 1; 0)"
        #expect(s.display(a("C4")) == "1")
        s[a("C5")] = "=(2+3)*4^2/10"
        #expect(s.display(a("C5")) == "8")
        s[a("C6")] = "=CONTAR(A1:C5)"
        #expect(s.value(a("C6")) == .number(9))
        // Errors.
        s[a("D1")] = "=D2"
        s[a("D2")] = "=D1"
        #expect(s.display(a("D1")) == "#CIRC")
        s[a("D3")] = "=1/0"
        #expect(s.display(a("D3")) == "#DIV/0")
        s[a("D4")] = "=FOO(1)"
        #expect(s.display(a("D4")) == "#NOMBRE")
        s[a("D5")] = "=SUMA(B2:B4"
        #expect(s.display(a("D5")) == "#ERROR")
        s[a("A1")] = "Concepto"
        s[a("D6")] = "=A1+1"
        #expect(s.display(a("D6")) == "#VALOR")
        // Empty input clears the cell.
        s[a("A1")] = "  "
        #expect(s.cells["A1"] == nil)
    }

    @Test func spreadsheetAddressesAutoSumAndCSV() {
        #expect(Sheet.Address("b12") == Sheet.Address(column: 1, row: 11))
        #expect(Sheet.Address("$C$3")?.name == "C3")
        #expect(Sheet.Address("AA1") == nil)
        #expect(Sheet.Address("A0") == nil)
        #expect(Sheet.Address(column: 0, row: 0).moved(dx: -1, dy: -1).name == "A1")
        let csv = "Concepto;Importe\nCafé;1,80\nCable HDMI;12,99\n\"Comida; cena\";14,50"
        var s = Sheet.fromCSV(csv)
        #expect(s.display(Sheet.Address("A4")!) == "Comida; cena")
        #expect(s.autoSum(at: Sheet.Address("B5")!) == "=SUMA(B2:B4)")
        s[Sheet.Address("B5")!] = s.autoSum(at: Sheet.Address("B5")!)!
        #expect(s.display(Sheet.Address("B5")!) == "29,29")
        #expect(Sheet.fromCSV(s.csv()) == s)
        #expect(Sheet.fromCSV("a,b\n1,2").display(Sheet.Address("B2")!) == "2")
    }

    @Test func iPhoneAppsAreListedOnceAndInOrder() {
        #expect(Set(PhoneApp.catalog.map { $0.id.lowercased() }).count == PhoneApp.catalog.count)
        #expect(Set(PhoneApp.catalog.map(\.name)).count == PhoneApp.catalog.count)
        let reported = [
            PhoneApp.reported(id: "net.whatsapp.WhatsApp", name: "WhatsApp", system: false),
            PhoneApp.reported(id: "net.whatsapp.WhatsApp", name: "WhatsApp", system: false),
            PhoneApp.reported(id: "com.example.banco", name: "Árbol Banco", system: false),
            PhoneApp.reported(id: "com.apple.mobilesafari", name: "Safari", system: true),
            PhoneApp.reported(id: "com.apple.SomeHiddenHelper", name: "Helper", system: true),
            PhoneApp.reported(id: "com.lololo.mesa", name: "Mesa", system: false),
        ]
        let shown = PhoneApp.arrange(reported, excluding: "com.lololo.mesa")
        #expect(shown.map(\.name) == ["Árbol Banco", "Safari", "WhatsApp"])
        #expect(shown.last?.symbol == "phone.bubble.fill")
        #expect(PhoneApp.reported(id: "com.example.banco", name: "", system: false).color == shown.first?.color)
        #expect(PhoneApp.matching("arbol", in: shown).count == 1)
    }
}
