import SwiftData
import SwiftUI

/// Ajustes → Mis cartas: the group's own cards, mixed into the app's. Written one at a time, or a whole list pasted
/// at once (80 questions copied from a chat, a note…), which the app splits into cards.
///
/// Three pieces that redraw on their own: the field (every keystroke stays inside it), the list (its own query,
/// filtered in the store, so only this game's cards are loaded) and this screen (game, section, messages).
struct CustomCardsView: View {
    @Environment(PartySession.self) private var session

    @State private var game: GameKind = .neverHave
    @State private var mode: PartyMode = .normal
    /// What the last list added, under the field until something else changes.
    @State private var notice: String?
    @State private var pasting = false

    /// The games that take the group's cards in each section.
    static func games(for mode: PartyMode) -> [GameKind] {
        mode == .hot ? [.neverHave, .mostLikely, .truthOrDrink, .dares] : [.neverHave, .mostLikely, .truthOrDrink]
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 24) {
                ScreenTitle(title: "Mis cartas", colors: [Neon.magenta, Neon.violet])
                    .padding(.bottom, -8)
                GlassSection(title: "Nueva carta", footer: footer, tint: Neon.magenta, lineInset: 0) {
                    if session.canUseHot {
                        CardModePicker(mode: $mode, prefix: "custom")
                    }
                    CardGamePicker(game: $game, games: Self.games(for: mode), mode: mode, prefix: "custom")
                    NewCardField(game: game, mode: mode, notice: $notice)
                    ActionRow(title: "Pegar una lista entera", symbol: "list.bullet.clipboard.fill", colors: [Neon.cyan, Neon.violet]) {
                        // The keyboard is put away for good. Left to come back for the field here as the other screen closes, it would
                        // still count for that one, already on its way down: it was squeezed, with its night out of place.
                        UIApplication.shared.frontWindow?.endEditing(true)
                        pasting = true
                    }
                    .accessibilityIdentifier("custom.paste")
                }
                // One pane for every game and section: the cards change inside it and it grows or shrinks to fit them.
                CustomCardList(game: game, mode: mode, notice: $notice)
            }
            .padding(.horizontal, Metrics.gutter)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .nightPage([Neon.magenta, Neon.violet])
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: mode) {
            withAnimation(.smooth(duration: 0.3)) {
                if !Self.games(for: mode).contains(game) { game = .neverHave }
                notice = nil
            }
        }
        .onChange(of: game) { withAnimation(.smooth(duration: 0.3)) { notice = nil } }
        .sheet(isPresented: $pasting) {
            PasteCardsSheet(game: $game, mode: $mode) { batch in
                withAnimation(.snappy) { notice = CustomCardRules.summary(of: batch) }
            }
            .displaySettings(session)
            .presentationBackground(Neon.canvas)
        }
    }

    private var footer: String {
        if let notice { return notice }
        if game == .dares {
            return "Usa {1} y {2} para que la app ponga nombres de jugadores. Ejemplo: «{1}, cántale una canción a {2}»."
        }
        return "Tus cartas se mezclan con las de la app. Si pegas varias de golpe, se separan solas."
    }
}

extension CustomCardsView {
    /// What there is in it that iOS has not seen anywhere else, bit by bit, and then all of it (see `Rehearsal`).
    static var pieces: [Rehearsal.Piece] {
        [
            Rehearsal.Piece("mis cartas: campo") { NewCardField(game: .neverHave, mode: .normal, notice: .constant(nil)) },
            Rehearsal.Piece("mis cartas: lista") { CustomCardList(game: .neverHave, mode: .normal, notice: .constant(nil)) },
            Rehearsal.Piece("mis cartas") { CustomCardsView() },
            Rehearsal.Piece("pegar una lista") { PasteCardsSheet(game: .constant(.neverHave), mode: .constant(.normal)) { _ in } },
        ]
    }
}

/// The field for one card. Pasting several lines into it adds them all at once, split into cards.
private struct NewCardField: View {
    let game: GameKind
    let mode: PartyMode
    @Binding var notice: String?

