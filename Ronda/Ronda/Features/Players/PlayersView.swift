import SwiftUI

/// Who is playing, in the order they sit. The field stays in its place at the top while the names go under it, and each name
/// that goes in is brought into view: with the keyboard up there is little room, and the last one typed is the one people
/// look for.
struct PlayersView: View {
    var isFirstRun = false

    @Environment(PartySession.self) private var session

    var body: some View {
        ZStack {
            NightBackground(colors: [Neon.violet, Neon.cyan])
            ScrollViewReader { list in
                seats
                    .onChange(of: session.players.map(\.id)) { before, now in
                        // Somebody else sits down (a new order or a farewell moves nothing).
                        guard now.count > before.count, let last = now.last else { return }
                        withAnimation(.snappy) { list.scrollTo(last, anchor: .bottom) }
                    }
            }
        }
        .navigationTitle(isFirstRun ? "" : "Jugadores")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var seats: some View {
        List {
            Section {
                ForEach(Array(session.players.enumerated()), id: \.element.id) { index, player in
                    PlayerSeat(number: index + 1, name: player.name, tint: Self.seatColors[index % Self.seatColors.count])
                }
                .onDelete { offsets in
                    // Who goes is read before anyone is removed: each removal shifts the seats after it.
                    let leaving = offsets.compactMap { session.players.indices.contains($0) ? session.players[$0] : nil }
                    for player in leaving { session.removePlayer(player) }
                }
                .onMove { source, destination in
                    session.movePlayers(from: source, to: destination)
                }
            } header: {
                // iOS's grey for a heading can hardly be read out of a pane by day.
                if !session.players.isEmpty { SeatCount(count: session.players.count).foregroundStyle(.quiet) }
            } footer: {
                // Right under the field while there is nobody; then the names push it down.
                Text("Escribid los nombres en el orden en el que estáis sentados: así la app sabe quién está a la izquierda y a la derecha de cada uno.")
                    .font(.subheadline)
                    // A colour of its own: `.secondary` would dim the footer's grey once more, and it could hardly be read.
                    .foregroundStyle(.quiet)
                    .padding(.top, session.players.isEmpty ? 0 : 6)
            }
        }
        .scrollContentBackground(.hidden)
        .contentMargins(.top, 10, for: .scrollContent)
        .environment(\.editMode, .constant(session.players.count > 1 ? .active : .inactive))
        .safeAreaBar(edge: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 12) {
                if isFirstRun {
                    Text("¿Quién juega?")
                        .font(.system(size: 34, weight: .black, design: .rounded))
                        .padding(.horizontal, 16)
                        .accessibilityAddTraits(.isHeader)
                }
                // Its own view: typing a name redraws the field, not the list of players under it.
                PlayerEntry()
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Metrics.gutter)
            .padding(.top, isFirstRun ? 20 : 6)
            .padding(.bottom, 6)
        }
        .safeAreaBar(edge: .bottom, spacing: 0) {
            if isFirstRun {
                BigButton(title: session.players.count < 2 ? "Añade al menos 2 jugadores" : "¡A jugar!", symbol: "party.popper.fill", tint: Neon.magenta, waits: true, identifier: "players.start") {
                    Haptics.success()
                    // The keyboard goes down as the page leaves. By itself it would stay up over the home screen until the
                    // very end, and then vanish.
                    UIApplication.shared.frontWindow?.endEditing(true)
                    session.setupDone = true
                }
                .preparesNextPage()
                .disabled(session.players.count < 2)
                .padding(.horizontal, Metrics.gutter)
                .padding(.vertical, 8)
            }
        }
    }

    /// One neon per seat around the table, repeating after seven.
    private static let seatColors: [Color] = [Neon.cyan, Neon.magenta, Neon.lime, Neon.amber, Neon.violet, Neon.orange, Neon.rose]
}

/// How many they are and what to do next: on one line or, with big letters, on two.
private struct SeatCount: View {
    let count: Int
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let people = count == 1 ? "1 jugador" : "\(count) jugadores"
        // The size of the letters says which one. `ViewThatFits` can't have a number that rolls inside (see `ScrollsIfNeeded`).
        if typeSize < .xxxLarge {
            Rolling("\(people) · \(count == 1 ? "añade al menos otro" : "arrastra para ordenar")", value: Double(count))
                .minimumScaleFactor(0.8)
        } else {
            // One piece of text can't go on under the number that rolls in front of it.
            VStack(alignment: .leading, spacing: 2) {
                Rolling(people, value: Double(count))
                Text(count == 1 ? "Añade al menos otro" : "Arrastra para ordenar")
            }
        }
    }
}

/// Somebody at the table: their number and their name on a capsule of their seat's colour.
private struct PlayerSeat: View {
    let number: Int
    let name: String
    let tint: Color

