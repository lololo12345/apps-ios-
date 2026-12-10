import SwiftUI

// MARK: - Widgets

struct WidgetsLayer: View {
    var body: some View {
        let desk = Desk.shared
        let area = desk.usableArea
        let list = desk.settings.widgets
        // Widgets on the left, desktop icons on the right (as on macOS), so they never overlap.
        // One glass container for all of them: the system renders their glass together (cheaper);
        // spacing 0 so neighbouring cards never melt into each other.
        GlassEffectContainer(spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(pairs(list), id: \.self) { pair in
                    HStack(spacing: 12) {
                        ForEach(pair, id: \.self) { w in
                            WidgetCard(widget: w, wide: pair.count == 1 && w.prefersWide)
                        }
                    }
                }
            }
        }
        .padding(.top, area.y + 14)
        .padding(.leading, area.x + 18)
        .frame(width: desk.size.width, height: desk.size.height, alignment: .topLeading)
        .hitLayer(DeskLayer.widgets)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("widgets")
    }

    /// Small widgets go two per row; wide ones get a row of their own.
    private func pairs(_ list: [DesktopWidget]) -> [[DesktopWidget]] {
        var rows: [[DesktopWidget]] = []
        var pending: DesktopWidget?
        for w in list {
            if w.prefersWide {
                rows.append([w])
            } else if let p = pending {
                rows.append([p, w])
                pending = nil
            } else {
                pending = w
            }
        }
        if let p = pending { rows.append([p]) }
        return rows
    }
}

extension DesktopWidget {
    var prefersWide: Bool { self == .nowPlaying || self == .worldClock || self == .reminders }

    var app: AppID {
        switch self {
        case .clock, .worldClock: .clock
        case .calendar: .calendar
        case .weather: .weather
        case .battery: .monitor
        case .nowPlaying: .music
        case .note: .notes
        case .reminders: .reminders
        }
    }
}

struct WidgetCard: View {
    let widget: DesktopWidget
    var wide = false

    var body: some View {
        let desk = Desk.shared
        let hovered = Hovering.isHovered("widget.\(widget.rawValue)")
        content
            .padding(14)
            .frame(width: wide ? 344 : 166, height: 166, alignment: .topLeading)
            .deskGlass(26, tint: widget.app.tint.opacity(0.6))
            // The coloured glow only exists while hovered: a `.shadow` on glass (even a transparent one) makes
            // the whole widget render off-screen on every frame.
            .background {
                if hovered {
                    RoundedRectangle(cornerRadius: 26).fill(widget.app.tint.opacity(0.35)).blur(radius: 14).offset(y: 6)
                        .transition(.opacity)
                }
            }
            .scaleEffect(hovered ? 1.025 : 1)
            .animation(.spring(duration: 0.3, bounce: 0.3), value: hovered)
            .contentShape(Rectangle())
            .hit("widget.\(widget.rawValue)", click: { _ in
                if widget != .note { desk.closeOverlays(); desk.activateOrOpen(widget.app) }
            }, rightClick: {
                [MenuEntry(title: "Quitar widget", symbol: "minus.circle", destructive: true) {
                    withAnimation(.spring(duration: 0.35)) { desk.settings.toggleWidget(widget) }
                }, MenuEntry(title: "Abrir \(widget.app.name)", symbol: widget.app.symbol) { desk.activateOrOpen(widget.app) }]
            }, hover: true)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("widget.\(widget.rawValue)")
    }

