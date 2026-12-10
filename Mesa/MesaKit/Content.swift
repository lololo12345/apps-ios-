import Foundation

// MARK: - Wallpapers

/// Wallpapers are drawn with radial glows (no images, no blur: they stay at 120 Hz).
struct Wallpaper: Hashable, Sendable {
    let name: String
    /// Base colour plus glow colours (hex).
    let base: UInt32
    let glows: [UInt32]
    /// Layered flowing bands (the default look) instead of soft glows.
    var waves = false

    static let presets: [Wallpaper] = [
        Wallpaper(name: "Mesa", base: 0x061433, glows: [0x1D4ED8, 0x38BDF8, 0xF59E0B], waves: true),
        Wallpaper(name: "Costa", base: 0x04221F, glows: [0x0F766E, 0x5EEAD4, 0xFDE68A], waves: true),
        Wallpaper(name: "Ocaso", base: 0x1E0B2B, glows: [0x7C3AED, 0xF472B6, 0xFB923C], waves: true),
        Wallpaper(name: "Aurora", base: 0x070B1F, glows: [0x3B82F6, 0x8B5CF6, 0x14B8A6]),
        Wallpaper(name: "Atardecer", base: 0x1A0B1E, glows: [0xF97316, 0xEC4899, 0xFACC15]),
        Wallpaper(name: "Océano", base: 0x041322, glows: [0x0EA5E9, 0x22D3EE, 0x6366F1]),
        Wallpaper(name: "Bosque", base: 0x07140E, glows: [0x10B981, 0x84CC16, 0x0EA5E9]),
        Wallpaper(name: "Lava", base: 0x1C0705, glows: [0xEF4444, 0xF97316, 0xA855F7]),
        Wallpaper(name: "Lavanda", base: 0x120B24, glows: [0xA78BFA, 0xF0ABFC, 0x60A5FA]),
        Wallpaper(name: "Grafito", base: 0x0B0D12, glows: [0x64748B, 0x94A3B8, 0x3B82F6]),
        Wallpaper(name: "Neón", base: 0x08020F, glows: [0xD946EF, 0x22D3EE, 0xA3E635]),
    ]

    /// «Dinámico» shifts the glow colours with the time of day: dawn, day, sunset, night.
    static func dynamic(hour: Int) -> Wallpaper {
        switch hour {
        case 6..<10: Wallpaper(name: "Amanecer", base: 0x14101F, glows: [0xFDBA74, 0xF472B6, 0x60A5FA])
        case 10..<18: Wallpaper(name: "Día", base: 0x0A1630, glows: [0x38BDF8, 0x60A5FA, 0xA5F3FC])
        case 18..<21: Wallpaper(name: "Atardecer", base: 0x1A0B1E, glows: [0xF97316, 0xEC4899, 0xFACC15])
        default: Wallpaper(name: "Noche", base: 0x050816, glows: [0x312E81, 0x7C3AED, 0x0EA5E9])
        }
    }
}

// MARK: - Notes

struct Note: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    var body: String
    var folder: String = "Notas"
    var pinned = false
    var modified = Date()

    /// The first non-empty line is the title.
    var title: String {
        body.split(separator: "\n").first.map { String($0).trimmingCharacters(in: .whitespaces) }.flatMap { $0.isEmpty ? nil : $0 } ?? "Nota nueva"
    }

    var preview: String {
        let lines = body.split(separator: "\n").dropFirst()
        return lines.first.map(String.init) ?? "Sin más texto"
    }

    func matches(_ query: String) -> Bool {
        query.isEmpty || body.localizedCaseInsensitiveContains(query)
    }

    static let samples: [Note] = [
        Note(body: "Bienvenido a Mesa\nConecta el iPhone a una pantalla y usa el móvil como trackpad. Escribe con el teclado del iPhone o con uno físico.", pinned: true),
        Note(body: "Lista de la compra\n- Café\n- Pan\n- Fruta\n- Cable USB-C a HDMI", folder: "Personal"),
        Note(body: "Ideas para el finde\nPelícula en la tele desde el móvil, buscaminas en grande y ordenar fotos.", folder: "Personal"),
        Note(body: "Reunión del lunes\n1. Revisar presupuesto\n2. Calendario de entregas\n3. Dudas", folder: "Trabajo"),
    ]
}

