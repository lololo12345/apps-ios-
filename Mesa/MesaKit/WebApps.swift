import Foundation

/// Services that open as real windows on the desktop through their web version (iOS lets no app show another
/// app inside it), with a shortcut to the iPhone app itself when it is installed.
/// Icons are drawn from a symbol and a colour: no brand artwork is shipped.
struct WebApp: Hashable, Identifiable, Sendable, Codable {
    let id: String
    let name: String
    let url: String
    /// URL scheme of the iPhone app («Abrir la app en el iPhone»), when it has one.
    let scheme: String?
    let symbol: String
    let color: UInt32
    let detail: String

    var host: String { URL(string: url)?.host ?? url }

    static let catalog: [WebApp] = [
        WebApp(id: "whatsapp", name: "WhatsApp", url: "https://web.whatsapp.com", scheme: "whatsapp://", symbol: "phone.bubble.fill", color: 0x25D366,
               detail: "Vincúlalo una vez: WhatsApp → Dispositivos vinculados, y escanea el código del monitor (o usa «Vincular con número»)."),
        WebApp(id: "instagram", name: "Instagram", url: "https://www.instagram.com", scheme: "instagram://", symbol: "camera.fill", color: 0xE1306C,
               detail: "Feed, historias y mensajes directos."),
        WebApp(id: "youtube", name: "YouTube", url: "https://www.youtube.com", scheme: "youtube://", symbol: "play.rectangle.fill", color: 0xFF0033,
               detail: "Vídeos a pantalla completa en el monitor."),
        WebApp(id: "tiktok", name: "TikTok", url: "https://www.tiktok.com", scheme: "tiktok://", symbol: "music.note", color: 0x25F4EE,
               detail: "Para ti, seguidos y mensajes."),
        WebApp(id: "x", name: "X", url: "https://x.com", scheme: "twitter://", symbol: "xmark", color: 0x2F3336,
               detail: "Tu cronología y mensajes."),
        WebApp(id: "facebook", name: "Facebook", url: "https://www.facebook.com", scheme: "fb://", symbol: "person.2.fill", color: 0x1877F2,
               detail: "Inicio, grupos y Marketplace."),
        WebApp(id: "messenger", name: "Messenger", url: "https://www.messenger.com", scheme: "fb-messenger://", symbol: "message.fill", color: 0xA334FA,
               detail: "Chats de Facebook."),
        WebApp(id: "telegram", name: "Telegram", url: "https://web.telegram.org/a/", scheme: "tg://", symbol: "paperplane.fill", color: 0x229ED9,
               detail: "Entra con el código QR o con tu número."),
        WebApp(id: "gmail", name: "Gmail", url: "https://mail.google.com", scheme: "googlegmail://", symbol: "envelope.fill", color: 0xEA4335,
               detail: "Correo en una ventana grande."),
        WebApp(id: "outlook", name: "Outlook", url: "https://outlook.live.com/mail/", scheme: "ms-outlook://", symbol: "tray.full.fill", color: 0x0078D4,
               detail: "Correo y calendario."),
        WebApp(id: "drive", name: "Google Drive", url: "https://drive.google.com", scheme: "googledrive://", symbol: "externaldrive.fill", color: 0x1FA463,
               detail: "Documentos, hojas y archivos."),
        WebApp(id: "docs", name: "Google Docs", url: "https://docs.google.com", scheme: "googledocs://", symbol: "doc.text.fill", color: 0x4285F4,
               detail: "Escribe con el teclado del iPhone o uno físico."),
        WebApp(id: "spotify", name: "Spotify", url: "https://open.spotify.com", scheme: "spotify://", symbol: "waveform", color: 0x1DB954,
               detail: "Reproductor web."),
        WebApp(id: "twitch", name: "Twitch", url: "https://www.twitch.tv", scheme: "twitch://", symbol: "gamecontroller.fill", color: 0x9146FF,
               detail: "Directos con el chat al lado."),
        WebApp(id: "discord", name: "Discord", url: "https://discord.com/app", scheme: "discord://", symbol: "headphones", color: 0x5865F2,
               detail: "Servidores y mensajes."),
        WebApp(id: "reddit", name: "Reddit", url: "https://www.reddit.com", scheme: "reddit://", symbol: "bubble.left.and.bubble.right.fill", color: 0xFF4500,
               detail: "Comunidades y comentarios."),
        WebApp(id: "linkedin", name: "LinkedIn", url: "https://www.linkedin.com", scheme: "linkedin://", symbol: "briefcase.fill", color: 0x0A66C2,
               detail: "Red profesional y mensajes."),
        WebApp(id: "pinterest", name: "Pinterest", url: "https://www.pinterest.es", scheme: "pinterest://", symbol: "pin.fill", color: 0xE60023,
               detail: "Ideas y tableros."),
        WebApp(id: "amazon", name: "Amazon", url: "https://www.amazon.es", scheme: "com.amazon.mobile.shopping://", symbol: "cart.fill", color: 0xFF9900,
               detail: "Compras y pedidos."),
        WebApp(id: "googlemaps", name: "Google Maps", url: "https://www.google.com/maps", scheme: "comgooglemaps://", symbol: "map.fill", color: 0x34A853,
               detail: "Mapas y rutas en grande."),
        WebApp(id: "chatgpt", name: "ChatGPT", url: "https://chatgpt.com", scheme: nil, symbol: "sparkles", color: 0x10A37F,
               detail: "Chat con IA."),
        WebApp(id: "wikipedia", name: "Wikipedia", url: "https://es.wikipedia.org", scheme: nil, symbol: "book.fill", color: 0x6B7280,
               detail: "La enciclopedia."),
        WebApp(id: "netflix", name: "Netflix", url: "https://www.netflix.com", scheme: "nflx://", symbol: "film.fill", color: 0xE50914,
               detail: "Series y películas en la tele (algunas pueden pedir la app)."),
        WebApp(id: "primevideo", name: "Prime Video", url: "https://www.primevideo.com", scheme: "aiv://", symbol: "play.tv.fill", color: 0x00A8E1,
               detail: "Series y películas de Amazon."),
        WebApp(id: "disney", name: "Disney+", url: "https://www.disneyplus.com", scheme: "disneyplus://", symbol: "sparkles.tv.fill", color: 0x113CCF,
               detail: "Películas y series de Disney."),
        WebApp(id: "max", name: "Max", url: "https://play.max.com", scheme: nil, symbol: "tv.fill", color: 0x002BE7,
               detail: "Series y películas."),
        WebApp(id: "threads", name: "Threads", url: "https://www.threads.net", scheme: "barcelona://", symbol: "at", color: 0x101010,
               detail: "Conversaciones de Instagram."),
        WebApp(id: "snapchat", name: "Snapchat", url: "https://web.snapchat.com", scheme: "snapchat://", symbol: "bolt.heart.fill", color: 0xFFFC00,
               detail: "Chats y llamadas desde el navegador."),
        WebApp(id: "gphotos", name: "Google Fotos", url: "https://photos.google.com", scheme: "googlephotos://", symbol: "photo.stack.fill", color: 0xFBBC04,
               detail: "Tus fotos en grande."),
        WebApp(id: "gcalendar", name: "Google Calendar", url: "https://calendar.google.com", scheme: "googlecalendar://", symbol: "calendar", color: 0x1A73E8,
               detail: "Tu agenda de Google."),
        WebApp(id: "meet", name: "Google Meet", url: "https://meet.google.com", scheme: nil, symbol: "video.fill", color: 0x00897B,
               detail: "Videollamadas."),
        WebApp(id: "zoom", name: "Zoom", url: "https://app.zoom.us/wc", scheme: "zoomus://", symbol: "video.circle.fill", color: 0x0B5CFF,
               detail: "Reuniones desde el navegador."),
        WebApp(id: "teams", name: "Microsoft Teams", url: "https://teams.microsoft.com", scheme: "msteams://", symbol: "person.3.fill", color: 0x5B5FC7,
               detail: "Chats y reuniones de trabajo."),
        WebApp(id: "office", name: "Microsoft 365", url: "https://www.office.com", scheme: nil, symbol: "doc.richtext.fill", color: 0xD83B01,
               detail: "Word, Excel y PowerPoint en la web."),
        WebApp(id: "slack", name: "Slack", url: "https://app.slack.com/client", scheme: "slack://", symbol: "number", color: 0x4A154B,
               detail: "Canales y mensajes."),
        WebApp(id: "notion", name: "Notion", url: "https://www.notion.so", scheme: "notion://", symbol: "note.text", color: 0x37352F,
               detail: "Notas, tareas y wikis."),
        WebApp(id: "canva", name: "Canva", url: "https://www.canva.com", scheme: nil, symbol: "paintpalette.fill", color: 0x00C4CC,
               detail: "Diseño en pantalla grande."),
        WebApp(id: "icloud", name: "iCloud", url: "https://www.icloud.com", scheme: nil, symbol: "icloud.fill", color: 0x3693F3,
               detail: "Fotos, Pages, Numbers y correo de iCloud."),
        WebApp(id: "gemini", name: "Gemini", url: "https://gemini.google.com", scheme: nil, symbol: "wand.and.stars", color: 0x8E75F2,
               detail: "Chat con IA de Google."),
        WebApp(id: "claude", name: "Claude", url: "https://claude.ai", scheme: nil, symbol: "asterisk", color: 0xD97757,
               detail: "Chat con IA."),
        WebApp(id: "booking", name: "Booking", url: "https://www.booking.com", scheme: "booking://", symbol: "bed.double.fill", color: 0x003B95,
               detail: "Hoteles y reservas."),
        WebApp(id: "airbnb", name: "Airbnb", url: "https://www.airbnb.es", scheme: "airbnb://", symbol: "house.fill", color: 0xFF385C,
               detail: "Alojamientos."),
        WebApp(id: "wallapop", name: "Wallapop", url: "https://es.wallapop.com", scheme: "wallapop://", symbol: "tag.fill", color: 0x13C1AC,
               detail: "Compra y vende de segunda mano."),
        WebApp(id: "duolingo", name: "Duolingo", url: "https://www.duolingo.com", scheme: "duolingo://", symbol: "character.bubble.fill", color: 0x58CC02,
               detail: "Lecciones de idiomas."),
    ]

