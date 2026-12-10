import SwiftUI

struct OverlaysLayer: View {
    var body: some View {
        let desk = Desk.shared
        ZStack(alignment: .topLeading) {
            switch desk.overlay {
            case .launcher: LauncherView().transition(.opacity.combined(with: .scale(scale: 1.06)))
            case .spotlight: SpotlightView().transition(.opacity.combined(with: .scale(scale: 0.96, anchor: .top)))
            case .missionControl: MissionControlView().transition(.opacity)
            case .controlCenter: ControlCenterView().transition(.opacity.combined(with: .scale(scale: 0.94, anchor: .topTrailing)))
            case .notificationCenter: NotificationCenterView().transition(.move(edge: .trailing).combined(with: .opacity))
            case .shortcuts: ShortcutsView().transition(.opacity.combined(with: .scale(scale: 0.96)))
            case .about: AboutView().transition(.opacity.combined(with: .scale(scale: 0.96)))
            case .wallpaperPicker: WallpaperPickerView().transition(.opacity.combined(with: .scale(scale: 0.96)))
            case nil: EmptyView()
            }
            if desk.switcherIndex != nil { AppSwitcherView().transition(.opacity.combined(with: .scale(scale: 0.95))) }
            if let name = desk.quickLookFile, let url = desk.services.files.first(where: { $0.lastPathComponent == name }) {
                QuickLookPanel(url: url).transition(.opacity.combined(with: .scale(scale: 0.9)))
            }
        }
        .frame(width: desk.size.width, height: desk.size.height, alignment: .topLeading)
    }
}

/// Dimmed backdrop that closes the overlay when clicked.
private struct Backdrop: View {
    var opacity = 0.35
    var layer = DeskLayer.overlay

    var body: some View {
        Color.black.opacity(opacity)
            .contentShape(Rectangle())
            .hit("overlay.backdrop", click: { _ in Desk.shared.closeOverlays() })
            .hitLayer(layer)
            .accessibilityHidden(true)
    }
}

// MARK: - Launcher

struct LauncherView: View {
    @State private var page = 0
    @State private var phonePage = 0

    private func pageChip(_ index: Int, _ title: String, _ symbol: String) -> some View {
        let on = page == index
        return Label(title, systemImage: symbol)
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(.white.opacity(on ? 1 : 0.75))
            .padding(.horizontal, 14)
            .frame(height: 30)
            .background(Capsule().fill(.white.opacity(on ? 0.22 : 0)))
            .contentShape(Capsule())
            .hit("launcher.page.\(index)", click: { _ in withAnimation(.smooth(duration: 0.3)) { page = index } }, hover: true)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("launcher.page.\(index)")
            .accessibilityAddTraits(.isButton)
    }

    var body: some View {
        let desk = Desk.shared
        let q = Spotlight.fold(desk.searchText)
        let searching = !q.isEmpty
        let apps = page == 0 || searching ? AppID.allCases.filter { q.isEmpty || Spotlight.fold($0.name).contains(q) } : []
        let web = page == 1 || searching ? WebApp.matching(q, custom: desk.settings.customWebApps) : []
        let allPhone = page == 2 || searching ? PhoneApp.matching(q, in: desk.phoneApps) : []
        // Five rows a page: an iPhone can have a hundred apps or more.
        let perPage = 35
        let phonePages = max(1, Int((Double(allPhone.count) / Double(perPage)).rounded(.up)))
        let shownPage = min(phonePage, phonePages - 1)
        let phone = Array(allPhone.dropFirst(shownPage * perPage).prefix(searching ? 14 : perPage))
        let columns = 7
        ZStack(alignment: .top) {
            Backdrop(opacity: 0.55)
            // A darker, desaturated copy of the wallpaper (no full-screen blur: keeps 120 Hz).
            VStack(spacing: 22) {
                DeskSearchField(id: "launcher.search", text: desk.searchText, placeholder: "Buscar", target: .spotlight)
                    .frame(width: 260)
                    .liquidGlass(18)
                if !searching {
                    HStack(spacing: 6) {
                        pageChip(0, "Apps", "square.grid.3x3.fill")
                        pageChip(1, "Internet", "globe")
                        pageChip(2, "iPhone", "iphone")
                    }
                    .padding(4)
                    .liquidGlass(18)
                }
                Grid(horizontalSpacing: 0, verticalSpacing: 14) {
                    ForEach(0..<Int((Double(apps.count) / Double(columns)).rounded(.up)), id: \.self) { row in
                        GridRow {
                            ForEach(apps[(row * columns)..<min(apps.count, row * columns + columns)]) { app in
                                LauncherIcon(app: app)
                            }
                        }
                    }
                    // Ids apart from the app rows above (same container): with both lists showing, repeated
                    // ids would make SwiftUI drop rows.
                    ForEach((0..<Int((Double(web.count) / Double(columns)).rounded(.up))).map { 1000 + $0 }, id: \.self) { key in
                        let row = key - 1000
                        GridRow {
                            ForEach(web[(row * columns)..<min(web.count, row * columns + columns)]) { w in
                                LauncherWebIcon(app: w)
                            }
                        }
                    }
                    ForEach((0..<Int((Double(phone.count) / Double(columns)).rounded(.up))).map { 2000 + $0 }, id: \.self) { key in
                        let row = key - 2000
                        GridRow {
                            ForEach(phone[(row * columns)..<min(phone.count, row * columns + columns)]) { p in
                                LauncherPhoneIcon(app: p)
                            }
                        }
                    }
                }
                .frame(maxWidth: min(desk.size.width - 160, 940))
                .padding(.vertical, 26)
                .padding(.horizontal, 10)
                .liquidGlass(34)
                .id(searching ? -1 : page)
                .transition(.opacity.combined(with: .scale(scale: 0.97)))
                if apps.isEmpty && web.isEmpty && phone.isEmpty {
                    Text("Sin resultados").font(.system(size: 15, weight: .medium)).foregroundStyle(.white.opacity(0.7))
                }
                if page == 1 && !searching {
                    Text("Se abren en ventanas como en un ordenador y no cierran tu sesión. Clic derecho: abrir la app en el iPhone o ponerla en el escritorio.")
                        .font(.system(size: 12)).foregroundStyle(.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 560)
                }
                if page == 2 && !searching && phonePages > 1 {
                    HStack(spacing: 6) {
                        ForEach(0..<phonePages, id: \.self) { i in
                            Text("\(i + 1)")
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundStyle(.white.opacity(i == shownPage ? 1 : 0.6))
                                .frame(width: 30, height: 26)
                                .background(Capsule().fill(.white.opacity(i == shownPage ? 0.22 : 0)))
                                .contentShape(Rectangle())
                                .hit("launcher.phonePage.\(i)", click: { _ in withAnimation(.smooth(duration: 0.3)) { phonePage = i } }, hover: true)
                        }
                    }
                    .padding(4)
                    .liquidGlass(16)
                }
                if page == 2 && !searching {
                    Text("Las apps de verdad de tu iPhone: se abren en el iPhone y el monitor las muestra. Para volver al escritorio, vuelve a Mesa.")
                        .font(.system(size: 12)).foregroundStyle(.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: 560)
                }
                Spacer(minLength: 0)
                HStack(spacing: 8) {
                    ForEach(0..<3, id: \.self) { i in
                        Circle().fill(.white.opacity(page == i ? 1 : 0.35)).frame(width: 7, height: 7)
                            .padding(4)
                            .contentShape(Rectangle())
                            .hit("launcher.dot.\(i)", click: { _ in withAnimation(.smooth(duration: 0.3)) { page = i } })
                    }
                }
                .padding(.bottom, 30)
            }
            .padding(.top, 54)
            .hitLayer(DeskLayer.overlay + 1)
        }
        .environment(\.colorScheme, .dark)
        .onAppear { Desk.shared.loadPhoneApps() }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("launcher")
    }
}

