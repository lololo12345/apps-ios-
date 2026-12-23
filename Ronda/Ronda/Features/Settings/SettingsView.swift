import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(PartySession.self) private var session
    @Environment(\.dismiss) private var dismiss
    /// How much of what comes after the first two groups is already built (everything: `Self.laterSteps`).
    @State private var built = 0
    private static let laterSteps = 8
    /// What fits on the tallest screen while the page is at the top, and one group more.
    private static let screenful = 2
    /// The sheet is going away for good.
    @State private var leaving = false
    @State private var place = PagePlace()

    /// Nobody draws anything because of it.
    private final class PagePlace {
        var isAtTop = true
    }

    var body: some View {
        NavigationStack {
            // Every group sits on its own pane of tinted Liquid Glass over the night lights. Each group is its own view
            // and reads only its own settings: flipping a switch redraws that group, not the whole page.
            ScrollView {
                VStack(spacing: 24) {
                    ScreenTitle(title: "Ajustes", colors: [Neon.violet, Neon.magenta])
                        .padding(.bottom, -8)
                    AppearanceSettings()
                    GameSettings()
                    // The sheet sets off with no more than what shows first. The next two groups are built while they are still
                    // under the edge of the screen, and the rest once it has settled, one at a time: neither the tap, nor the way
                    // up, nor a quick scroll waits for a whole page of glass.
                    if built >= 1 {
                        PenaltySettings()
                        TimeSettings()
                    }
                    if built >= 2 { ScreenSettings() }
                    if built >= 3 { ContentSettings() }
                    if built >= 4 { HotSettings() }
                    if built >= 5 { HelpSettings() }
                    if built >= 6 { ResetSettings() }
                    if built >= 7 { TipJarSection() }
                    if built >= 8 { ResponsibilitySettings() }
                }
                .padding(.horizontal, Metrics.gutter)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y + $0.contentInsets.top < 8 } action: { place.isAtTop = $1 }
            .task(id: leaving) {
                if leaving { await clearAway() } else { await build() }
            }
            .nightPage([Neon.violet, Neon.cyan])
            // The title lives in the content (ScreenTitle): the bar only holds «Listo».
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Listo") { dismiss() }
                }
            }
        }
        .background { FarewellWatch { leaving = $0 } }
        .presentationBackground(Neon.canvas)
        // A sheet already on screen does not pick up the app's new colour scheme by itself: switching
        // Apariencia here must repaint the sheet too, not only the screen behind it.
        .preferredColorScheme(session.appearance.colorScheme)
    }

    private func build() async {
        // The first pause lets the sheet set off, and the second, arrive.
        while built < Self.laterSteps {
            let pause = built == 0 ? 20 : built == 1 ? 380 : 30
            guard (try? await Task.sleep(for: .milliseconds(pause))) != nil else { return }
            built += 1
        }
    }

    /// The groups that nobody can see go first, one by one, while the phone takes the sheet down by itself. Left for when it is gone, iOS clears
    /// the whole page away at once, and the home does not feel the next finger until it has finished.
    private func clearAway() async {
        guard place.isAtTop, (try? await Task.sleep(for: .milliseconds(60))) != nil else { return }
        while built > Self.screenful {
            built -= 1
            guard (try? await Task.sleep(for: .milliseconds(16))) != nil else { return }
        }
    }
}

struct AppearanceSettings: View {
    @Environment(PartySession.self) private var session

    var body: some View {
        @Bindable var session = session
        GlassSection(title: "Apariencia",
                     footer: "Oscuro para la noche, claro para una tarde en la terraza, o automático como el iPhone.") {
            AppearancePicker(selection: $session.appearance)
        }
    }
}

struct GameSettings: View {
    @Environment(PartySession.self) private var session

    var body: some View {
        @Bindable var session = session
        GlassSection(title: "Juego",
                     footer: session.ageStatus == .minor
                        ? "Como eres menor, Ronda funciona siempre en modo sin alcohol: los sorbos son puntos y las cartas, las más suaves."
                        : "En modo sin alcohol los sorbos se convierten en puntos.",
                     tint: Neon.amber) {
            Toggle(isOn: $session.soberPreference) {
                RowLabel(title: "Modo sin alcohol", symbol: "star.fill", colors: [Neon.amber, Neon.orange],
                         trigger: session.soberPreference)
            }
            .disabled(session.ageStatus == .minor)
            .accessibilityIdentifier("settings.sober")
        }
    }
}

