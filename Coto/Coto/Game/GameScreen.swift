import SwiftUI

/// The game: the 3D world full screen, with the HUD and panels on top in SwiftUI glass (portrait).
struct GameScreen: View {
    @Environment(AppModel.self) private var app
    @Bindable var game: GameModel
    @State private var world: World3D?
    @State private var zoneBanner: Zone?
    @State private var pinchStart = 1.0

    var body: some View {
        ZStack {
            if let world {
                WorldView(world: world)
                    .id(ObjectIdentifier(world))
                    .ignoresSafeArea()
                    .accessibilityHidden(true)
            }
            if game.loading {
                LoadingView().transition(.opacity)
            } else if game.started {
                Joystick(game: game)
                    .simultaneousGesture(
                        MagnifyGesture()
                            .onChanged { value in game.zoom = min(1.45, max(0.7, pinchStart / value.magnification)) }
                            .onEnded { _ in pinchStart = game.zoom }
                    )
                HUD(game: game)
                    .transition(.opacity)
                if let zoneBanner {
                    ZoneBanner(zone: zoneBanner)
                        .transition(.scale(scale: 0.9).combined(with: .opacity))
                        .allowsHitTesting(false)
                }
            } else {
                TitleScreen(game: game).transition(.opacity)
            }
            if game.showCreator && game.started {
                ZStack {
                    Color.black.opacity(0.55).ignoresSafeArea()
                    CharacterCreator(game: game) { withAnimation(.smooth) { game.showCreator = false } }
                }
                .transition(.opacity)
            }
            if let panel = game.panel {
                PanelHost(game: game, panel: panel)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if let report = game.offline, game.started, game.panel == nil {
                OfflineCard(report: report) { withAnimation(.smooth) { game.offline = nil } }
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
            } else if let celebration = game.celebration {
                CelebrationCard(celebration: celebration) { withAnimation(.smooth) { game.celebration = nil } }
                    .transition(.scale(scale: 0.85).combined(with: .opacity))
            }
            if LaunchOptions.isUITesting {
                Text(game.debugPosition)
                    .font(.system(size: 1))
                    .opacity(0.01)
                    .accessibilityIdentifier("debug.position")
                    .allowsHitTesting(false)
            }
        }
        .task {
            guard world == nil else { return }
            await buildWorld()
        }
        .onChange(of: game.generation) {
            world?.stop()
            world = nil
            Task { await buildWorld() }
        }
        .onChange(of: game.quality) { world?.applyQuality() }
        .animation(.smooth(duration: 0.3), value: game.panel)
        .animation(.smooth(duration: 0.35), value: game.started)
        .animation(.smooth(duration: 0.4), value: game.loading)
        .sensoryFeedback(.impact(weight: .light, intensity: 0.55), trigger: game.hapticsTick) { _, _ in app.hapticsOn }
        .sensoryFeedback(.impact(weight: .medium, intensity: 0.7), trigger: game.coinTick) { _, _ in app.hapticsOn }
        .sensoryFeedback(.impact(weight: .heavy), trigger: game.hurtTick) { _, _ in app.hapticsOn }
        .onChange(of: game.zone) { _, zone in
            guard let zone else { return }
            withAnimation(.spring(duration: 0.5)) { zoneBanner = zone }
            Task {
                try? await Task.sleep(for: .seconds(2.0))
                withAnimation(.smooth) { if zoneBanner == zone { zoneBanner = nil } }
            }
        }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
    }

    private func buildWorld() async {
        // Unit tests run inside the app: they never look at the world, so do not build it.
        if ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil && !LaunchOptions.isUITesting { return }
        game.loading = true
        try? await Task.sleep(for: .milliseconds(60))
        let fresh = World3D(model: game)
        fresh.build()
        world = fresh
    }
}

struct LoadingView: View {
    var body: some View {
        ZStack {
            LinearGradient(colors: [Color(hex: 0x3A2A16), Color(hex: 0x120C06)], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            RadialGradient(colors: [Palette.accent.opacity(0.35), .clear], center: .center, startRadius: 10, endRadius: 260).ignoresSafeArea()
            VStack(spacing: 14) {
                Image(systemName: "crown.fill")
                    .font(.system(size: 48, weight: .bold))
                    .foregroundStyle(LinearGradient(colors: [Color(hex: 0xFFE29A), Palette.accent], startPoint: .top, endPoint: .bottom))
                    .symbolEffect(.pulse, options: .repeating)
                Text("Preparando el coto…")
                    .font(.system(.headline, design: .rounded, weight: .bold))
                    .foregroundStyle(.white)
            }
        }
        .accessibilityIdentifier("loading")
    }
}

// MARK: - Joystick

/// Floating stick: touch anywhere, the stick appears under the thumb.
struct Joystick: View {
    let game: GameModel
    @State private var origin: CGPoint?
    @State private var knob: CGSize = .zero
    private let radius: CGFloat = 56

