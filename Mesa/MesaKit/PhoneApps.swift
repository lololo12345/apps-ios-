import Foundation

/// An app installed on the iPhone. Mesa launches the real app (by its bundle identifier) and the monitor shows
/// it, because iOS goes back to duplicating the screen while Mesa is in the background.
/// The catalogue gives known apps a symbol and a colour, and is the fallback list when iOS does not share the
/// list of installed apps.
struct PhoneApp: Hashable, Identifiable, Sendable {
    /// Bundle identifier, e.g. «net.whatsapp.WhatsApp».
    let id: String
    let name: String
    let symbol: String
    let color: UInt32
    /// A link that opens the app when launching by identifier is not possible.
    let scheme: String?
    let system: Bool

    init(id: String, name: String, symbol: String = "app.fill", color: UInt32 = 0x5B6CFF, scheme: String? = nil, system: Bool = false) {
        self.id = id
        self.name = name
        self.symbol = symbol
        self.color = color
        self.scheme = scheme
        self.system = system
    }

    private static func apple(_ id: String, _ name: String, _ symbol: String, _ color: UInt32, _ scheme: String? = nil) -> PhoneApp {
        PhoneApp(id: "com.apple." + id, name: name, symbol: symbol, color: color, scheme: scheme, system: true)
    }

