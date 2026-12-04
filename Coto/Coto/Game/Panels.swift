import SwiftUI

/// Every panel shares the same frame: dimmed world, a tall glass card from the bottom, header and close button.
struct PanelHost: View {
    @Bindable var game: GameModel
    let panel: Panel

    var body: some View {
        ZStack(alignment: .bottom) {
            Color.black.opacity(0.4).ignoresSafeArea().onTapGesture { close() }
            VStack(spacing: 12) {
                header
                ScrollView {
                    content.padding(.bottom, 12)
                }
                .scrollIndicators(.hidden)
            }
            .padding(.horizontal, 16)
            .padding(.top, 18)
            .frame(maxWidth: 640)
            .frame(maxHeight: .infinity)
            .heroCard(tint: tint)
            .padding(.horizontal, 8)
            .padding(.top, 50)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("panel")
    }

    private func close() {
        game.panel = nil
        game.save()
    }

    private var subtitle: String {
        switch panel {
        case .gear: "Mejor equipo: más carga, más rapidez y más puntería"
        case .business: "Sube precios, cocina más rápido y contrata cajeros"
        case .team: "Cazadores que trabajan para ti, también con el juego cerrado"
        case .orders: "Misiones, encargos del día y el regalo diario"
        case .map: "Seis zonas, de la pradera a la nieve"
        case .medals: "Tus récords y logros"
        case .settings: "Sonido, gráficos, apariencia y partida"
        case .shop: "Packs de monedas para ir más rápido"
        }
    }

    private var tint: Color {
        switch panel {
        case .gear: Palette.sky
        case .business: Palette.accent
        case .team: Color(hex: 0x7AAE48)
        case .orders: Palette.gold
        case .map: Color(hex: 0x4AA8A0)
        case .medals: Palette.gold
        case .settings: Palette.secondary
        case .shop: Palette.gold
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            IconBadge(systemImage: panel.symbol, tint: tint, size: 44)
            VStack(alignment: .leading, spacing: 2) {
                Text(panel.title).font(.system(.title3, design: .rounded, weight: .black))
                Text(subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(2).minimumScaleFactor(0.85)
            }
            Spacer(minLength: 6)
            Button { close() } label: {
                Image(systemName: "xmark").font(.headline).frame(width: 24, height: 24)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .accessibilityLabel("Cerrar")
            .accessibilityIdentifier("panel.close")
        }
        .overlay(alignment: .bottomLeading) {
            WalletChip(coins: game.state.coins).offset(y: 34)
        }
        .padding(.bottom, 30)
    }

    @ViewBuilder
    private var content: some View {
        switch panel {
        case .gear: GearPanel(game: game)
        case .business: BusinessPanel(game: game)
        case .team: TeamPanel(game: game)
        case .orders: OrdersPanel(game: game)
        case .map: MapPanel(game: game)
        case .medals: MedalsPanel(game: game)
        case .settings: SettingsPanel(game: game)
        case .shop: ShopPanel(game: game)
        }
    }
}

struct WalletChip: View {
    let coins: Int
    var body: some View {
        Label(Money.short(coins), systemImage: "dollarsign.circle.fill")
            .font(.system(.subheadline, design: .rounded, weight: .heavy))
            .foregroundStyle(Palette.gold.ink)
            .monospacedDigit()
            .contentTransition(.numericText(value: Double(coins)))
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .glassEffect(.regular.tint(Palette.gold.opacity(0.25)), in: .capsule)
            .animation(.snappy, value: coins)
            .accessibilityIdentifier("panel.coins")
    }
}

/// Buy button that shows the price and dims when it is not affordable.
struct BuyButton: View {
    let price: Int?
    let coins: Int
    var label: String = ""
    let id: String
    let action: () -> Void

    var body: some View {
        if let price {
            Button(action: action) {
                HStack(spacing: 5) {
                    if !label.isEmpty { Text(label) }
                    Image(systemName: "dollarsign.circle.fill")
                    Text(Money.short(price)).monospacedDigit()
                }
                .font(.subheadline.weight(.heavy))
                .padding(.horizontal, 4)
            }
            .buttonStyle(.glassProminent)
            .tint(coins >= price ? Palette.accent : Color.gray)
            .disabled(coins < price)
            .accessibilityIdentifier(id)
        } else {
            Label("Máximo", systemImage: "checkmark.seal.fill")
                .font(.subheadline.weight(.heavy))
                .foregroundStyle(Palette.good)
                .padding(.horizontal, 10)
        }
    }
}

struct LevelDots: View {
    let level: Int
    let max: Int
    var tint: Color = Palette.accent

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<max, id: \.self) { i in
                Capsule()
                    .fill(i < level ? AnyShapeStyle(tint.gradient) : AnyShapeStyle(Color.primary.opacity(0.15)))
                    .frame(width: max > 8 ? 7 : 11, height: 6)
            }
        }
        .accessibilityLabel("Nivel \(level) de \(max)")
    }
}