    @ViewBuilder
    private var content: some View {
        let desk = Desk.shared
        switch widget {
        case .clock:
            TimelineView(.periodic(from: .now, by: 1)) { ctx in
                AnalogClock(date: ctx.date)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        case .calendar:
            MiniMonth()
        case .weather:
            let w = desk.services.weather ?? .demo
            let d = WeatherReport.describe(w.code)
            VStack(alignment: .leading, spacing: 4) {
                Text(w.city).font(.system(size: 14, weight: .semibold))
                Text("\(Int(w.temperature.rounded()))°").font(.system(size: 42, weight: .light, design: .rounded))
                Spacer(minLength: 0)
                Image(systemName: d.symbol).symbolRenderingMode(.multicolor).font(.system(size: 18))
                Text(d.text).font(.system(size: 12, weight: .semibold)).lineLimit(1)
                if let today = w.days.first {
                    Text("Máx. \(Int(today.high))°  Mín. \(Int(today.low))°").font(.system(size: 11)).foregroundStyle(.secondary)
                }
            }
            .task { if desk.services.weather == nil { await desk.services.loadWeather(city: desk.settings.weatherCity) } }
        case .battery:
            VStack(alignment: .leading, spacing: 8) {
                Label("Batería", systemImage: desk.services.batterySymbol).font(.system(size: 13, weight: .semibold))
                Spacer(minLength: 0)
                ProgressRing(fraction: Double(desk.services.batteryLevel), tint: desk.services.batteryLevel < 0.2 ? Palette.bad : Palette.good, size: 80, lineWidth: 10)
                    .frame(maxWidth: .infinity)
                Text(desk.services.charging ? "Cargando" : "iPhone").font(.system(size: 11)).foregroundStyle(.secondary).frame(maxWidth: .infinity)
            }
        case .nowPlaying:
            VStack(alignment: .leading, spacing: 8) {
                Label("Sonando", systemImage: "music.note").font(.system(size: 13, weight: .semibold))
                Spacer(minLength: 0)
                NowPlayingTile()
            }
        case .note:
            VStack(alignment: .leading, spacing: 6) {
                Label("Nota rápida", systemImage: "note.text").font(.system(size: 13, weight: .semibold)).foregroundStyle(AppID.notes.tint)
                DeskField(id: "widget.note.field", text: desk.quickNote, placeholder: "Escribe algo…", target: .quickNote, font: .system(size: 13), multiline: true)
                Spacer(minLength: 0)
            }
        case .reminders:
            VStack(alignment: .leading, spacing: 6) {
                Label("Recordatorios", systemImage: "checklist").font(.system(size: 13, weight: .semibold)).foregroundStyle(AppID.reminders.tint)
                ForEach(desk.reminders.filter { !$0.done }.prefix(4)) { r in
                    HStack(spacing: 8) {
                        Image(systemName: "circle").font(.system(size: 13)).foregroundStyle(.secondary)
                        Text(r.title).font(.system(size: 13)).lineLimit(1)
                        if r.flagged { Image(systemName: "flag.fill").font(.system(size: 10)).foregroundStyle(.orange) }
                    }
                }
                if desk.reminders.allSatisfy(\.done) { Text("Todo hecho 🎉").font(.system(size: 13)).foregroundStyle(.secondary) }
                Spacer(minLength: 0)
            }
        case .worldClock:
            TimelineView(ClockSchedule(seconds: false)) { ctx in
                HStack(spacing: 10) {
                    ForEach(desk.settings.worldCities.prefix(4), id: \.self) { name in
                        if let city = WorldCity.catalog.first(where: { $0.name == name }) {
                            VStack(spacing: 6) {
                                AnalogClock(date: ctx.date, timeZone: TimeZone(identifier: city.timeZone), showSeconds: false)
                                    .frame(width: 60, height: 60)
                                Text(city.name).font(.system(size: 11, weight: .semibold)).lineLimit(1)
                                Text(city.offsetText(at: ctx.date)).font(.system(size: 10)).foregroundStyle(.secondary)
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }
                }
                .frame(maxHeight: .infinity)
            }
        }
    }
}

/// Analog clock face with smooth hands.
struct AnalogClock: View {
    let date: Date
    var timeZone: TimeZone? = nil
    var showSeconds = true

    /// One Canvas instead of a dozen shapes inside a GeometryReader: ticking every second costs a single draw.
    var body: some View {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = timeZone ?? .current
        let c = cal.dateComponents([.hour, .minute, .second], from: date)
        let s = Double(c.second ?? 0), m = Double(c.minute ?? 0) + s / 60, h = Double((c.hour ?? 0) % 12) + m / 60
        let night = (c.hour ?? 12) < 7 || (c.hour ?? 12) >= 20
        let seconds = showSeconds
        return Canvas { ctx, size in
            let r = min(size.width, size.height) / 2
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let ink: Color = night ? .white : .black
            ctx.fill(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)),
                     with: .color(night ? Color(hex32: 0x1C1F2A) : .white))
            for i in 0..<12 {
                let major = i % 3 == 0
                let length = r * (major ? 0.16 : 0.1)
                Self.stroke(&ctx, center: center, from: r * 0.82 - length / 2, to: r * 0.82 + length / 2,
                            angle: Double(i) * 30, width: major ? 2.5 : 1.2, color: ink.opacity(night ? 0.7 : 0.65))
            }
            Self.stroke(&ctx, center: center, from: 0, to: r * 0.5, angle: h * 30, width: 4, color: ink)
            Self.stroke(&ctx, center: center, from: 0, to: r * 0.74, angle: m * 6, width: 3, color: ink)
            if seconds { Self.stroke(&ctx, center: center, from: 0, to: r * 0.82, angle: s * 6, width: 1.2, color: .orange) }
            ctx.fill(Path(ellipseIn: CGRect(x: center.x - 3, y: center.y - 3, width: 6, height: 6)), with: .color(.orange))
        }
        .accessibilityHidden(true)
    }

    private static func stroke(_ ctx: inout GraphicsContext, center: CGPoint, from: CGFloat, to: CGFloat, angle: Double, width: CGFloat, color: Color) {
        let a = angle * .pi / 180
        let dx = CGFloat(sin(a)), dy = CGFloat(-cos(a))
        var p = Path()
        p.move(to: CGPoint(x: center.x + dx * from, y: center.y + dy * from))
        p.addLine(to: CGPoint(x: center.x + dx * to, y: center.y + dy * to))
        ctx.stroke(p, with: .color(color), style: StrokeStyle(lineWidth: width, lineCap: .round))
    }
}

/// Small month grid for widgets.
struct MiniMonth: View {
    var body: some View {
        let today = Date()
        let cells = MonthGrid.days(for: today)
        let cal = MonthGrid.calendar
        VStack(alignment: .leading, spacing: 3) {
            Text(MonthGrid.title(for: today).components(separatedBy: " ").first ?? "")
                .font(.system(size: 12, weight: .bold))
                .foregroundStyle(AppID.calendar.tint)
            Grid(horizontalSpacing: 1, verticalSpacing: 1) {
                GridRow {
                    ForEach(MonthGrid.weekdaySymbols, id: \.self) { d in
                        Text(d).font(.system(size: 8, weight: .bold)).foregroundStyle(.secondary).frame(width: 18)
                    }
                }
                ForEach(0..<6, id: \.self) { week in
                    GridRow {
                        ForEach(0..<7, id: \.self) { d in
                            let date = cells[week * 7 + d]
                            let isToday = date.map { cal.isDate($0, inSameDayAs: today) } ?? false
                            Text(date.map { String(cal.component(.day, from: $0)) } ?? "")
                                .font(.system(size: 9, weight: isToday ? .bold : .regular))
                                .foregroundStyle(isToday ? .white : .primary)
                                .frame(width: 18, height: 15)
                                .background(Circle().fill(isToday ? AppID.calendar.tint : .clear))
                        }
                    }
                }
            }
        }
    }
}

// MARK: - Desktop icons

struct DesktopIconsLayer: View {
    var body: some View {
        let desk = Desk.shared
        ZStack(alignment: .topLeading) {
            ForEach(desk.items.filter { !$0.trashed && $0.parent == nil }) { item in
                DesktopIcon(item: item)
                    .equatable()
                    .position(x: item.position.x, y: item.position.y)
                    .transition(.scale(scale: 0.5).combined(with: .opacity))
            }
        }
        .frame(width: desk.size.width, height: desk.size.height, alignment: .topLeading)
        .hitLayer(DeskLayer.icons)
    }
}

struct DesktopIcon: View, Equatable {
    let item: DesktopItem

