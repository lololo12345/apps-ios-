import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(PartySession.self) private var session
    @Environment(\.dismiss) private var dismiss
    /// Shared by Icono de la app and Restablecer ajustes (which puts the main icon back).
    @State private var icon = AppIcons.current

    var body: some View {
        NavigationStack {
            // Every group sits on its own pane of tinted Liquid Glass over the night lights. Each group is its own view
            // and reads only its own settings: flipping a switch redraws that group, not the whole page.
            ScrollView {
                VStack(spacing: 24) {
                    ScreenTitle(title: "Ajustes", colors: [Neon.violet, Neon.magenta])
                        .padding(.bottom, -8)
                    AppearanceSettings()
                    AppIconSettings(icon: $icon)
                    GameSettings()
                    PenaltySettings()
                    TimeSettings()
                    ScreenSettings()
                    ContentSettings()
                    HotSettings()
                    ResetSettings(icon: $icon)
                    TipJarSection()
                    ResponsibilitySettings()
                }
                .padding(.horizontal, Metrics.gutter)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .background(NightBackground(colors: [Neon.violet, Neon.cyan]))
            // The title lives in the content (ScreenTitle): the bar only holds «Listo».
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Listo") { dismiss() }
                }
            }
        }
        .presentationBackground(Neon.canvas)
        // A sheet already on screen does not pick up the app's new colour scheme by itself: switching
        // Apariencia here must repaint the sheet too, not only the screen behind it.
        .preferredColorScheme(session.appearance.colorScheme)
    }
}

private struct AppearanceSettings: View {
    @Environment(PartySession.self) private var session

    var body: some View {
        @Bindable var session = session
        GlassSection(title: "Apariencia",
                     footer: "Oscuro para la noche, claro para una tarde en la terraza, o automático como el iPhone.") {
            AppearancePicker(selection: $session.appearance)
        }
    }
}

private struct AppIconSettings: View {
    @Binding var icon: AppIconChoice
    @State private var failed = false

    var body: some View {
        GlassSection(title: "Icono de la app",
                     footer: failed
                        ? "No se ha podido cambiar el icono. Inténtalo otra vez."
                        : AppIcons.supported
                            ? "El icono cambia en la pantalla de inicio al momento. iOS te avisa con un mensaje."
                            : "Este iPhone no permite cambiar el icono de las apps.",
                     tint: Neon.magenta) {
            AppIconPicker(selection: $icon, failed: $failed)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("settings.icon")
    }
}

private struct GameSettings: View {
    @Environment(PartySession.self) private var session

    var body: some View {
        @Bindable var session = session
        GlassSection(title: "Juego",
                     footer: session.ageStatus == .minor
                        ? "Como eres menor, Ronda funciona siempre en modo sin alcohol: los sorbos son puntos."
                        : "En modo sin alcohol los sorbos se convierten en puntos y prendas.",
                     tint: Neon.amber) {
            Toggle(isOn: $session.soberPreference) {
                RowLabel(title: "Modo sin alcohol", symbol: "star.fill", colors: [Neon.amber, Neon.orange])
            }
            .disabled(session.ageStatus == .minor)
            .accessibilityIdentifier("settings.sober")
        }
    }
}

private struct PenaltySettings: View {
    @Environment(PartySession.self) private var session

    var body: some View {
        @Bindable var session = session
        GlassSection(title: "Castigos y turnos",
                     footer: "\(session.lexicon.adapt(session.penaltyLevel.detail)) \(session.randomTurns ? "Le toca a alguien al azar, sin repetir hasta que hayáis jugado todos." : "Los turnos siguen el orden en que estáis sentados.")",
                     tint: Neon.orange) {
            VStack(alignment: .leading, spacing: 12) {
                RowLabel(title: "Castigos", symbol: "flame.fill", colors: [Neon.orange, Neon.crimson])
                GlassSegmented(options: PenaltyLevel.allCases, selection: $session.penaltyLevel, compact: true,
                               title: \.title,
                               colors: { level in
                                   switch level {
                                   case .soft: [Neon.cyan, Neon.violet]
                                   case .normal: [Neon.violet, Neon.magenta]
                                   case .strong: [Neon.crimson, Neon.orange]
                                   }
                               },
                               identifier: { "penalty.\($0.rawValue)" })
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("settings.penalty")
            Toggle(isOn: $session.randomTurns) {
                RowLabel(title: "Turnos al azar", symbol: "shuffle", colors: [Neon.cyan, Neon.violet])
            }
            .accessibilityIdentifier("settings.randomTurns")
        }
    }
}

private struct TimeSettings: View {
    @Environment(PartySession.self) private var session

