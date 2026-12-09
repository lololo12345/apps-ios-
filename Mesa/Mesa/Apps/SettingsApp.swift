import SwiftUI

enum SettingsPane: String, CaseIterable, Identifiable {
    case about, appearance, glass, wallpaper, icons, menuBar, dock, windows, hotCorners, desktop, trackpad, display, notifications

    var id: String { rawValue }

    var title: String {
        switch self {
        case .about: "General"
        case .appearance: "Apariencia"
        case .glass: "Cristal"
        case .wallpaper: "Fondo de pantalla"
        case .icons: "Iconos"
        case .menuBar: "Barra de menús"
        case .dock: "Dock"
        case .windows: "Ventanas"
        case .hotCorners: "Esquinas activas"
        case .desktop: "Escritorio y widgets"
        case .trackpad: "Trackpad y puntero"
        case .display: "Pantalla y bloqueo"
        case .notifications: "Notificaciones y sonido"
        }
    }

    var symbol: String {
        switch self {
        case .about: "gearshape"
        case .appearance: "circle.lefthalf.filled"
        case .glass: "drop.halffull"
        case .wallpaper: "photo.on.rectangle"
        case .icons: "app.badge"
        case .menuBar: "menubar.rectangle"
        case .dock: "dock.rectangle"
        case .windows: "macwindow.on.rectangle"
        case .hotCorners: "square.dashed.inset.filled"
        case .desktop: "square.grid.2x2"
        case .trackpad: "rectangle.and.hand.point.up.left"
        case .display: "display"
        case .notifications: "bell.badge"
        }
    }

    var tint: UInt32 {
        switch self {
        case .about: 0x8E8E93
        case .appearance: 0x1C1C1E
        case .glass: 0x06B6D4
        case .wallpaper: 0x0EA5E9
        case .icons: 0xEC4899
        case .menuBar: 0x0A84FF
        case .dock: 0x8B5CF6
        case .windows: 0x5E5CE6
        case .hotCorners: 0x14B8A6
        case .desktop: 0xF59E0B
        case .trackpad: 0x22C55E
        case .display: 0xEF4444
        case .notifications: 0xFF3B30
        }
    }
}

@Observable
@MainActor
final class SettingsWindowModel {
    var pane = SettingsPane.about
    var confirmCloseAll = false
    var confirmReset = false
    /// The icon being changed in Ajustes → Iconos.
    var iconSlot = AppID.settings.rawValue
    var confirmIconReset = false
}

