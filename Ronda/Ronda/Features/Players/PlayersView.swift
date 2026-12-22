import SwiftUI

struct PlayersView: View {
    var isFirstRun = false

    @Environment(PartySession.self) private var session
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            NightBackground(colors: [Neon.violet, Neon.cyan])
            List {
                Section {
                    VStack(alignment: .leading, spacing: 8) {
                        if isFirstRun {
                            Text("¿Quién juega?")
                                .font(.system(size: 34, weight: .black, design: .rounded))
                        }
                        Text("Escribid los nombres en el orden en el que estáis sentados: así la app sabe quién está a la izquierda y a la derecha de cada uno.")
                            .font(.callout)
                            .foregroundStyle(.secondary)
                    }
                    .listRowBackground(Color.clear)
                    .listRowSeparator(.hidden)

                    // Its own view: typing a name redraws the field, not the list of players under it.
                    PlayerEntry()
                }

                Section {
                    ForEach(Array(session.players.enumerated()), id: \.element.id) { index, player in
                        // Each player on a capsule of glass tinted with their seat's colour.
                        let tint = Self.seatColors[index % Self.seatColors.count]
                        HStack(spacing: 12) {
                            Text("\(index + 1)")
                                .font(.subheadline.weight(.heavy).monospacedDigit())
                                .foregroundStyle(tint.isBright ? Neon.ink : Color.white)
                                .frame(width: 30, height: 30)
                                .background {
                                    Circle().fill(LinearGradient(colors: [tint, tint.mix(with: .white, by: 0.25)], startPoint: .bottom, endPoint: .top))
                                }
                                .overlay(Circle().strokeBorder(.white.opacity(0.35), lineWidth: 0.8))
                                // Someone sits down before them, leaves or moves: the seat's number rolls.
                                .contentTransition(.numericText(value: Double(index)))
                                .motion(.snappy, value: index)
                            Text(player.name)
                                .font(.headline)
                                .lineLimit(1)
                                .minimumScaleFactor(0.75)
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 9)
                        .padding(.horizontal, 10)
                        .glassPane(tint.opacity(0.12), in: .capsule)
                        .overlay {
                            Capsule().strokeBorder(LinearGradient(colors: [tint.opacity(0.55), .white.opacity(0.15)], startPoint: .leading, endPoint: .trailing), lineWidth: 0.8)
                                .allowsHitTesting(false)
                        }
                        .listRowBackground(Color.clear)
                        .listRowSeparator(.hidden)
                        .listRowInsets(EdgeInsets(top: 4, leading: Metrics.gutter, bottom: 4, trailing: Metrics.gutter))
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
                    if !session.players.isEmpty {
                        Text(session.players.count == 1 ? "1 jugador · añade al menos otro" : "\(session.players.count) jugadores · arrastra para cambiar el orden")
                            .contentTransition(.numericText(value: Double(session.players.count)))
                            .motion(.snappy, value: session.players.count)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .environment(\.editMode, .constant(session.players.count > 1 ? .active : .inactive))
        }
        .navigationTitle(isFirstRun ? "" : "Jugadores")
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) {
            if isFirstRun {
                BigButton(title: session.players.count < 2 ? "Añade al menos 2 jugadores" : "¡A jugar!", symbol: "party.popper.fill", tint: Neon.magenta, identifier: "players.start") {
                    Haptics.success()
                    // The keyboard goes down as the page leaves. By itself it would stay up over the home screen until the
                    // very end, and then vanish.
                    UIApplication.shared.frontWindow?.endEditing(true)
                    session.setupDone = true
                }
                .disabled(session.players.count < 2)
                .padding(.horizontal, Metrics.gutter)
                .padding(.bottom, 8)
            }
        }
    }

    /// One neon per seat around the table, repeating after seven.
    private static let seatColors: [Color] = [Neon.cyan, Neon.magenta, Neon.lime, Neon.amber, Neon.violet, Neon.orange, Neon.rose]

}

/// The name field and its warning: the draft lives here, so each letter typed redraws only this.
private struct PlayerEntry: View {
    @Environment(PartySession.self) private var session
    @Environment(\.calmMotion) private var calmMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var draft = ""
    /// The last name that could not go in. The warning stays while the field still says the same.
    @State private var rejected: String?
    /// A name that can't go in shakes the field, like a wrong password.
    @State private var shakes: CGFloat = 0
    /// Players added from here: the + turns once for each one.
    @State private var added = 0
    @FocusState private var fieldFocused: Bool

    var body: some View {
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
            Button {
                add(draft)
            } label: {
                Image(systemName: "plus").font(.headline).frame(width: 22, height: 22)
                    .iconMotion(.turn, trigger: added)
            }
            .buttonStyle(.glassProminent)
            .buttonBorderShape(.circle)
            .disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
            .padding(6)
            .accessibilityLabel("Añadir jugador")
            .accessibilityIdentifier("players.add")
        }
        // Plain glass: an interactive one would swallow taps on the + button inside it.
        .glassPane(in: .capsule)
        .modifier(ShakeEffect(shakes: shakes, amplitude: calmMotion ? 0 : 8))
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .listRowInsets(EdgeInsets(top: 8, leading: Metrics.gutter, bottom: 8, trailing: Metrics.gutter))
        // Nobody yet: the keyboard comes up by itself, once the screen has slid in. Two big movements at once would get
        // in each other's way.
        .task {
            guard session.players.isEmpty else { return }
            if !LaunchOptions.holdsStill { try? await Task.sleep(for: .milliseconds(600)) }
            guard !Task.isCancelled else { return }
            fieldFocused = true
        }

        if rejected != nil {
            Text(session.players.count >= PlayerRules.maxPlayers
                 ? "Ya sois \(PlayerRules.maxPlayers): es el máximo de jugadores."
                 : "Ese nombre ya está o no es válido.")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(Neon.orange.ink)
                .listRowBackground(Color.clear)
                .listRowSeparator(.hidden)
        }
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