// MARK: - Gear

struct GearPanel: View {
    let game: GameModel

    var body: some View {
        VStack(spacing: 10) {
            ForEach(Array(Gear.allCases.enumerated()), id: \.element) { index, gear in
                let level = game.state.level(gear)
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 12) {
                        IconBadge(systemImage: gear.symbol, tint: tint(gear), size: 44)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(gear.name).font(.system(.headline, design: .rounded, weight: .bold))
                            Text(gear.detail(level: level)).font(.subheadline).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 4)
                    }
                    HStack {
                        LevelDots(level: level, max: gear.maxLevel, tint: tint(gear))
                        Spacer(minLength: 8)
                        BuyButton(price: gear.cost(from: level), coins: game.state.coins, id: "gear.\(gear.rawValue)") {
                            withAnimation(.snappy) { game.buy(gear) }
                        }
                    }
                    if level < gear.maxLevel {
                        Text("Siguiente: \(gear.detail(level: level + 1))")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(tint(gear).ink)
                    }
                }
                .card(tint: tint(gear))
                .appearAnimation(order: index)
            }
        }
    }

    private func tint(_ g: Gear) -> Color {
        switch g {
        case .backpack: Palette.accent
        case .boots: Palette.sky
        case .weapon: Color(hex: 0xE5532D)
        case .vest: Palette.good
        case .dog: Color(hex: 0xC48A4F)
        }
    }
}

// MARK: - Businesses

struct BusinessPanel: View {
    let game: GameModel

    var body: some View {
        VStack(spacing: 12) {
            ForEach(Array(StationKind.allCases.enumerated()), id: \.element) { index, kind in
                if let s = game.state.stations[kind] {
                    StationCard(game: game, kind: kind, station: s)
                        .appearAnimation(order: index)
                }
            }
        }
    }
}

struct StationCard: View {
    let game: GameModel
    let kind: StationKind
    let station: Station

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                IconBadge(systemImage: kind.symbol, tint: Palette.accent, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(kind.name).font(.system(.headline, design: .rounded, weight: .bold))
                    HStack(spacing: 4) {
                        if station.open { GoodIcon(good: kind.output, size: 22) }
                        Text(station.open ? "\(Money.short(station.price)) cada uno · \(kind.tagline.lowercased())" : kind.tagline)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(2)
                    }
                }
                Spacer(minLength: 0)
            }
            if station.open {
                HStack(spacing: 8) {
                    StatChip(text: "\(station.input)", label: "en la mesa", good: kind.input)
                    StatChip(text: "\(station.output)/\(station.shelf)", label: "listos", good: kind.output)
                    StatChip(text: "\(station.queue.count)", label: "en cola")
                }
                ForEach(StationUpgrade.allCases) { what in
                    let level = game.state.upgradeLevel(kind, what)
                    HStack(spacing: 10) {
                        Image(systemName: what.symbol).foregroundStyle(Palette.accent.ink).frame(width: 22)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(what.name).font(.subheadline.weight(.bold))
                            LevelDots(level: level, max: Stats.stationMaxLevel)
                        }
                        Spacer(minLength: 6)
                        BuyButton(price: level < Stats.stationMaxLevel ? Stats.upgradeCost(kind, level: level) : nil, coins: game.state.coins,
                                  id: "station.\(kind.rawValue).\(what.rawValue)") {
                            withAnimation(.snappy) { game.upgrade(kind, what) }
                        }
                    }
                }
                Divider().opacity(0.4)
                HStack(spacing: 10) {
                    Image(systemName: "person.crop.rectangle.fill").foregroundStyle(Palette.sky).frame(width: 22)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Cajero").font(.subheadline.weight(.bold))
                        Text(station.cashier ? "Atiende la cola por ti" : "Vende aunque no estés").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 6)
                    if station.cashier {
                        Label("Contratado", systemImage: "checkmark.circle.fill").font(.caption.weight(.heavy)).foregroundStyle(Palette.good)
                    } else {
                        BuyButton(price: Stats.cashierCost(kind), coins: game.state.coins, id: "station.\(kind.rawValue).cashier") {
                            withAnimation(.snappy) { game.hireCashier(kind) }
                        }
                    }
                }
                if station.cashier {
                    HStack(spacing: 10) {
                        Image(systemName: "briefcase.fill").foregroundStyle(Palette.gold).frame(width: 22)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Encargado").font(.subheadline.weight(.bold))
                            Text(station.manager ? "Ingresa la caja solo" : "Guarda el dinero sin que pases").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 6)
                        if station.manager {
                            Label("Contratado", systemImage: "checkmark.circle.fill").font(.caption.weight(.heavy)).foregroundStyle(Palette.good)
                        } else {
                            BuyButton(price: Stats.managerCost(kind), coins: game.state.coins, id: "station.\(kind.rawValue).manager") {
                                withAnimation(.snappy) { game.hireManager(kind) }
                            }
                        }
                    }
                }
            } else {
                Label(game.state.isAvailable(.station(kind)) ? "Ve a su cartel en el pueblo y quédate encima para abrirla (\(Money.short(kind.openCost)))."
                                                            : "Se puede abrir cuando llegues al río.",
                      systemImage: "lock.fill")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
        }
        .card(tint: Palette.accent)
    }
}

