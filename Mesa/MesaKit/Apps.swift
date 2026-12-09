import Foundation

/// Every app that lives on the Mesa desktop.
enum AppID: String, Codable, CaseIterable, Identifiable, Sendable {
    case browser, notes, files, photos, video, music, calculator, calendar, reminders, clock, weather
    case terminal, whiteboard, slides, monitor, minesweeper, game2048, solitaire, settings, trash
    case textEdit, preview, maps, sheet, recorder, contacts, radio

    var id: String { rawValue }

    var name: String {
        switch self {
        case .browser: "Navegador"
        case .notes: "Notas"
        case .files: "Archivos"
        case .photos: "Fotos"
        case .video: "Vídeo"
        case .music: "Música"
        case .calculator: "Calculadora"
        case .calendar: "Calendario"
        case .reminders: "Recordatorios"
        case .clock: "Reloj"
        case .weather: "Tiempo"
        case .terminal: "Terminal"
        case .whiteboard: "Pizarra"
        case .slides: "Presentaciones"
        case .monitor: "Monitor"
        case .minesweeper: "Buscaminas"
        case .game2048: "2048"
        case .solitaire: "Solitario"
        case .settings: "Ajustes"
        case .trash: "Papelera"
        case .textEdit: "Editor de texto"
        case .preview: "Vista previa"
        case .maps: "Mapas"
        case .sheet: "Hoja de cálculo"
        case .recorder: "Grabadora"
        case .contacts: "Contactos"
        case .radio: "Radio"
        }
    }

    var symbol: String {
        switch self {
        case .browser: "safari.fill"
        case .notes: "note.text"
        case .files: "folder.fill"
        case .photos: "photo.on.rectangle.angled"
        case .video: "play.rectangle.fill"
        case .music: "music.note"
        case .calculator: "plus.forwardslash.minus"
        case .calendar: "calendar"
        case .reminders: "checklist"
        case .clock: "clock.fill"
        case .weather: "cloud.sun.fill"
        case .terminal: "apple.terminal.fill"
        case .whiteboard: "pencil.and.scribble"
        case .slides: "rectangle.on.rectangle.angled.fill"
        case .monitor: "gauge.with.dots.needle.67percent"
        case .minesweeper: "flag.fill"
        case .game2048: "square.grid.3x3.fill"
        case .solitaire: "suit.spade.fill"
        case .settings: "gearshape.fill"
        case .trash: "trash.fill"
        case .textEdit: "doc.plaintext.fill"
        case .preview: "photo.artframe"
        case .maps: "map.fill"
        case .sheet: "tablecells.fill"
        case .recorder: "waveform.badge.mic"
        case .contacts: "person.crop.circle.fill"
        case .radio: "radio.fill"
        }
    }

    /// Two colours for the icon's glass gradient (hex).
    var colors: (UInt32, UInt32) {
        switch self {
        case .browser: (0x4FC3FF, 0x2563EB)
        case .notes: (0xFFE27A, 0xF5B300)
        case .files: (0x7CC8FF, 0x3B82F6)
        case .photos: (0xFF9FD0, 0xFF6B6B)
        case .video: (0x6E7BFF, 0x312E81)
        case .music: (0xFF6B8B, 0xE11D48)
        case .calculator: (0x9CA3AF, 0x374151)
        case .calendar: (0xFF8A7A, 0xEF4444)
        case .reminders: (0x7DD3FC, 0x0EA5E9)
        case .clock: (0x4B5563, 0x111827)
        case .weather: (0x93C5FD, 0x2563EB)
        case .terminal: (0x374151, 0x030712)
        case .whiteboard: (0xFDBA74, 0xF97316)
        case .slides: (0xFCD34D, 0xF97316)
        case .monitor: (0x86EFAC, 0x16A34A)
        case .minesweeper: (0xA5B4FC, 0x6366F1)
        case .game2048: (0xFDE68A, 0xD97706)
        case .solitaire: (0x6EE7B7, 0x047857)
        case .textEdit: (0x94A3B8, 0x334155)
        case .preview: (0x7DD3FC, 0x2563EB)
        case .maps: (0x86EFAC, 0x0EA5E9)
        case .sheet: (0x4ADE80, 0x15803D)
        case .recorder: (0xF87171, 0x7F1D1D)
        case .contacts: (0xD6C7A1, 0x8B6F47)
        case .radio: (0xC084FC, 0x6D28D9)
        case .settings: (0xD1D5DB, 0x6B7280)
        case .trash: (0xE5E7EB, 0x9CA3AF)
        }
    }

