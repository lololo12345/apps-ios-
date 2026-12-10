import SwiftUI

/// Inicio: connection status, how to connect, quick actions and the apps to open on the desktop.
struct HomeView: View {
    @Binding var tab: AppTab
    @Environment(AppModel.self) private var model
    @State private var taps = 0
    @State private var connecting = LaunchOptions.arguments.contains("-connectSheet")
    @State private var addingApp = LaunchOptions.arguments.contains("-addApp")
    @State private var allPhoneApps = LaunchOptions.arguments.contains("-phoneApps")

    var body: some View {
        let desk = Desk.shared
        NavigationStack {
            ScrollView {
                GlassEffectContainer(spacing: 16) {
                    VStack(alignment: .leading, spacing: 16) {
                        hero(desk).appearAnimation(order: 0)
                        stats(desk).appearAnimation(order: 1)
                        actions(desk).appearAnimation(order: 2)
                        apps(desk).appearAnimation(order: 3)
                        phoneApps(desk).appearAnimation(order: 4)
                        webApps(desk).appearAnimation(order: 5)
                        if !desk.externalConnected { howTo.appearAnimation(order: 6) }
                    }
                }
                .padding(.horizontal, Metrics.gutter)
                .padding(.bottom, 24)
            }
            .screenBackground(glow: desk.externalConnected ? Palette.secondary : Palette.accent)
            .navigationTitle("Mesa")
            .sensoryFeedback(.impact(weight: .light), trigger: taps) { _, _ in model.hapticsOn }
            .sheet(isPresented: $connecting) { ConnectScreenSheet() }
            .sheet(isPresented: $addingApp) { AddWebAppSheet() }
            .sheet(isPresented: $allPhoneApps) { PhoneAppsSheet() }
        }
    }