struct StatChip: View {
    let text: String
    let label: String
    var good: Good? = nil

    var body: some View {
        VStack(spacing: 1) {
            HStack(spacing: 3) {
                Text(text).font(.subheadline.weight(.heavy)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
                if let good { GoodIcon(good: good, size: 24) }
            }
            Text(label).font(.caption2.weight(.semibold)).foregroundStyle(.secondary).lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 6)
        .glassEffect(.regular, in: .rect(cornerRadius: 12))
    }
}

// MARK: - Team

struct TeamPanel: View {
    let game: GameModel

    var body: some View {
        VStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "Contrata un cazador", subtitle: "Caza en la zona que elijas y lleva la carne a tus negocios. Con el juego cerrado sigue trayendo género a los negocios con cajero.")
                HStack {
                    Text("\(game.state.helpers.count)/\(Stats.maxHunters) cazadores").font(.subheadline.weight(.bold))
                    Spacer()
                    BuyButton(price: game.state.hunterCost, coins: game.state.coins, label: "Contratar", id: "team.hire") {
                        withAnimation(.snappy) { game.hireHunter() }
                    }
                }
            }
            .card(tint: Color(hex: 0x7AAE48))
            if game.state.helpers.isEmpty {
                EmptyState(systemImage: "person.3.fill", title: "Aún cazas solo", message: "Tu primer cazador te ahorrará muchos viajes.")
            }
            ForEach(game.state.helpers) { helper in
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 12) {
                        IconBadge(systemImage: "person.fill", tint: Color(hex: 0x7AAE48), size: 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(helper.name).font(.system(.headline, design: .rounded, weight: .bold))
                            Text("Caza en \(helper.zone.name.lowercased()) · \(Int(Stats.hunterYield(helper.zone))) piezas por minuto").font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                    }
                    ScrollView(.horizontal) {
                        GlassEffectContainer(spacing: 6) {
                            HStack(spacing: 6) {
                                ForEach(Zone.allCases.filter { game.state.zones.contains($0) }) { zone in
                                    GlassChip(title: zone.name, systemImage: zone.symbol, selected: helper.zone == zone) {
                                        withAnimation(.snappy) { game.assign(helper, to: zone) }
                                    }
                                }
                            }
                        }
                        .padding(2)
                    }
                    .scrollIndicators(.hidden)
                }
                .card()
            }
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "Cajeros", subtitle: "Cada negocio con cajero vende solo, estés donde estés.")
                ForEach(game.state.openStations) { kind in
                    let has = game.state.stations[kind]?.cashier == true
                    HStack {
                        Label(kind.name, systemImage: kind.symbol).font(.subheadline.weight(.bold))
                        Spacer()
                        if has {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.good)
                        } else {
                            BuyButton(price: Stats.cashierCost(kind), coins: game.state.coins, id: "team.cashier.\(kind.rawValue)") {
                                withAnimation(.snappy) { game.hireCashier(kind) }
                            }
                        }
                    }
                }
            }
            .card(tint: Palette.sky)
        }
    }
}

// MARK: - Orders

struct OrdersPanel: View {
    let game: GameModel