    @Environment(\.modelContext) private var context
    @State private var draft = ""
    /// The last card tried that was already in the game. The warning stays while the field still says the same. It comes
    /// and goes inside an animation, so the cards below make room for it instead of jumping.
    @State private var rejected: String?
    /// A card that is already there shakes the field.
    @State private var shakes: CGFloat = 0
    /// Cards added from here: the + turns once for each one, like the one for the players.
    @State private var added = 0
    @Environment(\.calmMotion) private var calmMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 10) {
                TextField(placeholder, text: $draft, axis: .vertical)
                    .lineLimit(1...4)
                    .submitLabel(.done)
                    .onChange(of: draft) { _, text in
                        guard text.contains(where: \.isNewline) else {
                            let staleNote = !text.isEmpty && notice != nil
                            let staleWarning = rejected != nil && rejected != CustomCardRules.normalize(text, for: game)
                            if staleNote || staleWarning {
                                withAnimation(.snappy(duration: 0.25)) {
                                    if staleNote { notice = nil }
                                    if staleWarning { rejected = nil }
                                }
                            }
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
                AddButton(tint: Neon.magenta, added: added) { add(draft) }
                    .disabled(CustomCardRules.normalize(draft, for: game) == nil)
                    .accessibilityLabel("Añadir")
                    .accessibilityIdentifier("custom.add")
            }
            .modifier(ShakeEffect(shakes: shakes, amplitude: calmMotion ? 0 : 8))
            if rejected != nil {
                Label("Esa carta ya la tienes en este juego.", systemImage: "exclamationmark.circle.fill")
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Neon.crimson.ink)
                    .transition(.pose(y: -16, fades: true))
            }
        }
        .onChange(of: game) { withAnimation(.smooth(duration: 0.3)) { rejected = nil } }
        .onChange(of: mode) { withAnimation(.smooth(duration: 0.3)) { rejected = nil } }
    }

    private var placeholder: String {
        switch game {
        case .neverHave: "Yo nunca he…"
        case .mostLikely: "¿Quién es más probable que…?"
        case .truthOrDrink: "Escribe una pregunta"
        default: "Escribe un reto"
        }
    }

    /// One card, or every card of a list when the text holds several.
    private func add(_ text: String) {
        let existing = CustomCard.texts(for: game, mode: mode, in: context)
        let batch = CustomCardRules.batch(from: text, for: game, existing: existing)
        // Several lines are a list even when only one card comes out of it («Aquí tienes:» and one question):
        // that card, never the lines glued together. When no line is a card, the text stays in the field on one
        // line, to be finished by hand.
        if batch.cards.count + batch.repeated > 1 || text.contains(where: \.isNewline) {
            guard batch != .init() else {
                draft = text.split(whereSeparator: \.isNewline).joined(separator: " ")
                return
            }
            withAnimation(.snappy) {
                CustomCard.insert(batch.cards, game: game, mode: mode, into: context)
                notice = CustomCardRules.summary(of: batch)
                rejected = nil
            }
            draft = ""
            if batch.cards.isEmpty {
                Haptics.warning()
            } else {
                added += 1
                Haptics.success()
            }
            return
        }
        guard let card = CustomCardRules.normalize(text, for: game) else { return }
        guard !CustomCardRules.isDuplicate(card, of: existing) else {
            withAnimation(.snappy(duration: 0.25)) { rejected = card }
            withAnimation(.linear(duration: 0.45)) { shakes += 1 }
            Haptics.warning()
            return
        }
        // The new card opens its place at the top of the list.
        withAnimation(.snappy) {
            context.insert(CustomCard(game: game, mode: mode, text: card))
            notice = nil
            rejected = nil
        }
        draft = ""
        added += 1
        Haptics.success()
    }
}

/// The group's cards for one game and section, newest first, a page at a time.
private struct CustomCardList: View {
    let game: GameKind
    let mode: PartyMode
    @Binding var notice: String?

    @Environment(\.modelContext) private var context
    @Query private var cards: [CustomCard]
    @State private var shown = Self.page
    @State private var confirmClear = false

    private static let page = 40

    init(game: GameKind, mode: PartyMode, notice: Binding<String?>) {
        self.game = game
        self.mode = mode
        _notice = notice
        let gameRaw = game.rawValue
        let modeRaw = mode.rawValue
        _cards = Query(filter: #Predicate<CustomCard> { $0.gameRaw == gameRaw && $0.modeRaw == modeRaw },
                       sort: \CustomCard.createdAt, order: .reverse)
    }

    var body: some View {
        GlassSection(title: cards.isEmpty ? "Tus cartas" : cards.count == 1 ? "1 carta tuya" : "\(cards.count) cartas tuyas", count: cards.count,
                     tint: Neon.violet, lineInset: 0) {
            if cards.isEmpty {
                Text("Aún no has escrito ninguna para este juego.")
                    .foregroundStyle(.quiet)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            ForEach(cards.prefix(shown)) { card in
                row(card)
            }
            if cards.count > shown {
                Button {
                    withAnimation(.snappy) { shown += Self.page }
                } label: {
                    Label("Ver \(min(Self.page, cards.count - shown)) más", systemImage: "chevron.down")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Neon.violet.ink)
                        .frame(maxWidth: .infinity)
                        .contentShape(.rect)
                }
                .buttonStyle(PressableStyle())
                .accessibilityIdentifier("custom.more")
            }
            if cards.count > 1 {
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
        // Another game or section starts again from its first page.
        .onChange(of: game) { shown = Self.page }
        .onChange(of: mode) { shown = Self.page }
        .confirmationDialog("¿Borrar todas tus cartas de \(game.title)?", isPresented: $confirmClear, titleVisibility: .visible) {
            Button("Borrar todas", role: .destructive) { clear() }
        } message: {
            Text("Solo las que has escrito o pegado tú en \(mode == .hot ? "el modo Hot" : "el modo Normal"). Las de la app no se tocan.")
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
                // Flat on purpose: a pane of glass per card, over the pane of the group, would cost more to draw than the
                // rest of the screen put together.
                Image(systemName: "trash")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Neon.crimson.ink)
                    .frame(width: 34, height: 34)
                    .background(Circle().fill(Neon.crimson.opacity(0.12)))
                    .contentShape(Circle().inset(by: -5))
            }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("Borrar carta")
        }
    }

