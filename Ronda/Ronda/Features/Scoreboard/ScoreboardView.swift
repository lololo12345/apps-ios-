import SwiftUI

struct ScoreboardView: View {
    @Environment(PartySession.self) private var session
    @Environment(\.dismiss) private var dismiss
    @Environment(\.calmMotion) private var reduceMotion
    @State private var confirmReset = false
    @State private var grown = false

    var body: some View {
        let standings = session.ledger.standings(for: session.players)
        NavigationStack {
            ZStack {
                NightBackground(colors: [Neon.amber, Neon.magenta])
                ScrollView {
                    VStack(spacing: 22) {
                        if session.ledger.total(for: session.players) == 0 {
                            ContentUnavailableView {
                                Label {
                                    Text("Aún no hay marcador")
                                } icon: {
                                    // The empty trophy waits for a winner, held up now and then.
                                    Image(systemName: "trophy")
                                        .idleIconMotion(.lift, rest: 3.5, delay: 0.9)
                                }
                            } description: {
                                Text("Jugad un poco: cada vez que alguien \(session.lexicon.soberMode ? "sume puntos" : "beba"), aparecerá aquí.")
                            }
                            .padding(.top, 40)
                            .transition(.pop(calm: reduceMotion))
                        } else {
                            // Only who has something on the board climbs the podium: no medal for 0.
                            podium(Array(standings.prefix(3).filter { $0.sips > 0 }))
                                .transition(.pop(calm: reduceMotion))
                            // One container for every row: their glass is drawn in a single pass. Its spacing is under
                            // the gap, so they only touch, like drops, while two of them swap places.
                            GlassEffectContainer(spacing: 4) {
                                VStack(spacing: 8) {
                                    ForEach(Array(standings.enumerated()), id: \.element.player.id) { index, standing in
                                        row(standing, max: standings.first?.sips ?? 1, index: index)
                                    }
                                }
                            }
                            .transition(.pop(calm: reduceMotion))
                            Text(summary(standings))
                                .contentTransition(.opacity)
                                .font(.footnote)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                        }
                    }
                    .padding(Metrics.gutter)
                }
            }
            .navigationTitle("Marcador")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cerrar") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button("Reiniciar", role: .destructive) { confirmReset = true }
                        .disabled(session.ledger.total(for: session.players) == 0)
                }
            }
            .confirmationDialog("¿Reiniciar el marcador?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Reiniciar", role: .destructive) {
                    // The podium steps back and the trophy takes its place, waiting for the next night.
                    withAnimation(.smooth(duration: 0.4)) { session.resetLedger() }
                    Haptics.warning()
                }
            }
        }
        .presentationBackground(Neon.canvas)
        // Gold page, gold buttons: Cerrar, Reiniciar and the «−» of each row read on the amber glass.
        .tint(Neon.amber.ink)
        .onAppear {
            // Each step and each bar rises with its own delay (`rise`).
            grown = true
        }
    }

    private func podium(_ top: [SipLedger.Standing]) -> some View {
        // Classic podium order: 2nd, 1st, 3rd. A step nobody has earned yet is only sketched, so the podium is whole and the
        // first one stays in the middle even when only one or two players have points.
        GlassEffectContainer(spacing: 6) {
            HStack(alignment: .bottom, spacing: 10) {
                ForEach([1, 0, 2], id: \.self) { index in
                    if top.indices.contains(index) {
                        step(top[index])
                    } else {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .strokeBorder(Color.primary.opacity(0.14), style: StrokeStyle(lineWidth: 1, lineCap: .round, dash: [2, 6]))
                            .frame(height: Self.steps[index])
                            .frame(maxWidth: .infinity)
                            .accessibilityHidden(true)
                    }
                }
            }
        }
        .padding(.top, 10)
    }

    /// How high the first, the second and the third stand.
    private static let steps: [CGFloat] = [150, 110, 80]

    /// The way up of a step or a bar when the scoreboard opens, `delay` seconds after the sheet starts to come up.
    private func rise(after delay: Double) -> Animation? {
        reduceMotion ? nil : .spring(duration: 0.7, bounce: 0.25).delay(LaunchOptions.holdsStill ? 0 : delay)
    }

    private func step(_ standing: SipLedger.Standing) -> some View {
        // Ties share a step: medal and height follow the ranking position, not the slot.
        let rank = min(max(standing.position - 1, 0), 2)
        let full = Self.steps[rank]
        let low: CGFloat = 28
        // Each step is a block of tinted Liquid Glass: gold, orange and magenta, with a magenta glow at its foot.
        let tint = [Neon.amber, Neon.orange, Neon.magenta][rank]
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return VStack(spacing: 6) {
            VStack(spacing: 6) {
                Text(["🥇", "🥈", "🥉"][rank]).font(.largeTitle)
                    .contentTransition(.opacity)
                    // The medal pops out once its step is up.
                    .scaleEffect(grown ? 1 : 0.2, anchor: .bottom)
                    .opacity(grown ? 1 : 0)
                    .motion(rise(after: 0.45 + Double(2 - rank) * 0.16), value: grown)
                    // Where it goes is the business of its step: left to its own, later animation, it would ride up after the
                    // name and cross it.
                    .geometryGroup()
                podiumName(standing.player.name)
            }
            // Whoever is on the step rides up with it.
            .offset(y: grown ? 0 : full - low)
            shape
                .fill(LinearGradient(colors: [.white.opacity(0.28), .clear, Neon.magenta.opacity(0.45)], startPoint: .top, endPoint: .bottom))
                .frame(height: grown ? full : low)
                .overlay {
                    shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.7), .white.opacity(0.1)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
                }
                .overlay(alignment: .top) {
                    Text("\(standing.sips)")
                        .font(.title.weight(.black).monospacedDigit())
                        // «−1» in a row below: the number rolls on its step too.
                        .contentTransition(.numericText(value: Double(standing.sips)))
                        .foregroundStyle(tint.isBright ? Neon.ink : Color.white)
                        .padding(.top, 10)
                        .opacity(grown ? 1 : 0)
                }
                // Last, so the number and the rim are part of what the glass carries: the container draws every pane over
                // whatever is laid on it afterwards.
                .glassPane(tint.opacity(0.85), in: shape)
                // Its foot never leaves the ground: the step has its whole place from the start and fills it from below.
                .frame(height: full, alignment: .bottom)
        }
        .frame(maxWidth: .infinity)
        // Like a real podium: third first, then second, and the winner last.
        .motion(rise(after: 0.15 + Double(2 - rank) * 0.16), value: grown)
        .accessibilityElement(children: .combine)
    }

    /// A name on the podium: one line if it fits, else two split between words («Guadalupe / Sofía»), never inside
    /// a word («Maximil-iano»). A line that is still too wide shrinks a little instead of being cut.
    private func podiumName(_ name: String) -> some View {
        let lines = name.split(separator: " ", maxSplits: 1).map(String.init)
        return ViewThatFits(in: .horizontal) {
            Text(name)
                .lineLimit(1)
            VStack(spacing: 0) {
                ForEach(lines.indices, id: \.self) { index in
                    Text(lines[index])
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                }
            }
        }
        // Someone else climbs onto the step: the name melts into the new one.
        .contentTransition(.opacity)
        .font(.headline)
        .multilineTextAlignment(.center)
    }

    private func row(_ standing: SipLedger.Standing, max: Int, index: Int) -> some View {
        HStack(spacing: 12) {
            Text("\(standing.position)")
                .font(.subheadline.weight(.heavy).monospacedDigit())
                .frame(width: 26)
                .foregroundStyle(.secondary)
            // The name gets the whole width, with the bar under it: long names («Maximiliano José») fit.
            VStack(alignment: .leading, spacing: 7) {
                Text(standing.player.name)
                    .font(.headline)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                FillBar(fraction: max > 0 && grown ? Double(standing.sips) / Double(max) : 0, fill: Neon.amber.gradient)
                    .motion(rise(after: 0.25 + Double(min(index, 8)) * 0.05), value: grown)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text("\(standing.sips)")
                .font(.headline.monospacedDigit())
                .frame(minWidth: 30, alignment: .trailing)
                .contentTransition(.numericText(value: Double(standing.sips)))
            Button {
                withAnimation(.snappy) { session.undoSip(for: standing.player) }
                Haptics.select()
            } label: {
                // A plain disc: glass on top of glass is one more pane per player, and both would melt together.
                Image(systemName: "minus")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(Neon.amber.ink)
                    .frame(width: 36, height: 36)
                    .background {
                        Circle().fill(Color.primary.opacity(0.10))
                            .overlay(Circle().strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.8))
                    }
                    .frame(width: 44, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(PressableStyle())
            .disabled(standing.sips == 0)
            .opacity(standing.sips == 0 ? 0.4 : 1)
            .accessibilityLabel("Quitar 1 a \(standing.player.name)")
            .accessibilityIdentifier("undo.\(standing.player.name)")
        }
        .padding(.vertical, 8)
        .padding(.leading, 14)
        .padding(.trailing, 10)
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(LinearGradient(colors: [Neon.amber.opacity(standing.position == 1 ? 0.6 : 0.25), .white.opacity(0.1)],
                                             startPoint: .leading, endPoint: .trailing), lineWidth: 0.8)
                .allowsHitTesting(false)
        }
        // The container draws every pane over what is laid on it afterwards, so the rim goes before.
        .glassPane(Neon.amber.opacity(standing.position == 1 ? 0.16 : 0.06), in: .rect(cornerRadius: 18, style: .continuous))
    }

    private func summary(_ standings: [SipLedger.Standing]) -> String {
        let total = session.ledger.total(for: session.players)
        // The tally already holds what was played: no Ajustes → Castigos scaling here, only the right noun.
        let unit = total == 1 ? (session.lexicon.soberMode ? "punto" : "sorbo") : session.lexicon.unitTitle.lowercased()
        let free = standings.filter { $0.sips == 0 }.map(\.player.name)
        var text = "Total de la noche: \(total) \(unit)."
        if !free.isEmpty {
            let names = free.spanishList
            text += free.count == 1 ? " Se ha librado \(names)." : " Se han librado \(names)."
        }
        return text
    }
}