    var body: some View {
        GeometryReader { proxy in
            Color.clear
                .contentShape(.rect)
                .gesture(
                    DragGesture(minimumDistance: 0, coordinateSpace: .named("stick"))
                        .onChanged { value in
                            if origin == nil { origin = value.startLocation }
                            var dx = value.translation.width, dy = value.translation.height
                            let length = hypot(dx, dy)
                            if length > radius { dx *= radius / length; dy *= radius / length }
                            knob = CGSize(width: dx, height: dy)
                            game.stick = CGVector(dx: dx / radius, dy: -dy / radius)
                        }
                        .onEnded { _ in
                            withAnimation(.snappy(duration: 0.2)) { knob = .zero; origin = nil }
                            game.stick = .zero
                        }
                )
            let center = origin ?? CGPoint(x: proxy.size.width / 2, y: proxy.size.height - 120)
            ZStack {
                Circle()
                    .fill(.white.opacity(0.08))
                    .frame(width: radius * 2 + 22, height: radius * 2 + 22)
                    .glassEffect(.regular, in: .circle)
                Circle()
                    .fill(LinearGradient(colors: [.white.opacity(0.95), Palette.accentSoft], startPoint: .top, endPoint: .bottom))
                    .frame(width: 54, height: 54)
                    .shadow(color: .black.opacity(0.25), radius: 6, y: 3)
                    .offset(knob)
            }
            .position(center)
            .opacity(origin == nil ? 0.45 : 1)
            .allowsHitTesting(false)
        }
        .coordinateSpace(name: "stick")
        .ignoresSafeArea()
        .accessibilityElement()
        .accessibilityLabel("Joystick")
        .accessibilityIdentifier("joystick")
    }
}

// MARK: - HUD

struct HUD: View {
    @Bindable var game: GameModel

    var body: some View {
        let hud = game.hud
        VStack(spacing: 8) {
            HStack(alignment: .center, spacing: 8) {
                Button {
                    game.stick = .zero
                    game.panel = .shop
                } label: {
                    CoinPill(coins: hud.coins)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("\(hud.coins) monedas")
                .accessibilityHint("Abre la tienda")
                .accessibilityIdentifier("hud.shop")
                Spacer(minLength: 4)
                GlassEffectContainer(spacing: 6) {
                    HStack(spacing: 6) {
                        if hud.gift {
                            GlassIconButton(systemImage: "gift.fill", label: "Regalo del día") { game.claimDailyReward() }
                                .tint(Palette.gold)
                                .symbolEffect(.wiggle, options: .repeat(.periodic(delay: 2)))
                                .accessibilityIdentifier("hud.gift")
                        }
                        GlassIconButton(systemImage: "gearshape.fill", label: "Ajustes") { game.panel = .settings }
                            .accessibilityIdentifier("hud.settings")
                    }
                }
            }
            HStack(spacing: 8) {
                BackpackPill(carried: hud.carried, capacity: hud.capacity)
                HealthPill(health: hud.health, max: hud.maxHealth)
                Spacer(minLength: 0)
                TimeBadge(night: game.isNight)
            }
            QuestCard(hud: hud) { game.panel = .orders }
            if let boss = game.boss { BossBar(boss: boss).transition(.move(edge: .top).combined(with: .opacity)) }
            ToastStack(toasts: game.toasts)
            Spacer(minLength: 0)
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 8) {
                    if let truck = hud.truck {
                        Label("Camión · \(truck)", systemImage: "truck.box.fill")
                            .font(.caption.weight(.heavy))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .glassEffect(.regular.tint(Palette.gold.opacity(0.35)), in: .capsule)
                            .accessibilityIdentifier("hud.truck")
                    }
                    if let activity = game.activity { ActivityPill(activity: activity).transition(.scale.combined(with: .opacity)) }
                }
                Spacer(minLength: 8)
                SideButtons(game: game, ordersReady: hud.ordersReady)
            }
            .padding(.bottom, 92)
        }
        .padding(.horizontal, Metrics.gutter)
        .padding(.top, 6)
        .animation(.snappy, value: game.activity)
        .animation(.smooth, value: game.boss?.health)
    }
}

struct CoinPill: View {
    let coins: Int
    @State private var bump = false

