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

    // Apariencia
    var accent = AccentChoice.blue
    /// Kept for settings saved by older versions: «Reducir transparencia» is now `glassLevel == .solid`.
    var reduceTransparency = false
    /// Ajustes → Apariencia → Cristal: from very see-through glass to no transparency at all.
    var glassLevel = GlassLevel.standard
    /// Blur what is behind the glass (off: only the colour veil, cheaper for the GPU).
    var glassBlur = true
    var increaseContrast = false
    var windowCornerRadius: Double = 22
    // Barra de menús
    var clock24h = true
    var showWeekday = true
    var showDate = true
    var showBatteryPercent = false
    var menuBarAutoHide = false
    // Ventanas
    var snapToEdges = true
    var titleDoubleClick = TitleDoubleClick.zoom
    var windowPlacement = WindowPlacement.cascade
    var minimizeEffect = MinimizeEffect.genie
    // Dock
    var dockShowRecents = true
    var dockBounce = true
    var dockIndicators = true
    var dockMagnifyAmount: Double = 0.6
    // Puntero
    var pointerColor = PointerColor.black
    var shakeToFind = true
    var showClicks = false
    // Pantalla
    var nightShift = false
    var nightShiftWarmth: Double = 0.5
    var nightShiftScheduled = false
    var nightShiftFrom = 22
    var nightShiftTo = 7
    // Notificaciones
    var showBanners = true
    var bannerSeconds: Double = 5
    var notificationPreviews = true
    // Sonido
    var interfaceSounds = true
    // General
    var computerName = "Mi Mesa"
    var screenshotsToDesktop = true
    // Rendimiento y comodidad
    var powerSaving = PowerSaving.auto
    var showFileExtensions = true
    var scrollSpeed: Double = 1.0
    var doubleClickSpeed: Double = 0.4
    var wallpaperRotation = WallpaperRotation.never
    /// Real Liquid Glass in window sidebars (they show the desktop behind the window, like macOS 26).
    var windowGlass = true
    // Ratón, teclado y mandos conectados al iPhone
    var useAccessories = true
    var mouseSpeed: Double = 1.0
    /// Apps and sites the person added themselves (they open in a window like the catalogue ones).
    var customWebApps: [WebApp] = []

    static let `default` = DeskSettings()

    /// Whether the warm night light is on at this hour (always, or between `nightShiftFrom` and `nightShiftTo`).
    func nightShiftActive(hour: Int) -> Bool {
        guard nightShift else { return false }
        guard nightShiftScheduled else { return true }
        return NightSchedule.contains(hour: hour, from: nightShiftFrom, to: nightShiftTo)
    }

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
        case accent, reduceTransparency, glassLevel, glassBlur, increaseContrast, windowCornerRadius
        case clock24h, showWeekday, showDate, showBatteryPercent, menuBarAutoHide
        case snapToEdges, titleDoubleClick, windowPlacement, minimizeEffect
        case dockShowRecents, dockBounce, dockIndicators, dockMagnifyAmount, pointerColor, shakeToFind, showClicks
        case nightShift, nightShiftWarmth, nightShiftScheduled, nightShiftFrom, nightShiftTo
        case showBanners, bannerSeconds, notificationPreviews, interfaceSounds, computerName, screenshotsToDesktop
        case powerSaving, showFileExtensions, scrollSpeed, doubleClickSpeed, wallpaperRotation, windowGlass
        case useAccessories, mouseSpeed, customWebApps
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
        read(.accent, &accent); read(.reduceTransparency, &reduceTransparency); read(.increaseContrast, &increaseContrast)
        read(.windowCornerRadius, &windowCornerRadius)
        // Older versions only had the «Reducir transparencia» switch: keep it meaning opaque.
        if !c.contains(.glassLevel), reduceTransparency { glassLevel = .solid }
        read(.glassLevel, &glassLevel); read(.glassBlur, &glassBlur)
        read(.clock24h, &clock24h); read(.showWeekday, &showWeekday); read(.showDate, &showDate)
        read(.showBatteryPercent, &showBatteryPercent); read(.menuBarAutoHide, &menuBarAutoHide)
        read(.snapToEdges, &snapToEdges); read(.titleDoubleClick, &titleDoubleClick); read(.windowPlacement, &windowPlacement)
        read(.minimizeEffect, &minimizeEffect)
        read(.dockShowRecents, &dockShowRecents); read(.dockBounce, &dockBounce); read(.dockIndicators, &dockIndicators)
        read(.dockMagnifyAmount, &dockMagnifyAmount)
        read(.pointerColor, &pointerColor); read(.shakeToFind, &shakeToFind); read(.showClicks, &showClicks)
        read(.nightShift, &nightShift); read(.nightShiftWarmth, &nightShiftWarmth); read(.nightShiftScheduled, &nightShiftScheduled)
        read(.nightShiftFrom, &nightShiftFrom); read(.nightShiftTo, &nightShiftTo)
        read(.showBanners, &showBanners); read(.bannerSeconds, &bannerSeconds); read(.notificationPreviews, &notificationPreviews)
        read(.interfaceSounds, &interfaceSounds); read(.computerName, &computerName); read(.screenshotsToDesktop, &screenshotsToDesktop)
        read(.powerSaving, &powerSaving); read(.showFileExtensions, &showFileExtensions); read(.scrollSpeed, &scrollSpeed)
        read(.doubleClickSpeed, &doubleClickSpeed); read(.wallpaperRotation, &wallpaperRotation); read(.windowGlass, &windowGlass)
        read(.useAccessories, &useAccessories); read(.mouseSpeed, &mouseSpeed); read(.customWebApps, &customWebApps)
        mouseSpeed = min(4, max(0.2, mouseSpeed))
        scrollSpeed = min(3, max(0.25, scrollSpeed))
        doubleClickSpeed = min(0.8, max(0.2, doubleClickSpeed))
    }

    /// Whether the desktop should run in its light mode: always, never, or following the iPhone's Low Power Mode.
    func savesPower(systemLowPower: Bool) -> Bool {
        switch powerSaving {
        case .on: true
        case .off: false
        case .auto: systemLowPower
        }
    }

    /// A file name as Finder shows it: with or without its extension (names that are only an extension stay whole).
    static func displayName(_ name: String, showExtension: Bool) -> String {
        guard !showExtension, let dot = name.lastIndex(of: "."), dot != name.startIndex else { return name }
        return String(name[..<dot])
    }
}

