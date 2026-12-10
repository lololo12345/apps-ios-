import Foundation

/// The icons a person can replace with their own pictures (Ajustes → Iconos), and how a file name
/// is matched to one of them when several pictures are imported at once.
enum IconSlots {
    struct Slot: Identifiable, Hashable, Sendable {
        let id: String
        let title: String
    }

    /// Every app, plus the full trash and the «Todas las apps» button of the Dock.
    static let all: [Slot] = AppID.allCases.map { Slot(id: $0.rawValue, title: $0.name) }
        + [Slot(id: "trash-full", title: "Papelera llena"), Slot(id: "launcher", title: "Todas las apps")]
        + WebApp.catalog.map { Slot(id: $0.id, title: $0.name) }

    /// The name shown for a slot («Ajustes», «Papelera llena»…).
    static func title(_ id: String) -> String {
        all.first { $0.id == id }?.title ?? id
    }

    /// Names a picture may carry (lowercase, without accents or extension), for each slot.
    private static let aliases: [String: [String]] = [
        "browser": ["browser", "navegador", "safari", "chrome", "firefox", "web"],
        "notes": ["notes", "notas", "nota"],
        "files": ["files", "archivos", "finder", "explorador"],
        "photos": ["photos", "fotos", "galeria"],
        "video": ["video", "videos", "quicktime", "quicktime player", "tv", "reproductor"],
        "music": ["music", "musica", "itunes", "apple music"],
        "calculator": ["calculator", "calculadora"],
        "calendar": ["calendar", "calendario"],
        "reminders": ["reminders", "recordatorios"],
        "clock": ["clock", "reloj"],
        "weather": ["weather", "tiempo", "clima"],
        "terminal": ["terminal", "consola"],
        "whiteboard": ["whiteboard", "pizarra", "freeform"],
        "slides": ["slides", "presentaciones", "keynote", "powerpoint"],
        "monitor": ["monitor", "activity monitor", "monitor de actividad"],
        "minesweeper": ["minesweeper", "buscaminas", "games"],
        "game2048": ["game2048", "2048", "games alt"],
        "solitaire": ["solitaire", "solitario", "game center", "chess"],
        "settings": ["settings", "ajustes", "system settings", "system preferences", "preferencias", "configuracion"],
        "textEdit": ["textedit", "text edit", "microsoft word", "editor de texto", "editor", "texto"],
        "preview": ["preview", "vista previa", "visor"],
        "maps": ["maps", "mapas", "mapa"],
        "sheet": ["sheet", "numbers", "excel", "microsoft excel", "hoja de calculo", "hojas de calculo", "hoja"],
        "recorder": ["recorder", "grabadora", "voice memos", "notas de voz"],
        "contacts": ["contacts", "contactos", "agenda"],
        "radio": ["radio", "podcasts", "emisoras"],
        "trash": ["trash", "papelera", "trash (empty)", "trash empty", "papelera vacia"],
        "trash-full": ["trash-full", "trash full", "papelera llena"],
        "launcher": ["launcher", "apps", "launchpad", "todas las apps"],
    ]

    /// Extra names for the web apps (their own name and id are added automatically).
    private static let webAliases: [String: [String]] = [
        "whatsapp": ["whats app", "wasap", "wassap", "whatsapp web", "whatsapp business"],
        "instagram": ["insta"],
        "x": ["twitter", "x twitter", "twitter x"],
        "facebook": ["fb"],
        "messenger": ["facebook messenger"],
        "telegram": ["telegram desktop"],
        "gmail": ["google mail"],
        "outlook": ["microsoft outlook", "hotmail"],
        "drive": ["google drive"],
        "docs": ["google docs", "documentos de google"],
        "googlemaps": ["google maps", "maps google"],
        "chatgpt": ["chat gpt", "openai"],
        "youtube": ["yt", "you tube"],
        "amazon": ["amazon shopping"],
        "office": ["microsoft 365", "office 365", "microsoft office"],
        "teams": ["teams"],
        "gphotos": ["google photos"],
    ]

    private static let lookup: [String: String] = {
        var map: [String: String] = [:]
        for (slot, names) in aliases {
            for name in names { map[name] = slot }
        }
        for app in WebApp.catalog {
            for name in [app.id, clean(app.name)] + (webAliases[app.id] ?? []) where map[name] == nil { map[name] = app.id }
        }
        return map
    }()

    /// Aliases with their spaces removed («systemsettings», «googlemaps»…), for names written together.
    private static let squashed: [String: String] = {
        var map: [String: String] = [:]
        for (name, slot) in lookup { map[name.replacingOccurrences(of: " ", with: "")] = slot }
        return map
    }()

    /// Words that say nothing about which app a picture is for («Safari icon macOS Tahoe 1024@2x»).
    private static let noise: Set<String> = [
        "icon", "icons", "icono", "iconos", "app", "apps", "logo", "macos", "mac", "osx", "os", "ios", "ipados",
        "big", "sur", "tahoe", "sequoia", "sonoma", "ventura", "monterey", "catalina", "glass", "liquid",
        "lq", "hq", "hd", "new", "nuevo", "copy", "copia", "final", "png", "jpg", "jpeg", "light", "dark",
        "default", "rounded", "squircle", "style", "dock",
    ]

    /// Lowercase, no accents, no separators, no noise words, no sizes or versions.
    static func clean(_ raw: String) -> String {
        var name = raw.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es_ES"))
        for sep in ["_", "-", ".", "+", "@", "(", ")", "[", "]", ","] { name = name.replacingOccurrences(of: sep, with: " ") }
        let words = name.split(separator: " ").map(String.init).filter { w in
            if noise.contains(w) { return false }
            if w.allSatisfy(\.isNumber), w.count >= 2 { return false }                       // 1024, 512, 26
            if w.range(of: #"^\d+x\d*$"#, options: .regularExpression) != nil { return false } // 512x512, 2x, 3x
            if w.range(of: #"^v\d+$"#, options: .regularExpression) != nil { return false }    // v2
            return true
        }
        return words.joined(separator: " ")
    }

    /// The slot a picture belongs to, from its file name («Safari.png», «trash (full) (lq).png»…).
    static func slot(forFileName fileName: String) -> String? {
        let base = (fileName as NSString).deletingPathExtension
        var raw = base.folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es_ES"))
            .replacingOccurrences(of: "_", with: " ")
            .trimmingCharacters(in: .whitespaces)
        while raw.contains("  ") { raw = raw.replacingOccurrences(of: "  ", with: " ") }
        if let hit = lookup[raw] { return hit }
        if raw.hasPrefix("trash (full)") || raw.hasPrefix("trash full") || raw.hasPrefix("papelera llena") { return "trash-full" }
        if raw.hasPrefix("trash (empty)") || raw.hasPrefix("papelera vacia") { return "trash" }
        let name = clean(base)
        guard !name.isEmpty else { return nil }
        if let hit = lookup[name] ?? squashed[name.replacingOccurrences(of: " ", with: "")] { return hit }
        // The longest known name found as whole words inside it («Google Maps 2025» → Google Maps, not Mapas).
        let padded = " \(name) "
        var best: (length: Int, slot: String)?
        for (alias, slot) in lookup where alias.count >= 3 && padded.contains(" \(alias) ") {
            if best == nil || alias.count > best!.length || (alias.count == best!.length && slot < best!.slot) {
                best = (alias.count, slot)
            }
        }
        return best?.slot
    }
}