    var body: some View {
        HStack(spacing: 8) {
            ZStack {
                Circle().fill(LinearGradient(colors: [Color(hex: 0xFFE27A), Color(hex: 0xE8A020)], startPoint: .top, endPoint: .bottom))
                Circle().strokeBorder(Color(hex: 0xB87A10), lineWidth: 2)
                Text("$").font(.system(size: 15, weight: .black, design: .rounded)).foregroundStyle(Color(hex: 0x8A5A00))
            }
            .frame(width: 28, height: 28)
            .scaleEffect(bump ? 1.18 : 1)
            Text(Money.short(coins))
                .font(.system(.title3, design: .rounded, weight: .black))
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(coins)))
                .lineLimit(1)
                .fixedSize()
            Image(systemName: "plus.circle.fill")
                .font(.system(size: 18, weight: .bold))
                .foregroundStyle(.white, Palette.good)
        }
        .padding(.leading, 6)
        .padding(.trailing, 14)
        .padding(.vertical, 6)
        .glassEffect(.regular.tint(Palette.gold.opacity(0.28)), in: .capsule)
        .animation(.snappy, value: coins)
        .onChange(of: coins) { old, new in
            guard new > old else { return }
            withAnimation(.spring(duration: 0.18, bounce: 0.6)) { bump = true }
            withAnimation(.spring(duration: 0.3).delay(0.15)) { bump = false }
        }
    }
}

struct BackpackPill: View {
    let carried: Int
    let capacity: Int

    var body: some View {
        let full = carried >= capacity
        HStack(spacing: 7) {
            Image(systemName: "backpack.fill")
                .foregroundStyle(full ? Palette.gold : .primary)
                .symbolEffect(.bounce, value: full)
            VStack(alignment: .leading, spacing: 3) {
                Text(full ? "¡Llena!" : "\(carried)/\(capacity)")
                    .font(.caption.weight(.heavy))
                    .monospacedDigit()
                    .contentTransition(.numericText())
                Meter(fraction: Double(carried) / Double(max(capacity, 1)), colors: full ? [Palette.gold, .orange] : [Palette.accentSoft, Palette.accent])
                    .frame(width: 58)
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .glassEffect(.regular.tint(full ? Palette.gold.opacity(0.35) : Palette.background.opacity(0.2)), in: .capsule)
        .animation(.snappy, value: carried)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("hud.backpack")
    }
}

struct HealthPill: View {
    let health: Int
    let max: Int

    var body: some View {
        HStack(spacing: 7) {
            Image(systemName: "heart.fill").foregroundStyle(Palette.bad)
            Meter(fraction: Double(health) / Double(Swift.max(max, 1)), colors: [Color(hex: 0xFF8A8A), Palette.bad])
                .frame(width: 54)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 11)
        .glassEffect(.regular.tint(Palette.background.opacity(0.2)), in: .capsule)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Vida \(health) de \(max)")
    }
}

struct TimeBadge: View {
    let night: Bool

    var body: some View {
        Image(systemName: night ? "moon.stars.fill" : "sun.max.fill")
            .font(.subheadline.weight(.bold))
            .foregroundStyle(night ? Palette.sky : Palette.gold)
            .symbolEffect(.bounce, value: night)
            .frame(width: 36, height: 36)
            .glassEffect(.regular, in: .circle)
            .accessibilityLabel(night ? "Noche" : "Día")
    }
}

struct Meter: View {
    let fraction: Double
    let colors: [Color]

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(.black.opacity(0.25))
                Capsule()
                    .fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                    .frame(width: max(proxy.size.width * min(max(fraction, 0), 1), 4))
            }
        }
        .frame(height: 6)
        .animation(.smooth(duration: 0.3), value: fraction)
    }
}

