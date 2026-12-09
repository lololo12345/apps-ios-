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
        "music": ["music", "musica", "itunes", "spotify"],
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
        "textEdit": ["textedit", "text edit", "editor de texto", "editor", "texto"],
        "preview": ["preview", "vista previa", "visor"],
        "maps": ["maps", "mapas", "mapa"],
        "sheet": ["sheet", "numbers", "excel", "hoja de calculo", "hojas de calculo", "hoja"],
        "recorder": ["recorder", "grabadora", "voice memos", "notas de voz"],
        "contacts": ["contacts", "contactos", "agenda"],
        "radio": ["radio", "podcasts", "emisoras"],
        "trash": ["trash", "papelera", "trash (empty)", "trash empty", "papelera vacia"],
        "trash-full": ["trash-full", "trash full", "papelera llena"],
        "launcher": ["launcher", "apps", "launchpad", "todas las apps"],
    ]

    private static let lookup: [String: String] = {
        var map: [String: String] = [:]
        for (slot, names) in aliases {
            for name in names { map[name] = slot }
        }
        return map
    }()

    /// The slot a picture belongs to, from its file name («Safari.png», «trash (full) (lq).png»…).
    static func slot(forFileName fileName: String) -> String? {
        var name = (fileName as NSString).deletingPathExtension
            .folding(options: [.caseInsensitive, .diacriticInsensitive], locale: Locale(identifier: "es_ES"))
            .replacingOccurrences(of: "_", with: " ")
            .trimmingCharacters(in: .whitespaces)
        while name.contains("  ") { name = name.replacingOccurrences(of: "  ", with: " ") }
        if let hit = lookup[name] { return hit }
        if name.hasPrefix("trash (full)") || name.hasPrefix("trash full") { return "trash-full" }
        if name.hasPrefix("trash (empty)") { return "trash" }
        return nil
    }
}
