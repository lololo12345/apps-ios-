import Foundation

// MARK: - Hit testing

/// Something on the desktop the pointer can click: its frame and how high it sits.
struct HitTarget: Hashable, Sendable {
    let id: String
    var frame: DRect
    /// Higher layers win (window z, then dock, menus, overlays…).
    var layer: Double
}

enum HitResolver {
    /// The target under the pointer: highest layer first; inside the same layer, the smallest frame
    /// (a button inside a window beats the window's background).
    static func top(at p: DPoint, in targets: some Collection<HitTarget>) -> HitTarget? {
        var best: HitTarget?
        for t in targets where t.frame.contains(p) {
            guard let b = best else { best = t; continue }
            if t.layer > b.layer || (t.layer == b.layer && t.frame.area < b.frame.area) { best = t }
        }
        return best
    }
}

// MARK: - Trackpad

/// Turns finger movement on the iPhone into pointer movement, with macOS-style acceleration.
struct TrackpadMath: Sendable {
    /// 0.2…3, chosen in Ajustes.
    var speed: Double = 1.2
    /// 0 = linear, 1 = strong acceleration for fast flicks.
    var acceleration: Double = 0.6
    var naturalScroll = true

    /// `delta` is finger movement in iPhone points since the last event, `dt` the seconds it took.
    func pointerDelta(_ delta: DPoint, dt: Double) -> DPoint {
        let velocity = delta.length / max(dt, 1.0 / 240)          // points per second
        let boost = 1 + acceleration * min(velocity / 600, 3)     // 1…(1 + 3·accel)
        return delta * (speed * 1.6 * boost)
    }

    func scrollDelta(_ delta: DPoint) -> DPoint {
        let k = naturalScroll ? -2.2 : 2.2
        return DPoint(x: delta.x * k, y: delta.y * k)
    }

    /// Keeps the pointer inside the screen.
    static func clamp(_ p: DPoint, to size: DSize) -> DPoint {
        DPoint(x: p.x.clamped(0, size.width - 1), y: p.y.clamped(0, size.height - 1))
    }
}

/// Recognises taps and multi-finger swipes from raw touch summaries (finger count, movement, time).
enum GestureKind: Equatable, Sendable {
    case click, rightClick, doubleClick
    case swipeLeft, swipeRight, swipeUp, swipeDown
    case none

    /// A completed touch sequence: how many fingers, total movement, duration, taps in a row.
    static func classify(fingers: Int, movement: DPoint, duration: Double, tapCount: Int = 1) -> GestureKind {
        let moved = movement.length
        if moved < 10 && duration < 0.35 {
            switch fingers {
            case 1: return tapCount >= 2 ? .doubleClick : .click
            case 2: return .rightClick
            default: return .none
            }
        }
        guard fingers >= 3, moved > 60 else { return .none }
        if abs(movement.x) > abs(movement.y) {
            return movement.x < 0 ? .swipeLeft : .swipeRight
        }
        return movement.y < 0 ? .swipeUp : .swipeDown
    }
}

// MARK: - Keyboard shortcuts

struct KeyModifiers: OptionSet, Hashable, Sendable {
    let rawValue: Int
    static let command = KeyModifiers(rawValue: 1)
    static let shift = KeyModifiers(rawValue: 2)
    static let option = KeyModifiers(rawValue: 4)
    static let control = KeyModifiers(rawValue: 8)

    var symbols: String {
        var s = ""
        if contains(.control) { s += "⌃" }
        if contains(.option) { s += "⌥" }
        if contains(.shift) { s += "⇧" }
        if contains(.command) { s += "⌘" }
        return s
    }
}

/// Keys the desktop understands besides plain characters.
enum SpecialKey: String, Hashable, Sendable {
    case tab, space, enter, escape, backspace, left, right, up, down, f3
}

struct KeyCombo: Hashable, Sendable {
    var modifiers: KeyModifiers
    /// Lower-case character, or a special key.
    var key: String

    init(_ modifiers: KeyModifiers, _ key: String) {
        self.modifiers = modifiers
        self.key = key.lowercased()
    }

    init(_ modifiers: KeyModifiers, _ special: SpecialKey) {
        self.modifiers = modifiers
        self.key = special.rawValue
    }

    var label: String {
        let keyName: String
        switch SpecialKey(rawValue: key) {
        case .tab: keyName = "Tab"
        case .space: keyName = "Espacio"
        case .enter: keyName = "↩"
        case .escape: keyName = "Esc"
        case .backspace: keyName = "⌫"
        case .left: keyName = "←"
        case .right: keyName = "→"
        case .up: keyName = "↑"
        case .down: keyName = "↓"
        case .f3: keyName = "F3"
        case nil: keyName = key.uppercased()
        }
        return modifiers.symbols + keyName
    }
}

struct Shortcut: Hashable, Sendable {
    let combo: KeyCombo
    let action: DesktopAction
    let title: String
    let group: String
}