/// Sorting for the notes list: pinned first, then most recent.
enum NoteOrder {
    static func sorted(_ notes: [Note], query: String = "", folder: String? = nil) -> [Note] {
        notes.filter { $0.matches(query) && (folder == nil || $0.folder == folder) }
            .sorted { a, b in a.pinned != b.pinned ? a.pinned : a.modified > b.modified }
    }

    static func folders(_ notes: [Note]) -> [String] {
        var seen: [String] = []
        for n in notes where !seen.contains(n.folder) { seen.append(n.folder) }
        return seen.sorted { $0 == "Notas" ? true : $1 == "Notas" ? false : $0 < $1 }
    }
}

// MARK: - Reminders

struct Reminder: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    var title: String
    var done = false
    var due: Date?
    var flagged = false
    var list: String = "Recordatorios"

    static let samples: [Reminder] = [
        Reminder(title: "Probar Mesa en la tele"),
        Reminder(title: "Comprar adaptador USB-C a HDMI", flagged: true),
        Reminder(title: "Ordenar el escritorio", done: true),
    ]
}

enum ReminderFilter: String, CaseIterable, Sendable {
    case today, all, flagged, done

    var title: String {
        switch self {
        case .today: "Hoy"
        case .all: "Todos"
        case .flagged: "Marcados"
        case .done: "Hechos"
        }
    }

    func apply(_ items: [Reminder], now: Date = .now, calendar: Calendar = .current) -> [Reminder] {
        switch self {
        case .today: items.filter { !$0.done && ($0.due.map { calendar.isDate($0, inSameDayAs: now) || $0 < now } ?? false) }
        case .all: items.filter { !$0.done }
        case .flagged: items.filter { $0.flagged && !$0.done }
        case .done: items.filter(\.done)
        }
    }
}

// MARK: - Presentations

struct Slide: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    var title: String
    var bullets: [String]
    var notes: String = ""
    var theme: Int = 0
}

struct SlideDeck: Codable, Sendable {
    var title = "Presentación"
    var slides: [Slide]
    var current = 0

    static let sample = SlideDeck(title: "Conoce Mesa", slides: [
        Slide(title: "Mesa", bullets: ["Tu iPhone, en modo escritorio", "Ventanas, dock y Liquid Glass"], notes: "Saluda y presenta la idea en una frase."),
        Slide(title: "Cómo funciona", bullets: ["Conecta un cable USB-C o AirPlay", "El móvil es tu trackpad", "Escribe con su teclado o con uno físico"], notes: "Enseña el trackpad en vivo.", theme: 1),
        Slide(title: "Qué puedes hacer", bullets: ["Navegar con pestañas", "Tomar notas y ver archivos", "Presentar, jugar y ver fotos en grande"], notes: "Abre dos ventanas y colócalas a media pantalla.", theme: 2),
        Slide(title: "¡Gracias!", bullets: ["Preguntas"], notes: "Cierra con una demo de Mission Control.", theme: 3),
    ])

    var currentSlide: Slide? { slides.indices.contains(current) ? slides[current] : nil }
    var nextSlide: Slide? { slides.indices.contains(current + 1) ? slides[current + 1] : nil }

    mutating func next() { current = min(current + 1, slides.count - 1) }
    mutating func previous() { current = max(current - 1, 0) }

    mutating func addSlide() {
        slides.append(Slide(title: "Diapositiva \(slides.count + 1)", bullets: ["Escribe aquí"], theme: slides.count % 4))
        current = slides.count - 1
    }

    mutating func removeCurrent() {
        guard slides.count > 1 else { return }
        slides.remove(at: current)
        current = min(current, slides.count - 1)
    }
}

// MARK: - Desktop icons