private struct LauncherIcon: View {
    let app: AppID
    @State private var shown = false

    var body: some View {
        let id = "launcher.\(app.rawValue)"
        let hovered = Hovering.isHovered(id)
        VStack(spacing: 7) {
            AppIconView(app: app, size: 74)
                .scaleEffect(hovered ? (Desk.shared.pointer.pressed ? 0.94 : 1.08) : 1)
                .brightness(hovered && Desk.shared.pointer.pressed ? -0.12 : 0)
            Text(app.name).font(.system(size: 13)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.75)
                .shadow(color: .black.opacity(0.5), radius: 2, y: 1)
        }
        .frame(width: 118)
        .padding(.vertical, 6)
        // Icons float in one after another when «Todas las apps» opens.
        .opacity(shown ? 1 : 0)
        .scaleEffect(shown ? 1 : 0.7)
        .offset(y: shown ? 0 : 18)
        .onAppear {
            if Desk.shared.settings.reduceMotion { shown = true; return }
            let order = Double(AppID.allCases.firstIndex(of: app) ?? 0)
            withAnimation(.spring(duration: 0.5, bounce: 0.3).delay(min(0.4, order * 0.014))) { shown = true }
        }
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.white.opacity(hovered ? 0.12 : 0)))
        .animation(.spring(duration: 0.3, bounce: 0.4), value: hovered)
        .contentShape(Rectangle())
        .hit(id, click: { _ in Desk.shared.activateOrOpen(app) }, hover: true)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(.isButton)
    }
}

/// A web app in «Todas las apps»: click opens it in a window; right click offers the iPhone app.
private struct LauncherPhoneIcon: View {
    let app: PhoneApp

    var body: some View {
        let id = "launcher.phone.\(app.id)"
        let hovered = Hovering.isHovered(id)
        let desk = Desk.shared
        VStack(spacing: 7) {
            PhoneAppIcon(app: app, size: 74)
                .scaleEffect(hovered ? (desk.pointer.pressed ? 0.94 : 1.08) : 1)
            Text(app.name).font(.system(size: 13)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.75)
        }
        .frame(width: 118)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.white.opacity(hovered ? 0.12 : 0)))
        .animation(.spring(duration: 0.3, bounce: 0.4), value: hovered)
        .contentShape(Rectangle())
        .hit(id, click: { _ in desk.openPhoneApp(app.id) }, hover: true)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(.isButton)
    }
}

private struct LauncherWebIcon: View {
    let app: WebApp