    /// A catalogue app, or one the person added (Inicio → Añadir app).
    static func named(_ id: String, custom: [WebApp] = []) -> WebApp? {
        catalog.first { $0.id == id } ?? custom.first { $0.id == id }
    }

    /// Web apps (catalogue first, then the person's own) whose name matches the (already folded) query.
    static func matching(_ foldedQuery: String, custom: [WebApp] = []) -> [WebApp] {
        let all = catalog + custom
        guard !foldedQuery.isEmpty else { return all }
        return all.filter { Spotlight.fold($0.name).contains(foldedQuery) || $0.id.contains(foldedQuery) }
    }

    /// Any site or service the catalogue does not have: «Mi banco» + «mibanco.es» opens in its own window like the
    /// others. The optional app link («nombre://») opens the iPhone app. Nil when the address is not usable.
    static func custom(name rawName: String, address: String, scheme rawScheme: String = "") -> WebApp? {
        let name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        var text = address.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty, !text.contains(" ") else { return nil }
        if !text.lowercased().hasPrefix("http://") && !text.lowercased().hasPrefix("https://") { text = "https://" + text }
        guard let url = URL(string: text), let host = url.host, host.contains(".") else { return nil }
        var scheme = rawScheme.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if !scheme.isEmpty, !scheme.contains("://") { scheme = scheme.replacingOccurrences(of: ":", with: "") + "://" }
        let label = name.isEmpty ? host.replacingOccurrences(of: "www.", with: "") : String(name.prefix(30))
        let palette: [UInt32] = [0x0A84FF, 0x30D158, 0xFF9F0A, 0xFF375F, 0xBF5AF2, 0x64D2FF, 0xFFD60A, 0x5E5CE6]
        let color = palette[Int(label.unicodeScalars.reduce(0) { ($0 &* 31 &+ Int($1.value)) & 0xFFFF }) % palette.count]
        let stable = host.lowercased().unicodeScalars.reduce(UInt32(2166136261)) { ($0 ^ $1.value) &* 16777619 }
        let id = "custom." + Spotlight.fold(label).filter { $0.isLetter || $0.isNumber } + "." + String(stable & 0xFFFFF, radix: 16)
        return WebApp(id: id, name: label, url: url.absoluteString,
                      scheme: scheme.isEmpty || URL(string: scheme) == nil ? nil : scheme,
                      symbol: "globe", color: color, detail: host)
    }

    var isCustom: Bool { id.hasPrefix("custom.") }
}