struct PenaltySettings: View {
    @Environment(PartySession.self) private var session

    var body: some View {
        @Bindable var session = session
        GlassSection(title: "Castigos y turnos",
                     footer: "\(session.lexicon.adapt(session.penaltyLevel.detail)) \(session.randomTurns ? "Le toca a alguien al azar, sin repetir hasta que hayáis jugado todos." : "Los turnos siguen el orden en que estáis sentados.")",
                     tint: Neon.orange) {
            VStack(alignment: .leading, spacing: 12) {
                RowLabel(title: "Castigos", symbol: "flame.fill", colors: [Neon.orange, Neon.crimson],
                         trigger: session.penaltyLevel)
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
            // The note below may take one more line: the page makes room for it smoothly.
            Toggle(isOn: $session.randomTurns.animation(.smooth(duration: 0.3))) {
                RowLabel(title: "Turnos al azar", symbol: "shuffle", colors: [Neon.cyan, Neon.violet],
                         trigger: session.randomTurns)
            }
            .accessibilityIdentifier("settings.randomTurns")
        }
    }
}

struct TimeSettings: View {
    @Environment(PartySession.self) private var session

    var body: some View {
        @Bindable var session = session
        GlassSection(title: "Tiempos",
                     footer: "Rondas: lo que dura cada turno de Mímica y En la frente. Mecha: cuánto puede tardar en explotar La Bomba.",
                     tint: Neon.cyan) {
            ChoiceRow(label: RowLabel(title: "Rondas", symbol: "timer", colors: [Neon.violet, Neon.cyan],
                                      trigger: session.roundLength)) {
                GlassSegmented(options: RoundLength.allCases, selection: $session.roundLength, compact: true,
                               title: \.title, colors: { _ in [Neon.violet, Neon.cyan] },
                               identifier: { "roundLength.\($0.rawValue)" })
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("settings.roundLength")
            ChoiceRow(label: RowLabel(title: "Mecha", symbol: "burst.fill", colors: [Neon.crimson, Neon.orange],
                                      trigger: session.fuseLength)) {
                GlassSegmented(options: FuseLength.allCases, selection: $session.fuseLength, compact: true,
                               title: \.title, colors: { _ in [Neon.crimson, Neon.orange] },
                               identifier: { "fuse.\($0.rawValue)" })
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("settings.fuse")
        }
    }
}

/// A title with its choices beside it or, when the text is big, under it: side by side the longest one would have to shrink
/// and be smaller than the rest.
private struct ChoiceRow<Choices: View>: View {
    let label: RowLabel
    @ViewBuilder let choices: Choices
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        if typeSize > .large {
            VStack(alignment: .leading, spacing: 12) {
                label
                choices
            }
        } else {
            HStack(spacing: 10) {
                label
                Spacer(minLength: 0)
                choices.frame(maxWidth: 210)
            }
        }
    }
}

struct ScreenSettings: View {
    @Environment(PartySession.self) private var session

