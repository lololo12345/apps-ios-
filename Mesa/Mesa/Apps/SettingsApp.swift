import SwiftUI

enum SettingsPane: String, CaseIterable, Identifiable {
    case wallpaper, dock, desktop, trackpad, display, about

    var id: String { rawValue }

    var title: String {
        switch self {
        case .wallpaper: "Fondo y aspecto"
        case .dock: "Dock"
        case .desktop: "Escritorio y widgets"
        case .trackpad: "Trackpad y puntero"
        case .display: "Pantalla y bloqueo"
        case .about: "General"
        }
    }

    var symbol: String {
        switch self {
        case .wallpaper: "photo.on.rectangle"
        case .dock: "dock.rectangle"
        case .desktop: "square.grid.2x2"
        case .trackpad: "rectangle.and.hand.point.up.left"
        case .display: "display"
        case .about: "gearshape"
        }
    }

    var tint: UInt32 {
        switch self {
        case .wallpaper: 0x0EA5E9
        case .dock: 0x8B5CF6
        case .desktop: 0xF59E0B
        case .trackpad: 0x22C55E
        case .display: 0xEF4444
        case .about: 0x64748B
        }
    }
}

@Observable
@MainActor
final class SettingsWindowModel {
    var pane = SettingsPane.wallpaper
    var confirmReset = false
}

struct SettingsWindow: View {
    let window: DesktopWindow

    var body: some View {
        let desk = Desk.shared
        let m = desk.model(window.id) { SettingsWindowModel() }
        HStack(spacing: 0) {
            DeskSidebar(width: 220) {
                // A user card on top, like System Settings.
                HStack(spacing: 10) {
                    Image(systemName: "person.crop.circle.fill")
                        .font(.system(size: 34))
                        .foregroundStyle(.white, Color(hex32: 0x8E8E93))
                    VStack(alignment: .leading, spacing: 1) {
                        Text("Mesa").font(.system(size: 13, weight: .semibold))
                        Text("Este iPhone").font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 8)
                ForEach(SettingsPane.allCases) { pane in
                    DeskRow(id: "settings.pane.\(pane.rawValue)", selected: m.pane == pane, tint: Color(hex32: pane.tint), action: {
                        withAnimation(.snappy) { m.pane = pane }
                        desk.wm.rename(window.id, to: pane.title)
                    }) {
                        HStack(spacing: 8) {
                            Image(systemName: pane.symbol)
                                .font(.system(size: 11, weight: .semibold))
                                .foregroundStyle(.white)
                                .frame(width: 20, height: 20)
                                .background(RoundedRectangle(cornerRadius: 5, style: .continuous).fill(Color(hex32: pane.tint).gradient))
                            Text(pane.title).font(.system(size: 13)).lineLimit(1)
                            Spacer(minLength: 0)
                        }
                    }
                }
            }

            DeskScroll(id: "settings.scroll.\(m.pane.rawValue)") {
                VStack(alignment: .leading, spacing: 14) {
                    switch m.pane {
                    case .wallpaper: wallpaperPane
                    case .dock: dockPane
                    case .desktop: desktopPane
                    case .trackpad: trackpadPane
                    case .display: displayPane
                    case .about: aboutPane(m)
                    }
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .id(m.pane)
                .transition(.opacity)
            }
            .belowToolbar()
        }
        .onAppear { if window.title != m.pane.title { desk.wm.rename(window.id, to: m.pane.title) } }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("settings")
    }

    private var desk: Desk { Desk.shared }

    private func group(_ title: String? = nil, @ViewBuilder _ content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title { Text(title.uppercased()).font(.system(size: 10, weight: .bold)).foregroundStyle(.secondary) }
            content()
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.primary.opacity(0.05)))
    }