    var category: AppCategory {
        switch self {
        case .browser, .files, .notes, .reminders, .calendar, .slides, .whiteboard, .textEdit, .sheet, .contacts: .work
        case .photos, .video, .music, .preview, .radio, .recorder: .media
        case .calculator, .clock, .weather, .terminal, .monitor, .settings, .trash, .maps: .tools
        case .minesweeper, .game2048, .solitaire: .games
        }
    }

    /// Size a new window opens at (before being fitted to the screen).
    var defaultSize: DSize {
        switch self {
        case .browser: DSize(width: 900, height: 600)
        case .notes: DSize(width: 720, height: 480)
        case .files: DSize(width: 760, height: 480)
        case .photos: DSize(width: 820, height: 560)
        case .video: DSize(width: 800, height: 480)
        case .music: DSize(width: 560, height: 400)
        case .calculator: DSize(width: 300, height: 460)
        case .calendar: DSize(width: 760, height: 520)
        case .reminders: DSize(width: 460, height: 500)
        case .clock: DSize(width: 620, height: 440)
        case .weather: DSize(width: 600, height: 440)
        case .terminal: DSize(width: 680, height: 420)
        case .whiteboard: DSize(width: 760, height: 520)
        case .slides: DSize(width: 820, height: 520)
        case .monitor: DSize(width: 620, height: 460)
        case .minesweeper: DSize(width: 420, height: 500)
        case .game2048: DSize(width: 400, height: 500)
        case .solitaire: DSize(width: 760, height: 560)
        case .settings: DSize(width: 700, height: 500)
        case .trash: DSize(width: 600, height: 400)
        case .textEdit: DSize(width: 640, height: 520)
        case .preview: DSize(width: 760, height: 560)
        case .maps: DSize(width: 900, height: 600)
        case .sheet: DSize(width: 980, height: 600)
        case .recorder: DSize(width: 560, height: 460)
        case .contacts: DSize(width: 760, height: 500)
        case .radio: DSize(width: 820, height: 540)
        }
    }

    var minimumSize: DSize {
        switch self {
        case .calculator: DSize(width: 260, height: 400)
        case .minesweeper, .game2048: DSize(width: 340, height: 420)
        default: DSize(width: 320, height: 220)
        }
    }

    /// Opening this app again focuses the existing window instead of a new one.
    var singleWindow: Bool {
        switch self {
        case .settings, .music, .monitor, .weather, .trash, .calendar, .reminders, .clock, .maps, .recorder, .contacts, .radio: true
        default: false
        }
    }