struct QuestCard: View {
    let hud: HUDInfo
    let open: () -> Void

    var body: some View {
        Button(action: open) {
            HStack(spacing: 10) {
                Image(systemName: hud.questDone ? "crown.fill" : "flag.checkered")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 32, height: 32)
                    .background(Circle().fill(Palette.accent.gradient))
                VStack(alignment: .leading, spacing: 3) {
                    Text(hud.questTitle)
                        .font(.system(.subheadline, design: .rounded, weight: .heavy))
                        .lineLimit(1)
                        .minimumScaleFactor(0.7)
                    if !hud.questDone {
                        Text(hud.questHint)
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                        Meter(fraction: hud.questProgress, colors: [Palette.accentSoft, Palette.accent])
                    }
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .glassEffect(.regular.tint(Palette.background.opacity(0.25)), in: .rect(cornerRadius: 20))
        }
        .buttonStyle(PressableStyle())
        .accessibilityIdentifier("hud.quest")
    }
}

struct BossBar: View {
    let boss: (name: String, health: Int, max: Int)

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Label(boss.name, systemImage: "crown.fill")
                .font(.caption.weight(.heavy))
                .foregroundStyle(Color(hex: 0xFFB0A0))
            Meter(fraction: Double(boss.health) / Double(max(boss.max, 1)), colors: [Color(hex: 0xFF6B7D), Color(hex: 0xC8203A)])
                .frame(height: 9)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .glassEffect(.regular.tint(Color(hex: 0x6A1022).opacity(0.45)), in: .capsule)
        .accessibilityIdentifier("hud.boss")
    }
}

struct ActivityPill: View {
    let activity: Activity

    private var info: (String, String, Color) {
        switch activity {
        case .serving(let s): ("Atendiendo · \(s.name)", s.symbol, Palette.accent)
        case .unloading(let s): ("Descargando en \(s.name.lowercased())", "tray.and.arrow.down.fill", Palette.accent)
        case .fishing: ("Pescando…", "figure.fishing", Palette.sky)
        case .buying(let name): ("Pagando · \(name)", "banknote.fill", Palette.gold)
        case .truck: ("Cargando el camión", "truck.box.fill", Palette.gold)
        case .full: ("¡Mochila llena! Vuelve al pueblo", "backpack.fill", Palette.gold)
        }
    }

    var body: some View {
        Label(info.0, systemImage: info.1)
            .font(.subheadline.weight(.heavy))
            .foregroundStyle(.white)
            .lineLimit(1)
            .minimumScaleFactor(0.8)
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(Capsule().fill(info.2.opacity(0.55)))
            .glassEffect(.regular, in: .capsule)
            .accessibilityIdentifier("hud.activity")
    }
}

struct SideButtons: View {
    let game: GameModel
    let ordersReady: Int

    var body: some View {
        GlassEffectContainer(spacing: 8) {
            VStack(spacing: 8) {
                ForEach([Panel.gear, .business, .team, .orders, .map, .medals]) { panel in
                    Button {
                        game.stick = .zero
                        game.panel = panel
                    } label: {
                        Image(systemName: panel.symbol)
                            .font(.system(size: 18, weight: .bold))
                            .frame(width: 30, height: 30)
                            .overlay(alignment: .topTrailing) {
                                if panel == .orders && ordersReady > 0 {
                                    Text("\(ordersReady)")
                                        .font(.caption2.weight(.black))
                                        .foregroundStyle(.white)
                                        .frame(minWidth: 17, minHeight: 17)
                                        .background(Circle().fill(Palette.bad))
                                        .offset(x: 9, y: -9)
                                }
                            }
                    }
                    .buttonStyle(.glass)
                    .buttonBorderShape(.circle)
                    .accessibilityLabel(panel.title)
                    .accessibilityIdentifier("hud.\(panel.rawValue)")
                }
            }
        }
    }
}