    var body: some View {
        @Bindable var session = session
        GlassSection(title: "Pantalla",
                     footer: "Luz tenue baja los brillos de colores para jugar a oscuras. Efectos ligeros quita los brillos, lo que se mueve solo y el cristal de las tarjetas: va mejor en iPhones antiguos y gasta menos batería. La cuenta atrás y la ruleta siempre van a su ritmo, elijas las animaciones que elijas.",
                     tint: Neon.violet) {
            Toggle(isOn: $session.keepAwake) {
                RowLabel(title: "Pantalla siempre encendida", symbol: "sun.max.fill", colors: [Neon.amber, Neon.orange],
                         trigger: session.keepAwake)
            }
            .accessibilityIdentifier("settings.keepAwake")
            Toggle(isOn: $session.fullScreenGames) {
                RowLabel(title: "Pantalla completa al jugar", symbol: "arrow.up.left.and.arrow.down.right",
                         colors: [Neon.cyan, Neon.violet], detail: "Sin hora ni batería encima del juego",
                         trigger: session.fullScreenGames)
            }
            .accessibilityIdentifier("settings.fullScreen")
            Toggle(isOn: $session.largeCards) {
                RowLabel(title: "Letra grande en las cartas", symbol: "textformat.size", colors: [Neon.violet, Neon.magenta],
                         trigger: session.largeCards)
            }
            .accessibilityIdentifier("settings.largeCards")
            Toggle(isOn: $session.dimLights) {
                RowLabel(title: "Luz tenue", symbol: "sun.min.fill", colors: [Neon.violet, Neon.cyan],
                         detail: "Para jugar con las luces apagadas", trigger: session.dimLights)
            }
            .accessibilityIdentifier("settings.dimLights")
            Toggle(isOn: $session.lightEffects) {
                RowLabel(title: "Efectos ligeros", symbol: "leaf.fill", colors: [Neon.lime, Neon.cyan],
                         detail: session.saving?.note,
                         trigger: session.lightEffects)
            }
            .accessibilityIdentifier("settings.lightEffects")
            // While it is at work, the row above gains or loses a line: the page makes room for it smoothly.
            Toggle(isOn: $session.autoSaver.animation(.smooth(duration: 0.3))) {
                RowLabel(title: "Ahorro automático", symbol: "battery.25", colors: [Neon.lime, Neon.amber],
                         detail: "Menos luces en modo de bajo consumo o si el iPhone se calienta", trigger: session.autoSaver)
            }
            .accessibilityIdentifier("settings.autoSaver")
            VStack(alignment: .leading, spacing: 12) {
                RowLabel(title: "Animaciones", symbol: "wand.and.stars", colors: [Neon.magenta, Neon.violet],
                         trigger: session.motionSpeed)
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

struct ContentSettings: View {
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
                RowLabel(title: "Vibraciones", symbol: "iphone.radiowaves.left.and.right", colors: [Neon.violet, Neon.cyan],
                         trigger: haptics)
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

struct HotSettings: View {
    @Environment(PartySession.self) private var session

    var body: some View {
        @Bindable var session = session
        if session.canUseHot {
            GlassSection(title: "Modo Hot",
                         footer: session.rememberHot
                            ? "El aviso del modo Hot solo sale la primera vez."
                            : "El aviso del modo Hot sale cada vez que abres la app.",
                         tint: Neon.crimson) {
                Toggle(isOn: $session.rememberHot.animation(.smooth(duration: 0.3))) {
                    RowLabel(title: "Recordar la confirmación Hot", symbol: "flame", colors: [Neon.crimson, Neon.magenta],
                             trigger: session.rememberHot)
                }
                .accessibilityIdentifier("settings.rememberHot")
            }
        }
    }
}

/// Ajustes → Ayuda: the welcome pages again, over everything.
struct HelpSettings: View {
    @Environment(PartySession.self) private var session
    @State private var showing = false

    var body: some View {
        GlassSection(title: "Ayuda", footer: "Lo básico de Ronda en cinco pantallas: jugadores, modos, cartas y ajustes.",
                     tint: Neon.cyan) {
            ActionRow(title: "Cómo se juega", symbol: "sparkles", colors: [Neon.cyan, Neon.violet]) {
                showing = true
            }
            .accessibilityIdentifier("settings.tutorial")
        }
        .fullScreenCover(isPresented: $showing) {
            TutorialView(skipTitle: "Cerrar") { showing = false }
                // A root of its own, like every sheet: the display settings and the chosen appearance again.
                .displaySettings(session)
                .preferredColorScheme(session.appearance.colorScheme)
                .offPane()
        }
    }
}

/// Ajustes → Restablecer ajustes: everything here back to how the app came, after a confirmation.
struct ResetSettings: View {
    @Environment(PartySession.self) private var session
    @AppStorage("haptics") private var haptics = true
    @State private var confirm = false
    @State private var resets = 0

    var body: some View {
        let untouched = session.hasDefaultSettings && haptics
        GlassSection(title: "Restablecer",
                     footer: untouched
                        ? "Todos los ajustes están como venían."
                        : "Deja todos los ajustes como venían. Los jugadores, el marcador y tus cartas no se tocan.",
                     tint: Neon.orange) {
            ActionRow(title: "Restablecer ajustes", symbol: "arrow.uturn.backward", colors: [Neon.orange, Neon.crimson]) {
                confirm = true
            }
            .disabled(untouched)
            .accessibilityIdentifier("settings.reset")
            .sensoryFeedback(.success, trigger: resets)
        }
        .confirmationDialog("¿Restablecer todos los ajustes?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Restablecer", role: .destructive) { reset() }
        } message: {
            Text("Apariencia, juego, castigos, tiempos, pantalla, juegos visibles y vibraciones vuelven a como venían. Los jugadores, el marcador y tus cartas se quedan.")
        }
    }

    private func reset() {
        let turnsTheLight = session.appearance != .standard
        if turnsTheLight { ScreenMelt.play() }
        // Under the melting picture nobody sees anything move, and every text of the page would turn from black to white little by little.
        withAnimation(turnsTheLight ? nil : .smooth) {
            session.resetSettings()
            haptics = true
        }
        Haptics.enabled = true
        resets += 1
    }
}

struct ResponsibilitySettings: View {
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
                    .accessibilityHidden(true)
                Text(session.ageStatus == .minor
                     ? "Nadie está obligado a hacer ningún reto ni a contestar ninguna pregunta."
                     : "Bebe con responsabilidad. Si vas a conducir, no bebas. Nadie está obligado a beber ni a hacer ningún reto.")
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .font(.footnote)
            .foregroundStyle(.quiet)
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

/// Ajustes → Juegos visibles: hide the games the group never plays, and put the others in the order it likes.
struct GameVisibilityView: View {
    @Environment(PartySession.self) private var session
    @Environment(\.calmMotion) private var calmMotion
    /// The row on its way to another place.
    @State private var drag = TileDrag()
    /// How many of its games there are. All of them, but in a rehearsal: iOS learns the same from a couple, in a fraction of the time.
    private let rows: Int

    init(rows: Int = .max) { self.rows = rows }

    var body: some View {
        let order = GameOrder.complete(session.gameOrder).prefix(rows)
        ScrollView {
            VStack(spacing: 16) {
                ScreenTitle(title: "Juegos visibles", colors: [Neon.cyan, Neon.violet])
                GlassSection(title: "Juegos",
                             footer: "Los juegos ocultos no salen en el inicio. Siempre queda al menos uno a la vista. Mantén pulsado un juego y arrástralo para cambiarlo de sitio, aquí o en el inicio.",
                             tint: Neon.cyan, places: drag.places) {
                    ForEach(order) { kind in
                        Toggle(isOn: binding(for: kind)) { VisibleGameLabel(kind: kind, hidden: session.hiddenGames.contains(kind)) }
                            .disabled(isLastVisible(kind))
                            .contentShape(.rect)
                            .movable(kind, drag: drag, session: session, calm: calmMotion) { GameOrder.complete(session.gameOrder) }
                            .accessibilityIdentifier("visible.\(kind.rawValue)")
                    }
                }
                .movesGames(drag, session: session, calm: calmMotion, onlyUpAndDown: true, order: { GameOrder.complete(session.gameOrder) }) { kind in
                    FlyingRow(kind: kind)
                }
                // Over the section below too, when it goes that far.
                .zIndex(1)
                GlassSection(title: "Orden", footer: "Vuelve a poner los juegos como venían en la app.", tint: Neon.violet) {
                    ActionRow(title: "Orden original", symbol: "arrow.up.arrow.down", colors: [Neon.violet, Neon.cyan]) {
                        withAnimation(calmMotion ? nil : .snappy) { session.resetGameOrder() }
                        Haptics.select()
                    }
                    .disabled(GameOrder.isStandard(session.gameOrder))
                    .accessibilityIdentifier("visible.resetOrder")
                }
            }
            .padding(.horizontal, Metrics.gutter)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .nightPage([Neon.cyan, Neon.violet])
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

/// A game in Juegos visibles: its icon, its name and the grip that says the row can be picked up.
private struct VisibleGameLabel: View {
    let kind: GameKind
    let hidden: Bool

    var body: some View {
        HStack(spacing: 10) {
            // Each game's icon makes its own gesture when it's shown or hidden.
            RowLabel(title: kind.title, symbol: kind.symbol, colors: kind.gradient(for: .normal), trigger: hidden)
            Spacer(minLength: 0)
            Image(systemName: "line.3.horizontal")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.tertiary)
                .accessibilityHidden(true)
        }
    }
}

/// The row that goes along with the finger, on a card of its own.
private struct FlyingRow: View {
    let kind: GameKind
    @Environment(PartySession.self) private var session

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        let hidden = session.hiddenGames.contains(kind)
        Toggle(isOn: .constant(!hidden)) { VisibleGameLabel(kind: kind, hidden: hidden) }
            .tint(Neon.violet)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            // From one side of the pane to the other: the row itself stops short of its edges.
            .background { shape.fill(Neon.surfaceRaised).padding(.horizontal, -14) }
            .overlay {
                Rim([Neon.cyan.opacity(0.5), .white.opacity(0.16), Neon.cyan.opacity(0.25)], in: .rounded(18)).padding(.horizontal, -14)
            }
    }
}