    var body: some View {
        VStack(spacing: 12) {
            if let quest = game.state.currentQuest {
                HStack(spacing: 14) {
                    ProgressRing(fraction: game.state.progress(quest.goal), tint: Palette.accent, size: 66)
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Misión \(quest.id + 1) de \(Quest.all.count)").font(.caption.weight(.heavy)).foregroundStyle(.secondary)
                        Text(quest.title).font(.system(.headline, design: .rounded, weight: .bold))
                        Text(quest.hint).font(.subheadline).foregroundStyle(.secondary)
                        Text("Premio: \(Money.short(quest.reward)) monedas").font(.caption.weight(.bold)).foregroundStyle(Palette.gold.ink)
                    }
                    Spacer(minLength: 0)
                }
                .heroCard(tint: Palette.accent)
            }
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    SectionHeader(title: "Regalo del día", subtitle: "Racha de \(game.state.rewardStreak) día\(game.state.rewardStreak == 1 ? "" : "s"): vuelve cada día para que crezca.")
                    if game.dailyRewardAvailable {
                        Button("Abrir") { game.claimDailyReward() }
                            .buttonStyle(.glassProminent)
                            .tint(Palette.gold)
                            .accessibilityIdentifier("orders.gift")
                    } else {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.good).font(.title2)
                    }
                }
            }
            .card(tint: Palette.gold)
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "Encargos de hoy", subtitle: "Los mismos para todos. Se renuevan a medianoche.")
                ForEach(game.orders) { order in
                    let done = game.state.isMet(order.goal, daily: true)
                    let claimed = game.state.claimedOrders.contains(order.id)
                    let v = game.state.value(order.goal, in: game.state.today)
                    HStack(spacing: 12) {
                        Image(systemName: claimed ? "checkmark.seal.fill" : order.symbol)
                            .font(.title3)
                            .foregroundStyle(claimed ? Palette.good : Palette.gold)
                            .frame(width: 30)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(order.title).font(.subheadline.weight(.bold))
                            Meter(fraction: Double(v.have) / Double(max(1, v.need)), colors: [Palette.gold, Color(hex: 0xE8A020)])
                            Text("\(min(v.have, v.need).grouped)/\(v.need.grouped) · premio \(Money.short(order.reward))")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 6)
                        if done && !claimed {
                            Button("Cobrar") { withAnimation(.snappy) { game.claim(order) } }
                                .buttonStyle(.glassProminent)
                                .tint(Palette.gold)
                                .accessibilityIdentifier("orders.claim.\(order.id)")
                        }
                    }
                }
            }
            .card(tint: Palette.gold)
            if let truck = game.state.truck {
                Label("Hay un camión en el pueblo: quiere \(truck.count) \(truck.good.plural) y paga \(Money.short(truck.reward)).", systemImage: "truck.box.fill")
                    .font(.subheadline.weight(.semibold))
                    .card(tint: Palette.gold)
            }
        }
    }
}

// MARK: - Map

struct MapPanel: View {
    let game: GameModel

    var body: some View {
        VStack(spacing: 10) {
            ForEach(Array(Zone.allCases.reversed().enumerated()), id: \.element) { index, zone in
                let open = game.state.zones.contains(zone)
                let next = game.state.isAvailable(.zone(zone))
                HStack(spacing: 12) {
                    IconBadge(systemImage: open ? zone.symbol : "lock.fill", tint: open ? color(zone) : .gray, size: 46)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(zone.name).font(.system(.headline, design: .rounded, weight: .bold))
                        Text(zone.blurb).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                        Text(zone.animals.uniqued.map(\.emoji).joined(separator: " ") + (zone.boss.map { "  👑 \($0.name)" } ?? ""))
                            .font(.caption)
                    }
                    Spacer(minLength: 6)
                    if open {
                        Button("Ir") { game.travel(to: zone) }
                            .buttonStyle(.glassProminent)
                            .tint(color(zone))
                            .accessibilityIdentifier("map.go.\(zone.rawValue)")
                    } else {
                        Text(next ? Money.short(zone.cost) : "—")
                            .font(.subheadline.weight(.heavy))
                            .foregroundStyle(next ? AnyShapeStyle(Palette.gold.ink) : AnyShapeStyle(.secondary))
                    }
                }
                .card(tint: open ? color(zone) : nil)
                .opacity(open || next ? 1 : 0.6)
                .appearAnimation(order: index)
            }
            Text("Las zonas se abren pisando el cartel de su verja con dinero.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
    }

    private func color(_ z: Zone) -> Color {
        switch z {
        case .meadow: Color(hex: 0x6AAE48)
        case .forest: Color(hex: 0x3E7A3A)
        case .river: Palette.sky
        case .savanna: Color(hex: 0xD8A040)
        case .mountain: Color(hex: 0x7A8A9A)
        case .snow: Color(hex: 0x8AB8E0)
        }
    }
}

extension Array where Element: Hashable {
    var uniqued: [Element] {
        var seen = Set<Element>()
        return filter { seen.insert($0).inserted }
    }
}

// MARK: - Medals

struct MedalsPanel: View {
    let game: GameModel
    private let columns = [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)]