/// Icons on the desktop: folders, notes, files, app shortcuts. Positions are snapped to a grid.
struct DesktopItem: Codable, Hashable, Identifiable, Sendable {
    enum Kind: Codable, Hashable, Sendable {
        case folder
        case app(AppID)
        case note(UUID)
        case file(String)
        case url(String)
    }

    var id = UUID()
    var name: String
    var kind: Kind
    var position: DPoint
    /// Folder that contains it (nil = the desktop itself).
    var parent: UUID?
    var trashed = false

    var symbol: String {
        switch kind {
        case .folder: "folder.fill"
        case .app(let a): a.symbol
        case .note: "note.text"
        case .file(let name): FileKind(name: name).symbol
        case .url: "link"
        }
    }
}

enum IconGrid {
    static let cell = DSize(width: 96, height: 92)

    /// Nearest free grid slot to `p`, filling from the top-left of `area`.
    static func snap(_ p: DPoint, in area: DRect, taken: [DPoint]) -> DPoint {
        let columns = max(1, Int(area.width / cell.width)), rows = max(1, Int(area.height / cell.height))
        func slot(_ c: Int, _ r: Int) -> DPoint {
            DPoint(x: area.x + Double(c) * cell.width + cell.width / 2, y: area.y + Double(r) * cell.height + cell.height / 2)
        }
        var best: DPoint?
        var bestDistance = Double.infinity
        for c in 0..<columns {
            for r in 0..<rows {
                let s = slot(c, r)
                guard !taken.contains(where: { $0.distance(to: s) < 4 }) else { continue }
                let d = s.distance(to: p)
                if d < bestDistance { bestDistance = d; best = s }
            }
        }
        return best ?? p
    }

    /// Arrange icons in columns from the top-right corner (macOS «Ordenar»).
    static func arranged(count: Int, in area: DRect) -> [DPoint] {
        let rows = max(1, Int(area.height / cell.height))
        return (0..<count).map { i in
            let c = i / rows, r = i % rows
            return DPoint(x: area.maxX - cell.width / 2 - Double(c) * cell.width, y: area.y + cell.height / 2 + Double(r) * cell.height)
        }
    }

    static func selection(_ items: [DesktopItem], in rect: DRect) -> Set<UUID> {
        Set(items.filter { item in
            let frame = DRect(x: item.position.x - cell.width / 2 + 10, y: item.position.y - cell.height / 2 + 6, width: cell.width - 20, height: cell.height - 12)
            return rect.intersects(frame)
        }.map(\.id))
    }
}

// MARK: - Files

enum FileKind: String, Sendable {
    case image, pdf, text, video, audio, other

    init(name: String) {
        let ext = (name as NSString).pathExtension.lowercased()
        switch ext {
        case "jpg", "jpeg", "png", "heic", "gif", "webp", "tiff": self = .image
        case "pdf": self = .pdf
        case "txt", "md", "swift", "json", "csv", "html", "rtf", "log", "xml": self = .text
        case "mov", "mp4", "m4v": self = .video
        case "mp3", "m4a", "wav", "aac": self = .audio
        default: self = .other
        }
    }

    var symbol: String {
        switch self {
        case .image: "photo.fill"
        case .pdf: "doc.richtext.fill"
        case .text: "doc.text.fill"
        case .video: "film.fill"
        case .audio: "waveform"
        case .other: "doc.fill"
        }
    }

    var title: String {
        switch self {
        case .image: "Imagen"
        case .pdf: "PDF"
        case .text: "Texto"
        case .video: "Vídeo"
        case .audio: "Audio"
        case .other: "Documento"
        }
    }
}

enum ByteFormat {
    static func string(_ bytes: Int64) -> String {
        let units = ["bytes", "KB", "MB", "GB", "TB"]
        var v = Double(bytes)
        var u = 0
        while v >= 1000, u < units.count - 1 { v /= 1000; u += 1 }
        if u == 0 { return "\(bytes) bytes" }
        return String(format: v < 10 ? "%.1f %@" : "%.0f %@", v, units[u]).replacingOccurrences(of: ".", with: ",")
    }
}

// MARK: - Browser

