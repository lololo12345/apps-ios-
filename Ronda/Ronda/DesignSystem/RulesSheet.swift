import SwiftUI
import UIKit

/// What the «?» of a game opens: its rules, one by one, on a sheet with the night of that game behind it and no taller than what it says.
struct RulesSheet: View {
    let game: GameKind
    let colors: [Color]
    let lexicon: Lexicon
    var roundSeconds = 60
    /// Mezcla: there are cards of Hot among the rest.
    var mixed = false

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        // With big letters the longest ones are taller than the screen: then they scroll.
        ScrollView { page }
            .scrollBounceBehavior(.basedOnSize)
            .overlay(alignment: .topTrailing) { cross }
            .presentationDragIndicator(.visible)
            .presentationBackground { NightBackground(colors: colors) }
            .tint((colors.first ?? Neon.violet).ink)
    }

    private var page: RulesPage { RulesPage(game: game, colors: colors, soberMode: lexicon.soberMode, rules: rules.sentences + (mixed ? ["Jugáis en Mezcla: las cartas con la llama son de Hot."] : [])) }

    /// Dragging it down closes it too, but not everybody knows, and VoiceOver needs something to land on.
    private var cross: some View {
        Button { dismiss() } label: {
            Image(systemName: "xmark").font(.headline).frame(width: 24, height: 24)
        }
        .buttonStyle(.glass)
        .buttonBorderShape(.circle)
        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
        .accessibilityLabel("Cerrar")
        .accessibilityIdentifier("rules.close")
        // Level with the icon of the game.
        .padding(.top, 28)
        .padding(.trailing, 20)
    }

    /// The rules with this group's rounds (Ajustes → Rondas): their seconds and, in En la frente, the words it takes.
    private var rules: String {
        let text = lexicon.adapt(game.howToPlay).replacingOccurrences(of: "60 segundos", with: "\(roundSeconds) segundos")
        guard game == .forehead else { return text }
        let marks = Forehead.marks(seconds: roundSeconds)
        return text.replacingOccurrences(of: "con 6 aciertos", with: "con \(marks.star) aciertos")
            .replacingOccurrences(of: "con menos de 3,", with: "con menos de \(marks.safe),")
    }

    /// As tall as what it says, or the whole screen if that is not much more. Known before it comes up: a sheet that found it out on its way
    /// would change its mind in front of everybody.
    func detent(letters: DynamicTypeSize) -> PresentationDetent {
        guard let window = UIApplication.shared.frontWindow else { return .medium }
        let host = UIHostingController(rootView: page.dynamicTypeSize(letters))
        // It stands a little apart from the sides of the screen.
        let height = host.sizeThatFits(in: CGSize(width: window.bounds.width - 16, height: .greatestFiniteMagnitude)).height
        return height < window.bounds.height * 0.85 ? .height(height.rounded(.up)) : .large
    }
}

/// The rules of a game are open, on a sheet this tall.
struct OpenRules: Identifiable {
    let id = UUID()
    let detent: PresentationDetent
}

/// What there is to read. A view of its own: it is measured by itself before the sheet comes up.
private struct RulesPage: View {
    let game: GameKind
    let colors: [Color]
    let soberMode: Bool
    let rules: [String]

    @ScaledMetric(relativeTo: .body) private var dot: CGFloat = 7

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 14) {
                NeonBadge(symbol: game.symbol, colors: colors, motion: game.iconMotion, idleRest: game.idleRest, startDelay: 0.7)
                VStack(alignment: .leading, spacing: 3) {
                    Eyebrow("Cómo se juega", colors: colors, alignment: .leading)
                    Text(game.title)
                        .font(.title2.weight(.bold))
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            // Clear of the cross.
            .padding(.trailing, 48)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)

            // Each one on a line of its own: read out to a whole table, a paragraph is hard to follow.
            VStack(alignment: .leading, spacing: 12) {
                ForEach(Array(rules.enumerated()), id: \.offset) { _, rule in
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Circle()
                            .fill((colors.first ?? Neon.violet).ink)
                            .frame(width: dot, height: dot)
                            // Half-way up the small letters, not on the line they stand on.
                            .alignmentGuide(.firstTextBaseline) { $0[.bottom] + $0.height * 0.2 }
                            .accessibilityHidden(true)
                        Text(rule)
                            .foregroundStyle(.primary.opacity(0.95))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }

            VStack(alignment: .leading, spacing: 10) {
                if soberMode {
                    note("star.fill", "Modo sin alcohol: cada sorbo es un punto en el marcador.")
                }
                note("hand.raised.fill", "Siempre puedes pasar: nadie está obligado a nada.")
            }
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .glassPane((colors.first ?? Neon.violet).opacity(0.16), in: .rect(cornerRadius: 18, style: .continuous))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 24)
        .padding(.top, 24)
        .padding(.bottom, 14)
    }

    /// Icons in a fixed column, so both notes start at the same place.
    private func note(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: symbol)
                .frame(width: 20)
                .accessibilityHidden(true)
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.footnote.weight(.semibold))
        .foregroundStyle(.quiet)
    }
}