    var body: some View {
        @Bindable var session = session
        GlassSection(title: "Tiempos",
                     footer: "Rondas: lo que dura cada turno de Mímica y En la frente. Mecha: cuánto puede tardar en explotar La Bomba.",
                     tint: Neon.cyan) {
            HStack(spacing: 10) {
                RowLabel(title: "Rondas", symbol: "timer", colors: [Neon.violet, Neon.cyan])
                Spacer(minLength: 0)
                GlassSegmented(options: RoundLength.allCases, selection: $session.roundLength, compact: true,
                               title: \.title, colors: { _ in [Neon.violet, Neon.cyan] },
                               identifier: { "roundLength.\($0.rawValue)" })
                    .frame(maxWidth: 210)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("settings.roundLength")
            HStack(spacing: 10) {
                RowLabel(title: "Mecha", symbol: "burst.fill", colors: [Neon.crimson, Neon.orange])
                Spacer(minLength: 0)
                GlassSegmented(options: FuseLength.allCases, selection: $session.fuseLength, compact: true,
                               title: \.title, colors: { _ in [Neon.crimson, Neon.orange] },
                               identifier: { "fuse.\($0.rawValue)" })
                    .frame(maxWidth: 210)
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("settings.fuse")
        }
    }
}

private struct ScreenSettings: View {
    @Environment(PartySession.self) private var session

    var body: some View {
        @Bindable var session = session
        GlassSection(title: "Pantalla",
                     footer: "Luz tenue baja los brillos de colores para jugar a oscuras. Efectos ligeros quita las luces que se mueven y los brillos: va mejor en iPhones antiguos y gasta menos batería. La cuenta atrás y la ruleta siempre van a su ritmo, elijas las animaciones que elijas.",
                     tint: Neon.violet) {
            Toggle(isOn: $session.keepAwake) {
                RowLabel(title: "Pantalla siempre encendida", symbol: "sun.max.fill", colors: [Neon.amber, Neon.orange])
            }
            .accessibilityIdentifier("settings.keepAwake")
            Toggle(isOn: $session.fullScreenGames) {
                RowLabel(title: "Pantalla completa al jugar", symbol: "arrow.up.left.and.arrow.down.right",
                         colors: [Neon.cyan, Neon.violet], detail: "Sin hora ni batería encima del juego")
            }
            .accessibilityIdentifier("settings.fullScreen")
            Toggle(isOn: $session.largeCards) {
                RowLabel(title: "Letra grande en las cartas", symbol: "textformat.size", colors: [Neon.violet, Neon.magenta])
            }
            .accessibilityIdentifier("settings.largeCards")
            Toggle(isOn: $session.dimLights) {
                RowLabel(title: "Luz tenue", symbol: "sun.min.fill", colors: [Neon.violet, Neon.cyan],
                         detail: "Para jugar con las luces apagadas")
            }
            .accessibilityIdentifier("settings.dimLights")
            Toggle(isOn: $session.lightEffects) {
                RowLabel(title: "Efectos ligeros", symbol: "leaf.fill", colors: [Neon.lime, Neon.cyan],
                         detail: session.savingBattery ? "Activados ahora por el modo de bajo consumo" : nil)
            }
            .accessibilityIdentifier("settings.lightEffects")
            Toggle(isOn: $session.autoSaver) {
                RowLabel(title: "Ahorro automático", symbol: "battery.25", colors: [Neon.lime, Neon.amber],
                         detail: "Efectos ligeros solos en modo de bajo consumo")
            }
            .accessibilityIdentifier("settings.autoSaver")
            VStack(alignment: .leading, spacing: 12) {
                RowLabel(title: "Animaciones", symbol: "wand.and.stars", colors: [Neon.magenta, Neon.violet])
                GlassSegmented(options: MotionSpeed.allCases, selection: $session.motionSpeed, compact: true,
                               title: \.title,
                               colors: { speed in
                                   switch speed {
                                   case .normal: [Neon.violet, Neon.magenta]
                                   case .fast: [Neon.magenta, Neon.orange]
                                   case .off: [Neon.cyan, Neon.violet]
                                   }
                               },
                               identifier: { "motion.\($0.rawValue)" })
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("settings.motion")
        }
    }
}

private struct ContentSettings: View {
    @Environment(PartySession.self) private var session
    @AppStorage("haptics") private var haptics = true
    @State private var cardsReset = 0
    @State private var confirmNewNight = false
    @State private var nightsStarted = 0
    /// Worked out once: the number never changes while the app runs.
    private static let footer = "\(CardBank.cardCount.formatted(.number.locale(Locale(identifier: "es_ES")))) cartas en la app. Ronda recuerda las que ya han salido, aunque cierres la app: no se repite ninguna hasta que salgan todas las de ese juego."

    var body: some View {
        let vibrate = haptics
        let total = GameKind.allCases.count
        let hidden = session.hiddenGames.count
        GlassSection(title: "Contenido", footer: Self.footer, tint: Neon.magenta) {
            LinkRow(title: "Juegos visibles", symbol: "square.grid.2x2.fill", colors: [Neon.cyan, Neon.violet],
                    value: hidden == 0 ? "Todos" : "\(total - hidden) de \(total)") {
                GameVisibilityView()
            }
            .accessibilityIdentifier("settings.visibleGames")
            LinkRow(title: "Mis cartas", symbol: "square.and.pencil", colors: [Neon.magenta, Neon.violet]) {
                CustomCardsView()
            }
            .accessibilityIdentifier("settings.customCards")
            Toggle(isOn: $haptics) {
                RowLabel(title: "Vibraciones", symbol: "iphone.radiowaves.left.and.right", colors: [Neon.violet, Neon.cyan])
            }
            .onChange(of: haptics) { _, on in Haptics.enabled = on }
            .accessibilityIdentifier("settings.haptics")
            ActionRow(title: "Empezar las cartas desde cero", symbol: "arrow.counterclockwise", colors: [Neon.orange, Neon.amber]) {
                DeckMemory.standard.forgetAll()
                cardsReset += 1
            }
            .accessibilityIdentifier("settings.resetCards")
            .sensoryFeedback(trigger: cardsReset) { _, _ in vibrate ? .success : nil }
            ActionRow(title: "Nueva noche", symbol: "moon.stars.fill", colors: [Neon.violet, Neon.magenta]) {
                confirmNewNight = true
            }
            .accessibilityIdentifier("settings.newNight")
            .sensoryFeedback(trigger: nightsStarted) { _, _ in vibrate ? .success : nil }
        }
        .confirmationDialog("¿Empezar una noche nueva?", isPresented: $confirmNewNight, titleVisibility: .visible) {
            Button("Nueva noche", role: .destructive) {
                session.newNight()
                nightsStarted += 1
            }
        } message: {
            Text("El marcador vuelve a cero, empieza el primer jugador y todas las cartas vuelven a estar sin estrenar. Los jugadores se quedan.")
        }
    }
}

private struct HotSettings: View {
    @Environment(PartySession.self) private var session

    var body: some View {
        @Bindable var session = session
        if session.canUseHot {
            GlassSection(title: "Modo Hot",
                         footer: session.rememberHot
                            ? "El aviso del modo Hot solo sale la primera vez."
                            : "El aviso del modo Hot sale cada vez que abres la app.",
                         tint: Neon.crimson) {
                Toggle(isOn: $session.rememberHot) {
                    RowLabel(title: "Recordar la confirmación Hot", symbol: "flame", colors: [Neon.crimson, Neon.magenta])
                }
                .accessibilityIdentifier("settings.rememberHot")
            }
        }
    }
}

/// Ajustes → Restablecer ajustes: everything here back to how the app came, after a confirmation.
private struct ResetSettings: View {
    @Environment(PartySession.self) private var session
    @AppStorage("haptics") private var haptics = true
    @Binding var icon: AppIconChoice
    @State private var confirm = false
    @State private var resets = 0

    var body: some View {
        let untouched = session.hasDefaultSettings && haptics && icon == .cocktails
        GlassSection(title: "Restablecer",
                     footer: untouched
                        ? "Todos los ajustes están como venían."
                        : "Deja todos los ajustes como venían. Los jugadores, el marcador y tus cartas no se tocan.",
                     tint: Neon.orange) {
            ActionRow(title: "Restablecer ajustes", symbol: "arrow.uturn.backward", colors: [Neon.orange, Neon.crimson]) {
                confirm = true
            }
            .disabled(untouched)
            .opacity(untouched ? 0.45 : 1)
            .accessibilityIdentifier("settings.reset")
            .sensoryFeedback(.success, trigger: resets)
        }
        .confirmationDialog("¿Restablecer todos los ajustes?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Restablecer", role: .destructive) { reset() }
        } message: {
            Text("Apariencia, icono, juego, castigos, tiempos, pantalla, juegos visibles y vibraciones vuelven a como venían. Los jugadores, el marcador y tus cartas se quedan.")
        }
    }

    private func reset() {
        withAnimation(.smooth) { session.resetSettings() }
        haptics = true
        Haptics.enabled = true
        resets += 1
        guard icon != .cocktails else { return }
        Task {
            try? await AppIcons.set(.cocktails)
            withAnimation(.smooth) { icon = AppIcons.current }
        }
    }
}

private struct ResponsibilitySettings: View {
    @Environment(PartySession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @State private var confirmAgeReset = false

    var body: some View {
        GlassSection(title: "Responsabilidad", tint: Neon.rose) {
            ActionRow(title: "Cambiar la confirmación de edad", symbol: "person.badge.shield.checkmark", colors: [Neon.rose, Neon.magenta]) {
                confirmAgeReset = true
            }
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Image(systemName: "heart.fill")
                    .foregroundStyle(Neon.rose.ink)
                    .frame(width: 30)
                Text(session.ageStatus == .minor
                     ? "Nadie está obligado a hacer ningún reto ni a contestar ninguna pregunta."
                     : "Bebe con responsabilidad. Si vas a conducir, no bebas. Nadie está obligado a beber ni a hacer ningún reto.")
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.footnote)
            .foregroundStyle(.secondary)
            .accessibilityElement(children: .combine)
        }
        .confirmationDialog("¿Volver a preguntar la edad?", isPresented: $confirmAgeReset, titleVisibility: .visible) {
            Button("Volver a preguntar") {
                dismiss()
                session.hotUnlocked = false
                session.ageStatus = nil
            }
        }
    }
}

/// Ajustes → Juegos visibles: hide the games the group never plays.
struct GameVisibilityView: View {
    @Environment(PartySession.self) private var session

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                ScreenTitle(title: "Juegos visibles", colors: [Neon.cyan, Neon.violet])
                GlassSection(title: "Juegos", footer: "Los juegos ocultos no salen en el inicio. Siempre queda al menos uno a la vista.",
                             tint: Neon.cyan) {
                    ForEach(GameKind.allCases) { kind in
                        Toggle(isOn: binding(for: kind)) {
                            RowLabel(title: kind.title, symbol: kind.symbol, colors: kind.gradient(for: .normal))
                        }
                        .disabled(isLastVisible(kind))
                        .accessibilityIdentifier("visible.\(kind.rawValue)")
                    }
                }
            }
            .padding(.horizontal, Metrics.gutter)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .background(NightBackground(colors: [Neon.cyan, Neon.violet]))
        .navigationBarTitleDisplayMode(.inline)
    }

