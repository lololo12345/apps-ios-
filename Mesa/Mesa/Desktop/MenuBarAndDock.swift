import SwiftUI

// MARK: - Menu bar

struct MenuBarView: View {
    var body: some View {
        let desk = Desk.shared
        let app = desk.frontApp
        let dark = desk.settings.theme == .dark
        HStack(spacing: 0) {
            menuTitle(index: -1) {
                // The system menu (no brand logo: Mesa's own mark, drawn like a menu-bar glyph).
                Image(systemName: "circle.grid.2x2.fill")
                    .font(.system(size: 14, weight: .semibold))
            }
            menuTitle(index: -2) {
                Text(app?.name ?? "Mesa").font(.system(size: 13, weight: .bold))
            }
            ForEach(Array(menus.enumerated()), id: \.offset) { i, menu in
                menuTitle(index: i) { Text(menu.title).font(.system(size: 13)) }
            }
            Spacer()
            StatusItems()
        }
        .foregroundStyle(dark ? Color.white : Color.black.opacity(0.85))
        .shadow(color: .black.opacity(dark ? 0.35 : 0), radius: 2, y: 0.5)
        .padding(.horizontal, 8)
        .frame(width: desk.size.width, height: Desk.menuBarHeight)
        // macOS 26: the menu bar is transparent; a faint shade keeps it readable on bright wallpapers.
        .background(LinearGradient(colors: [.black.opacity(dark ? 0.22 : 0.0), .clear], startPoint: .top, endPoint: .bottom))
        .hit("menubar", click: { _ in desk.openMenu = nil })
        .hitLayer(DeskLayer.menuBar)
        .overlay(alignment: .topLeading) { MenuDropDown(menus: menus) }
        .animation(.smooth(duration: 0.2), value: app)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("menubar")
    }

    private var menus: [AppMenu] {
        if let app = Desk.shared.frontApp { return app.menus }
        return [
            AppMenu(title: "Archivo", items: [
                AppMenuItem(title: "Nueva ventana del Navegador", shortcut: "⌘N", action: .newWindow),
                AppMenuItem(title: "Nueva nota", shortcut: "⌘⇧N", action: .newNote),
            ]),
            AppMenu(title: "Ir", items: [
                AppMenuItem(title: "Todas las apps", shortcut: "⌥⌘Espacio", action: .launcher),
                AppMenuItem(title: "Buscar", shortcut: "⌘Espacio", action: .spotlight),
                AppMenuItem(title: "Ver todas las ventanas", shortcut: "⌃↑", action: .missionControl),
                AppMenuItem(title: "Escritorio siguiente", shortcut: "⌃→", action: .nextSpace),
            ]),
            AppMenu(title: "Ayuda", items: [
                AppMenuItem(title: "Atajos de teclado", shortcut: "⌘/", action: .showShortcuts),
                AppMenuItem(title: "Acerca de Mesa", shortcut: nil, action: .about),
            ]),
        ]
    }

    private func menuTitle<L: View>(index: Int, @ViewBuilder label: () -> L) -> some View {
        let desk = Desk.shared
        let open = desk.openMenu == index
        let hovered = Hovering.isHovered("menubar.menu.\(index)")
        let dark = desk.settings.theme == .dark
        return label()
            .padding(.horizontal, 10)
            .frame(height: 22)
            // macOS 26: the open title sits in a soft translucent capsule, no outline.
            .background(Capsule().fill((dark ? Color.white : Color.black).opacity(open ? (dark ? 0.22 : 0.1) : hovered && desk.openMenu != nil ? 0.08 : 0)))
            .animation(.snappy(duration: 0.12), value: open)
            .contentShape(Rectangle())
            .hit("menubar.menu.\(index)", click: { _ in
                withAnimation(.snappy(duration: 0.15)) {
                    desk.contextMenu = nil
                    desk.openMenu = open ? nil : index
                }
            }, hover: true)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("menubar.menu.\(index)")
            .accessibilityAddTraits(.isButton)
    }
}

/// Drop-down under the open menu title.
struct MenuDropDown: View {
    let menus: [AppMenu]