    static let catalog: [PhoneApp] = [
        apple("mobilesafari", "Safari", "safari.fill", 0x0A84FF),
        apple("MobileSMS", "Mensajes", "message.fill", 0x30D158, "sms:"),
        apple("mobilephone", "Teléfono", "phone.fill", 0x30D158),
        apple("facetime", "FaceTime", "video.fill", 0x30D158),
        apple("mobilemail", "Mail", "envelope.fill", 0x0A84FF, "message://"),
        apple("mobileslideshow", "Fotos", "photo.on.rectangle.angled", 0xFF9F0A, "photos-redirect://"),
        apple("camera", "Cámara", "camera.fill", 0x48484A),
        apple("mobilecal", "Calendario", "calendar", 0xFF3B30, "calshow://"),
        apple("mobilenotes", "Notas", "note.text", 0xFFCC00, "mobilenotes://"),
        apple("reminders", "Recordatorios", "checklist", 0xFF9500, "x-apple-reminderkit://"),
        apple("Maps", "Mapas", "map.fill", 0x34C759, "maps://"),
        apple("Music", "Música", "music.note", 0xFF2D55, "music://"),
        apple("podcasts", "Podcasts", "mic.fill", 0xAF52DE, "podcasts://"),
        apple("tv", "TV", "tv.fill", 0x1C1C1E, "videos://"),
        apple("iBooks", "Libros", "book.fill", 0xFF9500, "ibooks://"),
        apple("weather", "Tiempo", "cloud.sun.fill", 0x32ADE6),
        apple("mobiletimer", "Reloj", "clock.fill", 0x1C1C1E, "clock-alarm://"),
        apple("calculator", "Calculadora", "plus.forwardslash.minus", 0xFF9500),
        apple("DocumentsApp", "Archivos", "folder.fill", 0x0A84FF, "shareddocuments://"),
        apple("shortcuts", "Atajos", "square.on.square.squareshape.controlhandles", 0x5E5CE6, "shortcuts://"),
        apple("Health", "Salud", "heart.fill", 0xFF2D55, "x-apple-health://"),
        apple("Passbook", "Wallet", "wallet.pass.fill", 0x1C1C1E, "shoebox://"),
        apple("findmy", "Buscar", "location.circle.fill", 0x34C759, "findmy://"),
        apple("MobileAddressBook", "Contactos", "person.crop.circle.fill", 0x8E8E93),
        apple("VoiceMemos", "Notas de voz", "waveform", 0xFF3B30),
        apple("Translate", "Traducir", "character.bubble.fill", 0x0A84FF),
        apple("Home", "Casa", "house.fill", 0xFF9500),
        apple("stocks", "Bolsa", "chart.line.uptrend.xyaxis", 0x1C1C1E),
        apple("Fitness", "Fitness", "figure.run", 0x30D158),
        apple("freeform", "Freeform", "scribble.variable", 0x0A84FF),
        apple("Preferences", "Ajustes", "gearshape.fill", 0x8E8E93, "App-prefs:"),
        apple("AppStore", "App Store", "bag.fill", 0x0A84FF, "itms-apps://"),
        PhoneApp(id: "net.whatsapp.WhatsApp", name: "WhatsApp", symbol: "phone.bubble.fill", color: 0x25D366, scheme: "whatsapp://"),
        PhoneApp(id: "com.burbn.instagram", name: "Instagram", symbol: "camera.fill", color: 0xE1306C, scheme: "instagram://"),
        PhoneApp(id: "com.google.ios.youtube", name: "YouTube", symbol: "play.rectangle.fill", color: 0xFF0033, scheme: "youtube://"),
        PhoneApp(id: "com.zhiliaoapp.musically", name: "TikTok", symbol: "music.note", color: 0x25F4EE, scheme: "tiktok://"),
        PhoneApp(id: "com.atebits.Tweetie2", name: "X", symbol: "xmark", color: 0x2F3336, scheme: "twitter://"),
        PhoneApp(id: "com.facebook.Facebook", name: "Facebook", symbol: "person.2.fill", color: 0x1877F2, scheme: "fb://"),
        PhoneApp(id: "com.facebook.Messenger", name: "Messenger", symbol: "message.fill", color: 0xA334FA, scheme: "fb-messenger://"),
        PhoneApp(id: "com.burbn.barcelona", name: "Threads", symbol: "at", color: 0x1C1C1E, scheme: "barcelona://"),
        PhoneApp(id: "ph.telegra.Telegraph", name: "Telegram", symbol: "paperplane.fill", color: 0x229ED9, scheme: "tg://"),
        PhoneApp(id: "com.toyopagroup.picaboo", name: "Snapchat", symbol: "bubble.left.fill", color: 0xFFFC00, scheme: "snapchat://"),
        PhoneApp(id: "com.spotify.client", name: "Spotify", symbol: "waveform.circle.fill", color: 0x1DB954, scheme: "spotify://"),
        PhoneApp(id: "com.netflix.Netflix", name: "Netflix", symbol: "film.fill", color: 0xE50914, scheme: "nflx://"),
        PhoneApp(id: "com.amazon.aiv.AIVApp", name: "Prime Video", symbol: "play.tv.fill", color: 0x00A8E1, scheme: "aiv://"),
        PhoneApp(id: "com.disney.disneyplus", name: "Disney+", symbol: "sparkles.tv.fill", color: 0x113CCF, scheme: "disneyplus://"),
        PhoneApp(id: "tv.twitch", name: "Twitch", symbol: "gamecontroller.fill", color: 0x9146FF, scheme: "twitch://"),
        PhoneApp(id: "com.hammerandchisel.discord", name: "Discord", symbol: "headphones", color: 0x5865F2, scheme: "discord://"),
        PhoneApp(id: "com.reddit.Reddit", name: "Reddit", symbol: "bubble.left.and.bubble.right.fill", color: 0xFF4500, scheme: "reddit://"),
        PhoneApp(id: "pinterest", name: "Pinterest", symbol: "pin.fill", color: 0xE60023, scheme: "pinterest://"),
        PhoneApp(id: "com.linkedin.LinkedIn", name: "LinkedIn", symbol: "briefcase.fill", color: 0x0A66C2, scheme: "linkedin://"),
        PhoneApp(id: "com.google.Gmail", name: "Gmail", symbol: "envelope.fill", color: 0xEA4335, scheme: "googlegmail://"),
        PhoneApp(id: "com.google.chrome.ios", name: "Chrome", symbol: "circle.circle.fill", color: 0x4285F4, scheme: "googlechrome://"),
        PhoneApp(id: "com.google.Maps", name: "Google Maps", symbol: "mappin.and.ellipse", color: 0x34A853, scheme: "comgooglemaps://"),
        PhoneApp(id: "com.google.Drive", name: "Google Drive", symbol: "externaldrive.fill", color: 0x1FA463, scheme: "googledrive://"),
        PhoneApp(id: "com.google.photos", name: "Google Fotos", symbol: "photo.stack.fill", color: 0xFBBC04, scheme: "googlephotos://"),
        PhoneApp(id: "com.google.GoogleMobile", name: "Google", symbol: "magnifyingglass", color: 0x4285F4, scheme: "google://"),
        PhoneApp(id: "com.microsoft.Office.Outlook", name: "Outlook", symbol: "tray.full.fill", color: 0x0078D4, scheme: "ms-outlook://"),
        PhoneApp(id: "com.microsoft.skype.teams", name: "Teams", symbol: "person.3.fill", color: 0x6264A7, scheme: "msteams://"),
        PhoneApp(id: "us.zoom.videomeetings", name: "Zoom", symbol: "video.circle.fill", color: 0x2D8CFF, scheme: "zoomus://"),
        PhoneApp(id: "com.tinyspeck.chatlyio", name: "Slack", symbol: "number", color: 0x4A154B, scheme: "slack://"),
        PhoneApp(id: "notion.id", name: "Notion", symbol: "doc.text.fill", color: 0x2F2F2F, scheme: "notion://"),
        PhoneApp(id: "com.canva.canvaeditor", name: "Canva", symbol: "paintpalette.fill", color: 0x00C4CC, scheme: "canva://"),
        PhoneApp(id: "com.duolingo.DuolingoMobile", name: "Duolingo", symbol: "graduationcap.fill", color: 0x58CC02, scheme: "duolingo://"),
        PhoneApp(id: "com.openai.chat", name: "ChatGPT", symbol: "sparkle", color: 0x10A37F),
        PhoneApp(id: "com.amazon.Amazon", name: "Amazon", symbol: "cart.fill", color: 0xFF9900, scheme: "com.amazon.mobile.shopping://"),
        PhoneApp(id: "com.getdropbox.Dropbox", name: "Dropbox", symbol: "shippingbox.fill", color: 0x0061FF, scheme: "dbapi-1://"),
        PhoneApp(id: "com.ubercab.UberClient", name: "Uber", symbol: "car.fill", color: 0x1C1C1E, scheme: "uber://"),
        PhoneApp(id: "com.airbnb.app", name: "Airbnb", symbol: "house.fill", color: 0xFF5A5F, scheme: "airbnb://"),
        PhoneApp(id: "com.paypal.ppclient.touch", name: "PayPal", symbol: "creditcard.fill", color: 0x003087, scheme: "paypal://"),
        PhoneApp(id: "com.shazam.Shazam", name: "Shazam", symbol: "shazam.logo.fill", color: 0x0088FF, scheme: "shazam://"),
        PhoneApp(id: "com.lemon.lvoverseas", name: "CapCut", symbol: "scissors", color: 0x1C1C1E, scheme: "capcut://"),
        PhoneApp(id: "com.microsoft.Office.Word", name: "Word", symbol: "doc.richtext.fill", color: 0x185ABD, scheme: "ms-word://"),
        PhoneApp(id: "com.microsoft.Office.Excel", name: "Excel", symbol: "tablecells.fill", color: 0x107C41, scheme: "ms-excel://"),
        PhoneApp(id: "com.microsoft.Office.Powerpoint", name: "PowerPoint", symbol: "rectangle.on.rectangle.angled.fill", color: 0xC43E1C, scheme: "ms-powerpoint://"),
    ]