    var body: some View {
        let id = "launcher.web.\(app.id)"
        let hovered = Hovering.isHovered(id)
        let desk = Desk.shared
        VStack(spacing: 7) {
            WebAppIcon(app: app, size: 74)
                .scaleEffect(hovered ? (desk.pointer.pressed ? 0.94 : 1.08) : 1)
            Text(app.name).font(.system(size: 13)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.75)
        }
        .frame(width: 118)
        .padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(.white.opacity(hovered ? 0.12 : 0)))
        .animation(.spring(duration: 0.3, bounce: 0.4), value: hovered)
        .contentShape(Rectangle())
        .hit(id, click: { _ in desk.openWebApp(app.id) }, rightClick: {
            var menu = [MenuEntry(title: "Abrir en una ventana", symbol: "macwindow") { desk.openWebApp(app.id) }]
            if app.scheme != nil {
                menu.append(MenuEntry(title: "Abrir la app en el iPhone", symbol: "iphone") { desk.closeOverlays(); desk.openOnPhone(app.id) })
            }
            menu.append(.divider)
            menu.append(MenuEntry(title: "Poner en el escritorio", symbol: "menubar.dock.rectangle") { desk.closeOverlays(); desk.pinWebAppToDesktop(app.id) })
            if app.isCustom {
                menu.append(.divider)
                menu.append(MenuEntry(title: "Quitar de Mesa", symbol: "trash", destructive: true) { desk.removeCustomWebApp(app.id) })
            }
            return menu
        }, hover: true)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Spotlight

struct SpotlightView: View {
    var body: some View {
        let desk = Desk.shared
        let results = desk.spotlightResults
        ZStack(alignment: .top) {
            Backdrop(opacity: 0.12)
            // macOS 26 Spotlight: a floating glass capsule, with the results in their own panel just below it.
            VStack(spacing: 8) {
                HStack(spacing: 10) {
                    Image(systemName: "magnifyingglass").font(.system(size: 20, weight: .medium)).foregroundStyle(.secondary)
                    DeskField(id: "spotlight.field", text: desk.searchText, placeholder: "Spotlight", target: .spotlight, font: .system(size: 21))
                }
                .padding(.horizontal, 20)
                .frame(height: 54)
                .deskGlassCapsule()
                // Spotlight floats over windows full of text. The veil goes *behind* the glass, so the glass lenses a
                // calm surface instead of refracting the words of the window underneath.
                .background(Capsule().fill(.background.opacity(0.8)))
                .softShadow(corner: 27, radius: 24, y: 12, opacity: 0.3)
                if !results.isEmpty {
                    VStack(spacing: 2) {
                        ForEach(Array(results.prefix(8).enumerated()), id: \.element.id) { i, r in
                            DeskRow(id: "spotlight.result.\(i)", selected: i == min(desk.spotlightIndex, results.count - 1), radius: 10, prominent: true, action: { desk.runSearchResult(r) }) {
                                HStack(spacing: 12) {
                                    resultIcon(r)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(r.title).font(.system(size: 14, weight: .semibold)).lineLimit(1)
                                        Text(r.subtitle).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
                                    }
                                    Spacer()
                                    if i == min(desk.spotlightIndex, results.count - 1) { Text("↩").font(.system(size: 12, weight: .bold)).foregroundStyle(.secondary) }
                                }
                            }
                        }
                    }
                    .padding(8)
                    .deskGlass(20)
                    .background(RoundedRectangle(cornerRadius: 20).fill(.background.opacity(0.8)))
                    .softShadow(corner: 20, radius: 24, y: 12, opacity: 0.3)
                    .transition(.opacity.combined(with: .offset(y: -6)))
                }
            }
            .frame(width: 640)
            .padding(.top, desk.size.height * 0.18)
            .hitLayer(DeskLayer.overlay + 1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("spotlight")
    }

    @ViewBuilder
    private func resultIcon(_ r: SearchResult) -> some View {
        if case .app(let app) = r.kind {
            AppIconView(app: app, size: 30)
        } else if case .webApp(let id) = r.kind, let w = Desk.shared.webApp(id) {
            WebAppIcon(app: w, size: 30)
        } else {
            Image(systemName: r.symbol)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 30, height: 30)
                .background(RoundedRectangle(cornerRadius: 8).fill(Color.accentColor.gradient))
        }
    }
}

// MARK: - Mission Control

struct MissionControlView: View {
    var body: some View {
        let desk = Desk.shared
        let frames = desk.wm.overviewFrames(in: DRect(x: 40, y: 170, width: desk.size.width - 80, height: desk.size.height - 210))
        ZStack(alignment: .topLeading) {
            Backdrop(opacity: 0.4, layer: DeskLayer.panel)
            SpacesBar()
                .frame(width: desk.size.width)
                .padding(.top, 40)
                .hitLayer(DeskLayer.overlay + 2)
            ForEach(frames, id: \.0) { id, f in
                if let w = desk.wm.window(id) {
                    MissionTile(window: w)
                        .frame(width: f.width, height: f.height + 26)
                        .offset(x: f.x, y: f.y)
                        .hitLayer(DeskLayer.overlay + 1)
                }
            }
            if frames.isEmpty {
                Text("No hay ventanas en este escritorio")
                    .font(.system(size: 18, weight: .medium))
                    .foregroundStyle(.white.opacity(0.7))
                    .frame(width: desk.size.width, height: desk.size.height)
                    .allowsHitTesting(false)
            }
        }
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("missioncontrol")
    }
}

/// Clickable slot over a shrunken window, with its title underneath. Drag it onto a desktop above to move it.
private struct MissionTile: View {
    let window: DesktopWindow

