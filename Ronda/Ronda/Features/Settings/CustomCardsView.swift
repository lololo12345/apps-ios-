import SwiftData
import SwiftUI

/// Ajustes → Mis cartas: the group's own cards, mixed into the app's. Written one at a time, or a whole list pasted
/// at once (80 questions copied from a chat, a note…), which the app splits into cards.
struct CustomCardsView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \CustomCard.createdAt, order: .reverse) private var cards: [CustomCard]
    @Environment(PartySession.self) private var session

    @State private var game: GameKind = .neverHave
    @State private var mode: PartyMode = .normal
    @State private var draft = ""
    /// The last card tried that was already in the list. The warning stays while the field still says the same.
    @State private var rejected: String?
    /// What the last list added, under the field until something else changes.
    @State private var notice: String?
    @State private var pasting = false
    @State private var confirmClear = false
    /// Long lists are shown a page at a time: every row is a pane of glass.
    @State private var shown = Self.page

    private static let page = 40

    /// The games that take the group's cards in each section.
    static func games(for mode: PartyMode) -> [GameKind] {
        mode == .hot ? [.neverHave, .mostLikely, .truthOrDrink, .dares] : [.neverHave, .mostLikely, .truthOrDrink]
    }

    var body: some View {
        let filtered = cards.filter { $0.game == game && $0.mode == mode }
        ScrollView {
            VStack(spacing: 24) {
                ScreenTitle(title: "Mis cartas", colors: [Neon.magenta, Neon.violet])
                    .padding(.bottom, -8)
                GlassSection(title: "Nueva carta", footer: footer, tint: Neon.magenta) {
                    if session.canUseHot {
                        CardModePicker(mode: $mode, prefix: "custom")
                    }
                    CardGamePicker(game: $game, games: Self.games(for: mode), mode: mode, prefix: "custom")
                    field
                    ActionRow(title: "Pegar una lista entera", symbol: "list.bullet.clipboard.fill", colors: [Neon.cyan, Neon.violet]) {
                        pasting = true
                    }
                    .accessibilityIdentifier("custom.paste")
                }
                list(filtered)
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
            if !Self.games(for: mode).contains(game) { game = .neverHave }
            startOver()
        }
        .onChange(of: game) { startOver() }
        .sheet(isPresented: $pasting) {
            PasteCardsSheet(game: $game, mode: $mode) { batch in
                withAnimation(.snappy) { notice = CustomCardRules.summary(of: batch) }
            }
            .displaySettings(session)
        }
        .confirmationDialog("¿Borrar todas tus cartas de \(game.title)?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Borrar todas", role: .destructive) { clear() }
        } message: {
            Text("Solo las que has escrito o pegado tú en \(mode == .hot ? "el modo Hot" : "el modo Normal"). Las de la app no se tocan.")
        }
    }

    // MARK: - Pieces

    private var footer: String {
        if showsDuplicate { return "Esa carta ya la tienes en este juego." }
        if let notice { return notice }
        if game == .dares {
            return "Usa {1} y {2} para que la app ponga nombres de jugadores. Ejemplo: «{1}, cántale una canción a {2}»."
        }
        return "Tus cartas se mezclan con las de la app. Si pegas varias de golpe, se separan solas."
    }

    private var field: some View {
        HStack(spacing: 10) {
            TextField(placeholder, text: $draft, axis: .vertical)
                .lineLimit(1...4)
                .submitLabel(.done)
                .onChange(of: draft) { _, text in
                    guard text.contains(where: \.isNewline) else {
                        if !text.isEmpty, notice != nil { notice = nil }
                        return
                    }
                    if text.split(whereSeparator: \.isNewline).count > 1 {
                        // A pasted list: split into cards at once.
                        add(text)
                    } else {
                        // The return key adds the card instead of starting a new line.
                        draft = text.filter { !$0.isNewline }
                        add(draft)
                    }
                }
                .accessibilityIdentifier("custom.field")
            Button {
                add(draft)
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

    private func list(_ filtered: [CustomCard]) -> some View {
        GlassSection(title: filtered.count == 1 ? "1 carta tuya" : "\(filtered.count) cartas tuyas", tint: Neon.violet) {
            if filtered.isEmpty {
                Text("Aún no has escrito ninguna para este juego.")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            ForEach(filtered.prefix(shown)) { card in
                row(card)
            }
            if filtered.count > shown {
                Button {
                    withAnimation(.snappy) { shown += Self.page }
                } label: {
                    Label("Ver \(min(Self.page, filtered.count - shown)) más", systemImage: "chevron.down")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Neon.violet.ink)
                        .frame(maxWidth: .infinity)
                        .contentShape(.rect)
                }
                .buttonStyle(PressableStyle())
                .accessibilityIdentifier("custom.more")
            }
            if filtered.count > 1 {
                Button {
                    confirmClear = true
                } label: {
                    Label("Borrar todas", systemImage: "trash")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Neon.crimson.ink)
                        .frame(maxWidth: .infinity)
                        .contentShape(.rect)
                }
                .buttonStyle(PressableStyle())
                .accessibilityIdentifier("custom.clear")
            }
        }
    }

    private func row(_ card: CustomCard) -> some View {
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

    // MARK: - Changes

    /// One card, or every card of a list when the text holds several.
    private func add(_ text: String) {
        let existing = cards.filter { $0.game == game && $0.mode == mode }.map(\.text)
        let batch = CustomCardRules.batch(from: text, for: game, existing: existing)
        if batch.cards.count + batch.repeated > 1 {
            CustomCard.insert(batch.cards, game: game, mode: mode, into: context)
            draft = ""
            rejected = nil
            withAnimation(.snappy) { notice = CustomCardRules.summary(of: batch) }
            if batch.cards.isEmpty { Haptics.warning() } else { Haptics.success() }
            return
        }
        guard let card = CustomCardRules.normalize(text, for: game) else { return }
        guard !CustomCardRules.isDuplicate(card, of: existing) else {
            withAnimation(.snappy) { rejected = card }
            Haptics.warning()
            return
        }
        context.insert(CustomCard(game: game, mode: mode, text: card))
        draft = ""
        notice = nil
        Haptics.success()
    }

    private func clear() {
        let doomed = cards.filter { $0.game == game && $0.mode == mode }
        withAnimation(.snappy) {
            for card in doomed { context.delete(card) }
        }
        startOver()
        Haptics.success()
    }

    /// Another game or section: its list from the top, no old messages.
    private func startOver() {
        rejected = nil
        notice = nil
        shown = Self.page
    }
}

/// Mis cartas → Pegar una lista entera: a long text split into cards, with a preview of what will be added. The
/// game is guessed from the text («Yo nunca…», «¿Quién es más probable…?», questions) until it's chosen by hand.
struct PasteCardsSheet: View {
    @Binding var game: GameKind
    @Binding var mode: PartyMode
    /// After adding them, with what was added.
    let onAdded: @MainActor (CustomCardRules.Batch) -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @Environment(PartySession.self) private var session
    @Query private var cards: [CustomCard]
    @State private var text = ""
    /// What the text gives, worked out when the text, the game or the section change (not on every redraw).
    @State private var batch = CustomCardRules.Batch()
    /// Chosen by hand: no longer guessed from the text.
    @State private var gameChosen = false
    @FocusState private var focused: Bool

    private static let previewCount = 8

    var body: some View {
        let addTitle: String = batch.cards.isEmpty ? "Añadir" : "Añadir \(batch.cards.count)"
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    GlassSection(title: "Tu lista",
                                 footer: "Una por línea, numeradas o seguidas. La app las separa, les pone el principio que les falte y quita las repetidas.",
                                 tint: Neon.magenta) {
                        if session.canUseHot {
                            CardModePicker(mode: $mode, prefix: "paste")
                        }
                        CardGamePicker(game: chosenGame, games: CustomCardsView.games(for: mode), mode: mode, prefix: "paste")
                        editor
                    }
                    preview(batch)
                }
                .padding(.horizontal, Metrics.gutter)
                .padding(.top, 8)
                .padding(.bottom, 32)
                .motion(.snappy(duration: 0.25), value: batch.cards.isEmpty && batch.repeated == 0)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            .background(NightBackground(colors: [Neon.magenta, Neon.violet]))
            .navigationTitle("Pegar una lista")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar", systemImage: "xmark") { dismiss() }
                        .accessibilityIdentifier("paste.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(addTitle) { add(batch) }
                        .buttonStyle(.glassProminent)
                        .tint(Neon.magenta)
                        .disabled(batch.cards.isEmpty)
                        .accessibilityIdentifier("paste.add")
                }
            }
        }
        .onChange(of: text) {
            guessGame()
            refresh()
        }
        .onChange(of: game) { refresh() }
        .onChange(of: mode) { refresh() }
        .onAppear { focused = true }
    }

    private var editor: some View {
        TextEditor(text: $text)
            .focused($focused)
            .frame(minHeight: 170, maxHeight: 320)
            .scrollContentBackground(.hidden)
            // UI tests type into the simulator's English keyboard, whose autocorrect would rewrite Spanish words.
            .autocorrectionDisabled(LaunchOptions.isUITesting)
            .overlay(alignment: .topLeading) {
                if text.isEmpty {
                    Text(example)
                        .foregroundStyle(.tertiary)
                        .padding(.top, 8)
                        .padding(.leading, 5)
                        .allowsHitTesting(false)
                        .accessibilityHidden(true)
                }
            }
            .accessibilityLabel("Tu lista de cartas")
            .accessibilityIdentifier("paste.text")
    }

    private var example: String {
        let lines = switch game {
        case .neverHave: "1. Yo nunca he…\n2. Yo nunca he…"
        case .mostLikely: "¿Quién es más probable que…?\n¿Quién es más probable que…?"
        case .truthOrDrink: "¿Cuál es tu mayor miedo?\n¿A quién besarías de aquí?"
        default: "{1}, baila con {2}\nHaz 10 flexiones"
        }
        return "Pega aquí tu lista, por ejemplo:\n" + lines
    }

    @ViewBuilder
    private func preview(_ batch: CustomCardRules.Batch) -> some View {
        if !batch.cards.isEmpty || batch.repeated > 0 {
            GlassSection(title: batch.cards.count == 1 ? "1 carta nueva" : "\(batch.cards.count) cartas nuevas",
                         footer: repeatedNote(batch.repeated), tint: Neon.violet) {
                if batch.cards.isEmpty {
                    Text("Todas estaban ya en este juego.")
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                ForEach(Array(batch.cards.prefix(Self.previewCount).enumerated()), id: \.offset) { _, card in
                    Text(card)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                if batch.cards.count > Self.previewCount {
                    Text("…y \(batch.cards.count - Self.previewCount) más")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("paste.preview")
            .transition(.opacity)
        }
    }

    private func repeatedNote(_ repeated: Int) -> String? {
        switch repeated {
        case 0: nil
        case 1: "1 repetida no se añade."
        default: "\(repeated) repetidas no se añaden."
        }
    }

    /// Changing the game by hand stops the guessing.
    private var chosenGame: Binding<GameKind> {
        Binding {
            game
        } set: { newGame in
            game = newGame
            gameChosen = true
        }
    }

    private func refresh() {
        let existing = cards.filter { $0.game == game && $0.mode == mode }.map(\.text)
        batch = CustomCardRules.batch(from: text, for: game, existing: existing)
    }

    private func guessGame() {
        guard !gameChosen, let guess = CustomCardRules.guessGame(for: text), guess != game,
              CustomCardsView.games(for: mode).contains(guess) else { return }
        withAnimation(.snappy) { game = guess }
    }

    private func add(_ batch: CustomCardRules.Batch) {
        guard !batch.cards.isEmpty else { return }
        CustomCard.insert(batch.cards, game: game, mode: mode, into: context)
        Haptics.success()
        onAdded(batch)
        dismiss()
    }
}

/// Normal ⇄ Hot for the group's cards.
private struct CardModePicker: View {
    @Binding var mode: PartyMode
    let prefix: String

    var body: some View {
        GlassSegmented(options: PartyMode.allCases, selection: $mode, compact: true,
                       title: \.title, symbol: { $0.symbol },
                       colors: { $0 == .hot ? [Neon.crimson, Neon.magenta] : [Neon.violet, Neon.cyan] },
                       identifier: { "\(prefix).mode.\($0.rawValue)" })
    }
}

/// The games that take the group's cards, side by side under the glass lens.
private struct CardGamePicker: View {
    @Binding var game: GameKind
    let games: [GameKind]
    let mode: PartyMode
    let prefix: String

    var body: some View {
        GlassSegmented(options: games, selection: $game, compact: true,
                       title: { $0.cardsTitle }, colors: { $0.gradient(for: mode) },
                       identifier: { "\(prefix).game.\($0.rawValue)" })
    }
}

private extension GameKind {
    /// Short enough for four side by side.
    var cardsTitle: String {
        switch self {
        case .neverHave: "Yo nunca"
        case .mostLikely: "¿Quién?"
        case .truthOrDrink: "Verdad"
        case .dares: "Retos"
        default: title
        }
    }
}