enum BrowserInput {
    /// What the address bar should load: a URL as typed, a domain with https added, or a search.
    static func url(for text: String) -> URL? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return nil }
        if t.hasPrefix("http://") || t.hasPrefix("https://"), let u = URL(string: t) { return u }
        if !t.contains(" "), t.contains("."), let u = URL(string: "https://" + t), u.host() != nil { return u }
        var c = URLComponents(string: "https://duckduckgo.com/")!
        c.queryItems = [URLQueryItem(name: "q", value: t)]
        return c.url
    }

    /// "https://www.apple.com/es/" → "apple.com".
    static func displayHost(_ url: URL?) -> String {
        guard let host = url?.host() else { return "" }
        return host.hasPrefix("www.") ? String(host.dropFirst(4)) : host
    }
}

struct Bookmark: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    var title: String
    var url: String

    static let defaults: [Bookmark] = [
        Bookmark(title: "Wikipedia", url: "https://es.wikipedia.org"),
        Bookmark(title: "YouTube", url: "https://m.youtube.com"),
        Bookmark(title: "Apple", url: "https://www.apple.com/es/"),
        Bookmark(title: "El tiempo", url: "https://www.aemet.es"),
        Bookmark(title: "Mapas", url: "https://www.openstreetmap.org"),
        Bookmark(title: "Noticias", url: "https://news.google.com/?hl=es"),
    ]
}

struct HistoryEntry: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    var title: String
    var url: String
    var date = Date()
}

// MARK: - Notifications

struct DesktopNotification: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    var app: AppID
    var title: String
    var body: String
    var date = Date()
}

// MARK: - Search (Spotlight)

struct SearchResult: Hashable, Identifiable, Sendable {
    enum Kind: Hashable, Sendable {
        case app(AppID), note(UUID), calculation(String), web(String), command(DesktopAction), setting(String), webApp(String)
    }

    let id: String
    let title: String
    let subtitle: String
    let symbol: String
    let kind: Kind
}

enum Spotlight {
    static let commands: [(String, String, DesktopAction)] = [
        ("Ver todas las ventanas", "rectangle.3.group", .missionControl),
        ("Organizar ventanas", "rectangle.split.2x2", .tileAll),
        ("Mostrar el escritorio", "menubar.dock.rectangle", .showDesktop),
        ("Bloquear pantalla", "lock.fill", .lock),
        ("Atajos de teclado", "command", .showShortcuts),
        ("Centro de control", "switch.2", .controlCenter),
    ]

    static func fold(_ s: String) -> String {
        s.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "es_ES"))
    }

    static func results(for query: String, notes: [Note], customWebApps: [WebApp] = []) -> [SearchResult] {
        let q = query.trimmingCharacters(in: .whitespaces)
        guard !q.isEmpty else {
            return [AppID.browser, .notes, .files, .settings].map(appResult)
        }
        let fq = fold(q)
        var out: [SearchResult] = []
        if ExpressionEvaluator.looksLikeMath(q), let v = ExpressionEvaluator().tryEvaluate(q) {
            out.append(SearchResult(id: "calc", title: "= " + CalcFormat.string(v), subtitle: q, symbol: "equal.circle.fill", kind: .calculation(CalcFormat.string(v))))
        }
        let apps = AppID.allCases.filter { fold($0.name).contains(fq) || $0.rawValue.contains(fq) }
            .sorted { fold($0.name).hasPrefix(fq) && !fold($1.name).hasPrefix(fq) }
        out += apps.map(appResult)
        for w in WebApp.matching(fq, custom: customWebApps) {
            out.append(SearchResult(id: "webapp.\(w.id)", title: w.name, subtitle: "App web · \(w.host)", symbol: w.symbol, kind: .webApp(w.id)))
        }
        for (title, symbol, action) in commands where fold(title).contains(fq) {
            out.append(SearchResult(id: "cmd.\(action.rawValue)", title: title, subtitle: "Acción", symbol: symbol, kind: .command(action)))
        }
        for note in notes where fold(note.body).contains(fq) {
            out.append(SearchResult(id: "note.\(note.id)", title: note.title, subtitle: "Nota · \(note.folder)", symbol: "note.text", kind: .note(note.id)))
            if out.count > 14 { break }
        }
        out.append(SearchResult(id: "web", title: "Buscar «\(q)» en la web", subtitle: "Navegador", symbol: "magnifyingglass", kind: .web(q)))
        return out
    }

    static func appResult(_ app: AppID) -> SearchResult {
        SearchResult(id: "app.\(app.rawValue)", title: app.name, subtitle: "App · \(app.category.title)", symbol: app.symbol, kind: .app(app))
    }
}