// MARK: - Option types

enum AccentChoice: String, Codable, CaseIterable, Identifiable, Sendable {
    case blue, purple, pink, red, orange, yellow, green, graphite

    var id: String { rawValue }

    var title: String {
        switch self {
        case .blue: "Azul"
        case .purple: "Morado"
        case .pink: "Rosa"
        case .red: "Rojo"
        case .orange: "Naranja"
        case .yellow: "Amarillo"
        case .green: "Verde"
        case .graphite: "Grafito"
        }
    }

    /// sRGB colour (the macOS accent palette).
    var hex: UInt32 {
        switch self {
        case .blue: 0x0A84FF
        case .purple: 0xA550F0
        case .pink: 0xF74F9E
        case .red: 0xFF453A
        case .orange: 0xFF9F0A
        case .yellow: 0xFFC800
        case .green: 0x32D74B
        case .graphite: 0x8C8C91
        }
    }
}

enum TitleDoubleClick: String, Codable, CaseIterable, Identifiable, Sendable {
    case zoom, minimize, fill, nothing

    var id: String { rawValue }

    var title: String {
        switch self {
        case .zoom: "Ampliar"
        case .minimize: "Minimizar"
        case .fill: "Llenar la pantalla"
        case .nothing: "No hacer nada"
        }
    }
}

