import Foundation

/// Everything the user tunes, on the iPhone or in the desktop's Ajustes window. Saved as JSON.
struct DeskSettings: Codable, Equatable, Sendable {
    enum DockEdge: String, Codable, CaseIterable, Sendable {
        case bottom, left, right

        var title: String {
            switch self {
            case .bottom: "Abajo"
            case .left: "Izquierda"
            case .right: "Derecha"
            }
        }
    }

    enum Theme: String, Codable, CaseIterable, Sendable {
        case dark, light

        var title: String { self == .dark ? "Oscuro" : "Claro" }
    }

    /// -1 = dynamic (changes with the time of day), otherwise an index into `Wallpaper.presets`.
    var wallpaper = 0
    /// A picture from Archivos used as the wallpaper (set from Vista previa); nil = the preset above.
    var wallpaperFile: String?
    var theme = Theme.dark
    var dockEdge = DockEdge.bottom
    var dockAutoHide = false
    var dockMagnify = true
    var dockIconSize: Double = 50
    var pinnedApps: [AppID] = [.files, .browser, .notes, .photos, .music, .calendar, .reminders, .terminal, .settings]
    var pointerSize: Double = 1.0
    var trackpadSpeed: Double = 1.2
    var trackpadAcceleration: Double = 0.6
    var naturalScroll = true
    var tapToClick = true
    var clickHaptics = true
    var showWidgets = true
    var widgets: [DesktopWidget] = [.clock, .calendar, .weather, .battery]
    var showDesktopIcons = true
    var focusMode = false
    var screenSaverMinutes = 5
    var dimming: Double = 0
    var showSeconds = false
    var weatherCity = "Madrid"
    var worldCities = WorldCity.defaults
    var reduceMotion = false
    var restoreSession = true
    var windowShadows = true
    /// Esquinas activas: what happens when the pointer is pushed into each corner of the screen.
    var cornerTopLeft = HotCornerAction.missionControl
    var cornerTopRight = HotCornerAction.notificationCenter
    var cornerBottomLeft = HotCornerAction.none
    var cornerBottomRight = HotCornerAction.showDesktop

    static let `default` = DeskSettings()

    func action(for corner: HotCorner) -> HotCornerAction {
        switch corner {
        case .topLeft: cornerTopLeft
        case .topRight: cornerTopRight
        case .bottomLeft: cornerBottomLeft
        case .bottomRight: cornerBottomRight
        }
    }

    mutating func setAction(_ action: HotCornerAction, for corner: HotCorner) {
        switch corner {
        case .topLeft: cornerTopLeft = action
        case .topRight: cornerTopRight = action
        case .bottomLeft: cornerBottomLeft = action
        case .bottomRight: cornerBottomRight = action
        }
    }

    mutating func togglePin(_ app: AppID) {
        if let i = pinnedApps.firstIndex(of: app) { pinnedApps.remove(at: i) } else { pinnedApps.append(app) }
    }

    mutating func toggleWidget(_ w: DesktopWidget) {
        if let i = widgets.firstIndex(of: w) { widgets.remove(at: i) } else { widgets.append(w) }
    }

    /// Wallpaper to draw right now.
    func currentWallpaper(hour: Int) -> Wallpaper {
        Wallpaper.presets.indices.contains(wallpaper) ? Wallpaper.presets[wallpaper] : Wallpaper.dynamic(hour: hour)
    }
}

// MARK: - Saved data that survives new versions

extension DeskSettings {
    enum CodingKeys: String, CodingKey {
        case wallpaper, wallpaperFile, theme, dockEdge, dockAutoHide, dockMagnify, dockIconSize, pinnedApps, pointerSize
        case trackpadSpeed, trackpadAcceleration, naturalScroll, tapToClick, clickHaptics, showWidgets, widgets
        case showDesktopIcons, focusMode, screenSaverMinutes, dimming, showSeconds, weatherCity, worldCities
        case reduceMotion, restoreSession, windowShadows
        case cornerTopLeft, cornerTopRight, cornerBottomLeft, cornerBottomRight
    }

    /// Every field is optional when reading: settings saved by an older version keep their values and
    /// new options take their defaults (instead of the whole file being thrown away).
    init(from decoder: Decoder) throws {
        self.init()
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ value: inout T) {
            if let v = try? c.decodeIfPresent(T.self, forKey: key) { value = v }
        }
        read(.wallpaper, &wallpaper); read(.wallpaperFile, &wallpaperFile); read(.theme, &theme); read(.dockEdge, &dockEdge)
        read(.dockAutoHide, &dockAutoHide); read(.dockMagnify, &dockMagnify); read(.dockIconSize, &dockIconSize)
        read(.pinnedApps, &pinnedApps); read(.pointerSize, &pointerSize); read(.trackpadSpeed, &trackpadSpeed)
        read(.trackpadAcceleration, &trackpadAcceleration); read(.naturalScroll, &naturalScroll)
        read(.tapToClick, &tapToClick); read(.clickHaptics, &clickHaptics); read(.showWidgets, &showWidgets)
        read(.widgets, &widgets); read(.showDesktopIcons, &showDesktopIcons); read(.focusMode, &focusMode)
        read(.screenSaverMinutes, &screenSaverMinutes); read(.dimming, &dimming); read(.showSeconds, &showSeconds)
        read(.weatherCity, &weatherCity); read(.worldCities, &worldCities); read(.reduceMotion, &reduceMotion)
        read(.restoreSession, &restoreSession); read(.windowShadows, &windowShadows)
        read(.cornerTopLeft, &cornerTopLeft); read(.cornerTopRight, &cornerTopRight)
        read(.cornerBottomLeft, &cornerBottomLeft); read(.cornerBottomRight, &cornerBottomRight)
    }
}