    private func binding(for kind: GameKind) -> Binding<Bool> {
        Binding {
            !session.hiddenGames.contains(kind)
        } set: { visible in
            if visible { session.hiddenGames.remove(kind) } else { session.hiddenGames.insert(kind) }
        }
    }

    /// The last game still showing cannot be hidden.
    private func isLastVisible(_ kind: GameKind) -> Bool {
        !session.hiddenGames.contains(kind) && session.hiddenGames.count >= GameKind.allCases.count - 1
    }
}

struct CustomCardsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \CustomCard.createdAt, order: .reverse) private var cards: [CustomCard]
    @Environment(PartySession.self) private var session

    @State private var game: GameKind = .neverHave
    @State private var mode: PartyMode = .normal
    @State private var draft = ""
    /// The last card tried that was already in the list. The warning stays while the field still says the same.
    @State private var rejected: String?

    private var editableGames: [GameKind] {
        mode == .hot ? [.neverHave, .mostLikely, .truthOrDrink, .dares] : [.neverHave, .mostLikely, .truthOrDrink]
    }

    var body: some View {
        let filtered = cards.filter { $0.game == game && $0.mode == mode }
        ScrollView {
            VStack(spacing: 24) {
                ScreenTitle(title: "Mis cartas", colors: [Neon.magenta, Neon.violet])
                    .padding(.bottom, -8)
                GlassSection(title: "Nueva carta",
                             footer: showsDuplicate
                                ? "Esa carta ya la tienes en este juego."
                                : game == .dares
                                ? "Usa {1} y {2} para que la app ponga nombres de jugadores. Ejemplo: «{1}, cántale una canción a {2}»."
                                : "Tus cartas se mezclan con las de la app. Ideal para bromas internas del grupo.",
                             tint: Neon.magenta) {
                    if session.canUseHot {
                        GlassSegmented(options: PartyMode.allCases, selection: $mode, compact: true,
                                       title: \.title, symbol: { $0.symbol },
                                       colors: { $0 == .hot ? [Neon.crimson, Neon.magenta] : [Neon.violet, Neon.cyan] },
                                       identifier: { "custom.mode.\($0.rawValue)" })
                    }
                    HStack(spacing: 8) {
                        RowLabel(title: "Juego", symbol: game.symbol, colors: game.gradient(for: mode))
                        Spacer(minLength: 0)
                        Picker("Juego", selection: $game) {
                            ForEach(editableGames) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.menu)
                        .tint(Neon.magenta.ink)
                    }
                    HStack(spacing: 10) {
                        TextField(placeholder, text: $draft, axis: .vertical)
                            .lineLimit(1...4)
                            .submitLabel(.done)
                            .onChange(of: draft) { _, text in
                                // The return key adds the card instead of starting a new line.
                                guard text.contains("\n") else { return }
                                draft = text.replacingOccurrences(of: "\n", with: "")
                                add()
                            }
                            .accessibilityIdentifier("custom.field")
                        Button {
                            add()
                        } label: {
                            Image(systemName: "plus").font(.headline).frame(width: 22, height: 22)
                        }
                        .buttonStyle(.glassProminent)
                        .buttonBorderShape(.circle)
                        .tint(Neon.magenta)
                        .disabled(CustomCardRules.normalize(draft, for: game) == nil)
                        .accessibilityLabel("Añadir")
                        .accessibilityIdentifier("custom.add")
                    }
                }

                GlassSection(title: filtered.count == 1 ? "1 carta tuya" : "\(filtered.count) cartas tuyas", tint: Neon.violet) {
                    if filtered.isEmpty {
                        Text("Aún no has escrito ninguna para este juego.")
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    ForEach(filtered) { card in
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(card.text)
                                .fixedSize(horizontal: false, vertical: true)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Button {
                                withAnimation(.snappy) { context.delete(card) }
                                Haptics.select()
                            } label: {
                                Image(systemName: "trash").font(.footnote.weight(.bold)).frame(width: 26, height: 26)
                            }
                            .buttonStyle(.glass)
                            .buttonBorderShape(.circle)
                            .tint(Neon.crimson.ink)
                            .accessibilityLabel("Borrar carta")
                        }
                    }
                }
            }
            .padding(.horizontal, Metrics.gutter)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(NightBackground(colors: [Neon.magenta, Neon.violet]))
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: mode) {
            if !editableGames.contains(game) { game = .neverHave }
            rejected = nil
        }
        .onChange(of: game) { rejected = nil }
    }

    private var showsDuplicate: Bool {
        rejected != nil && rejected == CustomCardRules.normalize(draft, for: game)
    }

    private var placeholder: String {
        switch game {
        case .neverHave: "Yo nunca he…"
        case .mostLikely: "¿Quién es más probable que…?"
        case .truthOrDrink: "Escribe una pregunta"
        default: "Escribe un reto"
        }
    }

    private func add() {
        guard let text = CustomCardRules.normalize(draft, for: game) else { return }
        let existing = cards.filter { $0.game == game && $0.mode == mode }.map(\.text)
        guard !CustomCardRules.isDuplicate(text, of: existing) else {
            withAnimation(.snappy) { rejected = text }
            Haptics.warning()
            return
        }
        context.insert(CustomCard(game: game, mode: mode, text: text))
        draft = ""
        Haptics.success()
    }
}