    var body: some View {
        let desk = Desk.shared
        if let i = desk.openMenu, let anchor = desk.hits.frame("menubar.menu.\(i)") {
            let entries = i == -1 ? mesaMenu : i == -2 ? appMenu : menus.indices.contains(i) ? menus[i].items.map { item in
                MenuEntry(title: item.title, shortcut: item.shortcut) { desk.perform(item.action) }
            } : []
            MenuPanel(entries: entries, idPrefix: "menu.\(i)") { desk.openMenu = nil }
                .offset(x: anchor.minX, y: Desk.menuBarHeight + 4)
                .hitLayer(DeskLayer.menu)
                .transition(.scale(scale: 0.9, anchor: .top).combined(with: .opacity).combined(with: .offset(y: -6)))
        }
    }

    /// The bold app-name menu: about, hide, quit.
    private var appMenu: [MenuEntry] {
        let desk = Desk.shared
        guard let app = desk.frontApp else {
            return [
                MenuEntry(title: "Acerca de Mesa", symbol: "info.circle") { desk.toggle(.about) },
                .divider,
                MenuEntry(title: "Ajustes…", symbol: "gearshape", shortcut: "⌘,") { desk.open(.settings) },
            ]
        }
        return [
            MenuEntry(title: "Acerca de \(app.name)", symbol: "info.circle") { desk.toggle(.about) },
            .divider,
            MenuEntry(title: "Ajustes…", symbol: "gearshape", shortcut: "⌘,") { desk.open(.settings) },
            .divider,
            MenuEntry(title: "Ocultar \(app.name)", symbol: "eye.slash", shortcut: "⌘H") {
                for w in desk.wm.windows(of: app) where !w.minimized { desk.minimize(w.id) }
            },
            .divider,
            MenuEntry(title: "Salir de \(app.name)", symbol: "xmark.rectangle", shortcut: "⌘Q") { withAnimation(.smooth) { desk.wm.quit(app) } },
        ]
    }

    private var mesaMenu: [MenuEntry] {
        let desk = Desk.shared
        return [
            MenuEntry(title: "Acerca de Mesa", symbol: "info.circle") { desk.toggle(.about) },
            .divider,
            MenuEntry(title: "Ajustes…", symbol: "gearshape", shortcut: "⌘,") { desk.open(.settings) },
            MenuEntry(title: "Todas las apps", symbol: "square.grid.3x3", shortcut: "⌥⌘Espacio") { desk.toggle(.launcher) },
            MenuEntry(title: "Atajos de teclado", symbol: "command", shortcut: "⌘/") { desk.toggle(.shortcuts) },
            .divider,
            MenuEntry(title: "Bloquear pantalla", symbol: "lock.fill", shortcut: "⌃⌘Q") { desk.perform(.lock) },
            MenuEntry(title: "Cerrar todas las ventanas", symbol: "xmark.rectangle", destructive: true) {
                withAnimation(.smooth) { desk.wm.closeAll() }
            },
        ]
    }
}

/// A glass menu: rows with icon, title and shortcut, highlighted under the pointer.
struct MenuPanel: View {
    let entries: [MenuEntry]
    let idPrefix: String
    let dismiss: () -> Void
    @Namespace private var highlight

    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            ForEach(Array(entries.enumerated()), id: \.offset) { i, entry in
                if entry.divider {
                    Rectangle().fill(Color.primary.opacity(0.12)).frame(height: 0.5).padding(.vertical, 4).padding(.horizontal, 6)
                } else {
                    MenuPanelRow(entry: entry, id: "\(idPrefix).\(i)", highlight: highlight, dismiss: dismiss)
                }
            }
        }
        .padding(5)
        // Like a real NSMenu: as wide as its longest row (with a sensible minimum), not a fixed column.
        .frame(minWidth: 190, maxWidth: 320)
        .fixedSize(horizontal: true, vertical: false)
        .liquidGlass(12, clear: false)
    }
}

private struct MenuPanelRow: View {
    let entry: MenuEntry
    let id: String
    let highlight: Namespace.ID
    let dismiss: () -> Void

