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

    static let `default` = DeskSettings()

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

    static func encode(_ s: DeskSnapshot) -> Data? { try? JSONEncoder().encode(s) }
    static func decode(_ d: Data) -> DeskSnapshot? { try? JSONDecoder().decode(DeskSnapshot.self, from: d) }
}
