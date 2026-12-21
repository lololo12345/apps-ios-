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
                            ContentUnavailableView(
                                "Aún no hay marcador",
                                systemImage: "trophy",
                                description: Text("Jugad un poco: cada vez que alguien \(session.lexicon.soberMode ? "sume puntos" : "beba"), aparecerá aquí.")
                            )
                            // The empty trophy waits, shaking now and then.
                            .idleIconMotion(.wiggle, rest: 4)
                            .padding(.top, 40)
                        } else {
                            // Only who has something on the board climbs the podium: no medal for 0.
                            podium(Array(standings.prefix(3).filter { $0.sips > 0 }))
                            VStack(spacing: 8) {
                                ForEach(standings, id: \.player.id) { standing in
                                    row(standing, max: standings.first?.sips ?? 1)
                                }
                            }
                            Text(summary(standings))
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
                    session.resetLedger()
                    Haptics.warning()
                }
            }
        }
        .presentationBackground(Neon.canvas)
        // Gold page, gold buttons: Cerrar, Reiniciar and the «−» of each row read on the amber glass.
        .tint(Neon.amber.ink)
        .onAppear {
            guard !grown else { return }
            withAnimation(reduceMotion ? nil : .spring(duration: 0.7, bounce: 0.25).delay(0.15)) { grown = true }
        }
    }

    private func podium(_ top: [SipLedger.Standing]) -> some View {
        // Classic podium order: 2nd, 1st, 3rd. A step nobody has earned yet keeps its place empty, so the first one
        // stays in the middle even when only one or two players have points.
        HStack(alignment: .bottom, spacing: 10) {
            ForEach([1, 0, 2], id: \.self) { index in
                if top.indices.contains(index) {
                    step(top[index])
                } else {
                    Color.clear.frame(maxWidth: .infinity, maxHeight: 1)
                }
            }
        }
        .padding(.top, 10)
    }

    private func step(_ standing: SipLedger.Standing) -> some View {
        // Ties share a step: medal and height follow the ranking position, not the slot.
        let rank = min(max(standing.position - 1, 0), 2)
        let height: CGFloat = grown ? [150, 110, 80][rank] : 28
        // Each step is a block of tinted Liquid Glass: gold, orange and magenta, with a magenta glow at its foot.
        let tint = [Neon.amber, Neon.orange, Neon.magenta][rank]
        let shape = RoundedRectangle(cornerRadius: 14, style: .continuous)
        return VStack(spacing: 6) {
            Text(["🥇", "🥈", "🥉"][rank]).font(.largeTitle)
            podiumName(standing.player.name)
            shape
                .fill(LinearGradient(colors: [.white.opacity(0.28), .clear, Neon.magenta.opacity(0.45)], startPoint: .top, endPoint: .bottom))
                .frame(height: height)
                .glassEffect(.regular.tint(tint.opacity(0.85)), in: shape)
                .overlay {
                    shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.7), .white.opacity(0.1)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
                }
                .overlay(alignment: .top) {
                    Text("\(standing.sips)")
                        .font(.title.weight(.black).monospacedDigit())
                        .foregroundStyle(tint.isBright ? Neon.ink : Color.white)
                        .padding(.top, 10)
                        .opacity(grown ? 1 : 0)
                }
        }
        .frame(maxWidth: .infinity)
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
        .font(.headline)
        .multilineTextAlignment(.center)
    }

    private func row(_ standing: SipLedger.Standing, max: Int) -> some View {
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
                // The bar grows as a transform (no layout pass per frame while it animates), over a faint track.
                Capsule()
                    .fill(Neon.amber.gradient)
                    .scaleEffect(x: max > 0 && grown ? CGFloat(standing.sips) / CGFloat(max) : 0.001, anchor: .leading)
                    .background(Capsule().fill(Color.primary.opacity(0.08)))
                    .frame(height: 6)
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
                Image(systemName: "minus")
                    .font(.footnote.weight(.bold))
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.glass)
            .buttonBorderShape(.circle)
            .disabled(standing.sips == 0)
            .accessibilityLabel("Quitar 1 a \(standing.player.name)")
            .accessibilityIdentifier("undo.\(standing.player.name)")
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 14)
        .glassEffect(.regular.tint(Neon.amber.opacity(standing.position == 1 ? 0.16 : 0.06)), in: .rect(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(LinearGradient(colors: [Neon.amber.opacity(standing.position == 1 ? 0.6 : 0.25), .white.opacity(0.1)],
                                             startPoint: .leading, endPoint: .trailing), lineWidth: 0.8)
                .allowsHitTesting(false)
        }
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
