import Foundation

/// Services that open as real windows on the desktop through their web version (iOS lets no app show another
/// app inside it), with a shortcut to the iPhone app itself when it is installed.
/// Icons are drawn from a symbol and a colour: no brand artwork is shipped.
struct WebApp: Hashable, Identifiable, Sendable {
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
    ]

    static func named(_ id: String) -> WebApp? { catalog.first { $0.id == id } }

    /// Web apps whose name matches the (already folded) query.
    static func matching(_ foldedQuery: String) -> [WebApp] {
        guard !foldedQuery.isEmpty else { return catalog }
        return catalog.filter { Spotlight.fold($0.name).contains(foldedQuery) || $0.id.contains(foldedQuery) }
    }
}
