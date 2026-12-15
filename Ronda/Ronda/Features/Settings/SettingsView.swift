import SwiftData
import SwiftUI

struct SettingsView: View {
    @Environment(PartySession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @AppStorage("haptics") private var haptics = true
    @State private var confirmAgeReset = false
    @State private var cardsReset = 0
    @State private var confirmNewNight = false
    @State private var nightsStarted = 0
    private static let cardCount = CardBank.allCards.count

    var body: some View {
        @Bindable var session = session
        let vibrate = haptics
        NavigationStack {
            Form {
                Section {
                    AppearancePicker(selection: $session.appearance)
                } header: {
                    Text("Apariencia")
                } footer: {
                    Text("Oscuro para la noche, claro para una tarde en la terraza, o automático como el iPhone.")
                }

                Section {
                    Toggle(isOn: $session.soberPreference) {
                        Label("Modo sin alcohol", systemImage: "star.fill")
                    }
                    .disabled(session.ageStatus == .minor)
                    .accessibilityIdentifier("settings.sober")
                } header: {
                    Text("Juego")
                } footer: {
                    Text(session.ageStatus == .minor
                         ? "Como eres menor, Ronda funciona siempre en modo sin alcohol: los sorbos son puntos."
                         : "En modo sin alcohol los sorbos se convierten en puntos y prendas.")
                }

                Section {
                    Picker(selection: $session.penaltyLevel) {
                        ForEach(PenaltyLevel.allCases) { Text($0.title).tag($0) }
                    } label: {
                        Label("Castigos", systemImage: "flame.fill")
                    }
                    .pickerStyle(.segmented)
                    .accessibilityIdentifier("settings.penalty")
                    Toggle(isOn: $session.randomTurns) {
                        Label("Turnos al azar", systemImage: "shuffle")
                    }
                    .accessibilityIdentifier("settings.randomTurns")
                } header: {
                    Text("Castigos y turnos")
                } footer: {
                    Text("\(session.lexicon.adapt(session.penaltyLevel.detail)) \(session.randomTurns ? "Le toca a alguien al azar, sin repetir hasta que hayáis jugado todos." : "Los turnos siguen el orden en que estáis sentados.")")
                }

                Section {
                    LabeledContent {
                        Picker("Tiempo de las rondas", selection: $session.roundLength) {
                            ForEach(RoundLength.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .frame(maxWidth: 190)
                        .accessibilityIdentifier("settings.roundLength")
                    } label: {
                        Label("Rondas", systemImage: "timer")
                    }
                    LabeledContent {
                        Picker("Mecha de la Bomba", selection: $session.fuseLength) {
                            ForEach(FuseLength.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .frame(maxWidth: 190)
                        .accessibilityIdentifier("settings.fuse")
                    } label: {
                        Label("Mecha", systemImage: "burst.fill")
                    }
                } header: {
                    Text("Tiempos")
                } footer: {
                    Text("Rondas: lo que dura cada turno de Mímica y En la frente. Mecha: cuánto puede tardar en explotar La Bomba.")
                }

                Section {
                    Toggle(isOn: $session.keepAwake) {
                        Label("Pantalla siempre encendida", systemImage: "sun.max.fill")
                    }
                    .accessibilityIdentifier("settings.keepAwake")
                    Toggle(isOn: $session.largeCards) {
                        Label("Letra grande en las cartas", systemImage: "textformat.size")
                    }
                    .accessibilityIdentifier("settings.largeCards")
                    Toggle(isOn: $session.lightEffects) {
                        Label("Efectos ligeros", systemImage: "leaf.fill")
                    }
                    .accessibilityIdentifier("settings.lightEffects")
                } header: {
                    Text("Pantalla")
                } footer: {
                    Text("Efectos ligeros quita las luces que se mueven, los brillos y las animaciones de las cartas: va mejor en iPhones antiguos y gasta menos batería.")
                }

                Section {
                    NavigationLink {
                        GameVisibilityView()
                    } label: {
                        LabeledContent {
                            Text(session.hiddenGames.isEmpty ? "Todos" : "\(GameKind.allCases.count - session.hiddenGames.count) de \(GameKind.allCases.count)")
                        } label: {
                            Label("Juegos visibles", systemImage: "square.grid.2x2.fill")
                        }
                    }
                    .accessibilityIdentifier("settings.visibleGames")
                    NavigationLink {
                        CustomCardsView()
                    } label: {
                        Label("Mis cartas", systemImage: "square.and.pencil")
                    }
                    .accessibilityIdentifier("settings.customCards")
                    Toggle(isOn: $haptics) {
                        Label("Vibraciones", systemImage: "iphone.radiowaves.left.and.right")
                    }
                    .onChange(of: haptics) { _, on in Haptics.enabled = on }
                    Button {
                        DeckMemory.standard.forgetAll()
                        cardsReset += 1
                    } label: {
                        Label("Empezar las cartas desde cero", systemImage: "arrow.counterclockwise")
                    }
                    .accessibilityIdentifier("settings.resetCards")
                    .sensoryFeedback(trigger: cardsReset) { _, _ in vibrate ? .success : nil }
                    Button {
                        confirmNewNight = true
                    } label: {
                        Label("Nueva noche", systemImage: "moon.stars.fill")
                    }
                    .accessibilityIdentifier("settings.newNight")
                    .sensoryFeedback(trigger: nightsStarted) { _, _ in vibrate ? .success : nil }
                } header: {
                    Text("Contenido")
                } footer: {
                    Text("\(Self.cardCount.formatted(.number.locale(Locale(identifier: "es_ES")))) cartas en la app. Ronda recuerda las que ya han salido, aunque cierres la app: no se repite ninguna hasta que salgan todas las de ese juego.")
                        .accessibilityIdentifier("settings.cardCount")
                }

                if session.canUseHot {
                    Section {
                        Toggle(isOn: $session.rememberHot) {
                            Label("Recordar la confirmación Hot", systemImage: "flame")
                        }
                        .accessibilityIdentifier("settings.rememberHot")
                    } header: {
                        Text("Modo Hot")
                    } footer: {
                        Text(session.rememberHot
                             ? "El aviso del modo Hot solo sale la primera vez."
                             : "El aviso del modo Hot sale cada vez que abres la app.")
                    }
                }

                Section {
                    Button {
                        confirmAgeReset = true
                    } label: {
                        Label("Cambiar la confirmación de edad", systemImage: "person.badge.shield.checkmark")
                    }
                    Label(session.ageStatus == .minor
                          ? "Nadie está obligado a hacer ningún reto ni a contestar ninguna pregunta."
                          : "Bebe con responsabilidad. Si vas a conducir, no bebas. Nadie está obligado a beber ni a hacer ningún reto.",
                          systemImage: "heart.fill")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("Responsabilidad")
                }
            }
            .scrollContentBackground(.hidden)
            .background(NightBackground(colors: [Neon.violet, Neon.cyan]))
            .navigationTitle("Ajustes")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Listo") { dismiss() }
                }
            }
            .confirmationDialog("¿Empezar una noche nueva?", isPresented: $confirmNewNight, titleVisibility: .visible) {
                Button("Nueva noche", role: .destructive) {
                    session.newNight()
                    nightsStarted += 1
                }
            } message: {
                Text("El marcador vuelve a cero, empieza el primer jugador y todas las cartas vuelven a estar sin estrenar. Los jugadores se quedan.")
            }
            .confirmationDialog("¿Volver a preguntar la edad?", isPresented: $confirmAgeReset, titleVisibility: .visible) {
                Button("Volver a preguntar") {
                    dismiss()
                    session.hotUnlocked = false
                    session.ageStatus = nil
                }
            }
        }
        .presentationBackground(Neon.canvas)
        // A sheet already on screen does not pick up the app's new colour scheme by itself: switching
        // Apariencia here must repaint the sheet too, not only the screen behind it.
        .preferredColorScheme(session.appearance.colorScheme)
    }
}

/// Ajustes → Juegos visibles: hide the games the group never plays.
struct GameVisibilityView: View {
    @Environment(PartySession.self) private var session

    var body: some View {
        List {
            Section {
                ForEach(GameKind.allCases) { kind in
                    Toggle(isOn: binding(for: kind)) {
                        Label {
                            Text(kind.title)
                        } icon: {
                            Image(systemName: kind.symbol)
                                .gradientText(kind.gradient(for: .normal))
                        }
                    }
                    .disabled(isLastVisible(kind))
                    .accessibilityIdentifier("visible.\(kind.rawValue)")
                }
            } footer: {
                Text("Los juegos ocultos no salen en el inicio. Siempre queda al menos uno a la vista.")
            }
        }
        .scrollContentBackground(.hidden)
        .background(NightBackground(colors: [Neon.cyan, Neon.violet]))
        .navigationTitle("Juegos visibles")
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

    private var editableGames: [GameKind] {
        mode == .hot ? [.neverHave, .mostLikely, .truthOrDrink, .dares] : [.neverHave, .mostLikely, .truthOrDrink]
    }

    var body: some View {
        let filtered = cards.filter { $0.game == game && $0.mode == mode }
        List {
            Section {
                if session.canUseHot {
                    Picker("Apartado", selection: $mode) {
                        ForEach(PartyMode.allCases) { Text($0.title).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }
                Picker("Juego", selection: $game) {
                    ForEach(editableGames) { Text($0.title).tag($0) }
                }
                HStack {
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
                    Button("Añadir") { add() }
                        .disabled(CustomCardRules.normalize(draft, for: game) == nil)
                        .accessibilityIdentifier("custom.add")
                }
            } footer: {
                Text(game == .dares
                     ? "Usa {1} y {2} para que la app ponga nombres de jugadores. Ejemplo: «{1}, cántale una canción a {2}»."
                     : "Tus cartas se mezclan con las de la app. Ideal para bromas internas del grupo.")
            }

            Section(filtered.count == 1 ? "1 carta tuya" : "\(filtered.count) cartas tuyas") {
                if filtered.isEmpty {
                    Text("Aún no has escrito ninguna para este juego.")
                        .foregroundStyle(.secondary)
                }
                ForEach(filtered) { card in
                    Text(card.text)
                }
                .onDelete { offsets in
                    for index in offsets { context.delete(filtered[index]) }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(NightBackground(colors: [Neon.magenta, Neon.violet]))
        .navigationTitle("Mis cartas")
        .onChange(of: mode) {
            if !editableGames.contains(game) { game = .neverHave }
        }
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
        context.insert(CustomCard(game: game, mode: mode, text: text))
        draft = ""
        Haptics.success()
    }
}