    var body: some View {
        let hovered = Hovering.isHovered(id)
        HStack(spacing: 8) {
            Image(systemName: entry.symbol ?? "circle")
                .font(.system(size: 12, weight: .medium))
                .frame(width: 18)
                .opacity(entry.symbol == nil ? 0 : 1)
            Text(entry.title).font(.system(size: 13)).lineLimit(1)
            Spacer(minLength: 28)
            if let s = entry.shortcut {
                Text(s).font(.system(size: 13)).foregroundStyle(hovered ? .white.opacity(0.75) : .secondary).fixedSize()
            }
        }
        .foregroundStyle(hovered && entry.enabled ? Color.white : entry.destructive ? Color.red : Color.primary)
        .opacity(entry.enabled ? 1 : 0.4)
        .padding(.horizontal, 8)
        .frame(height: 24)
        .background {
            // One flat accent-coloured highlight that glides from row to row under the pointer (NSMenu style).
            if hovered && entry.enabled {
                RoundedRectangle(cornerRadius: 7, style: .continuous)
                    .fill(Color.accentColor)
                    .matchedGeometryEffect(id: "highlight", in: highlight)
            }
        }
        .animation(.snappy(duration: 0.16), value: hovered)
        .contentShape(Rectangle())
        .hit(id, click: { _ in
            guard entry.enabled else { return }
            dismiss()
            entry.action()
        }, hover: true)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(.isButton)
    }
}

/// Right side of the menu bar: focus, network, battery, control centre, search, clock.
struct StatusItems: View {
    var body: some View {
        let desk = Desk.shared
        let s = desk.services
        HStack(spacing: 2) {
            if desk.settings.focusMode {
                item("status.focus", "moon.fill") { desk.toggle(.controlCenter) }
            }
            if desk.settings.showBatteryPercent {
                Text("\(Int((s.batteryLevel * 100).rounded())) %")
                    .font(.system(size: 12))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .padding(.trailing, -6)
            }
            Image(systemName: s.batterySymbol).font(.system(size: 16))
                .symbolRenderingMode(.hierarchical)
                .foregroundStyle(s.batteryLevel < 0.2 && !s.charging ? Color.red : Color.primary)
                .frame(width: 34, height: 22)
                .accessibilityElement()
                .accessibilityLabel("Batería \(s.batteryText)")
                .accessibilityIdentifier("status.battery")
            item("status.wifi", s.online ? "wifi" : "wifi.slash") { desk.toggle(.controlCenter) }
            item("status.search", "magnifyingglass") { desk.perform(.spotlight) }
            item("status.control", "switch.2") { desk.toggle(.controlCenter) }
            // Without seconds the clock only needs to wake up once a minute.
            TimelineView(ClockSchedule(seconds: desk.settings.showSeconds)) { ctx in
                let text = DeskDate.menuBar(ctx.date, settings: desk.settings)
                Text(text)
                    .font(.system(size: 13))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                    .animation(.snappy, value: text)
            }
            .padding(.horizontal, 8)
            .frame(height: 22)
            .contentShape(Rectangle())
            .hit("status.clock", click: { _ in desk.toggle(.notificationCenter) }, hover: true)
            .accessibilityIdentifier("status.clock")
        }
    }