    private func sliderRow(_ id: String, _ title: String, value: Double, range: ClosedRange<Double>, text: String, set: @escaping (Double) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(title).font(.system(size: 13))
                Spacer()
                Text(text).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary).monospacedDigit()
            }
            DeskSlider(id: id, value: (value - range.lowerBound) / (range.upperBound - range.lowerBound)) { f in
                set(range.lowerBound + f * (range.upperBound - range.lowerBound))
            }
        }
    }

    // MARK: Panes

    private var wallpaperPane: some View {
        VStack(alignment: .leading, spacing: 14) {
            group("Tema") {
                DeskSegmented(id: "settings.theme", options: DeskSettings.Theme.allCases.map { ($0, $0.title) }, selection: desk.settings.theme) { t in
                    withAnimation(.smooth) { desk.settings.theme = t }
                }
            }
            group("Fondo de pantalla") {
                Text("«Dinámico» cambia de color con la hora del día.").font(.system(size: 12)).foregroundStyle(.secondary)
                WallpaperGrid(columns: 3)
            }
            group {
                DeskToggle(id: "settings.shadows", title: "Sombras de las ventanas", symbol: "square.on.square", isOn: desk.settings.windowShadows) { desk.settings.windowShadows = $0 }
                DeskToggle(id: "settings.motion", title: "Reducir movimiento", symbol: "figure.walk.motion", isOn: desk.settings.reduceMotion) { desk.settings.reduceMotion = $0 }
            }
        }
    }

    private var dockPane: some View {
        VStack(alignment: .leading, spacing: 14) {
            group("Posición") {
                DeskSegmented(id: "settings.dockEdge", options: DeskSettings.DockEdge.allCases.map { ($0, $0.title) }, selection: desk.settings.dockEdge) { e in
                    withAnimation(.spring(duration: 0.45)) { desk.settings.dockEdge = e }
                }
            }
            group("Tamaño") {
                sliderRow("settings.dockSize", "Tamaño de los iconos", value: desk.settings.dockIconSize, range: 36...80, text: "\(Int(desk.settings.dockIconSize)) pt") {
                    desk.settings.dockIconSize = $0.rounded()
                }
                DeskToggle(id: "settings.magnify", title: "Ampliar al pasar el puntero", symbol: "plus.magnifyingglass", isOn: desk.settings.dockMagnify) { desk.settings.dockMagnify = $0 }
                DeskToggle(id: "settings.autohide", title: "Ocultar el Dock automáticamente", symbol: "eye.slash", isOn: desk.settings.dockAutoHide) { v in
                    withAnimation(.smooth) { desk.settings.dockAutoHide = v }
                }
            }
            group("Apps en el Dock") {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: 5), spacing: 12) {
                    ForEach(AppID.allCases.filter { $0 != .trash }, id: \.self) { app in
                        let pinned = desk.settings.pinnedApps.contains(app)
                        VStack(spacing: 4) {
                            AppIconView(app: app, size: 40)
                                .opacity(pinned ? 1 : 0.4)
                                .overlay(alignment: .topTrailing) {
                                    Image(systemName: pinned ? "checkmark.circle.fill" : "plus.circle.fill")
                                        .foregroundStyle(pinned ? .green : .secondary)
                                        .background(Circle().fill(.background))
                                        .offset(x: 5, y: -5)
                                }
                            Text(app.name).font(.system(size: 10)).lineLimit(1)
                        }
                        .contentShape(Rectangle())
                        .hit("settings.pin.\(app.rawValue)", click: { _ in withAnimation(.snappy) { desk.settings.togglePin(app) } }, hover: true)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("settings.pin.\(app.rawValue)")
                    }
                }
            }
        }
    }

    private var desktopPane: some View {
        VStack(alignment: .leading, spacing: 14) {
            group {
                DeskToggle(id: "settings.icons", title: "Mostrar iconos en el escritorio", symbol: "folder", isOn: desk.settings.showDesktopIcons) { v in
                    withAnimation(.smooth) { desk.settings.showDesktopIcons = v }
                }
                DeskToggle(id: "settings.widgets", title: "Mostrar widgets", symbol: "square.grid.2x2", isOn: desk.settings.showWidgets) { v in
                    withAnimation(.smooth) { desk.settings.showWidgets = v }
                }
                DeskToggle(id: "settings.focus", title: "Modo concentración (sin avisos)", symbol: "moon.fill", isOn: desk.settings.focusMode) { desk.settings.focusMode = $0 }
            }
            group("Widgets") {
                ForEach(DesktopWidget.allCases) { w in
                    DeskToggle(id: "settings.widget.\(w.rawValue)", title: w.title, symbol: w.symbol, isOn: desk.settings.widgets.contains(w)) { _ in
                        withAnimation(.snappy) { desk.settings.toggleWidget(w) }
                    }
                }
            }
            group("Ciudad del tiempo") {
                FlowChips(items: WeatherCity.catalog.map(\.name), selected: desk.settings.weatherCity, idPrefix: "settings.city") { name in
                    desk.settings.weatherCity = name
                    Task { await desk.services.loadWeather(city: name) }
                }
            }
            group {
                DeskButton(id: "settings.arrange", symbol: "square.grid.3x3", title: "Ordenar iconos") { desk.arrangeIcons() }
            }
        }
    }

    private var trackpadPane: some View {
        VStack(alignment: .leading, spacing: 14) {
            group("Velocidad") {
                sliderRow("settings.speed", "Velocidad del puntero", value: desk.settings.trackpadSpeed, range: 0.4...3, text: String(format: "%.1f×", desk.settings.trackpadSpeed)) {
                    desk.settings.trackpadSpeed = $0
                }
                sliderRow("settings.accel", "Aceleración", value: desk.settings.trackpadAcceleration, range: 0...1.5, text: String(format: "%.1f", desk.settings.trackpadAcceleration)) {
                    desk.settings.trackpadAcceleration = $0
                }
                sliderRow("settings.pointer", "Tamaño del puntero", value: desk.settings.pointerSize, range: 0.7...2.2, text: String(format: "%.1f×", desk.settings.pointerSize)) {
                    desk.settings.pointerSize = $0
                }
            }
            group("Gestos") {
                DeskToggle(id: "settings.tap", title: "Tocar para hacer clic", symbol: "hand.tap", isOn: desk.settings.tapToClick) { desk.settings.tapToClick = $0 }
                DeskToggle(id: "settings.natural", title: "Desplazamiento natural", symbol: "arrow.up.arrow.down", isOn: desk.settings.naturalScroll) { desk.settings.naturalScroll = $0 }
                DeskToggle(id: "settings.haptics", title: "Vibración al hacer clic", symbol: "iphone.radiowaves.left.and.right", isOn: desk.settings.clickHaptics) { desk.settings.clickHaptics = $0 }
            }
            group("Chuleta de gestos") {
                VStack(alignment: .leading, spacing: 6) {
                    gestureRow("hand.point.up", "1 dedo", "Mover el puntero · toque = clic · doble toque = doble clic")
                    gestureRow("hand.point.up.braille", "Mantener y mover", "Arrastrar ventanas, iconos y selecciones")
                    gestureRow("hand.raised", "2 dedos", "Desplazar · toque = clic derecho")
                    gestureRow("hand.wave", "3 dedos ↑", "Mission Control")
                    gestureRow("arrow.left.and.right", "3 dedos ← →", "Cambiar de escritorio")
                    gestureRow("hand.draw", "3 dedos ↓", "Mostrar el escritorio")
                }
            }
        }
    }

    private func gestureRow(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol).frame(width: 22).foregroundStyle(Color(hex32: 0x22C55E))
            Text(title).font(.system(size: 13, weight: .semibold)).frame(width: 130, alignment: .leading)
            Text(detail).font(.system(size: 12)).foregroundStyle(.secondary)
        }
    }

    private var displayPane: some View {
        VStack(alignment: .leading, spacing: 14) {
            group("Pantalla") {
                HStack {
                    Image(systemName: desk.externalConnected ? "display" : "iphone")
                    Text(desk.externalConnected ? "Conectada: \(desk.externalName)" : "Vista previa en el iPhone")
                    Spacer()
                    Text("\(Int(desk.size.width)) × \(Int(desk.size.height))").foregroundStyle(.secondary).monospacedDigit()
                }
                .font(.system(size: 13))
                sliderRow("settings.dimming", "Atenuar", value: desk.settings.dimming, range: 0...0.7, text: "\(Int(desk.settings.dimming * 100)) %") {
                    desk.settings.dimming = $0
                }
                DeskToggle(id: "settings.seconds", title: "Mostrar segundos en el reloj", symbol: "clock", isOn: desk.settings.showSeconds) { desk.settings.showSeconds = $0 }
            }
            group("Salvapantallas") {
                DeskSegmented(id: "settings.saver", options: [(0, "Nunca"), (2, "2 min"), (5, "5 min"), (10, "10 min"), (30, "30 min")], selection: desk.settings.screenSaverMinutes) {
                    desk.settings.screenSaverMinutes = $0
                }
                DeskButton(id: "settings.lockNow", symbol: "lock.fill", title: "Bloquear ahora") { desk.perform(.lock) }
            }
        }
    }

    private func aboutPane(_ m: SettingsWindowModel) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            group {
                HStack(spacing: 14) {
                    AppIconView(app: .settings, size: 54)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Mesa").font(.system(size: 20, weight: .bold))
                        Text("Tu iPhone, en modo escritorio").foregroundStyle(.secondary)
                    }
                }
            }
            group("Sesión") {
                DeskToggle(id: "settings.restore", title: "Reabrir las ventanas al volver", symbol: "arrow.clockwise.circle", isOn: desk.settings.restoreSession) { desk.settings.restoreSession = $0 }
                DeskButton(id: "settings.shortcuts", symbol: "command", title: "Ver atajos de teclado") { desk.perform(.showShortcuts) }
            }
            group("Restablecer") {
                if m.confirmReset {
                    Text("Se borrarán notas, recordatorios, iconos, ajustes y ventanas. No se puede deshacer.")
                        .font(.system(size: 12)).foregroundStyle(.red)
                    HStack {
                        DeskButton(id: "settings.reset.cancel", title: "Cancelar") { withAnimation(.snappy) { m.confirmReset = false } }
                        DeskButton(id: "settings.reset.confirm", symbol: "trash", title: "Borrar todo", tint: .red, prominent: true) {
                            m.confirmReset = false
                            desk.resetEverything()
                        }
                    }
                } else {
                    DeskButton(id: "settings.reset", symbol: "arrow.counterclockwise", title: "Restablecer Mesa…", tint: .red) {
                        withAnimation(.snappy) { m.confirmReset = true }
                    }
                }
            }
        }
    }
}

/// Wrapping row of selectable chips.
struct FlowChips: View {
    let items: [String]
    let selected: String
    let idPrefix: String
    let onSelect: (String) -> Void

    var body: some View {
        FlowLayout(spacing: 6) {
            ForEach(items, id: \.self) { item in
                let on = item == selected
                Text(item)
                    .font(.system(size: 12, weight: on ? .semibold : .regular))
                    .padding(.horizontal, 10).padding(.vertical, 5)
                    .background(Capsule().fill(on ? Color.accentColor.opacity(0.25) : Color.primary.opacity(0.07)))
                    .overlay(Capsule().strokeBorder(on ? Color.accentColor : .clear, lineWidth: 1))
                    .hit("\(idPrefix).\(item)", click: { _ in onSelect(item) }, hover: true)
            }
        }
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 600
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x + s.width > width, x > 0 { x = 0; y += rowH + spacing; rowH = 0 }
            x += s.width + spacing
            rowH = max(rowH, s.height)
        }
        return CGSize(width: width, height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x + s.width > bounds.maxX, x > bounds.minX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing
            rowH = max(rowH, s.height)
        }
    }
}