    var body: some View {
        let desk = Desk.shared
        let id = "mission.\(window.id.uuidString)"
        let hovered = Hovering.isHovered(id)
        VStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 12)
                .strokeBorder(Color.accentColor.opacity(hovered ? 0.9 : 0), lineWidth: 3)
                .frame(maxHeight: .infinity)
            HStack(spacing: 6) {
                AppIconView(app: window.app, size: 18)
                Text(window.title).font(.system(size: 12, weight: .semibold)).foregroundStyle(.white).lineLimit(1)
            }
        }
        .contentShape(Rectangle())
        .hit(id, click: { _ in
            withAnimation(.spring(duration: 0.45, bounce: 0.12)) {
                desk.overlay = nil
                desk.wm.focus(window.id)
            }
        }, drag: { phase in
            switch phase {
            case .began: break
            case .changed(let p, _):
                let target = spaceUnder(p)
                if target != desk.missionDragTarget { desk.missionDragTarget = target }
            case .ended(let p):
                if let s = spaceUnder(p), s != window.space {
                    withAnimation(.spring(duration: 0.4)) { desk.wm.moveWindow(window.id, toSpace: s) }
                }
                desk.missionDragTarget = nil
            }
        }, hover: true)
        .accessibilityElement()
        .accessibilityIdentifier("mission.window.\(window.app.rawValue)")
    }

    private func spaceUnder(_ p: CGPoint) -> Int? {
        let desk = Desk.shared
        for s in 0..<desk.wm.spaceCount {
            if let f = desk.hits.frame("space.\(s)"), f.contains(p) { return s }
        }
        return nil
    }
}

private struct SpacesBar: View {
    var body: some View {
        let desk = Desk.shared
        HStack(spacing: 18) {
            ForEach(0..<desk.wm.spaceCount, id: \.self) { s in
                let current = s == desk.wm.space
                let id = "space.\(s)"
                let hovered = Hovering.isHovered(id) || desk.missionDragTarget == s
                VStack(spacing: 6) {
                    ZStack {
                        WallpaperCanvas(wallpaper: desk.settings.currentWallpaper(hour: Calendar.current.component(.hour, from: .now)))
                        ForEach(desk.wm.windows(inSpace: s)) { w in
                            let k = 150 / max(1, desk.size.width)
                            RoundedRectangle(cornerRadius: 3)
                                .fill(w.app.tint.opacity(0.85))
                                .frame(width: w.frame.width * k, height: w.frame.height * k)
                                .position(x: w.frame.midX * k, y: w.frame.midY * k)
                        }
                    }
                    .frame(width: 150, height: 150 * desk.size.height / max(1, desk.size.width))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).strokeBorder(current ? Color.white : hovered ? Color.accentColor : .white.opacity(0.2), lineWidth: current || hovered ? 2.5 : 1))
                    .scaleEffect(hovered ? 1.05 : 1)
                    Text("Escritorio \(s + 1)").font(.system(size: 12, weight: .semibold)).foregroundStyle(.white)
                }
                .contentShape(Rectangle())
                .hit(id, click: { _ in
                    desk.goToSpace(s)
                    desk.closeOverlays()
                }, rightClick: {
                    desk.wm.spaceCount > 1 ? [MenuEntry(title: "Eliminar escritorio", symbol: "minus.circle", destructive: true) {
                        withAnimation(.spring(duration: 0.4)) { desk.wm.removeSpace(s) }
                    }] : []
                }, hover: true)
                .animation(.snappy(duration: 0.2), value: hovered)
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier(id)
            }
            if desk.wm.spaceCount < WindowManager.maxSpaces {
                Image(systemName: "plus")
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 70, height: 70)
                    .deskGlass(14)
                    .hit("space.add", click: { _ in withAnimation(.spring(duration: 0.4, bounce: 0.25)) { desk.wm.addSpace() } }, hover: true)
                    .accessibilityIdentifier("space.add")
            }
        }
        .padding(14)
        .deskGlass(20)
    }
}

// MARK: - App switcher (⌘Tab)

struct AppSwitcherView: View {
    @Namespace private var ring

    var body: some View {
        let desk = Desk.shared
        let apps = desk.wm.switcherApps
        let selected = desk.switcherIndex ?? 0
        VStack(spacing: 10) {
            HStack(spacing: 14) {
                ForEach(Array(apps.enumerated()), id: \.element) { i, app in
                    AppIconView(app: app, size: 74)
                        .padding(10)
                        .background {
                            if i == selected {
                                RoundedRectangle(cornerRadius: 18, style: .continuous)
                                    .fill(Color.white.opacity(0.22))
                                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(.white.opacity(0.35), lineWidth: 0.8))
                                    .matchedGeometryEffect(id: "ring", in: ring)
                            }
                        }
                        .scaleEffect(i == selected ? 1.06 : 1)
                        .animation(.spring(duration: 0.28, bounce: 0.3), value: selected)
                        .hit("switcher.\(app.rawValue)", click: { _ in desk.switcherIndex = nil; desk.activate(app) }, hover: true)
                }
            }
            if apps.indices.contains(selected) {
                Text(apps[selected].name).font(.system(size: 14, weight: .semibold)).foregroundStyle(.white)
                    .contentTransition(.interpolate)
                    .animation(.snappy, value: selected)
            }
        }
        .padding(18)
        .deskGlass(28)
        .frame(width: desk.size.width, height: desk.size.height)
        .hitLayer(DeskLayer.overlay + 3)
        .environment(\.colorScheme, .dark)
        .accessibilityIdentifier("switcher")
    }
}