    private func item(_ id: String, _ symbol: String, action: @escaping () -> Void) -> some View {
        let hovered = Hovering.isHovered(id)
        return Image(systemName: symbol)
            .font(.system(size: 14, weight: .regular))
            .frame(width: 30, height: 22)
            .background(Capsule().fill(Color.white.opacity(hovered ? 0.2 : 0)))
            .contentShape(Rectangle())
            .hit(id, click: { _ in action() }, hover: true)
            .accessibilityElement()
            .accessibilityIdentifier(id)
            .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Dock

struct DockView: View {
    private enum Slot: Hashable {
        case app(AppID)
        case launcher
        case separator
        case minimized(UUID)
        case trash
    }

    var body: some View {
        let desk = Desk.shared
        let slots = self.slots
        let base = desk.settings.dockIconSize
        let vertical = desk.settings.dockEdge != .bottom
        let scales = magnification(slots: slots, base: base, vertical: vertical)
        let stack = Group {
            ForEach(Array(slots.enumerated()), id: \.offset) { i, slot in
                slotView(slot, size: base * scales[i])
            }
        }
        let content = Group {
            if vertical {
                VStack(spacing: 2) { stack }
            } else {
                HStack(alignment: .bottom, spacing: 2) { stack }
            }
        }
        .padding(.horizontal, 6)
        .padding(.top, 5)
        .padding(.bottom, 7)
        .liquidGlass(24)
        .hit("dock", click: { _ in })
        .hitLayer(DeskLayer.dock)
        .animation(.spring(duration: 0.25, bounce: 0.1), value: scales)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("dock")

        let hidden = desk.settings.dockAutoHide && desk.dockHidden
        Group {
            switch desk.settings.dockEdge {
            case .bottom:
                content
                    .frame(width: desk.size.width, height: desk.size.height, alignment: .bottom)
                    .padding(.bottom, 8)
                    .offset(y: hidden ? base + 40 : 0)
            case .left:
                content
                    .frame(width: desk.size.width, height: desk.size.height, alignment: .leading)
                    .padding(.leading, 8)
                    .offset(x: hidden ? -(base + 40) : 0)
            case .right:
                content
                    .frame(width: desk.size.width, height: desk.size.height, alignment: .trailing)
                    .padding(.trailing, 8)
                    .offset(x: hidden ? base + 40 : 0)
            }
        }
        .allowsHitTesting(false)
    }

    private var slots: [Slot] {
        let desk = Desk.shared
        // As on macOS: the file browser first, then «Todas las apps», then the rest.
        var list: [Slot] = desk.settings.pinnedApps.map { .app($0) }
        list.insert(.launcher, at: desk.settings.pinnedApps.first == .files ? 1 : 0)
        var extra = desk.windows.running.filter { !desk.settings.pinnedApps.contains($0) && $0 != .trash }
        if desk.settings.dockShowRecents { extra += desk.windows.recents(pinned: desk.settings.pinnedApps) }
        if !extra.isEmpty { list.append(.separator); list += extra.map { .app($0) } }
        let minimized = desk.windows.minimized.suffix(4)
        list.append(.separator)
        list += minimized.map { .minimized($0.id) }
        list.append(.trash)
        // Two separators in a row look odd: drop duplicates.
        var cleaned: [Slot] = []
        for s in list where !(s == .separator && cleaned.last == .separator) { cleaned.append(s) }
        return cleaned
    }

    /// Icons grow near the pointer (macOS magnification), computed from where they would sit at rest.
    private func magnification(slots: [Slot], base: Double, vertical: Bool) -> [Double] {
        let desk = Desk.shared
        // Only `dockFocus` is read (set while the pointer is near the Dock), so moving the pointer anywhere
        // else on the screen never redraws the Dock.
        guard desk.settings.dockMagnify, !desk.savesPower, !desk.dockHidden || !desk.settings.dockAutoHide,
              let along = desk.dockFocus else { return slots.map { _ in 1 } }
        let widths = slots.map { $0 == .separator ? 1.0 : base }
        let total = widths.reduce(0, +) + Double(slots.count - 1) * 2
        let axisCenter = vertical ? desk.size.height / 2 : desk.size.width / 2
        let amount = desk.settings.dockMagnifyAmount
        var cursor = axisCenter - total / 2
        return widths.map { w in
            let center = cursor + w / 2
            cursor += w + 2
            guard w > 1 else { return 1 }
            let d = abs(along - center)
            let reach = base * 2.6
            guard d < reach else { return 1 }
            let t = cos(d / reach * .pi / 2)
            return 1 + amount * t * t
        }
    }

    @ViewBuilder
    private func slotView(_ slot: Slot, size: Double) -> some View {
        let desk = Desk.shared
        switch slot {
        case .separator:
            Rectangle().fill(Color.primary.opacity(0.2))
                .frame(width: desk.settings.dockEdge == .bottom ? 1 : size * 0.8, height: desk.settings.dockEdge == .bottom ? size * 0.8 : 1)
                .frame(width: desk.settings.dockEdge == .bottom ? 1 : nil, height: desk.settings.dockEdge == .bottom ? nil : 1)
        case .app(let app):
            DockIcon(app: app, size: size, running: desk.windows.isRunning(app))
        case .minimized(let id):
            if let w = desk.windows.minimized.first(where: { $0.id == id }) {
                DockMinimized(window: w, size: size)
            }
        case .trash:
            DockIcon(app: .trash, size: size, running: false)
        case .launcher:
            LauncherDockIcon(size: size)
        }
    }
}

private struct DockIcon: View {
    let app: AppID
    let size: Double
    let running: Bool
    @State private var bounce = 0

    var body: some View {
        let desk = Desk.shared
        let id = app == .trash ? "dock.trash" : "dock.\(app.rawValue)"
        let hovered = Hovering.isHovered(id)
        let trashCount = app == .trash ? desk.items.filter(\.trashed).count : 0
        let trashFull = trashCount > 0
        let fullPicture = trashFull && CustomIcons.image("trash-full") != nil
        AppIconView(app: app, size: size, variant: fullPicture ? "trash-full" : nil)
            .overlay {
                if trashFull && !fullPicture {
                    Image(systemName: "doc.fill").font(.system(size: size * 0.22)).foregroundStyle(.white.opacity(0.9)).offset(y: -size * 0.3)
                }
            }
            // Launch bounce, like the macOS Dock: two hops that get smaller.
            .keyframeAnimator(initialValue: 0.0, trigger: bounce) { view, y in
                view.offset(y: y)
            } keyframes: { _ in
                KeyframeTrack {
                    CubicKeyframe(-size * 0.42, duration: 0.22)
                    CubicKeyframe(0, duration: 0.2)
                    CubicKeyframe(-size * 0.2, duration: 0.17)
                    CubicKeyframe(0, duration: 0.16)
                }
            }
            // The trash wobbles when something is thrown into it.
            .keyframeAnimator(initialValue: 0.0, trigger: trashCount) { view, angle in
                view.rotationEffect(.degrees(angle), anchor: .bottom)
            } keyframes: { _ in
                KeyframeTrack {
                    CubicKeyframe(-7, duration: 0.08)
                    CubicKeyframe(6, duration: 0.1)
                    CubicKeyframe(-3, duration: 0.1)
                    CubicKeyframe(0, duration: 0.12)
                }
            }
            .brightness(hovered && desk.pointer.pressed ? -0.18 : 0)
            .overlay(alignment: .bottom) {
                Circle()
                    .fill(Color.primary.opacity(running && desk.settings.dockIndicators ? 0.85 : 0))
                    .frame(width: 4, height: 4)
                    .shadow(color: .white.opacity(running ? 0.6 : 0), radius: 3)
                    .offset(y: 6)
                    .animation(.smooth(duration: 0.3), value: running)
            }
            .overlay(alignment: .top) {
                if hovered {
                    Text(app.name)
                        .font(.system(size: 13))
                        .padding(.horizontal, 12).padding(.vertical, 5)
                        .deskGlassCapsule()
                        .fixedSize()
                        .offset(y: -40)
                        .transition(.opacity.combined(with: .scale(scale: 0.85, anchor: .bottom)).combined(with: .offset(y: 4)))
                }
            }
            .animation(.snappy(duration: 0.15), value: hovered)
            .contentShape(Rectangle())
            .hit(id, click: { _ in
                if !running && app != .trash && desk.settings.dockBounce { bounce += 1 }
                if app == .trash { desk.activateOrOpen(.trash) } else { desk.activateOrOpen(app) }
            }, rightClick: { menu }, hover: true)
            .accessibilityElement()
            .accessibilityIdentifier(id)
            .accessibilityLabel(app.name)
            .accessibilityAddTraits(.isButton)
    }

    private var menu: [MenuEntry] {
        let desk = Desk.shared
        if app == .trash {
            return [
                MenuEntry(title: "Abrir", symbol: "trash") { desk.activateOrOpen(.trash) },
                MenuEntry(title: "Vaciar la papelera", symbol: "trash.slash", destructive: true, enabled: desk.items.contains(where: \.trashed)) { desk.emptyTrash() },
            ]
        }
        let windows = desk.wm.windows(of: app)
        var list = windows.map { w in MenuEntry(title: w.title, symbol: w.minimized ? "minus.circle" : "macwindow") { desk.focusWindow(w.id); desk.activate(app) } }
        if !list.isEmpty { list.append(.divider) }
        list.append(MenuEntry(title: "Nueva ventana", symbol: "plus.rectangle") { desk.open(app) })
        let pinned = desk.settings.pinnedApps.contains(app)
        list.append(MenuEntry(title: pinned ? "Quitar del Dock" : "Dejar en el Dock", symbol: pinned ? "pin.slash" : "pin") {
            withAnimation(.spring(duration: 0.35)) { desk.settings.togglePin(app) }
        })
        if !windows.isEmpty {
            list.append(.divider)
            list.append(MenuEntry(title: "Salir", symbol: "xmark", destructive: true) { withAnimation(.smooth) { desk.wm.quit(app) } })
        }
        return list
    }
}

private struct DockMinimized: View {
    let window: DesktopWindow
    let size: Double

    var body: some View {
        let desk = Desk.shared
        let id = "dock.min.\(window.id.uuidString)"
        RoundedRectangle(cornerRadius: size * 0.18)
            .fill(Color(hex32: 0x1B1E27).opacity(0.9))
            .overlay(alignment: .top) {
                Rectangle().fill(window.app.tint.opacity(0.5)).frame(height: size * 0.18)
            }
            .overlay { AppIconView(app: window.app, size: size * 0.45).offset(x: size * 0.22, y: size * 0.22) }
            .clipShape(RoundedRectangle(cornerRadius: size * 0.18))
            .frame(width: size, height: size * 0.78)
            .frame(height: size, alignment: .bottom)
            .hit(id, click: { _ in desk.focusWindow(window.id); withAnimation(.spring(duration: 0.4)) { desk.wm.focus(window.id) } }, hover: true)
            .accessibilityElement()
            .accessibilityIdentifier("dock.minimized")
    }
}

/// «Todas las apps» (like Launchpad), always first in the Dock.
private struct LauncherDockIcon: View {
    let size: Double

    var body: some View {
        let desk = Desk.shared
        let hovered = Hovering.isHovered("dock.launcher")
        Group {
            if let custom = CustomIcons.image("launcher") {
                CustomIconImage(image: custom, size: size)
            } else {
                drawn(size * 0.84)
            }
        }
        .frame(width: size, height: size)
        .overlay(alignment: .top) {
            if hovered {
                Text("Todas las apps")
                    .font(.system(size: 13))
                    .padding(.horizontal, 12).padding(.vertical, 5)
                    .deskGlassCapsule()
                    .fixedSize()
                    .offset(y: -40)
                    .transition(.opacity.combined(with: .scale(scale: 0.85, anchor: .bottom)).combined(with: .offset(y: 4)))
            }
        }
        .animation(.snappy(duration: 0.15), value: hovered)
        .contentShape(Rectangle())
        .hit("dock.launcher", click: { _ in desk.toggle(.launcher) }, hover: true)
        .accessibilityElement()
        .accessibilityIdentifier("dock.launcher")
        .accessibilityLabel("Todas las apps")
        .accessibilityAddTraits(.isButton)
    }

    private func drawn(_ s: Double) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: s * 0.225, style: .continuous)
                .fill(LinearGradient(colors: [Color(hex32: 0xE9EAEE), Color(hex32: 0xC9CBD2)], startPoint: .top, endPoint: .bottom))
            RoundedRectangle(cornerRadius: s * 0.225, style: .continuous)
                .strokeBorder(LinearGradient(colors: [.white, .white.opacity(0.2), .white.opacity(0.0), .white.opacity(0.7)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: max(0.8, s * 0.022))
            Grid(horizontalSpacing: s * 0.07, verticalSpacing: s * 0.07) {
                ForEach(0..<3, id: \.self) { r in
                    GridRow {
                        ForEach(0..<3, id: \.self) { c in
                            let app = AppID.allCases[(r * 3 + c) % AppID.allCases.count]
                            RoundedRectangle(cornerRadius: s * 0.05, style: .continuous).fill(app.gradient).frame(width: s * 0.19, height: s * 0.19)
                        }
                    }
                }
            }
            .frame(width: s, height: s)
        }
        .frame(width: s, height: s)
        .softShadow(corner: s * 0.225, radius: s * 0.035, y: s * 0.025, opacity: 0.28)
    }
}