    static func known(_ id: String) -> PhoneApp? { catalog.first { $0.id.caseInsensitiveCompare(id) == .orderedSame } }

    /// An app iOS reported: the catalogue's look when it is a known one, otherwise a colour taken from its
    /// identifier (stable between launches) and the generic app symbol.
    static func reported(id: String, name: String, system: Bool) -> PhoneApp {
        if let known = known(id) {
            return PhoneApp(id: id, name: name.isEmpty ? known.name : name, symbol: known.symbol, color: known.color, scheme: known.scheme, system: known.system)
        }
        let palette: [UInt32] = [0x5B6CFF, 0xFF6B6B, 0x22C55E, 0xF59E0B, 0x06B6D4, 0xA855F7, 0xEC4899, 0x14B8A6]
        var hash: UInt32 = 2_166_136_261
        for byte in id.utf8 { hash = (hash ^ UInt32(byte)) &* 16_777_619 }
        return PhoneApp(id: id, name: name.isEmpty ? id : name, color: palette[Int(hash % UInt32(palette.count))], system: system)
    }

    /// What to show: no repeats, not Mesa itself, apps of the system only when they are ones people open
    /// (iOS also lists hidden helpers), sorted by name the Spanish way.
    static func arrange(_ apps: [PhoneApp], excluding own: String) -> [PhoneApp] {
        var seen = Set<String>()
        let kept = apps.filter { app in
            guard app.id != own, !app.name.isEmpty, seen.insert(app.id.lowercased()).inserted else { return false }
            return !app.system || known(app.id) != nil
        }
        let es = Locale(identifier: "es_ES")
        return kept.sorted { $0.name.compare($1.name, options: [.caseInsensitive, .diacriticInsensitive], locale: es) == .orderedAscending }
    }

    static func matching(_ query: String, in apps: [PhoneApp]) -> [PhoneApp] {
        let q = Spotlight.fold(query.trimmingCharacters(in: .whitespaces))
        guard !q.isEmpty else { return apps }
        return apps.filter { Spotlight.fold($0.name).contains(q) }
    }
}