// MARK: - Control Centre

struct ControlCenterView: View {
    var body: some View {
        let desk = Desk.shared
        let s = desk.services
        VStack(spacing: 10) {
            // macOS layout: a tall connectivity module on the left (rows, not tiles), Focus and two small squares on the right.
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    ccRow("cc.wifi", s.online ? "wifi" : "wifi.slash", "Wi‑Fi", s.networkName, on: s.online) {}
                    ccRow("cc.theme", desk.settings.theme == .dark ? "moon.stars.fill" : "sun.max.fill", "Aspecto", desk.settings.theme.title, on: desk.settings.theme == .dark) {
                        withAnimation(.smooth(duration: 0.5)) { desk.settings.theme = desk.settings.theme == .dark ? .light : .dark }
                    }
                    ccRow("cc.night", "sun.horizon.fill", "Luz nocturna", desk.settings.nightShift ? "Activada" : "Desactivada", on: desk.settings.nightShift) {
                        withAnimation(.smooth(duration: 0.8)) { desk.settings.nightShift.toggle() }
                    }
                }
                .padding(6)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .glassTile()
                VStack(spacing: 10) {
                    ccRow("cc.focus", "moon.fill", "Concentración", desk.settings.focusMode ? "No molestar" : "Desactivada", on: desk.settings.focusMode) {
                        withAnimation(.snappy) { desk.settings.focusMode.toggle() }
                    }
                    .padding(3)
                    .glassTile()
                    HStack(spacing: 10) {
                        ccSquare("cc.dock", "dock.rectangle", "Ocultar Dock", on: desk.settings.dockAutoHide) {
                            withAnimation(.spring(duration: 0.4)) {
                                desk.settings.dockAutoHide.toggle()
                                desk.dockHidden = desk.settings.dockAutoHide
                            }
                        }
                        ccSquare("cc.sounds", desk.settings.interfaceSounds ? "speaker.wave.2.fill" : "speaker.slash.fill", "Sonidos", on: desk.settings.interfaceSounds) {
                            withAnimation(.snappy) { desk.settings.interfaceSounds.toggle() }
                        }
                    }
                }
                .frame(maxWidth: .infinity)
            }
            .fixedSize(horizontal: false, vertical: true)
            // One module per slider, titled like macOS («Pantalla», «Sonido»…).
            VStack(alignment: .leading, spacing: 8) {
                Text("Atenuar pantalla").font(.system(size: 13, weight: .semibold))
                DeskSlider(id: "cc.dim", value: desk.settings.dimming, symbolLow: "sun.max", symbolHigh: "sun.min") { desk.settings.dimming = $0 }
            }
            .padding(12)
            .glassTile()
            VStack(alignment: .leading, spacing: 8) {
                Text("Puntero").font(.system(size: 13, weight: .semibold))
                DeskSlider(id: "cc.pointer", value: (desk.settings.pointerSize - 0.7) / 1.3, symbolLow: "cursorarrow", symbolHigh: "cursorarrow.rays") {
                    desk.settings.pointerSize = 0.7 + $0 * 1.3
                }
            }
            .padding(12)
            .glassTile()
            NowPlayingTile()
            HStack(spacing: 8) {
                DeskButton(id: "cc.screenshot", symbol: "camera.viewfinder", title: "Captura") { desk.closeOverlays(); desk.perform(.screenshot) }
                DeskButton(id: "cc.lock", symbol: "lock.fill", title: "Bloquear") { desk.closeOverlays(); desk.perform(.lock) }
                DeskButton(id: "cc.tile", symbol: "rectangle.split.2x2", title: "Ordenar") { desk.closeOverlays(); desk.perform(.tileAll) }
            }
        }
        .padding(12)
        .frame(width: 340)
        .liquidGlass(26, clear: false)
        .hitLayer(DeskLayer.panel)
        .frame(width: desk.size.width - 10, alignment: .trailing)
        .padding(.top, Desk.menuBarHeight + 6)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("controlcenter")
    }

    private func ccCircle(_ symbol: String, on: Bool, size: CGFloat = 28) -> some View {
        // macOS: flat accent disc when on, a quiet grey one when off (no glow).
        Image(systemName: symbol)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(on ? .white : .primary)
            .frame(width: size, height: size)
            .background(Circle().fill(on ? AnyShapeStyle(Color.accentColor) : AnyShapeStyle(Color.primary.opacity(0.12))))
            .symbolEffect(.bounce, value: on)
    }

    private func ccRow(_ id: String, _ symbol: String, _ title: String, _ subtitle: String, on: Bool, action: @escaping () -> Void) -> some View {
        HStack(spacing: 9) {
            ccCircle(symbol, on: on)
            VStack(alignment: .leading, spacing: 0) {
                Text(title).font(.system(size: 13, weight: .semibold)).lineLimit(1).minimumScaleFactor(0.8)
                Text(subtitle).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 0)
        }
        .padding(5)
        .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(Hovering.isHovered(id) ? 0.08 : 0)))
        .contentShape(Rectangle())
        .hit(id, click: { _ in action() }, hover: true)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }

    private func ccSquare(_ id: String, _ symbol: String, _ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        VStack(spacing: 4) {
            ccCircle(symbol, on: on, size: 30)
            Text(title).font(.system(size: 10, weight: .medium)).lineLimit(1).minimumScaleFactor(0.7)
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 4)
        .frame(maxWidth: .infinity)
        .glassTile(highlighted: Hovering.isHovered(id))
        .contentShape(Rectangle())
        .hit(id, click: { _ in action() }, hover: true)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
    }
}