    private func clear() {
        let doomed = cards
        withAnimation(.snappy) {
            for card in doomed { context.delete(card) }
            notice = nil
        }
        shown = Self.page
        Haptics.success()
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
    @Environment(\.calmMotion) private var calmMotion
    @State private var text = ""
    /// What the text gives, worked out when the text, the game or the section change (not on every redraw).
    @State private var batch = CustomCardRules.Batch()
    /// The cards already in the chosen game, read from the store and prepared for comparing once per game and
    /// section (not on every keystroke).
    @State private var known: Set<String> = []
    /// Splitting a very long text, off the main thread.
    @State private var parsing: Task<Void, Never>?
    /// The preview is out of date until that split comes back: nothing can be added meanwhile.
    @State private var working = false
    /// Chosen by hand: no longer guessed from the text.
    @State private var gameChosen = false
    @FocusState private var focused: Bool

    private static let previewCount = 8
    /// Texts up to this size (a few dozen cards) are split at once, while typing; longer ones in the background.
    private static let inlineLimit = 3_000

    var body: some View {
        let addTitle: String = batch.cards.isEmpty ? "Añadir" : "Añadir \(batch.cards.count)"
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    GlassSection(title: "Tu lista",
                                 footer: "Una por línea, numeradas o seguidas. La app las separa, les pone el principio que les falte y quita las repetidas.",
                                 tint: Neon.magenta, lineInset: 0) {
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
            .nightPage([Neon.magenta, Neon.violet])
            .navigationTitle("Pegar una lista")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar", systemImage: "xmark") { dismiss() }
                        .accessibilityIdentifier("paste.cancel")
                }
                ToolbarItemGroup(placement: .keyboard) {
                    Spacer()
                    Button("Ver las cartas", systemImage: "keyboard.chevron.compact.down") { focused = false }
                        .accessibilityIdentifier("paste.hideKeyboard")
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(addTitle) { add(batch) }
                        .buttonStyle(.glassProminent)
                        .tint(Neon.magenta)
                        .disabled(batch.cards.isEmpty || working)
                        .accessibilityIdentifier("paste.add")
                }
            }
        }
        .onChange(of: text) { old, new in
            // A list just pasted: the keyboard goes away so the preview below can be seen.
            if new.utf8.count > old.utf8.count + 40, new.contains(where: \.isNewline) { focused = false }
            refresh(guessing: true)
        }
        .onChange(of: game) { reload() }
        .onChange(of: mode) { reload() }
        .onAppear {
            reload()
            focused = true
        }
        .onDisappear { parsing?.cancel() }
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
            GlassSection(title: batch.cards.count == 1 ? "1 carta nueva" : "\(batch.cards.count) cartas nuevas", count: batch.cards.count,
                         footer: repeatedNote(batch.repeated), tint: Neon.violet, lineInset: 0) {
                if batch.cards.isEmpty {
                    Text("Todas estaban ya en este juego.")
                        .foregroundStyle(.quiet)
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
                        .foregroundStyle(.quiet)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityIdentifier("paste.preview")
            .transition(.pop(calm: calmMotion))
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

    private func reload() {
        known = CustomCardRules.keys(of: CustomCard.texts(for: game, mode: mode, in: context))
        refresh()
    }

    /// What splitting the text gives: the cards, or first another game that clearly fits the text better.
    private enum Parse: Sendable {
        case cards(CustomCardRules.Batch)
        case game(GameKind)
    }

    /// Splits the text again. While it hasn't been chosen by hand, the game is guessed from the text first.
    private func refresh(guessing: Bool = false) {
        parsing?.cancel()
        let text = text
        let game = game
        let known = known
        let candidates = guessing && !gameChosen ? CustomCardsView.games(for: mode) : []
        let work: @Sendable () -> Parse = {
            if !candidates.isEmpty, let guess = CustomCardRules.guessGame(for: text), guess != game,
               candidates.contains(guess) {
                return .game(guess)
            }
            return .cards(CustomCardRules.batch(from: text, for: game, known: known))
        }
        guard text.utf8.count > Self.inlineLimit else {
            parsing = nil
            working = false
            apply(work())
            return
        }
        // Thousands of lines: split in the background so the sheet keeps moving. Typing into them waits for a
        // pause first, and a newer text drops this one, so splits never pile up.
        working = true
        parsing = Task {
            if guessing { try? await Task.sleep(for: .milliseconds(150)) }
            guard !Task.isCancelled else { return }
            let result = await Task.detached(priority: .userInitiated, operation: work).value
            guard !Task.isCancelled else { return }
            working = false
            apply(result)
        }
    }

    private func apply(_ parse: Parse) {
        switch parse {
        case .cards(let cards):
            batch = cards
        case .game(let guess):
            // Its cards are read again (and the text split for it) by onChange(of: game).
            withAnimation(.snappy) { game = guess }
        }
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