enum Shortcuts {
    static let all: [Shortcut] = [
        Shortcut(combo: KeyCombo(.command, .tab), action: .switchApp, title: "Cambiar de app", group: "Escritorio"),
        Shortcut(combo: KeyCombo([.command, .shift], .tab), action: .switchAppBack, title: "Cambiar de app (atrás)", group: "Escritorio"),
        Shortcut(combo: KeyCombo(.command, .space), action: .spotlight, title: "Buscar", group: "Escritorio"),
        Shortcut(combo: KeyCombo([.command, .option], .space), action: .launcher, title: "Todas las apps", group: "Escritorio"),
        Shortcut(combo: KeyCombo(.control, .up), action: .missionControl, title: "Ver todas las ventanas", group: "Escritorio"),
        Shortcut(combo: KeyCombo([], .f3), action: .missionControl, title: "Ver todas las ventanas", group: "Escritorio"),
        Shortcut(combo: KeyCombo(.control, .right), action: .nextSpace, title: "Escritorio siguiente", group: "Escritorio"),
        Shortcut(combo: KeyCombo(.control, .left), action: .previousSpace, title: "Escritorio anterior", group: "Escritorio"),
        Shortcut(combo: KeyCombo(.command, .f3), action: .showDesktop, title: "Mostrar el escritorio", group: "Escritorio"),
        Shortcut(combo: KeyCombo([.control, .command], "q"), action: .lock, title: "Bloquear pantalla", group: "Escritorio"),
        Shortcut(combo: KeyCombo([.command, .shift], "3"), action: .screenshot, title: "Captura de pantalla", group: "Escritorio"),
        Shortcut(combo: KeyCombo(.command, "/"), action: .showShortcuts, title: "Ver atajos", group: "Escritorio"),
        Shortcut(combo: KeyCombo([.command, .option], "n"), action: .notificationCenter, title: "Centro de notificaciones", group: "Escritorio"),
        Shortcut(combo: KeyCombo([.command, .option], "c"), action: .controlCenter, title: "Centro de control", group: "Escritorio"),

        Shortcut(combo: KeyCombo(.command, "n"), action: .newWindow, title: "Nueva ventana", group: "Ventanas"),
        Shortcut(combo: KeyCombo(.command, "w"), action: .closeWindow, title: "Cerrar ventana", group: "Ventanas"),
        Shortcut(combo: KeyCombo(.command, "q"), action: .quitApp, title: "Salir de la app", group: "Ventanas"),
        Shortcut(combo: KeyCombo(.command, "m"), action: .minimize, title: "Minimizar", group: "Ventanas"),
        Shortcut(combo: KeyCombo([.control, .command], "f"), action: .fullScreen, title: "Pantalla completa", group: "Ventanas"),
        Shortcut(combo: KeyCombo([.control, .option], .enter), action: .toggleMaximize, title: "Ampliar", group: "Ventanas"),
        Shortcut(combo: KeyCombo([.control, .option], .left), action: .snapLeft, title: "Mitad izquierda", group: "Ventanas"),
        Shortcut(combo: KeyCombo([.control, .option], .right), action: .snapRight, title: "Mitad derecha", group: "Ventanas"),
        Shortcut(combo: KeyCombo([.control, .option], .up), action: .snapTop, title: "Mitad superior", group: "Ventanas"),
        Shortcut(combo: KeyCombo([.control, .option], .down), action: .snapBottom, title: "Mitad inferior", group: "Ventanas"),
        Shortcut(combo: KeyCombo([.control, .option], "t"), action: .tileAll, title: "Organizar todas", group: "Ventanas"),
        Shortcut(combo: KeyCombo([.control, .option], "c"), action: .centerWindow, title: "Centrar", group: "Ventanas"),

        Shortcut(combo: KeyCombo(.command, "z"), action: .undo, title: "Deshacer", group: "Edición"),
        Shortcut(combo: KeyCombo(.command, "c"), action: .copy, title: "Copiar", group: "Edición"),
        Shortcut(combo: KeyCombo(.command, "v"), action: .paste, title: "Pegar", group: "Edición"),
        Shortcut(combo: KeyCombo(.command, "a"), action: .selectAll, title: "Seleccionar todo", group: "Edición"),

        Shortcut(combo: KeyCombo(.command, "t"), action: .newTab, title: "Nueva pestaña", group: "Navegador"),
        Shortcut(combo: KeyCombo(.command, "r"), action: .reload, title: "Recargar", group: "Navegador"),
        Shortcut(combo: KeyCombo(.command, "["), action: .back, title: "Atrás", group: "Navegador"),
        Shortcut(combo: KeyCombo(.command, "]"), action: .forward, title: "Adelante", group: "Navegador"),
        Shortcut(combo: KeyCombo([.command, .shift], "n"), action: .newNote, title: "Nueva nota", group: "Notas"),

        Shortcut(combo: KeyCombo(.command, "+"), action: .zoomIn, title: "Ampliar / letra más grande", group: "Documentos y mapas"),
        Shortcut(combo: KeyCombo(.command, "="), action: .zoomIn, title: "Ampliar (teclado físico)", group: "Documentos y mapas"),
        Shortcut(combo: KeyCombo(.command, "-"), action: .zoomOut, title: "Reducir / letra más pequeña", group: "Documentos y mapas"),
        Shortcut(combo: KeyCombo(.command, "0"), action: .actualSize, title: "Tamaño real", group: "Documentos y mapas"),
        Shortcut(combo: KeyCombo(.command, "l"), action: .rotate, title: "Girar la imagen", group: "Documentos y mapas"),
        Shortcut(combo: KeyCombo(.command, "f"), action: .find, title: "Buscar en Mapas", group: "Documentos y mapas"),
    ]

    static var groups: [String] {
        var seen: [String] = []
        for s in all where !seen.contains(s.group) { seen.append(s.group) }
        return seen
    }

    static func action(for combo: KeyCombo) -> DesktopAction? {
        all.first { $0.combo == combo }?.action
    }

    /// ⌘1…⌘9 open the apps pinned in the dock, in order.
    static func dockIndex(for combo: KeyCombo) -> Int? {
        guard combo.modifiers == .command, let n = Int(combo.key), (1...9).contains(n) else { return nil }
        return n - 1
    }
}