struct NowPlayingTile: View {
    var compact = false

    var body: some View {
        let desk = Desk.shared
        let s = desk.services
        HStack(spacing: 10) {
            Group {
                if let art = s.artwork {
                    Image(uiImage: art).resizable().scaledToFill()
                } else {
                    LinearGradient(colors: [AppID.music.tint, .purple], startPoint: .topLeading, endPoint: .bottomTrailing)
                        .overlay(Image(systemName: "music.note").font(.system(size: 18, weight: .bold)).foregroundStyle(.white))
                }
            }
            .frame(width: 44, height: 44)
            .clipShape(RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text(s.nowPlayingTitle).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                Text(s.nowPlayingArtist).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer(minLength: 4)
            DeskButton(id: "np.prev", symbol: "backward.fill") { s.previousTrack() }
            DeskButton(id: "np.play", symbol: s.isPlaying ? "pause.fill" : "play.fill") { s.togglePlayback() }
            DeskButton(id: "np.next", symbol: "forward.fill") { s.nextTrack() }
        }
        .padding(10)
        .glassTile()
    }
}

// MARK: - Notification Centre

struct NotificationCenterView: View {
    var body: some View {
        let desk = Desk.shared
        VStack(alignment: .leading, spacing: 12) {
            TimelineView(ClockSchedule(seconds: false)) { ctx in
                VStack(alignment: .leading, spacing: 2) {
                    Text(DeskDate.time(ctx.date)).font(.system(size: 40, weight: .bold, design: .rounded)).monospacedDigit()
                    Text(DeskDate.long(ctx.date)).font(.system(size: 14, weight: .medium)).foregroundStyle(.secondary)
                }
            }
            HStack {
                Text("Notificaciones").font(.system(size: 14, weight: .bold))
                Spacer()
                if !desk.notifications.isEmpty {
                    DeskButton(id: "nc.clear", symbol: "xmark", title: "Borrar") { withAnimation(.smooth) { desk.notifications = [] } }
                }
            }
            if desk.notifications.isEmpty {
                Text("Sin notificaciones").font(.system(size: 13)).foregroundStyle(.secondary).frame(maxWidth: .infinity).padding(.vertical, 18)
                    .glassTile()
            } else {
                VStack(spacing: 8) {
                    ForEach(desk.notifications.prefix(6)) { n in NotificationCard(notification: n) }
                }
            }
            Text("Widgets").font(.system(size: 14, weight: .bold)).padding(.top, 4)
            HStack(spacing: 10) {
                WidgetCard(widget: .calendar)
                WidgetCard(widget: .weather)
            }
            WidgetCard(widget: .reminders, wide: true)
            Spacer(minLength: 0)
        }
        .padding(16)
        .frame(width: 360)
        .frame(maxHeight: .infinity, alignment: .top)
        .liquidGlass(26, clear: false)
        .padding(.top, Desk.menuBarHeight + 6)
        .padding(.bottom, 10)
        .padding(.trailing, 10)
        .hitLayer(DeskLayer.panel)
        .frame(width: desk.size.width, height: desk.size.height, alignment: .topTrailing)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("notificationcenter")
    }
}

struct NotificationCard: View {
    let notification: DesktopNotification

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            AppIconView(app: notification.app, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(notification.title).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    Spacer()
                    Text(DeskDate.relative(notification.date)).font(.system(size: 11)).foregroundStyle(.secondary)
                }
                if Desk.shared.settings.notificationPreviews {
                    Text(notification.body).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(2)
                }
            }
        }
        .padding(10)
        .deskGlass(16)
        .hit("notification.\(notification.id.uuidString)", click: { _ in
            Desk.shared.closeOverlays()
            Desk.shared.activateOrOpen(notification.app)
        }, hover: true)
    }
}

// MARK: - Banners

struct BannerLayer: View {
    var body: some View {
        let desk = Desk.shared
        if let n = desk.banner {
            NotificationCard(notification: n)
                .overlay(alignment: .bottom) { BannerCountdown(seconds: desk.settings.bannerSeconds) }
                .frame(width: 340)
                .softShadow(corner: 16, radius: 18, y: 10, opacity: 0.3)
                .padding(.top, Desk.menuBarHeight + 10)
                .padding(.trailing, 12)
                .frame(width: desk.size.width, alignment: .topTrailing)
                .hitLayer(DeskLayer.panel + 1)
                .transition(.move(edge: .trailing).combined(with: .opacity))
                .id(n.id)
                .accessibilityIdentifier("banner")
        }
    }
}

/// A hairline at the bottom of a banner that shrinks until the banner goes away.
private struct BannerCountdown: View {
    let seconds: Double
    @State private var left = 1.0