struct ToastStack: View {
    let toasts: [Toast]

    var body: some View {
        VStack(spacing: 6) {
            ForEach(toasts) { toast in
                Label(toast.text, systemImage: toast.symbol)
                    .font(.caption.weight(.bold))
                    .foregroundStyle(.white)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(Capsule().fill(toast.tint.opacity(0.55)))
                    .glassEffect(.regular, in: .capsule)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .frame(maxWidth: .infinity)
        .allowsHitTesting(false)
    }
}

struct ZoneBanner: View {
    let zone: Zone

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: zone.symbol)
                .font(.system(size: 30, weight: .bold))
                .foregroundStyle(.white)
            Text(zone.name)
                .font(.system(size: 40, weight: .black, design: .rounded))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.45), radius: 8, y: 3)
        }
        .padding(.top, 230)
        .frame(maxHeight: .infinity, alignment: .top)
    }
}

struct CelebrationCard: View {
    let celebration: Celebration
    let close: () -> Void
    @State private var pop = false

    var body: some View {
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea().onTapGesture(perform: close)
            VStack(spacing: 12) {
                Image(systemName: celebration.symbol)
                    .font(.system(size: 44, weight: .bold))
                    .foregroundStyle(.white)
                    .frame(width: 86, height: 86)
                    .background(Circle().fill(celebration.tint.gradient))
                    .overlay(Circle().strokeBorder(.white.opacity(0.5), lineWidth: 2))
                    .shadow(color: celebration.tint.opacity(0.6), radius: 16)
                    .symbolEffect(.bounce, value: pop)
                Text(celebration.title)
                    .font(.system(.title2, design: .rounded, weight: .black))
                    .multilineTextAlignment(.center)
                Text(celebration.detail)
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                PrimaryButton(title: "¡Genial!", systemImage: "checkmark", action: close)
                    .frame(maxWidth: 220)
                    .accessibilityIdentifier("celebration.ok")
            }
            .padding(24)
            .heroCard(tint: celebration.tint)
            .padding(.horizontal, 28)
            .scaleEffect(pop ? 1 : 0.85)
        }
        .onAppear { withAnimation(.spring(duration: 0.5, bounce: 0.4)) { pop = true } }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("celebration")
    }
}

struct OfflineCard: View {
    let report: OfflineReport
    let close: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.4).ignoresSafeArea().onTapGesture(perform: close)
            VStack(spacing: 14) {
                IconBadge(systemImage: "moon.zzz.fill", tint: Palette.sky, size: 72)
                Text("Mientras no estabas…")
                    .font(.system(.title2, design: .rounded, weight: .black))
                Text("Tus cazadores y cajeros han trabajado \(report.minutes >= 60 ? "\(report.minutes / 60) h \(report.minutes % 60) min" : "\(report.minutes) min").")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                HStack(spacing: 10) {
                    StatTile(value: Money.short(report.coins), label: "monedas", systemImage: "banknote.fill", tint: Palette.gold)
                    StatTile(value: report.sold.grouped, label: "productos vendidos", systemImage: "cart.fill", tint: Palette.accent)
                }
                PrimaryButton(title: "Recoger", systemImage: "hand.raised.fill", action: close)
                    .accessibilityIdentifier("offline.ok")
            }
            .padding(22)
            .heroCard(tint: Palette.sky)
            .padding(.horizontal, 24)
        }
    }
}

// MARK: - Title and first steps

struct TitleScreen: View {
    let game: GameModel
    private enum Step { case title, creator, tips }
    @State private var step = Step.title