    var body: some View {
        let c = game.state.counters
        VStack(spacing: 12) {
            LazyVGrid(columns: columns, spacing: 10) {
                StatTile(value: c.huntedTotal.grouped, label: "animales cazados", systemImage: "scope", tint: Color(hex: 0xE5532D))
                StatTile(value: c.soldTotal.grouped, label: "productos vendidos", systemImage: "cart.fill", tint: Palette.accent)
                StatTile(value: Money.short(c.earned), label: "monedas ganadas", systemImage: "banknote.fill", tint: Palette.gold)
                StatTile(value: c.fished.grouped, label: "peces", systemImage: "fish.fill", tint: Palette.sky)
            }
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "Logros", subtitle: "\(game.state.achievements.count) de \(Achievement.all.count)")
                ForEach(Achievement.all) { medal in
                    let got = game.state.achievements.contains(medal.id)
                    HStack(spacing: 12) {
                        IconBadge(systemImage: medal.symbol, tint: got ? Palette.gold : .gray, size: 38)
                            .opacity(got ? 1 : 0.5)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(medal.title).font(.subheadline.weight(.bold))
                            Text(medal.detail).font(.caption).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 4)
                        if got {
                            Image(systemName: "checkmark.seal.fill").foregroundStyle(Palette.gold)
                        } else {
                            Text("\(Int(game.state.progress(medal.goal) * 100)) %").font(.caption.weight(.heavy)).foregroundStyle(.secondary).monospacedDigit()
                        }
                    }
                }
            }
            .card(tint: Palette.gold)
        }
    }
}

// MARK: - Settings

struct SettingsPanel: View {
    @Environment(AppModel.self) private var app
    @Bindable var game: GameModel
    @State private var confirmReset = false

    var body: some View {
        @Bindable var app = app
        VStack(alignment: .leading, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                GlassRow(title: "Sonido", systemImage: "speaker.wave.2.fill") {
                    Toggle("Sonido", isOn: $game.soundOn).labelsHidden().accessibilityIdentifier("soundToggle")
                }
                GlassRow(title: "Vibración", systemImage: "iphone.radiowaves.left.and.right") {
                    Toggle("Vibración", isOn: $app.hapticsOn).labelsHidden().accessibilityIdentifier("hapticsToggle")
                }
            }
            .card()
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "Gráficos", subtitle: "Equilibrada: 60 Hz estables, el iPhone no se calienta. Alta: 120 Hz, sombras finas, brillo y oclusión (se calienta más). Ahorro: sin sombras y menos píxeles. Si el iPhone se calienta, el juego baja solo hasta que se enfría.")
                Picker("Gráficos", selection: $game.quality) {
                    ForEach(Quality.allCases) { Text($0.title).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("quality")
                GlassRow(title: "Mostrar FPS", systemImage: "speedometer") {
                    Toggle("Mostrar FPS", isOn: $game.showStats).labelsHidden().accessibilityIdentifier("statsToggle")
                }
            }
            .card()
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "Apariencia", subtitle: "Los paneles y botones; el coto tiene su propio día y noche.")
                AppearancePicker(selection: $app.appearance)
            }
            .card()
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: "Tu cazador", subtitle: "Cambia su aspecto cuando quieras.")
                Button {
                    game.panel = nil
                    game.showCreator = true
                } label: {
                    Label("Cambiar aspecto", systemImage: "person.crop.circle").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
                .accessibilityIdentifier("settings.creator")
            }
            .card()
            VStack(alignment: .leading, spacing: 8) {
                SectionHeader(title: "Tu partida", subtitle: "\(game.state.counters.huntedTotal.grouped) presas · \(game.state.zones.count) zonas · \(game.state.helpers.count) cazadores · \(game.state.achievements.count) logros")
                Button(role: .destructive) { confirmReset = true } label: {
                    Label("Empezar una partida nueva", systemImage: "arrow.counterclockwise").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
            }
            .card()
            Text("Coto Dorado · versión \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"). Todo se guarda solo en este iPhone, sin cuentas ni anuncios.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .confirmationDialog("¿Borrar la partida y empezar de cero?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Borrar y empezar", role: .destructive) { game.resetGame() }
        }
    }
}