    var body: some View {
        GeometryReader { geo in
            Capsule()
                .fill(Color.accentColor.opacity(0.7))
                .frame(width: max(0, (geo.size.width - 32) * left), height: 2)
                .frame(maxWidth: .infinity)
        }
        .frame(height: 2)
        .padding(.bottom, 4)
        .allowsHitTesting(false)
        .onAppear { withAnimation(.linear(duration: seconds)) { left = 0 } }
    }
}

// MARK: - Context menu

struct ContextMenuLayer: View {
    var body: some View {
        let desk = Desk.shared
        if let menu = desk.contextMenu {
            let height = CGFloat(menu.entries.reduce(0) { $0 + ($1.divider ? 9 : 25) }) + 10
            let x = min(menu.location.x + 2, desk.size.width - 326)
            let y = min(menu.location.y + 2, desk.size.height - height - 6)
            MenuPanel(entries: menu.entries, idPrefix: "context") { desk.contextMenu = nil }
                .offset(x: x, y: y)
                .hitLayer(DeskLayer.menu)
                .transition(.scale(scale: 0.92, anchor: .topLeading).combined(with: .opacity))
                .id(menu.id)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("contextmenu")
        }
    }
}

// MARK: - Shortcuts, about, wallpaper picker

struct ShortcutsView: View {
    var body: some View {
        let desk = Desk.shared
        ZStack {
            Backdrop()
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Label("Atajos de teclado", systemImage: "command").font(.system(size: 20, weight: .bold))
                    Spacer()
                    DeskButton(id: "shortcuts.close", symbol: "xmark") { desk.closeOverlays() }
                }
                HStack(alignment: .top, spacing: 28) {
                    ForEach(Shortcuts.groups, id: \.self) { group in
                        VStack(alignment: .leading, spacing: 6) {
                            Text(group).font(.system(size: 13, weight: .bold)).foregroundStyle(Color.accentColor)
                            ForEach(Shortcuts.all.filter { $0.group == group }, id: \.self) { s in
                                HStack {
                                    Text(s.title).font(.system(size: 12))
                                    Spacer(minLength: 12)
                                    Text(s.combo.label)
                                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                                        .padding(.horizontal, 6).padding(.vertical, 2)
                                        .background(RoundedRectangle(cornerRadius: 5).fill(Color.primary.opacity(0.1)))
                                }
                                .frame(width: 230)
                            }
                        }
                    }
                }
                Text("También: ⌘1 a ⌘9 abren las apps del Dock por orden. Sin teclado físico, usa la barra de atajos del iPhone.")
                    .font(.system(size: 12)).foregroundStyle(.secondary)
            }
            .padding(22)
            .deskGlass(24)
            .softShadow(corner: 24, radius: 30, y: 16, opacity: 0.35)
            .hitLayer(DeskLayer.overlay + 1)
        }
        .frame(width: desk.size.width, height: desk.size.height)
        .accessibilityIdentifier("shortcuts")
    }
}

struct AboutView: View {
    var body: some View {
        let desk = Desk.shared
        ZStack {
            Backdrop()
            VStack(spacing: 12) {
                Image(systemName: "square.on.square.squareshape.controlhandles")
                    .font(.system(size: 54, weight: .bold))
                    .foregroundStyle(LinearGradient(colors: Palette.brand, startPoint: .top, endPoint: .bottom))
                    .symbolEffect(.bounce, value: desk.overlay)
                Text("Mesa").font(.system(size: 26, weight: .bold))
                Text("Versión 1.0 · Modo escritorio para iPhone").font(.system(size: 13)).foregroundStyle(.secondary)
                Grid(alignment: .leading, horizontalSpacing: 14, verticalSpacing: 6) {
                    GridRow { Text("Pantalla").foregroundStyle(.secondary); Text("\(Int(desk.size.width)) × \(Int(desk.size.height)) puntos") }
                    GridRow { Text("Conexión").foregroundStyle(.secondary); Text(desk.externalConnected ? desk.externalName : "Vista previa en el iPhone") }
                    GridRow { Text("Ventanas").foregroundStyle(.secondary); Text("\(desk.windows.windowCount) abiertas en \(desk.windows.spaceCount) escritorios") }
                    GridRow { Text("Batería").foregroundStyle(.secondary); Text(desk.services.batteryText) }
                }
                .font(.system(size: 13))
                DeskButton(id: "about.close", title: "Cerrar", prominent: true) { desk.closeOverlays() }
            }
            .padding(28)
            .frame(width: 380)
            .deskGlass(26)
            .hitLayer(DeskLayer.overlay + 1)
        }
        .frame(width: desk.size.width, height: desk.size.height)
        .accessibilityIdentifier("about")
    }
}

struct WallpaperPickerView: View {
    var body: some View {
        let desk = Desk.shared
        ZStack {
            Backdrop(opacity: 0.25)
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Text("Fondo de escritorio").font(.system(size: 18, weight: .bold))
                    Spacer()
                    DeskButton(id: "wallpaper.close", symbol: "xmark") { desk.closeOverlays() }
                }
                WallpaperGrid()
            }
            .padding(20)
            .frame(width: 640)
            .deskGlass(24)
            .hitLayer(DeskLayer.overlay + 1)
        }
        .frame(width: desk.size.width, height: desk.size.height)
        .accessibilityIdentifier("wallpaperpicker")
    }
}

struct WallpaperGrid: View {
    var columns = 3