// MARK: - Hot corners

enum HotCorner: String, CaseIterable, Identifiable, Sendable {
    case topLeft, topRight, bottomLeft, bottomRight

    var id: String { rawValue }

    var title: String {
        switch self {
        case .topLeft: "Arriba a la izquierda"
        case .topRight: "Arriba a la derecha"
        case .bottomLeft: "Abajo a la izquierda"
        case .bottomRight: "Abajo a la derecha"
        }
    }

    /// The corner the point is pushed into (within `margin` points of both edges), if any.
    static func at(_ x: Double, _ y: Double, width: Double, height: Double, margin: Double = 2) -> HotCorner? {
        let left = x <= margin, right = x >= width - margin, top = y <= margin, bottom = y >= height - margin
        switch (left, right, top, bottom) {
        case (true, _, true, _): return .topLeft
        case (_, true, true, _): return .topRight
        case (true, _, _, true): return .bottomLeft
        case (_, true, _, true): return .bottomRight
        default: return nil
        }
    }
}

enum HotCornerAction: String, Codable, CaseIterable, Identifiable, Sendable {
    case none, missionControl, showDesktop, launcher, notificationCenter, controlCenter, spotlight, lock, screenSaver

    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: "Nada"
        case .missionControl: "Ver todas las ventanas"
        case .showDesktop: "Mostrar el escritorio"
        case .launcher: "Todas las apps"
        case .notificationCenter: "Notificaciones"
        case .controlCenter: "Centro de control"
        case .spotlight: "Buscar"
        case .lock: "Bloquear pantalla"
        case .screenSaver: "Salvapantallas"
        }
    }

    var symbol: String {
        switch self {
        case .none: "minus"
        case .missionControl: "rectangle.3.group"
        case .showDesktop: "menubar.dock.rectangle"
        case .launcher: "square.grid.3x3"
        case .notificationCenter: "bell"
        case .controlCenter: "switch.2"
        case .spotlight: "magnifyingglass"
        case .lock: "lock"
        case .screenSaver: "sparkles.tv"
        }
    }
}

enum DesktopWidget: String, Codable, CaseIterable, Identifiable, Sendable {
    case clock, calendar, weather, battery, nowPlaying, note, reminders, worldClock

    var id: String { rawValue }

    var title: String {
        switch self {
        case .clock: "Reloj"
        case .calendar: "Calendario"
        case .weather: "Tiempo"
        case .battery: "Batería"
        case .nowPlaying: "Música"
        case .note: "Nota rápida"
        case .reminders: "Recordatorios"
        case .worldClock: "Reloj mundial"
        }
    }

    var symbol: String {
        switch self {
        case .clock: "clock"
        case .calendar: "calendar"
        case .weather: "cloud.sun"
        case .battery: "battery.75percent"
        case .nowPlaying: "music.note"
        case .note: "note.text"
        case .reminders: "checklist"
        case .worldClock: "globe"
        }
    }
}

/// What is saved between connections: windows, icons, notes and the rest of the user's things.
struct DeskSnapshot: Codable, Sendable {
    var windows = WindowManager()
    var settings = DeskSettings()
    var notes: [Note] = Note.samples
    var reminders: [Reminder] = Reminder.samples
    var items: [DesktopItem] = []
    var deck = SlideDeck.sample
    var bookmarks: [Bookmark] = Bookmark.defaults
    var history: [HistoryEntry] = []
    var calculator = CalculatorState()
    var bestScores: [String: Int] = [:]
    var quickNote = "Llamar a Marta a las 18:00"
    var strokes: [Stroke] = []

    /// Starting icons on a fresh desktop.
    static func starterItems(in area: DRect) -> [DesktopItem] {
        let names: [(String, DesktopItem.Kind)] = [
            ("Documentos", .folder), ("Proyectos", .folder), ("Bienvenida", .note(Note.samples[0].id)), ("Terminal", .app(.terminal)),
        ]
        let spots = IconGrid.arranged(count: names.count, in: area)
        return zip(names, spots).map { DesktopItem(name: $0.0.0, kind: $0.0.1, position: $0.1) }
    }

    enum CodingKeys: String, CodingKey {
        case windows, settings, notes, reminders, items, deck, bookmarks, history, calculator, bestScores, quickNote, strokes
    }

    init() {}

    /// Tolerant reading: a part that cannot be read keeps its default instead of losing everything.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func read<T: Decodable>(_ key: CodingKeys, _ value: inout T) {
            if let v = try? c.decodeIfPresent(T.self, forKey: key) { value = v }
        }
        read(.windows, &windows); read(.settings, &settings); read(.notes, &notes); read(.reminders, &reminders)
        read(.items, &items); read(.deck, &deck); read(.bookmarks, &bookmarks); read(.history, &history)
        read(.calculator, &calculator); read(.bestScores, &bestScores); read(.quickNote, &quickNote); read(.strokes, &strokes)
    }

    static func encode(_ s: DeskSnapshot) -> Data? { try? JSONEncoder().encode(s) }
    static func decode(_ d: Data) -> DeskSnapshot? { try? JSONDecoder().decode(DeskSnapshot.self, from: d) }
}