enum WindowPlacement: String, Codable, CaseIterable, Identifiable, Sendable {
    case cascade, center, pointer

    var id: String { rawValue }

    var title: String {
        switch self {
        case .cascade: "En cascada"
        case .center: "En el centro"
        case .pointer: "Junto al puntero"
        }
    }
}

/// How see-through the desktop's Liquid Glass is (Dock, menus, panels, widgets, buttons), from literally
/// transparent (only the rim is drawn) to opaque.
enum GlassLevel: String, Codable, CaseIterable, Identifiable, Sendable {
    case invisible, clear, light, standard, frosted, heavy, solid

    var id: String { rawValue }

    var title: String {
        switch self {
        case .invisible: "Invisible"
        case .clear: "Muy transparente"
        case .light: "Transparente"
        case .standard: "Normal"
        case .frosted: "Esmerilado"
        case .heavy: "Muy esmerilado"
        case .solid: "Opaco"
        }
    }

    var detail: String {
        switch self {
        case .invisible: "Transparente del todo: sin cristal ni relleno, solo el borde. Se ve el fondo tal cual."
        case .clear: "Cristal limpio, casi sin color: el fondo pasa entero."
        case .light: "Cristal limpio con un velo muy suave."
        case .standard: "Como macOS 26: transparente con un ligero esmerilado."
        case .frosted: "Más esmerilado: el fondo se intuye y el texto se lee mejor."
        case .heavy: "Muy esmerilado: casi opaco, con un poco de fondo detrás."
        case .solid: "Sin transparencia: superficies lisas y opacas."
        }
    }

    /// How much of the theme colour (dark or light grey) is painted over the glass, 0…1.
    var veil: Double {
        switch self {
        case .invisible: 0
        case .clear: 0
        case .light: 0.08
        case .standard: 0.16
        case .frosted: 0.32
        case .heavy: 0.58
        case .solid: 1
        }
    }

    /// Whether any glass (blur and refraction) is drawn at all.
    var hasGlass: Bool { self != .invisible && self != .solid }

    /// Light, clean glass (`Glass.clear`) rather than the frostier regular glass.
    var cleanGlass: Bool { self == .clear || self == .light }
}

enum MinimizeEffect: String, Codable, CaseIterable, Identifiable, Sendable {
    case genie, scale

    var id: String { rawValue }
    var title: String { self == .genie ? "Genio" : "Escala" }
}

enum PointerColor: String, Codable, CaseIterable, Identifiable, Sendable {
    case black, white, blue, purple, red, orange, green

    var id: String { rawValue }

    var title: String {
        switch self {
        case .black: "Negro"
        case .white: "Blanco"
        case .blue: "Azul"
        case .purple: "Morado"
        case .red: "Rojo"
        case .orange: "Naranja"
        case .green: "Verde"
        }
    }

    /// Fill and outline colours.
    var fill: UInt32 {
        switch self {
        case .black: 0x000000
        case .white: 0xFFFFFF
        case .blue: 0x0A84FF
        case .purple: 0xA550F0
        case .red: 0xFF453A
        case .orange: 0xFF9F0A
        case .green: 0x30D158
        }
    }

    var outline: UInt32 { self == .white ? 0x000000 : 0xFFFFFF }
}

enum NightSchedule {
    /// Whether `hour` is inside the range that starts at `from` and ends (exclusive) at `to`, wrapping past midnight.
    static func contains(hour: Int, from: Int, to: Int) -> Bool {
        if from == to { return true }
        return from < to ? (hour >= from && hour < to) : (hour >= from || hour < to)
    }
}

/// Detects a quick back-and-forth shake of the pointer (macOS «Agitar el puntero para localizarlo»).
struct ShakeDetector: Sendable {
    private var samples: [(t: Double, dx: Double)] = []
    var window: Double = 0.6
    var minimumTravel: Double = 900
    var minimumReversals = 4

    init() {}