    var body: some View {
        let desk = Desk.shared
        let options: [(Int, Wallpaper)] = [(-1, Wallpaper.dynamic(hour: Calendar.current.component(.hour, from: .now)))] + Wallpaper.presets.enumerated().map { ($0.offset, $0.element) }
        Grid(horizontalSpacing: 12, verticalSpacing: 12) {
            ForEach(0..<Int((Double(options.count) / Double(columns)).rounded(.up)), id: \.self) { row in
                GridRow {
                    ForEach(options[(row * columns)..<min(options.count, row * columns + columns)], id: \.0) { index, wp in
                        let on = desk.settings.wallpaper == index
                        VStack(spacing: 5) {
                            WallpaperCanvas(wallpaper: wp)
                                .frame(height: 90)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(on ? Color.accentColor : .white.opacity(0.15), lineWidth: on ? 3 : 1))
                            Text(index == -1 ? "Dinámico" : wp.name).font(.system(size: 12, weight: on ? .bold : .regular))
                        }
                        .contentShape(Rectangle())
                        .hit("wallpaper.\(index)", click: { _ in withAnimation(.smooth(duration: 0.8)) { desk.settings.wallpaper = index; desk.settings.wallpaperFile = nil } }, hover: true)
                        .accessibilityElement(children: .combine)
                        .accessibilityIdentifier("wallpaper.\(index)")
                    }
                }
            }
        }
    }
}

// MARK: - Lock screen / screen saver

struct LockScreenView: View {
    var body: some View {
        let desk = Desk.shared
        // The lock screen shows hours and minutes: redrawing it (wallpaper included) once a minute is enough.
        TimelineView(ClockSchedule(seconds: false)) { ctx in
            ZStack {
                WallpaperCanvas(wallpaper: Wallpaper.dynamic(hour: Calendar.current.component(.hour, from: ctx.date)))
                    .scaleEffect(1.1)
                Color.black.opacity(0.25)
                VStack(spacing: 6) {
                    Text(DeskDate.long(ctx.date)).font(.system(size: 22, weight: .semibold)).foregroundStyle(.white.opacity(0.85))
                    Text(DeskDate.time(ctx.date))
                        .font(.system(size: 120, weight: .bold, design: .rounded))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                        .contentTransition(.numericText())
                    Spacer().frame(height: 30)
                    VStack(spacing: 8) {
                        Image(systemName: "person.crop.circle.fill")
                            .font(.system(size: 54))
                            .foregroundStyle(.white.opacity(0.9), .white.opacity(0.25))
                        Text(desk.settings.computerName).font(.system(size: 15, weight: .semibold)).foregroundStyle(.white)
                    }
                    Spacer().frame(height: 16)
                    Label("Toca el trackpad del iPhone para volver", systemImage: "hand.tap")
                        .font(.system(size: 15, weight: .medium))
                        .foregroundStyle(.white.opacity(0.8))
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .deskGlassCapsule()
                }
            }
        }
        .contentShape(Rectangle())
        .hit("lock", click: { _ in desk.noteActivity() })
        .hitLayer(DeskLayer.lock)
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("lockscreen")
    }
}

// MARK: - Vista rápida

/// Space bar on a selected file: a floating glass panel with its preview, like Quick Look.
struct QuickLookPanel: View {
    let url: URL

    var body: some View {
        let desk = Desk.shared
        let kind = FileKind(name: url.lastPathComponent)
        let width = min(desk.size.width * 0.6, 820), height = min(desk.size.height * 0.68, 560)
        ZStack {
            Color.black.opacity(0.001)
                .hit("quicklook.backdrop", click: { _ in withAnimation(.spring(duration: 0.3)) { desk.quickLookFile = nil } })
            VStack(spacing: 0) {
                HStack(spacing: 10) {
                    DeskButton(id: "quicklook.close", symbol: "xmark") { withAnimation(.spring(duration: 0.3)) { desk.quickLookFile = nil } }
                    Image(systemName: kind.symbol).foregroundStyle(AppID.files.tint)
                    Text(url.lastPathComponent).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                    Spacer()
                    Text("\(kind.title) · \(DeskServices.size(of: url))").font(.system(size: 11)).foregroundStyle(.secondary)
                    DeskButton(id: "quicklook.open", symbol: "arrow.up.forward.app", title: "Abrir") {
                        desk.quickLookFile = nil
                        desk.openFile(named: url.lastPathComponent)
                    }
                }
                .padding(10)
                Group {
                    switch kind {
                    case .image:
                        FileImage(url: url, maxPixel: 1800).padding(12)
                    case .pdf:
                        PDFViewer(url: url).clipShape(RoundedRectangle(cornerRadius: 10)).padding(12).allowsHitTesting(false)
                    case .text:
                        DeskScroll(id: "quicklook.text") {
                            FileText(url: url)
                                .font(.system(size: 13, design: .monospaced))
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(16)
                        }
                    default:
                        DeskEmpty(symbol: kind.symbol, title: url.lastPathComponent, message: "Pulsa «Abrir» para verlo en su app.")
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(width: width, height: height)
            .liquidGlass(26, clear: false)
            .environment(\.colorScheme, .dark)
            .hitLayer(DeskLayer.overlay + 2)
        }
        .frame(width: desk.size.width, height: desk.size.height)
        .hitLayer(DeskLayer.overlay)
    }
}