// MARK: - Weather (Open-Meteo, no key needed)

struct WeatherReport: Codable, Hashable, Sendable {
    struct Day: Codable, Hashable, Sendable {
        let date: String
        let code: Int
        let high: Double
        let low: Double
    }

    struct Hour: Codable, Hashable, Sendable {
        let time: String
        let code: Int
        let temperature: Double
    }

    let city: String
    let temperature: Double
    let apparent: Double
    let code: Int
    let wind: Double
    let humidity: Double
    let days: [Day]
    let hours: [Hour]

    static func url(latitude: Double, longitude: Double) -> URL {
        var c = URLComponents(string: "https://api.open-meteo.com/v1/forecast")!
        c.queryItems = [
            URLQueryItem(name: "latitude", value: String(latitude)),
            URLQueryItem(name: "longitude", value: String(longitude)),
            URLQueryItem(name: "current", value: "temperature_2m,apparent_temperature,weather_code,wind_speed_10m,relative_humidity_2m"),
            URLQueryItem(name: "hourly", value: "temperature_2m,weather_code"),
            URLQueryItem(name: "daily", value: "weather_code,temperature_2m_max,temperature_2m_min"),
            URLQueryItem(name: "forecast_days", value: "7"),
            URLQueryItem(name: "timezone", value: "auto"),
        ]
        return c.url!
    }

    private struct Raw: Decodable {
        struct Current: Decodable {
            let temperature_2m: Double
            let apparent_temperature: Double
            let weather_code: Int
            let wind_speed_10m: Double
            let relative_humidity_2m: Double
        }
        struct Daily: Decodable {
            let time: [String]
            let weather_code: [Int]
            let temperature_2m_max: [Double]
            let temperature_2m_min: [Double]
        }
        struct Hourly: Decodable {
            let time: [String]
            let temperature_2m: [Double]
            let weather_code: [Int]
        }
        let current: Current
        let daily: Daily
        let hourly: Hourly
    }

    static func decode(_ data: Data, city: String, now: Date = .now) throws -> WeatherReport {
        let raw = try JSONDecoder().decode(Raw.self, from: data)
        let days = raw.daily.time.indices.map {
            Day(date: raw.daily.time[$0], code: raw.daily.weather_code[$0], high: raw.daily.temperature_2m_max[$0], low: raw.daily.temperature_2m_min[$0])
        }
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd'T'HH"
        let currentHour = f.string(from: now)
        let start = raw.hourly.time.firstIndex { $0.hasPrefix(currentHour) } ?? 0
        let hours = raw.hourly.time.indices.dropFirst(start).prefix(12).map {
            Hour(time: raw.hourly.time[$0], code: raw.hourly.weather_code[$0], temperature: raw.hourly.temperature_2m[$0])
        }
        return WeatherReport(city: city, temperature: raw.current.temperature_2m, apparent: raw.current.apparent_temperature,
                             code: raw.current.weather_code, wind: raw.current.wind_speed_10m, humidity: raw.current.relative_humidity_2m,
                             days: days, hours: hours)
    }

