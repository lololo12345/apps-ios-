import SwiftUI

/// Ready-made desktops for the UI tests' screenshots (`-deskScene work`, `-deskTheme light`…).
/// Never used in a normal launch.
extension Desk {
    func boot() {
        guard !booted else { return }
        booted = true
        guard LaunchOptions.isUITesting else { return }
        if LaunchOptions.value(after: "-deskTheme") == "light" { settings.theme = .light }
        if let scene = LaunchOptions.value(after: "-deskScene") { loadScene(scene) }
    }

    private func place(_ app: AppID, _ zone: SnapZone? = nil, document: String? = nil) -> UUID {
        let id = wm.open(app, document: document)
        if let zone { wm.snap(id, to: zone) }
        return id
    }

    func loadScene(_ name: String) {
        wm.area = usableArea
        switch name {
        case "work":
            let notes = place(.notes, .left)
            notesModel(for: notes).selected = self.notes.first?.id
            _ = place(.calendar, .right)
        case "apps":
            _ = place(.weather, .topLeft)
            _ = place(.clock, .bottomLeft)
            _ = place(.music, .topRight)
            _ = place(.reminders, .bottomRight)
        case "games":
            _ = place(.game2048, .leftThird)
            _ = place(.minesweeper, .centerThird)
            _ = place(.solitaire, .rightThird)
        case "tools":
            let t = place(.terminal, .left)
            let term = terminalModel(for: t)
            for cmd in ["neofetch", "ls", "cal"] {
                term.session.input = cmd
                _ = term.session.submit(now: .now, seed: 7)
            }
            _ = place(.monitor, .topRight)
            strokes = Self.demoStrokes
            _ = place(.whiteboard, .bottomRight)
        case "slides":
            _ = place(.slides, .maximize)
        case "files":
            _ = place(.files, .left)
            _ = place(.photos, .right)
        case "settings":
            _ = place(.settings)
        case "docs":
            _ = place(.textEdit, .left, document: "file:Ideas.md")
            _ = place(.sheet, .right, document: "file:Presupuesto.csv")
        case "media":
            _ = place(.maps, .left)
            _ = place(.radio, .right)
            RadioPlayer.shared.play(RadioStation.samples[3])
        case "people":
            _ = place(.contacts, .left)
            _ = place(.recorder, .right)
        case "nightshift":
            settings.nightShift = true
            settings.accent = .pink
            settings.pointerColor = .purple
            _ = place(.notes, .left)
            _ = place(.weather, .topRight)
        case "launcher":
            _ = place(.notes, .left)
            overlay = .launcher
        case "mission":
            _ = place(.notes, .left)
            _ = place(.weather, .topRight)
            _ = place(.calculator, .bottomRight)
            _ = place(.clock)
            overlay = .missionControl
        case "control":
            _ = place(.music)
            overlay = .controlCenter
        case "notifications":
            notify(.calendar, "Reunión en 10 minutos", "Diseño semanal · Sala Azul")
            notify(.reminders, "Comprar pan", "Hoy a las 19:00")
            notify(.photos, "Captura guardada", "La tienes en Fotos.")
            banner = nil
            overlay = .notificationCenter
        case "spotlight":
            _ = place(.notes, .left)
            overlay = .spotlight
            focus = .spotlight
            searchText = "cal"
        case "menu":
            _ = place(.notes, .maximize)
            openMenu = 1
        case "lock":
            locked = true
        default:
            break
        }
    }

    private static var demoStrokes: [Stroke] {
        var out: [Stroke] = []
        // A sun, a house and a wave: simple shapes drawn with points.
        out.append(Stroke(points: (0...40).map { i in
            let a = Double(i) / 40 * 2 * .pi
            return DPoint(x: 0.22 + 0.09 * cos(a), y: 0.3 + 0.15 * sin(a))
        }, color: 1, width: 6))
        out.append(Stroke(points: [DPoint(x: 0.5, y: 0.8), DPoint(x: 0.5, y: 0.5), DPoint(x: 0.62, y: 0.32),
                                   DPoint(x: 0.74, y: 0.5), DPoint(x: 0.74, y: 0.8), DPoint(x: 0.5, y: 0.8)], color: 6, width: 5))
        out.append(Stroke(points: (0...40).map { i in
            let x = Double(i) / 40
            return DPoint(x: 0.05 + x * 0.9, y: 0.9 + 0.03 * sin(x * 14))
        }, color: 7, width: 4))
        return out
    }
}