    var body: some View {
        ZStack {
            LinearGradient(colors: [.black.opacity(0.55), .clear, .black.opacity(0.7)], startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
                .allowsHitTesting(false)
            switch step {
            case .title:
                VStack(spacing: 10) {
                    Spacer().frame(height: 40)
                    Image(systemName: "crown.fill")
                        .font(.system(size: 40, weight: .bold))
                        .foregroundStyle(LinearGradient(colors: [Color(hex: 0xFFE29A), Palette.accent], startPoint: .top, endPoint: .bottom))
                        .shadow(color: Palette.accent.opacity(0.6), radius: 14)
                    Text("Coto Dorado")
                        .font(.system(size: 54, weight: .black, design: .rounded))
                        .foregroundStyle(LinearGradient(colors: [.white, Color(hex: 0xFFE2A8)], startPoint: .top, endPoint: .bottom))
                        .shadow(color: .black.opacity(0.5), radius: 12, y: 4)
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                    Text("Caza · Vende · Hazte rico")
                        .font(.title3.weight(.bold))
                        .foregroundStyle(.white.opacity(0.92))
                        .shadow(color: .black.opacity(0.6), radius: 4)
                    Spacer()
                    VStack(spacing: 10) {
                        Text("Caza, carga la carne a la espalda, véndela en tus negocios y construye un imperio con seis zonas por descubrir.")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(.white.opacity(0.9))
                            .multilineTextAlignment(.center)
                            .shadow(color: .black.opacity(0.7), radius: 4)
                        PrimaryButton(title: game.state.tutorialDone ? "Continuar" : "Jugar", systemImage: "play.fill") { next() }
                            .accessibilityIdentifier("title.play")
                    }
                    .padding(.horizontal, Metrics.gutter + 8)
                    .padding(.bottom, 30)
                }
                .transition(.opacity)
            case .creator:
                CharacterCreator(game: game) { withAnimation(.smooth) { finishCreator() } }
                    .background(Color.black.opacity(0.35).ignoresSafeArea())
                    .transition(.move(edge: .trailing).combined(with: .opacity))
            case .tips:
                Tips {
                    game.state.tutorialDone = true
                    game.save()
                    game.started = true
                }
                .transition(.move(edge: .trailing).combined(with: .opacity))
            }
        }
    }

    private func next() {
        if game.state.hero == nil {
            withAnimation(.smooth) { step = .creator }
        } else {
            finishCreator()
        }
    }

    private func finishCreator() {
        if game.state.tutorialDone {
            game.started = true
        } else {
            withAnimation(.smooth) { step = .tips }
        }
    }
}

struct Tips: View {
    let start: () -> Void

    private let tips: [(String, String, String, Color)] = [
        ("hand.draw.fill", "Caza moviéndote", "Arrastra el dedo por la pantalla. Disparas solo a lo que tengas cerca y la carne salta a tu espalda.", Palette.accent),
        ("storefront.fill", "Vende en tus negocios", "Ponte detrás del mostrador: descargas, atiendes la cola y recoges el dinero.", Palette.gold),
        ("arrow.up.circle.fill", "Crece sin parar", "Pisa los carteles para abrir zonas y negocios. Contrata cazadores y cajeros: ganan dinero aunque cierres el juego.", Palette.sky),
    ]

    var body: some View {
        VStack(spacing: 14) {
            Text("Cómo se juega")
                .font(.system(.title, design: .rounded, weight: .black))
                .foregroundStyle(.white)
            ForEach(Array(tips.enumerated()), id: \.offset) { index, tip in
                HStack(alignment: .top, spacing: 12) {
                    IconBadge(systemImage: tip.0, tint: tip.3, size: 46)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(tip.1).font(.system(.headline, design: .rounded, weight: .bold))
                        Text(tip.2).font(.subheadline).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .card(tint: tip.3)
                .appearAnimation(order: index)
            }
            PrimaryButton(title: "¡A cazar!", systemImage: "scope", action: start)
                .accessibilityIdentifier("tutorial.start")
        }
        .padding(.horizontal, Metrics.gutter)
        .padding(.vertical, 24)
        .background(Color.black.opacity(0.35).ignoresSafeArea())
    }
}