    /// Plausible demo report (UI tests and offline first launch).
    static let demo: WeatherReport = {
        let raw: [(Int, Double, Double)] = [(1, 24, 13), (2, 23, 12), (61, 19, 11), (3, 20, 10), (0, 25, 14), (0, 26, 15), (80, 21, 13)]
        var days: [Day] = []
        for (i, d) in raw.enumerated() {
            days.append(Day(date: String(format: "2026-06-%02d", 10 + i), code: d.0, high: d.1, low: d.2))
        }
        var hours: [Hour] = []
        for i in 0..<12 {
            let t: Double = 18 + Double(i < 6 ? i : 12 - i)
            hours.append(Hour(time: String(format: "2026-06-10T%02d:00", 10 + i), code: i < 6 ? 1 : 2, temperature: t))
        }
        return WeatherReport(city: "Madrid", temperature: 21, apparent: 20, code: 2, wind: 9, humidity: 45, days: days, hours: hours)
    }()

    /// WMO weather code → Spanish text and SF Symbol.
    static func describe(_ code: Int, night: Bool = false) -> (text: String, symbol: String) {
        switch code {
        case 0: ("Despejado", night ? "moon.stars.fill" : "sun.max.fill")
        case 1: ("Casi despejado", night ? "moon.fill" : "sun.min.fill")
        case 2: ("Parcialmente nuboso", night ? "cloud.moon.fill" : "cloud.sun.fill")
        case 3: ("Nublado", "cloud.fill")
        case 45, 48: ("Niebla", "cloud.fog.fill")
        case 51, 53, 55, 56, 57: ("Llovizna", "cloud.drizzle.fill")
        case 61, 63, 65, 66, 67: ("Lluvia", "cloud.rain.fill")
        case 71, 73, 75, 77: ("Nieve", "cloud.snow.fill")
        case 80, 81, 82: ("Chubascos", "cloud.heavyrain.fill")
        case 85, 86: ("Chubascos de nieve", "cloud.snow.fill")
        case 95, 96, 99: ("Tormenta", "cloud.bolt.rain.fill")
        default: ("—", "cloud.fill")
        }
    }
}

struct WeatherCity: Hashable, Sendable {
    let name: String
    let latitude: Double
    let longitude: Double

    static let catalog: [WeatherCity] = [
        WeatherCity(name: "Madrid", latitude: 40.4168, longitude: -3.7038),
        WeatherCity(name: "Barcelona", latitude: 41.3874, longitude: 2.1686),
        WeatherCity(name: "Valencia", latitude: 39.4699, longitude: -0.3763),
        WeatherCity(name: "Sevilla", latitude: 37.3891, longitude: -5.9845),
        WeatherCity(name: "Bilbao", latitude: 43.2630, longitude: -2.9350),
        WeatherCity(name: "Málaga", latitude: 36.7213, longitude: -4.4214),
        WeatherCity(name: "Zaragoza", latitude: 41.6488, longitude: -0.8891),
        WeatherCity(name: "Las Palmas", latitude: 28.1235, longitude: -15.4363),
        WeatherCity(name: "Ciudad de México", latitude: 19.4326, longitude: -99.1332),
        WeatherCity(name: "Buenos Aires", latitude: -34.6037, longitude: -58.3816),
        WeatherCity(name: "Bogotá", latitude: 4.7110, longitude: -74.0721),
        WeatherCity(name: "Nueva York", latitude: 40.7128, longitude: -74.0060),
    ]
}

// MARK: - Whiteboard

struct Stroke: Codable, Hashable, Identifiable, Sendable {
    var id = UUID()
    /// Points normalised to 0…1 so the same drawing fits the iPhone and the window.
    var points: [DPoint]
    var color: Int
    var width: Double

    static let palette: [UInt32] = [0xFFFFFF, 0xFACC15, 0xF97316, 0xEF4444, 0xEC4899, 0x8B5CF6, 0x3B82F6, 0x22C55E]
}

/// Removes points closer than `minDistance` to keep long strokes light.
enum StrokeSimplifier {
    static func simplify(_ points: [DPoint], minDistance: Double = 0.004) -> [DPoint] {
        guard var last = points.first else { return [] }
        var out = [last]
        for p in points.dropFirst() where p.distance(to: last) >= minDistance {
            out.append(p)
            last = p
        }
        if let end = points.last, end != out.last { out.append(end) }
        return out
    }
}