    /// Feeds a horizontal move at time `t`; returns true when the last moves form a shake.
    mutating func add(dx: Double, at t: Double) -> Bool {
        guard dx != 0 else { return false }
        samples.append((t, dx))
        samples.removeAll { t - $0.t > window }
        let travel = samples.reduce(0) { $0 + abs($1.dx) }
        var reversals = 0
        for i in samples.indices.dropFirst() where (samples[i].dx > 0) != (samples[i - 1].dx > 0) { reversals += 1 }
        if travel >= minimumTravel && reversals >= minimumReversals {
            samples.removeAll()
            return true
        }
        return false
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

/// Date pattern of the menu-bar clock built from the user's choices («mié 9 dic  17:05»).
enum ClockFormat {
    static func pattern(weekday: Bool, date: Bool, seconds: Bool, h24: Bool) -> String {
        var parts: [String] = []
        if weekday { parts.append("EEE") }
        if date { parts.append("d MMM") }
        let time = (h24 ? "H:mm" : "h:mm") + (seconds ? ":ss" : "") + (h24 ? "" : " a")
        return parts.isEmpty ? time : parts.joined(separator: " ") + "  " + time
    }
}

/// «Ahorro de energía»: fewer effects (no live blur, quick fades instead of motion) so the iPhone stays cool.
enum PowerSaving: String, Codable, CaseIterable, Identifiable, Sendable {
    case auto, on, off
    var id: String { rawValue }
    var title: String {
        switch self {
        case .auto: "Automático"
        case .on: "Siempre"
        case .off: "Nunca"
        }
    }
}

/// «Cambiar fondo»: moves to the next wallpaper every hour or every day.
enum WallpaperRotation: String, Codable, CaseIterable, Identifiable, Sendable {
    case never, hourly, daily
    var id: String { rawValue }
    var title: String {
        switch self {
        case .never: "Nunca"
        case .hourly: "Cada hora"
        case .daily: "Cada día"
        }
    }

    /// A number that changes exactly when the wallpaper should change (nil when it never rotates).
    func slot(for date: Date, calendar: Calendar = .current) -> Int? {
        let c = calendar.dateComponents([.year, .month, .day, .hour], from: date)
        guard let y = c.year, let m = c.month, let d = c.day, let h = c.hour else { return nil }
        let day = (y * 12 + m) * 31 + d
        switch self {
        case .never: return nil
        case .daily: return day
        case .hourly: return day * 24 + h
        }
    }

    /// The wallpaper after `current` among `count` presets.
    static func next(after current: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return current < 0 ? 0 : (current + 1) % count
    }
}

/// How a mouse, its wheel and a game controller's sticks move the desktop pointer (GameController reports
/// mouse Y and stick Y upwards; the screen grows downwards).
enum AccessoryMath {
    /// Pointer movement for a raw mouse delta.
    static func mouseMove(dx: Double, dy: Double, speed: Double) -> (x: Double, y: Double) {
        // A little acceleration: slow moves stay precise, quick flicks cross the monitor.
        let mag = (dx * dx + dy * dy).squareRoot()
        let boost = 1 + min(1.5, mag / 40)
        return (dx * speed * boost, -dy * speed * boost)
    }

    /// Content scroll for a wheel/trackpad step on the mouse (natural scrolling flips it).
    static func wheel(x: Double, y: Double, natural: Bool) -> (x: Double, y: Double) {
        let k = 14.0
        let sign = natural ? 1.0 : -1.0
        return (-x * k * sign, y * k * sign)
    }

    /// Pointer speed (points per second) for a stick position in -1…1, with a dead zone and a curve.
    static func stick(x: Double, y: Double, speed: Double) -> (x: Double, y: Double) {
        let mag = (x * x + y * y).squareRoot()
        guard mag > 0.12 else { return (0, 0) }
        let k = pow((mag - 0.12) / 0.88, 1.6) * 1400 * speed / mag
        return (x * k, -y * k)
    }
}