struct SettingsWindow: View {
    let window: DesktopWindow
    @Namespace private var iconNamespace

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
                        Text(desk.settings.computerName).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                        Text("Este iPhone").font(.system(size: 11)).foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 8)
                DeskScroll(id: "settings.panes") {
                VStack(spacing: 1) {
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
                }
            }

            DeskScroll(id: "settings.scroll.\(m.pane.rawValue)") {
                VStack(alignment: .leading, spacing: 14) {
                    switch m.pane {
                    case .appearance: appearancePane
                    case .glass: glassPane
                    case .wallpaper: wallpaperPane
                    case .icons: iconsPane(m)
                    case .menuBar: menuBarPane
                    case .windows: windowsPane
                    case .hotCorners: hotCornersPane
                    case .notifications: notificationsPane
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

    private func accessoryRow(_ symbol: String, _ kind: String, _ name: String?, extra: Int) -> some View {
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(name == nil ? Color.secondary : Color.white)
                .frame(width: 30, height: 30)
                .background(Circle().fill(name == nil ? AnyShapeStyle(Color.primary.opacity(0.1)) : AnyShapeStyle(Color.green.gradient)))
            VStack(alignment: .leading, spacing: 1) {
                Text(kind).font(.system(size: 13, weight: .semibold))
                Text(name.map { extra > 0 ? "\($0) y \(extra) más" : $0 } ?? "Sin conectar").font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Spacer()
        }
        .contentTransition(.opacity)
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

    // MARK: Icons

    /// Ajustes → Iconos on the desktop: pick an app (Ajustes included), then a picture from Archivos or
    /// from the iPhone; pictures named after the apps can be imported all at once.
    private func iconsPane(_ m: SettingsWindowModel) -> some View {
        let icons = CustomIcons.shared
        let slot = m.iconSlot
        let title = IconSlots.title(slot)
        return VStack(alignment: .leading, spacing: 14) {
            group {
                HStack(spacing: 14) {
                    SettingsSlotIcon(slot: slot, size: 76)
                        .id("\(slot).\(icons.version)")
                        .transition(.scale(scale: 0.6).combined(with: .opacity))
                    VStack(alignment: .leading, spacing: 4) {
                        Text(title).font(.system(size: 17, weight: .semibold))
                        Text(icons.isCustom(slot) ? "Con una imagen tuya" : "Icono original")
                            .font(.system(size: 12)).foregroundStyle(.secondary)
                            .contentTransition(.opacity)
                        HStack(spacing: 8) {
                            DeskButton(id: "settings.icon.phone", symbol: "iphone", title: "Elegir en el iPhone", prominent: true) {
                                desk.services.requestPicker(.icon(slot))
                                desk.notify(.settings, "Iconos", "Elige en el iPhone la imagen para \(title).")
                            }
                            if icons.isCustom(slot) {
                                DeskButton(id: "settings.icon.restore", symbol: "arrow.uturn.backward", title: "Original") {
                                    withAnimation(.smooth) { icons.remove(slot) }
                                }
                                .transition(.scale.combined(with: .opacity))
                            }
                        }
                        .padding(.top, 4)
                    }
                    Spacer(minLength: 0)
                }
                .animation(.spring(duration: 0.4, bounce: 0.3), value: slot)
                .animation(.smooth, value: icons.version)
            }

            let pictures = desk.services.imageFiles
            group("Imágenes de Archivos") {
                if pictures.isEmpty {
                    Text("No hay imágenes en Archivos. Añádelas desde la app Archivos o usa «Elegir en el iPhone».")
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                } else {
                    Text("Haz clic en una imagen para ponerla como icono de \(title).")
                        .font(.system(size: 12)).foregroundStyle(.secondary)
                    FlowLayout(spacing: 8) {
                        ForEach(Array(pictures.prefix(24).enumerated()), id: \.offset) { index, url in
                            FileThumb(url: url)
                                .hit("settings.icon.file.\(index)", click: { _ in
                                    let ok = icons.set(slot, from: url)
                                    if ok { desk.playSound(.corner) } else {
                                        desk.notify(.settings, "Iconos", "No se ha podido leer \(url.lastPathComponent).")
                                    }
                                }, hover: true)
                                .accessibilityIdentifier("settings.icon.file.\(index)")
                        }
                    }
                }
            }

            group("Apps") {
                FlowLayout(spacing: 10) {
                    ForEach(IconSlots.all) { s in
                        let on = s.id == slot
                        VStack(spacing: 4) {
                            SettingsSlotIcon(slot: s.id, size: 44)
                                .overlay(alignment: .topTrailing) {
                                    if icons.isCustom(s.id) {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.system(size: 13))
                                            .foregroundStyle(.white, .green)
                                            .offset(x: 4, y: -4)
                                    }
                                }
                            Text(s.title).font(.system(size: 10, weight: on ? .semibold : .regular)).lineLimit(1)
                        }
                        .frame(width: 72)
                        .padding(.vertical, 6)
                        .background {
                            if on {
                                RoundedRectangle(cornerRadius: 10, style: .continuous)
                                    .fill(Color.accentColor.opacity(0.18))
                                    .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).strokeBorder(Color.accentColor.opacity(0.6), lineWidth: 1))
                                    .matchedGeometryEffect(id: "iconSlot", in: iconNamespace)
                            }
                        }
                        .contentShape(Rectangle())
                        .hit("settings.icon.\(s.id)", click: { _ in
                            withAnimation(.snappy) { m.iconSlot = s.id }
                        }, hover: true)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("settings.icon.\(s.id)")
                        .accessibilityAddTraits(.isButton)
                    }
                }
            }

            group("Varias a la vez") {
                Text("Elige en el iPhone varias imágenes: cada una va a la app de su nombre (ajustes.png, safari.png, notas.png…).")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    DeskButton(id: "settings.icon.many", symbol: "square.and.arrow.down.on.square", title: "Elegir varias en el iPhone") {
                        desk.services.requestPicker(.icons)
                        desk.notify(.settings, "Iconos", "Elige las imágenes en el iPhone.")
                    }
                    if icons.customCount > 0 {
                        DeskButton(id: "settings.icon.resetAll", symbol: "arrow.counterclockwise", title: "Quitar todos mis iconos", tint: .red) {
                            m.confirmIconReset = true
                        }
                    }
                }
                if m.confirmIconReset {
                    HStack(spacing: 8) {
                        Text("¿Volver a los iconos originales?").font(.system(size: 12, weight: .semibold))
                        Spacer(minLength: 0)
                        DeskButton(id: "settings.icon.resetCancel", title: "Cancelar") { m.confirmIconReset = false }
                        DeskButton(id: "settings.icon.resetConfirm", title: "Quitar", tint: .red, prominent: true) {
                            withAnimation(.smooth) {
                                icons.removeAll()
                                m.confirmIconReset = false
                            }
                        }
                    }
                    .transition(.move(edge: .top).combined(with: .opacity))
                }
                Text("Las imágenes se guardan solo en este iPhone.").font(.system(size: 11)).foregroundStyle(.tertiary)
            }
        }
    }

    // MARK: Panes

    private var wallpaperPane: some View {
        VStack(alignment: .leading, spacing: 14) {
            group("Fondo de pantalla") {
                Text("«Dinámico» cambia de color con la hora del día.").font(.system(size: 12)).foregroundStyle(.secondary)
                WallpaperGrid(columns: 3)
            }
            group("Una foto tuya") {
                Text("Abre una foto en Vista previa y elige «Usar como fondo».").font(.system(size: 12)).foregroundStyle(.secondary)
                if desk.settings.wallpaperFile != nil {
                    DeskButton(id: "settings.wallpaper.clear", symbol: "xmark.circle", title: "Quitar la foto del fondo") {
                        withAnimation(.smooth) { desk.settings.wallpaperFile = nil }
                    }
                }
            }
            group("Cambiar el fondo") {
                DeskSegmented(id: "settings.rotation", options: WallpaperRotation.allCases.map { ($0, $0.title) }, selection: desk.settings.wallpaperRotation) {
                    desk.settings.wallpaperRotation = $0
                }
                Text("Pasa al siguiente fondo de la lista (no cambia una foto tuya).").font(.system(size: 12)).foregroundStyle(.secondary)
            }
        }
    }

    private var glassPane: some View {
        VStack(alignment: .leading, spacing: 14) {
            group("Transparencia") {
                // Every level drawn for real over coloured light, so the choice is seen, not described.
                FlowLayout(spacing: 8) {
                    ForEach(GlassLevel.allCases) { level in
                        GlassLevelTile(level: level, blur: desk.settings.glassBlur, on: desk.settings.glassLevel == level)
                            .hit("settings.glass.\(level.rawValue)", click: { _ in
                                withAnimation(.smooth) { desk.settings.glassLevel = level }
                            }, hover: true)
                            .accessibilityIdentifier("settings.glass.\(level.rawValue)")
                    }
                }
                Text(desk.settings.glassLevel.detail).font(.system(size: 12)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                DeskToggle(id: "settings.glassBlur", title: "Desenfoque del fondo", symbol: "drop.halffull", isOn: desk.settings.glassBlur) { v in
                    withAnimation(.smooth) { desk.settings.glassBlur = v }
                }
                DeskToggle(id: "settings.windowGlass", title: "Cristal en las ventanas", symbol: "macwindow", isOn: desk.settings.windowGlass) { v in
                    withAnimation(.smooth) { desk.settings.windowGlass = v }
                }
                Text("Las barras laterales (Notas, Archivos, Ajustes, Contactos) dejan ver el escritorio a través del cristal, como en macOS. Gasta algo más de batería al mover ventanas.")
                    .font(.system(size: 11)).foregroundStyle(.tertiary)
                    .fixedSize(horizontal: false, vertical: true)
                if !desk.settings.glassLevel.hasGlass {
                    Text(desk.settings.glassLevel == .invisible ? "Con «Invisible» no hay nada que desenfocar." : "Con «Opaco» no hay nada que desenfocar.")
                        .font(.system(size: 11)).foregroundStyle(.tertiary)
                }
            }
            group("Ahorro de energía") {
                DeskSegmented(id: "settings.power", options: PowerSaving.allCases.map { ($0, $0.title) }, selection: desk.settings.powerSaving) { v in
                    withAnimation(.smooth) { desk.settings.powerSaving = v }
                }
                Text("Quita el desenfoque en vivo, cambia los movimientos por fundidos rápidos y apaga la lupa del Dock. «Automático» lo hace cuando el iPhone está en modo Ahorro de batería o se calienta.")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                Label(desk.savesPower ? "Ahora: ahorrando energía" : "Ahora: todos los efectos", systemImage: desk.savesPower ? "leaf.fill" : "sparkles")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(desk.savesPower ? Color.green : Color.secondary)
                    .contentTransition(.opacity)
            }
        }
    }

    private var appearancePane: some View {
        VStack(alignment: .leading, spacing: 14) {
            group("Aspecto") {
                DeskSegmented(id: "settings.theme", options: DeskSettings.Theme.allCases.map { ($0, $0.title) }, selection: desk.settings.theme) { t in
                    withAnimation(.smooth) { desk.settings.theme = t }
                }
            }
            group("Color de acento") {
                HStack(spacing: 12) {
                    ForEach(AccentChoice.allCases) { c in
                        swatch("settings.accent.\(c.rawValue)", color: Color(hex32: c.hex), on: desk.settings.accent == c, label: c.title) {
                            withAnimation(.smooth) { desk.settings.accent = c }
                        }
                    }
                }
                Text(desk.settings.accent.title).font(.system(size: 12)).foregroundStyle(.secondary)
            }
            group("Ventanas") {
                sliderRow("settings.radius", "Esquinas de las ventanas", value: desk.settings.windowCornerRadius, range: 6...30,
                          text: "\(Int(desk.settings.windowCornerRadius)) pt") { desk.settings.windowCornerRadius = $0.rounded() }
                DeskToggle(id: "settings.shadows", title: "Sombras de las ventanas", symbol: "square.on.square", isOn: desk.settings.windowShadows) { desk.settings.windowShadows = $0 }
            }
            group("Accesibilidad") {
                DeskToggle(id: "settings.transparency", title: "Reducir transparencia", symbol: "circle.dotted.and.circle", isOn: desk.settings.glassLevel == .solid) { v in
                    withAnimation(.smooth) { desk.settings.glassLevel = v ? .solid : .standard }
                }
                DeskToggle(id: "settings.contrast", title: "Aumentar contraste", symbol: "circle.righthalf.filled", isOn: desk.settings.increaseContrast) { v in
                    withAnimation(.smooth) { desk.settings.increaseContrast = v }
                }
                DeskToggle(id: "settings.motion", title: "Reducir movimiento", symbol: "figure.walk.motion", isOn: desk.settings.reduceMotion) { desk.settings.reduceMotion = $0 }
            }
        }
    }

    private var menuBarPane: some View {
        VStack(alignment: .leading, spacing: 14) {
            group("Reloj") {
                TimelineView(ClockSchedule(seconds: desk.settings.showSeconds)) { ctx in
                    Text(DeskDate.menuBar(ctx.date, settings: desk.settings))
                        .font(.system(size: 22, weight: .semibold)).monospacedDigit()
                        .contentTransition(.numericText())
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                }
                DeskToggle(id: "settings.clock24", title: "Formato de 24 horas", symbol: "clock", isOn: desk.settings.clock24h) { v in withAnimation(.snappy) { desk.settings.clock24h = v } }
                DeskToggle(id: "settings.seconds", title: "Mostrar los segundos", symbol: "stopwatch", isOn: desk.settings.showSeconds) { v in withAnimation(.snappy) { desk.settings.showSeconds = v } }
                DeskToggle(id: "settings.weekday", title: "Mostrar el día de la semana", symbol: "calendar", isOn: desk.settings.showWeekday) { v in withAnimation(.snappy) { desk.settings.showWeekday = v } }
                DeskToggle(id: "settings.date", title: "Mostrar la fecha", symbol: "calendar.badge.clock", isOn: desk.settings.showDate) { v in withAnimation(.snappy) { desk.settings.showDate = v } }
            }
            group("Barra") {
                DeskToggle(id: "settings.battery", title: "Porcentaje de batería", symbol: "battery.75percent", isOn: desk.settings.showBatteryPercent) { v in withAnimation(.snappy) { desk.settings.showBatteryPercent = v } }
                DeskToggle(id: "settings.menuHide", title: "Ocultar la barra de menús automáticamente", symbol: "menubar.arrow.up.rectangle", isOn: desk.settings.menuBarAutoHide) { v in
                    desk.settings.menuBarAutoHide = v
                    if !v { withAnimation(.smooth) { desk.menuBarHidden = false } }
                }
                Text("Aparece al llevar el puntero arriba del todo.").font(.system(size: 12)).foregroundStyle(.secondary)
            }
        }
    }

    private var windowsPane: some View {
        VStack(alignment: .leading, spacing: 14) {
            group("Al hacer doble clic en la barra de una ventana") {
                DeskSegmented(id: "settings.dblclick", options: TitleDoubleClick.allCases.map { ($0, $0.title) }, selection: desk.settings.titleDoubleClick) {
                    desk.settings.titleDoubleClick = $0
                }
            }
            group("Las ventanas nuevas se abren") {
                DeskSegmented(id: "settings.placement", options: WindowPlacement.allCases.map { ($0, $0.title) }, selection: desk.settings.windowPlacement) {
                    desk.settings.windowPlacement = $0
                }
            }
            group("Efecto al minimizar") {
                DeskSegmented(id: "settings.minimize", options: MinimizeEffect.allCases.map { ($0, $0.title) }, selection: desk.settings.minimizeEffect) {
                    desk.settings.minimizeEffect = $0
                }
            }
            group("Organizar") {
                DeskToggle(id: "settings.snap", title: "Encajar al arrastrar a los bordes", symbol: "rectangle.split.2x1", isOn: desk.settings.snapToEdges) { desk.settings.snapToEdges = $0 }
                Text("Lleva una ventana a un lado, a una esquina o arriba para que ocupe esa parte de la pantalla.")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
                HStack {
                    DeskButton(id: "settings.tile", symbol: "rectangle.split.2x2", title: "Organizar ventanas") { desk.perform(.tileAll) }
                    DeskButton(id: "settings.showDesktop", symbol: "menubar.dock.rectangle", title: "Mostrar el escritorio") { desk.perform(.showDesktop) }
                }
            }
        }
    }

    private var hotCornersPane: some View {
        VStack(alignment: .leading, spacing: 14) {
            group {
                Text("Lleva el puntero a una esquina de la pantalla y déjalo un instante para lanzar la acción.")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
                HotCornersPreview()
                    .frame(height: 150)
            }
            ForEach(HotCorner.allCases) { corner in
                group(corner.title) {
                    FlowLayout(spacing: 6) {
                        ForEach(HotCornerAction.allCases.filter { $0 != .screenSaver }) { action in
                            let on = desk.settings.action(for: corner) == action
                            Label(action.title, systemImage: action.symbol)
                                .font(.system(size: 12, weight: on ? .semibold : .regular))
                                .padding(.horizontal, 10).padding(.vertical, 5)
                                .background(Capsule().fill(on ? Color.accentColor.opacity(0.25) : Color.primary.opacity(0.07)))
                                .overlay(Capsule().strokeBorder(on ? Color.accentColor : .clear, lineWidth: 1))
                                .hit("settings.corner.\(corner.rawValue).\(action.rawValue)", click: { _ in
                                    withAnimation(.snappy) { desk.settings.setAction(action, for: corner) }
                                }, hover: true)
                                .accessibilityElement(children: .combine)
                                .accessibilityIdentifier("settings.corner.\(corner.rawValue).\(action.rawValue)")
                                .accessibilityAddTraits(.isButton)
                        }
                    }
                }
            }
        }
    }

    private var notificationsPane: some View {
        VStack(alignment: .leading, spacing: 14) {
            group("Avisos") {
                DeskToggle(id: "settings.banners", title: "Mostrar avisos en pantalla", symbol: "rectangle.topthird.inset.filled", isOn: desk.settings.showBanners) { desk.settings.showBanners = $0 }
                DeskToggle(id: "settings.previews", title: "Mostrar el texto de los avisos", symbol: "text.bubble", isOn: desk.settings.notificationPreviews) { desk.settings.notificationPreviews = $0 }
                sliderRow("settings.bannerTime", "Tiempo en pantalla", value: desk.settings.bannerSeconds, range: 2...12, text: "\(Int(desk.settings.bannerSeconds)) s") {
                    desk.settings.bannerSeconds = $0.rounded()
                }
                DeskToggle(id: "settings.focus2", title: "Modo concentración (sin avisos)", symbol: "moon.fill", isOn: desk.settings.focusMode) { desk.settings.focusMode = $0 }
                DeskButton(id: "settings.testBanner", symbol: "bell", title: "Probar un aviso") {
                    desk.notify(.settings, "Así se ve un aviso", "Puedes cambiar cuánto dura o quitar el texto.")
                }
            }
            group("Sonido") {
                DeskToggle(id: "settings.sounds", title: "Sonidos del escritorio", symbol: "speaker.wave.2", isOn: desk.settings.interfaceSounds) { desk.settings.interfaceSounds = $0 }
                Text("Avisos, capturas, papelera y esquinas activas. Siguen el interruptor de silencio del iPhone.")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
            }
            group("Historial") {
                HStack {
                    Text("\(desk.notifications.count) avisos guardados").font(.system(size: 13))
                    Spacer()
                    DeskButton(id: "settings.clearNotifications", symbol: "trash", title: "Borrar", enabled: !desk.notifications.isEmpty) {
                        withAnimation(.smooth) { desk.notifications.removeAll() }
                    }
                }
            }
        }
    }

    private func swatch(_ id: String, color: Color, on: Bool, label: String, action: @escaping () -> Void) -> some View {
        Circle()
            .fill(color.gradient)
            .frame(width: 24, height: 24)
            .overlay(Circle().strokeBorder(.white.opacity(on ? 1 : 0), lineWidth: 2.5).padding(-1))
            .overlay(Circle().strokeBorder(Color.primary.opacity(0.15), lineWidth: 0.5))
            .scaleEffect(on ? 1.12 : 1)
            .shadow(color: color.opacity(on ? 0.6 : 0), radius: 6)
            .animation(.spring(duration: 0.3, bounce: 0.4), value: on)
            .contentShape(Circle())
            .hit(id, click: { _ in action() }, hover: true)
            .accessibilityElement()
            .accessibilityLabel(label)
            .accessibilityIdentifier(id)
            .accessibilityAddTraits(.isButton)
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
                if desk.settings.dockMagnify {
                    sliderRow("settings.magnifyAmount", "Ampliación", value: desk.settings.dockMagnifyAmount, range: 0.2...1.2,
                              text: "\(Int((1 + desk.settings.dockMagnifyAmount) * 100)) %") { desk.settings.dockMagnifyAmount = $0 }
                }
                DeskToggle(id: "settings.autohide", title: "Ocultar el Dock automáticamente", symbol: "eye.slash", isOn: desk.settings.dockAutoHide) { v in
                    withAnimation(.smooth) { desk.settings.dockAutoHide = v }
                }
            }
            group("Comportamiento") {
                DeskToggle(id: "settings.recents", title: "Mostrar apps recientes", symbol: "clock.arrow.circlepath", isOn: desk.settings.dockShowRecents) { v in
                    withAnimation(.spring(duration: 0.35)) { desk.settings.dockShowRecents = v }
                }
                DeskToggle(id: "settings.bounce", title: "Animar al abrir apps", symbol: "arrow.up.and.down.circle", isOn: desk.settings.dockBounce) { desk.settings.dockBounce = $0 }
                DeskToggle(id: "settings.indicators", title: "Indicar las apps abiertas", symbol: "smallcircle.filled.circle", isOn: desk.settings.dockIndicators) { v in
                    withAnimation(.smooth) { desk.settings.dockIndicators = v }
                }
            }
            group("Apps en el Dock") {
                // Not lazy: every icon exists even below the fold (27 small views).
                FlowLayout(spacing: 10) {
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
                        .frame(width: 72)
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
                DeskToggle(id: "settings.extensions", title: "Mostrar extensiones de archivo", symbol: "doc.text", isOn: desk.settings.showFileExtensions) { v in
                    withAnimation(.snappy) { desk.settings.showFileExtensions = v }
                }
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
                sliderRow("settings.scrollSpeed", "Velocidad de desplazamiento", value: desk.settings.scrollSpeed, range: 0.25...3, text: String(format: "%.1f×", desk.settings.scrollSpeed)) {
                    desk.settings.scrollSpeed = $0
                }
                sliderRow("settings.dblSpeed", "Tiempo para el doble clic", value: desk.settings.doubleClickSpeed, range: 0.2...0.8, text: String(format: "%.2f s", desk.settings.doubleClickSpeed)) {
                    desk.settings.doubleClickSpeed = $0
                }
            }
            group("Puntero") {
                HStack(spacing: 16) {
                    MacArrow(fill: Color(hex32: desk.settings.pointerColor.fill), outline: Color(hex32: desk.settings.pointerColor.outline))
                        .frame(width: 17 * desk.settings.pointerSize, height: 25 * desk.settings.pointerSize)
                        .shadow(color: .black.opacity(0.35), radius: 2.5, y: 1.5)
                        .frame(width: 48, height: 60)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.06)))
                    VStack(alignment: .leading, spacing: 8) {
                        sliderRow("settings.pointer", "Tamaño del puntero", value: desk.settings.pointerSize, range: 0.7...2.2, text: String(format: "%.1f×", desk.settings.pointerSize)) {
                            desk.settings.pointerSize = $0
                        }
                        HStack(spacing: 10) {
                            ForEach(PointerColor.allCases) { c in
                                swatch("settings.pointerColor.\(c.rawValue)", color: Color(hex32: c.fill), on: desk.settings.pointerColor == c, label: c.title) {
                                    desk.settings.pointerColor = c
                                }
                            }
                        }
                    }
                }
                DeskToggle(id: "settings.shake", title: "Agitar el puntero para encontrarlo", symbol: "cursorarrow.motionlines", isOn: desk.settings.shakeToFind) { desk.settings.shakeToFind = $0 }
                DeskToggle(id: "settings.clicks", title: "Mostrar los clics (para presentar)", symbol: "cursorarrow.click.2", isOn: desk.settings.showClicks) { desk.settings.showClicks = $0 }
            }
            group("Gestos") {
                DeskToggle(id: "settings.tap", title: "Tocar para hacer clic", symbol: "hand.tap", isOn: desk.settings.tapToClick) { desk.settings.tapToClick = $0 }
                DeskToggle(id: "settings.natural", title: "Desplazamiento natural", symbol: "arrow.up.arrow.down", isOn: desk.settings.naturalScroll) { desk.settings.naturalScroll = $0 }
                DeskToggle(id: "settings.haptics", title: "Vibración al hacer clic", symbol: "iphone.radiowaves.left.and.right", isOn: desk.settings.clickHaptics) { desk.settings.clickHaptics = $0 }
            }
            group("Ratón, teclado y mandos") {
                let acc = Accessories.shared
                Text("Conéctalos al iPhone por Bluetooth o por cable (USB-C o adaptador). En iPhone, el ratón se empareja en Ajustes → Accesibilidad → Tocar → AssistiveTouch → Dispositivos.")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 6) {
                    accessoryRow("computermouse.fill", "Ratón", acc.mice.first, extra: acc.mice.count > 1 ? acc.mice.count - 1 : 0)
                    accessoryRow("keyboard.fill", "Teclado", acc.keyboard, extra: 0)
                    accessoryRow("gamecontroller.fill", "Mando", acc.controllers.first, extra: acc.controllers.count > 1 ? acc.controllers.count - 1 : 0)
                }
                DeskToggle(id: "settings.accessories", title: "Usar ratón, teclado y mandos conectados", symbol: "cable.connector", isOn: desk.settings.useAccessories) {
                    desk.settings.useAccessories = $0
                }
                sliderRow("settings.mouseSpeed", "Velocidad del ratón y del mando", value: desk.settings.mouseSpeed, range: 0.2...4, text: String(format: "%.1f×", desk.settings.mouseSpeed)) {
                    desk.settings.mouseSpeed = $0
                }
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

    private func infoRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title).font(.system(size: 13))
            Spacer()
            Text(value).font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(1)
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
            }
            group("Luz nocturna") {
                DeskToggle(id: "settings.night", title: "Colores más cálidos", symbol: "sun.horizon.fill", isOn: desk.settings.nightShift) { v in
                    withAnimation(.smooth(duration: 0.8)) { desk.settings.nightShift = v }
                }
                sliderRow("settings.warmth", "Calidez", value: desk.settings.nightShiftWarmth, range: 0...1, text: "\(Int(desk.settings.nightShiftWarmth * 100)) %") {
                    desk.settings.nightShiftWarmth = $0
                }
                DeskToggle(id: "settings.nightSchedule", title: "Solo por la noche", symbol: "moon.stars", isOn: desk.settings.nightShiftScheduled) { desk.settings.nightShiftScheduled = $0 }
                if desk.settings.nightShiftScheduled {
                    HStack(spacing: 8) {
                        Text("De").font(.system(size: 13))
                        DeskSegmented(id: "settings.nightFrom", options: [(20, "20:00"), (21, "21:00"), (22, "22:00"), (23, "23:00")], selection: desk.settings.nightShiftFrom) {
                            desk.settings.nightShiftFrom = $0
                        }
                        Text("a").font(.system(size: 13))
                        DeskSegmented(id: "settings.nightTo", options: [(6, "6:00"), (7, "7:00"), (8, "8:00")], selection: desk.settings.nightShiftTo) {
                            desk.settings.nightShiftTo = $0
                        }
                    }
                }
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
                        Text(desk.settings.computerName).font(.system(size: 20, weight: .bold)).lineLimit(1)
                        Text("Mesa · tu iPhone, en modo escritorio").foregroundStyle(.secondary)
                    }
                }
            }
            group("Nombre del ordenador") {
                DeskField(id: "settings.name", text: desk.settings.computerName, placeholder: "Mi Mesa", target: .computerName, symbol: "desktopcomputer")
                Text("Sale en la barra lateral de Ajustes, en Archivos y en la pantalla de bloqueo.").font(.system(size: 12)).foregroundStyle(.secondary)
            }
            group("Este iPhone") {
                infoRow("Pantalla", desk.externalConnected ? desk.externalName : "Vista previa en el iPhone")
                infoRow("Resolución del escritorio", "\(Int(desk.size.width)) × \(Int(desk.size.height))")
                infoRow("Sistema", "iOS \(ProcessInfo.processInfo.operatingSystemVersion.majorVersion).\(ProcessInfo.processInfo.operatingSystemVersion.minorVersion)")
                infoRow("Memoria", ByteCountFormatter.string(fromByteCount: Int64(ProcessInfo.processInfo.physicalMemory), countStyle: .memory))
                infoRow("Procesadores", "\(ProcessInfo.processInfo.activeProcessorCount) núcleos")
            }
            group("Almacenamiento") {
                StorageBar()
            }
            group("Sesión") {
                DeskToggle(id: "settings.restore", title: "Reabrir las ventanas al volver", symbol: "arrow.clockwise.circle", isOn: desk.settings.restoreSession) { desk.settings.restoreSession = $0 }
                DeskButton(id: "settings.shortcuts", symbol: "command", title: "Ver atajos de teclado") { desk.perform(.showShortcuts) }
            }
            group("Ordenar") {
                HStack {
                    DeskButton(id: "settings.closeAll", symbol: "xmark.rectangle", title: m.confirmCloseAll ? "¿Cerrar todas?" : "Cerrar todas las ventanas",
                               tint: m.confirmCloseAll ? .red : nil, prominent: m.confirmCloseAll) {
                        if m.confirmCloseAll {
                            m.confirmCloseAll = false
                            for w in desk.wm.windows where w.id != window.id { desk.close(w.id) }
                        } else {
                            withAnimation(.snappy) { m.confirmCloseAll = true }
                        }
                    }
                    DeskButton(id: "settings.arrangeIcons", symbol: "square.grid.3x3", title: "Ordenar iconos") { desk.arrangeIcons() }
                    DeskButton(id: "settings.defaults", symbol: "slider.horizontal.below.rectangle", title: "Ajustes de fábrica") {
                        var fresh = DeskSettings()
                        fresh.pinnedApps = desk.settings.pinnedApps
                        fresh.computerName = desk.settings.computerName
                        withAnimation(.smooth) { desk.settings = fresh }
                    }
                }
                Text("«Ajustes de fábrica» deja todas las opciones como venían, sin tocar tus notas, archivos ni el Dock.")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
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

/// A tiny screen with the action of each corner.
struct HotCornersPreview: View {
    var body: some View {
        let desk = Desk.shared
        ZStack {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex32: 0x1E3A8A), Color(hex32: 0x7C3AED), Color(hex32: 0xDB2777)], startPoint: .topLeading, endPoint: .bottomTrailing))
            RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.white.opacity(0.3), lineWidth: 1)
            ForEach(HotCorner.allCases) { corner in
                let action = desk.settings.action(for: corner)
                let alignment: Alignment = switch corner {
                case .topLeft: .topLeading
                case .topRight: .topTrailing
                case .bottomLeft: .bottomLeading
                case .bottomRight: .bottomTrailing
                }
                Label(action.title, systemImage: action.symbol)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(.white)
                    .padding(.horizontal, 8).padding(.vertical, 5)
                    .deskGlassCapsule()
                    .opacity(action == .none ? 0.45 : 1)
                    .padding(8)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: alignment)
                    .contentTransition(.opacity)
            }
        }
    }
}