    private func hero(_ desk: Desk) -> some View {
        let tint = desk.externalConnected ? Color.green : Palette.accent
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 12) {
                IconBadge(systemImage: desk.externalConnected ? "display" : "display.trianglebadge.exclamationmark", tint: tint, size: 50)
                    .symbolEffect(.pulse, isActive: !desk.externalConnected)
                VStack(alignment: .leading, spacing: 3) {
                    Text(desk.externalConnected ? "Pantalla conectada" : "Sin pantalla")
                        .font(.caption.weight(.heavy))
                        .textCase(.uppercase)
                        .foregroundStyle(tint.ink)
                    Text(desk.externalConnected
                         ? "\(desk.externalName). El escritorio está en el monitor: usa el iPhone como trackpad y teclado."
                         : "Conecta el iPhone a un monitor o a una tele, o prueba el escritorio aquí mismo.")
                        .font(.system(.title3, design: .rounded, weight: .bold))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("home.status")
            HStack(spacing: 10) {
                if desk.externalConnected {
                    Button {
                        taps += 1
                        tab = .trackpad
                    } label: {
                        Label("Trackpad", systemImage: "rectangle.and.hand.point.up.left.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glassProminent)
                    .accessibilityIdentifier("home.trackpad")
                    Button {
                        taps += 1
                        tab = .keyboard
                    } label: {
                        Label("Teclado", systemImage: "keyboard.fill").frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.glass)
                } else {
                    VStack(spacing: 10) {
                        Button {
                            taps += 1
                            connecting = true
                        } label: {
                            Label("Conectar pantalla por AirPlay", systemImage: "airplayvideo").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glassProminent)
                        .accessibilityIdentifier("home.connect")
                        Button {
                            taps += 1
                            desk.previewOpen = true
                        } label: {
                            Label("Abrir el escritorio aquí", systemImage: "macwindow.on.rectangle").frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.glass)
                        .accessibilityIdentifier("home.preview")
                    }
                }
            }
            .controlSize(.large)
        }
        .heroCard(tint: tint)
    }

    private func stats(_ desk: Desk) -> some View {
        HStack(spacing: 10) {
            StatTile(value: "\(desk.windows.windowCount)", label: desk.windows.windowCount == 1 ? "ventana" : "ventanas", systemImage: "macwindow")
            StatTile(value: "\(desk.windows.space + 1)/\(desk.windows.spaceCount)", label: "escritorio", systemImage: "rectangle.split.3x1")
            StatTile(value: desk.services.batteryText, label: "batería", systemImage: desk.services.batterySymbol)
        }
    }

    private func actions(_ desk: Desk) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Acciones rápidas", subtitle: "Se hacen en el escritorio al momento.")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 96), spacing: 10)], spacing: 10) {
                quick("Apps", "square.grid.3x3.fill", .launcher, desk)
                quick("Ventanas", "rectangle.3.group.fill", .missionControl, desk)
                quick("Buscar", "magnifyingglass", .spotlight, desk)
                quick("Escritorio", "menubar.dock.rectangle", .showDesktop, desk)
                quick("Ordenar", "square.grid.2x2.fill", .tileAll, desk)
                quick("Captura", "camera.viewfinder", .screenshot, desk)
                quick("Centro", "switch.2", .controlCenter, desk)
                quick("Avisos", "bell.badge.fill", .notificationCenter, desk)
                quick("Bloquear", "lock.fill", .lock, desk)
            }
        }
        .card()
    }

    private func quick(_ title: String, _ symbol: String, _ action: DesktopAction, _ desk: Desk) -> some View {
        Button {
            taps += 1
            desk.perform(action)
        } label: {
            VStack(spacing: 6) {
                Image(systemName: symbol).font(.title3)
                Text(title).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 56)
        }
        .buttonStyle(.glass)
        .accessibilityIdentifier("home.action.\(action)")
    }

    private func apps(_ desk: Desk) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Abrir en el escritorio", subtitle: "\(AppID.allCases.count - 1) apps pensadas para pantalla grande.")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 70), spacing: 8)], spacing: 14) {
                ForEach(AppID.allCases.filter { $0 != .trash }, id: \.self) { app in
                    Button {
                        taps += 1
                        desk.activateOrOpen(app)
                    } label: {
                        VStack(spacing: 5) {
                            AppIconView(app: app, size: 50)
                                .overlay(alignment: .bottom) {
                                    if desk.windows.isRunning(app) {
                                        Circle().fill(.primary).frame(width: 5, height: 5).offset(y: 8)
                                    }
                                }
                            Text(app.name).font(.caption2.weight(.medium)).lineLimit(1).minimumScaleFactor(0.75)
                                .padding(.top, 3)
                        }
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityIdentifier("home.app.\(app.rawValue)")
                }
            }
        }
        .card()
    }

    /// The real apps of the iPhone: they open on the iPhone and the monitor shows them.
    private func phoneApps(_ desk: Desk) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Apps del iPhone", subtitle: "Todas tus apps de verdad. Se abren y el monitor las muestra; vuelve a Mesa para el escritorio.")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 70), spacing: 8)], spacing: 14) {
                ForEach(desk.phoneApps.prefix(11)) { app in
                    Button {
                        taps += 1
                        desk.openPhoneApp(app.id)
                    } label: {
                        VStack(spacing: 5) {
                            PhoneAppIcon(app: app, size: 50)
                            Text(app.name).font(.caption2.weight(.medium)).lineLimit(1).minimumScaleFactor(0.75)
                                .padding(.top, 3)
                        }
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityIdentifier("home.phone.\(app.id)")
                }
                Button {
                    taps += 1
                    allPhoneApps = true
                } label: {
                    VStack(spacing: 5) {
                        Image(systemName: "square.grid.3x3.fill")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(Palette.secondary.ink)
                            .frame(width: 50, height: 50)
                            .glassEffect(.regular.tint(Palette.secondary.opacity(0.2)), in: .rect(cornerRadius: 12))
                        Text("Todas").font(.caption2.weight(.medium)).lineLimit(1)
                            .padding(.top, 3)
                    }
                }
                .buttonStyle(PressableStyle())
                .accessibilityIdentifier("home.phone.all")
            }
        }
        .card()
        .onAppear { desk.loadPhoneApps() }
    }

    /// WhatsApp, Instagram, YouTube… and any site the person adds: tap opens it in a window on the monitor,
    /// hold for the real iPhone app. (iOS lets no app show another app inside it.)
    private func webApps(_ desk: Desk) -> some View {
        let all = WebApp.catalog + desk.settings.customWebApps
        return VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Apps de Internet", subtitle: "Se abren en una ventana del escritorio. Mantén pulsado para abrir la app del iPhone.")
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 70), spacing: 8)], spacing: 14) {
                ForEach(all) { app in
                    Button {
                        taps += 1
                        desk.openWebApp(app.id)
                        if !desk.externalConnected { desk.previewOpen = true }
                    } label: {
                        VStack(spacing: 5) {
                            WebAppIcon(app: app, size: 50)
                            Text(app.name).font(.caption2.weight(.medium)).lineLimit(1).minimumScaleFactor(0.75)
                                .padding(.top, 3)
                        }
                    }
                    .buttonStyle(PressableStyle())
                    .contextMenu {
                        Button("Abrir en el escritorio", systemImage: "macwindow") {
                            desk.openWebApp(app.id)
                            if !desk.externalConnected { desk.previewOpen = true }
                        }
                        if app.scheme != nil {
                            Button("Abrir la app del iPhone", systemImage: "iphone") { desk.openOnPhone(app.id) }
                        }
                        Button("Poner en el escritorio", systemImage: "menubar.dock.rectangle") { desk.pinWebAppToDesktop(app.id) }
                        if app.isCustom {
                            Button("Quitar de Mesa", systemImage: "trash", role: .destructive) { desk.removeCustomWebApp(app.id) }
                        }
                    }
                    .accessibilityIdentifier("home.web.\(app.id)")
                }
                Button {
                    taps += 1
                    addingApp = true
                } label: {
                    VStack(spacing: 5) {
                        Image(systemName: "plus")
                            .font(.system(size: 22, weight: .semibold))
                            .foregroundStyle(Palette.accent.ink)
                            .frame(width: 50, height: 50)
                            .glassEffect(.regular.tint(Palette.accent.opacity(0.2)), in: .rect(cornerRadius: 12))
                        Text("Añadir").font(.caption2.weight(.medium)).lineLimit(1)
                            .padding(.top, 3)
                    }
                }
                .buttonStyle(PressableStyle())
                .accessibilityIdentifier("home.web.add")
            }
        }
        .card()
    }

    private var howTo: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Cómo conectarlo")
            step("cable.connector", "Cable USB-C a HDMI o USB-C a USB-C", "Los iPhone con USB-C mandan imagen por cable. Con Lightning hace falta el adaptador AV digital.")
            step("airplayvideo", "AirPlay", "Centro de control → Duplicar pantalla → tu Apple TV o tele compatible.")
            step("rectangle.and.hand.point.up.left", "Y a trabajar", "Mesa detecta la pantalla y pone allí el escritorio. El iPhone pasa a ser trackpad y teclado.")
        }
        .card()
    }

    private func step(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            IconBadge(systemImage: symbol, tint: Palette.secondary, size: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.bold))
                Text(detail).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// The desktop on the iPhone itself, for trying Mesa without a monitor. Touches act as the pointer.
struct PreviewScreen: View {
    var body: some View {
        let desk = Desk.shared
        GeometryReader { geo in
            let landscape = geo.size.width > geo.size.height
            let canvasW: CGFloat = landscape ? 1280 : 900
            let scale = geo.size.width / canvasW
            let canvas = CGSize(width: canvasW, height: (geo.size.height / scale).rounded())
            DesktopView(canvas: canvas, directTouch: true)
                .scaleEffect(scale, anchor: .topLeading)
                .frame(width: geo.size.width, height: geo.size.height, alignment: .topLeading)
                .overlay(alignment: .top) {
                    Button {
                        desk.previewOpen = false
                    } label: {
                        Label("Salir", systemImage: "xmark")
                            .font(.caption.weight(.bold))
                            .padding(.horizontal, 6)
                    }
                    .buttonStyle(.glass)
                    .controlSize(.small)
                    .padding(.top, 2)
                    .accessibilityIdentifier("preview.close")
                }
        }
        .background(Color.black.ignoresSafeArea())
        .persistentSystemOverlays(.hidden)
        .statusBarHidden()
    }
}