    var body: some View {
        HStack(spacing: 12) {
            // Someone sits down before them, leaves or moves: the seat's number rolls.
            Rolling(number)
                .font(.subheadline.weight(.heavy).monospacedDigit())
                .foregroundStyle(tint.isBright ? Neon.ink : Color.white)
                .frame(width: 30, height: 30)
                .background {
                    Circle().fill(LinearGradient(colors: [tint, tint.mix(with: .white, by: 0.25)], startPoint: .bottom, endPoint: .top))
                }
                .overlay(Circle().strokeBorder(.white.opacity(0.35), lineWidth: 0.8))
            Text(name)
                .font(.headline)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Spacer(minLength: 0)
        }
        .padding(.vertical, 9)
        .padding(.horizontal, 10)
        .glassPane(tint.opacity(0.16), in: .capsule)
        // Painted, not real glass: the row of a list cuts off the shadow that glass casts around itself, and on a light
        // page the cut shows as a grey box round every name.
        .environment(\.paintedPanes, true)
        .overlay {
            Rim([tint.opacity(0.6), .white.opacity(0.18)], in: .capsule, lineWidth: 0.8, from: .leading, to: .trailing)
        }
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: 4, leading: Metrics.gutter, bottom: 4, trailing: Metrics.gutter))
    }
}

/// The name field and its warning: the draft lives here, so each letter typed redraws only this.
struct PlayerEntry: View {
    @Environment(PartySession.self) private var session
    @Environment(\.calmMotion) private var calmMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.pageTurn) private var page
    /// The page that comes after this one, the first evening.
    @Environment(PreparedPage.self) private var prepared: PreparedPage?
    @State private var draft = ""
    /// The last name that could not go in. The warning stays while the field still says the same.
    @State private var rejected: String?
    /// A name that can't go in shakes the field, like a wrong password.
    @State private var shakes: CGFloat = 0
    /// Players added from here: the + turns once for each one.
    @State private var added = 0
    @FocusState private var fieldFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            field
            if rejected != nil {
                Label {
                    Text(session.players.count >= PlayerRules.maxPlayers ? "Ya sois \(PlayerRules.maxPlayers): es el máximo de jugadores."
                                                                         : "Ese nombre ya está o no es válido.")
                } icon: {
                    Image(systemName: "exclamationmark.circle.fill").accessibilityHidden(true)
                }
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(Neon.orange.ink)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    // A pane of its own: on a small iPhone the first names go by right behind it, and nothing could be read.
                    .glassPane(Neon.orange.opacity(0.16), in: .capsule)
                    .transition(.pop(calm: calmMotion))
            }
        }
        // Nobody yet: the keyboard comes up by itself, once the screen has slid in. Two big movements at once would get
        // in each other's way.
        .task(id: page?.waiting) {
            guard page?.waiting != true, session.players.isEmpty else { return }
            if !LaunchOptions.holdsStill { try? await Task.sleep(for: .milliseconds(600)) }
            guard !Task.isCancelled else { return }
            fieldFocused = true
        }
        // The names are in and nobody is typing: the home is made now, while they look at the list. It has so much glass in it
        // that a quick tap on the button would catch it half-made, and the page would start to turn late.
        .task(id: enoughNames) {
            guard enoughNames, let prepared, prepared.page == nil,
                  (try? await Task.sleep(for: .milliseconds(700))) != nil else { return }
            prepared.page = session.pagesAhead.dropFirst().first
        }
    }

    private var enoughNames: Bool { draft.isEmpty && session.players.count >= 2 }

    private var field: some View {
        HStack(spacing: 10) {
            // Vertical so that Return writes a line break, which adds the name (`typed`). In a field of a single line it closes
            // the keyboard: it went down and came back up with every player.
            TextField("Nombre", text: $draft, axis: .vertical)
                .lineLimit(1...(typeSize.isAccessibilitySize ? 2 : 1))
                .textInputAutocapitalization(.words)
                .autocorrectionDisabled()
                .submitLabel(.next)
                .focused($fieldFocused)
                .onChange(of: draft) { _, text in typed(text) }
                .padding(.vertical, 12)
                .padding(.leading, 16)
                .accessibilityIdentifier("players.field")
            AddButton(tint: Neon.violet, added: added) { add(draft) }
                .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
                .padding(6)
                .accessibilityLabel("Añadir jugador")
                .accessibilityIdentifier("players.add")
        }
        // Plain glass: an interactive one would swallow taps on the + button inside it.
        .glassPane(in: .capsule)
        .modifier(ShakeEffect(shakes: shakes, amplitude: calmMotion ? 0 : 8))
    }

    /// Return adds the name; several lines at once are a pasted list. The warning goes away as soon as the name is being
    /// fixed.
    private func typed(_ text: String) {
        if text.contains(where: \.isNewline) {
            add(text)
        } else if let rejected, rejected != text {
            withAnimation(.snappy) { self.rejected = nil }
        }
    }

    /// Everyone in the text sits down, one name per line. They slide into the list instead of popping in.
    private func add(_ text: String) {
        var seated = 0
        withAnimation(.snappy) {
            for name in text.split(whereSeparator: \.isNewline) where session.addPlayer(named: String(name)) { seated += 1 }
        }
        if seated > 0 {
            draft = ""
            added += 1
            Haptics.tap()
        } else {
            let name = text.filter { !$0.isNewline }
            draft = name
            if !name.trimmingCharacters(in: .whitespaces).isEmpty {
                withAnimation(.snappy) { rejected = name }
                withAnimation(.linear(duration: 0.45)) { shakes += 1 }
                Haptics.warning()
            }
        }
        fieldFocused = true
    }
}