    /// Menus shown in the menu bar while this app is in front.
    var menus: [AppMenu] {
        var list: [AppMenu] = [
            AppMenu(title: "Archivo", items: [
                AppMenuItem(title: "Nueva ventana", shortcut: "⌘N", action: .newWindow),
                AppMenuItem(title: "Cerrar ventana", shortcut: "⌘W", action: .closeWindow),
                AppMenuItem(title: "Salir de \(name)", shortcut: "⌘Q", action: .quitApp),
            ]),
            AppMenu(title: "Edición", items: [
                AppMenuItem(title: "Deshacer", shortcut: "⌘Z", action: .undo),
                AppMenuItem(title: "Copiar", shortcut: "⌘C", action: .copy),
                AppMenuItem(title: "Pegar", shortcut: "⌘V", action: .paste),
                AppMenuItem(title: "Seleccionar todo", shortcut: "⌘A", action: .selectAll),
            ]),
            AppMenu(title: "Ventana", items: [
                AppMenuItem(title: "Minimizar", shortcut: "⌘M", action: .minimize),
                AppMenuItem(title: "Ampliar", shortcut: "⌃⌘F", action: .toggleMaximize),
                AppMenuItem(title: "Mitad izquierda", shortcut: "⌃⌥←", action: .snapLeft),
                AppMenuItem(title: "Mitad derecha", shortcut: "⌃⌥→", action: .snapRight),
                AppMenuItem(title: "Organizar todas", shortcut: "⌃⌥T", action: .tileAll),
                AppMenuItem(title: "Ver todas las ventanas", shortcut: "⌃↑", action: .missionControl),
            ]),
        ]
        switch self {
        case .browser:
            list.insert(AppMenu(title: "Ir", items: [
                AppMenuItem(title: "Atrás", shortcut: "⌘[", action: .back),
                AppMenuItem(title: "Adelante", shortcut: "⌘]", action: .forward),
                AppMenuItem(title: "Recargar", shortcut: "⌘R", action: .reload),
                AppMenuItem(title: "Nueva pestaña", shortcut: "⌘T", action: .newTab),
            ]), at: 2)
        case .textEdit:
            list.insert(AppMenu(title: "Formato", items: [
                AppMenuItem(title: "Documento nuevo", shortcut: "⌘N", action: .newWindow),
                AppMenuItem(title: "Letra más grande", shortcut: "⌘+", action: .zoomIn),
                AppMenuItem(title: "Letra más pequeña", shortcut: "⌘−", action: .zoomOut),
                AppMenuItem(title: "Letra monoespaciada", shortcut: nil, action: .toggleMonospace),
            ]), at: 2)
        case .preview:
            list.insert(AppMenu(title: "Visualización", items: [
                AppMenuItem(title: "Ampliar", shortcut: "⌘+", action: .zoomIn),
                AppMenuItem(title: "Reducir", shortcut: "⌘−", action: .zoomOut),
                AppMenuItem(title: "Tamaño real", shortcut: "⌘0", action: .actualSize),
                AppMenuItem(title: "Girar a la izquierda", shortcut: "⌘L", action: .rotate),
                AppMenuItem(title: "Anterior", shortcut: "←", action: .back),
                AppMenuItem(title: "Siguiente", shortcut: "→", action: .forward),
            ]), at: 2)
        case .maps:
            list.insert(AppMenu(title: "Visualización", items: [
                AppMenuItem(title: "Acercar", shortcut: "⌘+", action: .zoomIn),
                AppMenuItem(title: "Alejar", shortcut: "⌘−", action: .zoomOut),
                AppMenuItem(title: "Buscar un sitio", shortcut: "⌘F", action: .find),
            ]), at: 2)
        case .notes:
            list.insert(AppMenu(title: "Formato", items: [
                AppMenuItem(title: "Nueva nota", shortcut: "⌘⇧N", action: .newNote),
                AppMenuItem(title: "Fijar nota", shortcut: nil, action: .pinNote),
            ]), at: 2)
        default:
            break
        }
        list.append(AppMenu(title: "Ayuda", items: [
            AppMenuItem(title: "Atajos de teclado", shortcut: "⌘/", action: .showShortcuts),
            AppMenuItem(title: "Acerca de Mesa", shortcut: nil, action: .about),
        ]))
        return list
    }
}

enum AppCategory: String, CaseIterable, Sendable {
    case work, media, tools, games

    var title: String {
        switch self {
        case .work: "Trabajo"
        case .media: "Ocio"
        case .tools: "Utilidades"
        case .games: "Juegos"
        }
    }
}

struct AppMenu: Hashable, Sendable {
    let title: String
    let items: [AppMenuItem]
}

struct AppMenuItem: Hashable, Sendable {
    let title: String
    let shortcut: String?
    let action: DesktopAction
}

/// Everything the desktop can be asked to do, by a menu, a shortcut, the iPhone or the terminal.
enum DesktopAction: String, Codable, Hashable, Sendable {
    case newWindow, closeWindow, quitApp, minimize, toggleMaximize, fullScreen
    case snapLeft, snapRight, snapTop, snapBottom, tileAll, centerWindow
    case missionControl, launcher, spotlight, switchApp, switchAppBack
    case nextSpace, previousSpace, showDesktop, notificationCenter, controlCenter
    case undo, copy, paste, selectAll
    case back, forward, reload, newTab
    case newNote, pinNote
    case zoomIn, zoomOut, actualSize, rotate, toggleMonospace, find
    case showShortcuts, about, lock, screenshot
}