/// How much space Mesa's files take, by kind.
struct StorageBar: View {
    var body: some View {
        let files = Desk.shared.services.files
        let groups = Self.groups(files)
        let total = max(1, groups.reduce(0) { $0 + $1.bytes })
        VStack(alignment: .leading, spacing: 8) {
            GeometryReader { geo in
                HStack(spacing: 1) {
                    ForEach(groups, id: \.name) { g in
                        Rectangle().fill(g.color.gradient).frame(width: max(2, geo.size.width * CGFloat(g.bytes) / CGFloat(total)))
                    }
                    if groups.isEmpty { Rectangle().fill(Color.primary.opacity(0.08)) }
                }
                .clipShape(Capsule())
            }
            .frame(height: 12)
            HStack(spacing: 14) {
                ForEach(groups, id: \.name) { g in
                    HStack(spacing: 5) {
                        Circle().fill(g.color).frame(width: 8, height: 8)
                        Text("\(g.name) · \(ByteCountFormatter.string(fromByteCount: g.bytes, countStyle: .file))").font(.system(size: 11))
                    }
                }
            }
            Text("\(files.count) archivos en total").font(.system(size: 12)).foregroundStyle(.secondary)
        }
    }

    private struct Slice { let name: String; let color: Color; var bytes: Int64 }