    /// Dragging some icons moves only those: the rest are skipped.
    nonisolated static func == (a: DesktopIcon, b: DesktopIcon) -> Bool { a.item == b.item }

    var body: some View {
        let desk = Desk.shared
        let selected = desk.selection.contains(item.id)
        let renaming = desk.focus == .rename(item.id)
        let dropTarget = desk.draggingItem != nil && desk.draggingItem != item.id && item.kind == .folder && Hovering.isHovered("icon.\(item.id.uuidString)")
        VStack(spacing: 4) {
            iconImage
                .frame(width: 56, height: 50)
                .padding(4)
                .background(RoundedRectangle(cornerRadius: 10).fill(Color.white.opacity(selected || dropTarget ? 0.22 : 0)))
            Group {
                if renaming {
                    HStack(spacing: 0) {
                        Text(desk.renameText)
                            .background(desk.selectAllPending ? Color.accentColor.opacity(0.5) : .clear)
                        Caret(height: 13)
                    }
                    .padding(.horizontal, 4)
                    .background(RoundedRectangle(cornerRadius: 4).fill(Color.black.opacity(0.55)))
                } else {
                    Text(label)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1)
                        .background(RoundedRectangle(cornerRadius: 4).fill(selected ? Color.accentColor : .clear))
                }
            }
            .font(.system(size: 12, weight: .semibold))
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(selected ? 0 : 0.8), radius: 2, y: 1)
            .lineLimit(2)
            .multilineTextAlignment(.center)
            .frame(width: 92)
        }
        .frame(width: IconGrid.cell.width, height: IconGrid.cell.height)
        .contentShape(Rectangle())
        .hit("icon.\(item.id.uuidString)", click: { _ in
            if desk.focus != .rename(item.id), desk.focus != nil { desk.focus = nil }
            desk.selection = [item.id]
        }, doubleClick: { _ in
            desk.selection = []
            desk.openItem(item)
        }, rightClick: { menu }, drag: { phase in dragIcon(phase) }, hover: true)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("icon.\(item.name)")
        .accessibilityAddTraits(.isButton)
    }

    /// Files follow «Mostrar extensiones de archivo»; folders, apps and notes keep their names.
    private var label: String {
        if case .file = item.kind {
            return DeskSettings.displayName(item.name, showExtension: Desk.shared.settings.showFileExtensions)
        }
        return item.name
    }

    @ViewBuilder
    private var iconImage: some View {
        switch item.kind {
        case .folder:
            Image(systemName: "folder.fill")
                .font(.system(size: 46))
                .foregroundStyle(LinearGradient(colors: [Color(hex32: 0x8CCBFF), Color(hex32: 0x3B8BEB)], startPoint: .top, endPoint: .bottom))
                .shadow(color: .black.opacity(0.3), radius: 3, y: 2)
        case .app(let app):
            AppIconView(app: app, size: 48)
        case .note:
            RoundedRectangle(cornerRadius: 6)
                .fill(Color(hex32: 0xFFF6C8))
                .frame(width: 40, height: 50)
                .overlay(alignment: .top) {
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(0..<5, id: \.self) { i in Capsule().fill(Color.black.opacity(0.18)).frame(width: i == 4 ? 16 : 28, height: 2) }
                    }
                    .padding(.top, 8)
                }
                .shadow(color: .black.opacity(0.3), radius: 3, y: 2)
        case .file(let name) where !name.isEmpty:
            DocumentIcon(name: name, size: 54)
        case .url(let u) where WebApp.forURL(u) != nil:
            if let app = WebApp.forURL(u) { WebAppIcon(app: app, size: 48) }
        case .file, .url:
            Image(systemName: item.symbol)
                .font(.system(size: 40))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.3), radius: 3, y: 2)
        }
    }

    private var menu: [MenuEntry] {
        let desk = Desk.shared
        return [
            MenuEntry(title: "Abrir", symbol: "arrow.up.forward.app") { desk.openItem(item) },
            MenuEntry(title: "Renombrar", symbol: "pencil") { desk.selection = [item.id]; desk.startRename(item.id) },
            .divider,
            MenuEntry(title: "Mover a la papelera", symbol: "trash", destructive: true) { desk.trash(desk.selection.union([item.id])) },
        ]
    }

    private func dragIcon(_ phase: DragPhase) {
        let desk = Desk.shared
        switch phase {
        case .began:
            if !desk.selection.contains(item.id) { desk.selection = [item.id] }
            desk.draggingItem = item.id
        case .changed(_, let d):
            for i in desk.items.indices where desk.selection.contains(desk.items[i].id) {
                desk.items[i].position = desk.items[i].position + DPoint(x: d.width, y: d.height)
            }
        case .ended(let p):
            desk.draggingItem = nil
            if let trash = desk.hits.frame("dock.trash"), trash.insetBy(dx: -10, dy: -10).contains(p) {
                desk.trash(desk.selection)
                return
            }
            if let folder = desk.items.first(where: { candidate in
                candidate.kind == .folder && !candidate.trashed && candidate.parent == nil && !desk.selection.contains(candidate.id)
                    && (desk.hits.frame("icon.\(candidate.id.uuidString)")?.contains(p) ?? false)
            }) {
                withAnimation(.spring(duration: 0.35)) {
                    for i in desk.items.indices where desk.selection.contains(desk.items[i].id) { desk.items[i].parent = folder.id }
                }
                desk.notify(.files, "Movido a \(folder.name)", "\(desk.selection.count) elemento(s)")
                desk.selection = []
                return
            }
            withAnimation(.spring(duration: 0.3, bounce: 0.2)) {
                var taken = desk.items.filter { !$0.trashed && !desk.selection.contains($0.id) }.map(\.position)
                for i in desk.items.indices where desk.selection.contains(desk.items[i].id) {
                    let spot = IconGrid.snap(desk.items[i].position, in: desk.iconArea, taken: taken)
                    desk.items[i].position = spot
                    taken.append(spot)
                }
            }
        }
    }
}