    private static func groups(_ files: [URL]) -> [Slice] {
        var list = [Slice(name: "Fotos", color: .orange, bytes: 0), Slice(name: "Vídeo y audio", color: .purple, bytes: 0),
                    Slice(name: "Documentos", color: .blue, bytes: 0), Slice(name: "Otros", color: .gray, bytes: 0)]
        for url in files {
            let size = Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
            switch url.pathExtension.lowercased() {
            case "jpg", "jpeg", "png", "heic", "gif", "webp": list[0].bytes += size
            case "mov", "mp4", "m4v", "m4a", "mp3", "wav", "aac": list[1].bytes += size
            case "txt", "md", "csv", "pdf", "rtf", "json": list[2].bytes += size
            default: list[3].bytes += size
            }
        }
        return list.filter { $0.bytes > 0 }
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

/// One glass level drawn for real (the same modifier the Dock and menus use) over coloured light.
private struct GlassLevelTile: View {
    let level: GlassLevel
    let blur: Bool
    let on: Bool

    var body: some View {
        VStack(spacing: 5) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(LinearGradient(colors: [Color(hex32: 0x7C3AED), Color(hex32: 0xEC4899), Color(hex32: 0xF59E0B)],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                Circle().fill(Color(hex32: 0x22D3EE)).frame(width: 26).offset(x: -16, y: 10)
                Text("Aa").font(.system(size: 15, weight: .bold))
                    .frame(width: 50, height: 32)
                    .liquidGlass(10)
                    .environment(\.deskLook, DeskLook(glass: level, blur: blur))
            }
            .frame(width: 72, height: 52)
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous)
                .strokeBorder(on ? Color.accentColor : Color.primary.opacity(0.12), lineWidth: on ? 2.5 : 0.7))
            Text(level.title).font(.system(size: 10, weight: on ? .semibold : .regular))
                .foregroundStyle(on ? .primary : .secondary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .frame(width: 76, height: 26, alignment: .top)
        }
        .scaleEffect(on ? 1.04 : 1)
        .animation(.snappy(duration: 0.2), value: on)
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

/// The current icon of a slot in Ajustes → Iconos (own picture or the drawn one).
struct SettingsSlotIcon: View {
    let slot: String
    var size: CGFloat = 44

    var body: some View {
        if let app = AppID(rawValue: slot) {
            AppIconView(app: app, size: size)
        } else if let web = WebApp.named(slot) {
            WebAppIcon(app: web, size: size)
        } else if slot == "trash-full" {
            AppIconView(app: .trash, size: size, variant: "trash-full")
        } else if let custom = CustomIcons.image(slot) {
            CustomIconImage(image: custom, size: size)
        } else {
            Image(systemName: "square.grid.3x3.fill")
                .font(.system(size: size * 0.4, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: size * 0.84, height: size * 0.84)
                .background(RoundedRectangle(cornerRadius: size * 0.19, style: .continuous).fill(Color.gray.gradient))
                .frame(width: size, height: size)
        }
    }
}

/// A small thumbnail of a picture in Archivos (from the shared, off-main-thread thumbnail cache).
private struct FileThumb: View {
    let url: URL

    var body: some View {
        FileImage(url: url, maxPixel: 120, fill: true)
            .frame(width: 52, height: 52)
            .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.5))
    }
}
