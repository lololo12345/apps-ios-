import SwiftUI

/// Liquid Glass segmented control: a clear glass track (a groove, in a card) and a coloured lens that glides, with a little bounce,
/// to the chosen option, or follows the finger when dragged (see `LensTrack`). Used for Normal ⇄ Hot, Suave ⇄ Fiesta
/// and the choices in Ajustes.
struct GlassSegmented<Value: Hashable & Identifiable>: View {
    let options: [Value]
    @Binding var selection: Value
    var compact = false
    let title: (Value) -> String
    var symbol: (Value) -> String? = { _ in nil }
    /// The lens takes the colours of the option it sits on.
    let colors: (Value) -> [Color]
    let identifier: (Value) -> String
    /// A finger has just landed on the control (see `LensTrack`).
    var touched: @MainActor () -> Void = {}

    @Environment(\.calmMotion) private var calmMotion

    var body: some View {
        LensTrack(options: options, selection: selection, spacing: compact ? 2 : 4, touched: touched,
                  select: { option in
                      withAnimation(calmMotion ? .smooth(duration: 0.2) : .lens) {
                          selection = option
                      }
                  },
                  label: title, identifier: identifier) { option, highlighted, lifted in
            segment(option, highlighted: highlighted, lifted: lifted)
        } lens: { option, lifted in
            GlassLens(colors: colors(option), lifted: lifted)
        }
        // From there on the longest word had to shrink on its own, next to others much bigger than it.
        .dynamicTypeSize(...(compact ? DynamicTypeSize.xxxLarge : .accessibility1))
        .padding(compact ? 3 : 5)
        .glassPane(in: .capsule)
    }

    private func segment(_ option: Value, highlighted: Bool, lifted: Bool) -> some View {
        let tint = colors(option).first ?? Neon.violet
        let magnified = highlighted && lifted
        // Dark text on a light lens (cyan, lime, amber), white on the deep ones.
        let tone = LensTone(highlighted: highlighted, magnified: magnified, onLens: tint.isBright ? Neon.ink : Color.white)
        return HStack(spacing: 6) {
            if let symbol = symbol(option) {
                Group {
                    // The Hot flame of Normal ⇄ Hot is always alight.
                    if IconGesture.isFlame(symbol) {
                        Toned(tone: tone) { ink in
                            LivingFlame(symbol: symbol, ink: ink, size: compact ? 15 : 17, growsWith: compact ? .subheadline : .headline)
                        }
                    } else {
                        Image(systemName: symbol).modifier(tone)
                    }
                }
                .iconMotion(.fitting(symbol), whenever: highlighted)
            }
            // Shrinks rather than cutting a word («Nor…») when the row is tight or the text is big.
            Text(title(option))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .modifier(tone)
        }
        .font(compact ? .subheadline.weight(.semibold) : .headline)
        // On the lifted bubble the label looks magnified, as through a lens.
        .posed(scale: magnified ? 1.12 : 1)
        .frame(maxWidth: .infinity)
        .padding(.vertical, compact ? 7 : 12)
        .padding(.horizontal, compact ? 8 : 6)
        .motion(.snappy(duration: 0.2), value: highlighted)
        .motion(.snappy(duration: 0.24), value: magnified)
        .contentShape(.capsule)
    }
}

/// The colour of a label under a lens: faint at rest, dark or white over the tinted glass and, on the clear bubble, which has
/// next to no colour, that of the page's own text. For each of them the label is there again, over the last one, and one fades as the
/// other shows: a colour that turns into another little by little draws the words again on every frame, right while the lens travels.
/// Still, there is only one.
struct LensTone: ViewModifier {
    let highlighted: Bool
    let magnified: Bool
    let onLens: Color

    func body(content: Content) -> some View {
        Toned(tone: self) { ink in content.iconInk(ink) }
    }
}

/// The same for a label that has to be told its colour.
private struct Toned<Label: View>: View {
    let tone: LensTone
    @ViewBuilder let label: (_ ink: Color) -> Label

    var body: some View {
        ZStack {
            if tone.highlighted {
                // It stays under the next one while the lens is in the air. When the bubble bursts, that one fades and this one is
                // already there: coming in only then, the word would blink as the lens lands.
                label(tone.onLens).transition(.opacity)
            } else {
                label(Neon.quiet).transition(.opacity)
            }
            if tone.magnified {
                label(Color.primary).transition(.opacity)
            }
        }
    }
}

/// The coloured lens under the chosen option. Lifted (dragged, or on its way to a tapped option), the clear bubble goes on it
/// and it keeps only a hint of its colour, like the iOS 26 switches. It is only painted: the glass is that of the track, and that of the
/// bubble while it flies. With a pane of its own it threw a grey shadow inside the track, and turned the clear bubble milky.
private struct GlassLens: View {
    let colors: [Color]
    var lifted = false

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let first = colors.first ?? Neon.violet
        let last = colors.last ?? first
        // Painted once for each option. On the way to another one the first fades into the second, in the air it fades almost away
        // and it pours back in as the lens lands. Glass that changes its own tint does it at once, in a flash.
        ZStack {
            Capsule()
                .fill(LinearGradient(colors: [first.opacity(0.87), last.mix(with: first, by: 0.36).opacity(0.94)],
                                     startPoint: .leading, endPoint: .trailing))
                .id(colors)
                .transition(.opacity)
        }
        .opacity(lifted ? scheme == .light ? 0.28 : 0.2 : 1)
        .overlay {
            Rim([.white.opacity(0.7), .white.opacity(0.08)], in: .capsule, from: .top, to: .bottom)
                .opacity(lifted ? 0 : 1)
        }
        .allowsHitTesting(false)
    }
}

/// A group of settings on a pane of tinted Liquid Glass, with a small title above and an optional note below.
/// Rows are separated by hairlines automatically.
struct GlassSection<Content: View>: View {
    let title: String
    /// The number in the title, when it has one that changes («3 cartas tuyas»): it rolls.
    var count: Int?
    var footer: String?
    var tint: Color = Neon.violet
    /// Where the hairlines start: under the titles of rows with an icon; 0 where the text starts at the edge.
    var lineInset: CGFloat = 44
    /// Where each row ends up, when they can be moved with a finger (`movesGames`).
    var places: PlaceMap?
    @ViewBuilder let content: Content

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let radius: CGFloat = 24
        VStack(alignment: .leading, spacing: 8) {
            Group {
                if let count {
                    Rolling(title.uppercased(), value: Double(count))
                } else {
                    Text(title.uppercased())
                }
            }
            .font(.footnote.weight(.heavy))
            .tracking(0.8)
            .foregroundStyle(.quiet)
            .padding(.horizontal, 8)
            .accessibilityAddTraits(.isHeader)
            Group {
                if let places {
                    // Each row with its line, all of them the same: they change places without the ones around moving at all.
                    EvenGrid(columns: .fixed(1), spacing: 0, places: places) {
                        Group(subviews: content) { rows in
                            ForEach(rows) { row in
                                row.padding(.vertical, 11)
                                    .overlay(alignment: .top) { if row.id != rows.first?.id { hairline } }
                            }
                        }
                    }
                    .onGeometryChange(for: CGPoint.self) { $0.frame(in: .named(PlaceMap.space)).origin } action: { places.corner = $0 }
                } else {
                    VStack(spacing: 0) {
                        Group(subviews: content) { rows in
                            ForEach(rows) { row in
                                if row.id != rows.first?.id { hairline }
                                row.padding(.vertical, 11)
                            }
                        }
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 3)
            // The switches, in the neon itself: the colour of the app is the one its words can be read in.
            .tint(Neon.violet)
            .glassPane(tint.opacity(scheme == .dark ? 0.10 : 0.06), in: .rect(cornerRadius: radius, style: .continuous))
            .overlay {
                Rim([tint.opacity(0.45), .white.opacity(scheme == .dark ? 0.12 : 0.45), tint.opacity(0.2)], in: .rounded(radius))
            }
            if let footer {
                // The note of the option chosen now.
                Text(footer)
                    .font(.footnote)
                    .foregroundStyle(.quiet)
                    .fixedSize(horizontal: false, vertical: true)
                    .phrase(footer)
                    .padding(.horizontal, 8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var hairline: some View {
        Rectangle()
            .fill(Neon.hairline)
            .frame(height: 0.5)
            .padding(.leading, lineInset)
    }
}

/// Settings row title with its icon on a small glossy neon tile, like the iPhone's own Ajustes.
struct RowLabel: View {
    let title: String
    let symbol: String
    var colors: [Color] = [Neon.violet, Neon.magenta]
    /// Optional second line under the title.
    var detail: String? = nil
    /// The icon plays its gesture whenever this changes: the row's switch flipped, another option chosen, a tap.
    var trigger: AnyHashable? = nil

    var body: some View {
        HStack(spacing: 12) {
            icon
                .iconMotion(.fitting(symbol), trigger: trigger)
                .frame(width: 30, height: 30)
                .background { IconPlate(.tile, side: 30, colors: colors) }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .foregroundStyle(.primary)
                if let detail {
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(.quiet)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    @ViewBuilder
    private var icon: some View {
        let ink = (colors.first ?? Neon.violet).isBright ? Neon.ink : Color.white
        if IconGesture.isFlame(symbol) {
            Burning(rest: 5) { LivingSymbol(symbol: symbol, size: 14, weight: .bold, ink: ink, gesture: .flicker, plays: $0) }
        } else {
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(ink)
        }
    }
}

/// A settings row that opens another screen: title, current value and a chevron.
struct LinkRow<Destination: View>: View {
    let title: String
    let symbol: String
    var colors: [Color] = [Neon.violet, Neon.magenta]
    var value: String?
    @ViewBuilder let destination: () -> Destination

    var body: some View {
        NavigationLink(destination: { destination().offPane() }) {
            HStack(spacing: 8) {
                RowLabel(title: title, symbol: symbol, colors: colors)
                Spacer(minLength: 8)
                if let value {
                    Text(value).foregroundStyle(.quiet)
                }
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(.tertiary)
                    .accessibilityHidden(true)
            }
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}

/// A settings row that does something right away («Nueva noche»): the whole row is the button.
struct ActionRow: View {
    let title: String
    let symbol: String
    var colors: [Color] = [Neon.violet, Neon.magenta]
    let action: () -> Void
    /// Each tap plays the icon's gesture.
    @State private var taps = 0
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Button {
            taps += 1
            action()
        } label: {
            HStack {
                RowLabel(title: title, symbol: symbol, colors: colors, trigger: taps)
                Spacer(minLength: 0)
            }
            .contentShape(.rect)
        }
        .buttonStyle(PressableStyle())
        // Nothing to do («Orden original» with the games as they came): the row steps back.
        .opacity(isEnabled ? 1 : 0.45)
        .motion(.smooth(duration: 0.25), value: isEnabled)
    }
}

/// Big rounded title at the top of a screen's content (Ajustes and its pages). It scrolls with the content instead of
/// sitting in the bar, where Liquid Glass can turn a title white over a light page.
struct ScreenTitle: View {
    let title: String
    var colors: [Color] = [Neon.violet, Neon.magenta]

    var body: some View {
        Text(title)
            .font(.system(size: 34, weight: .black, design: .rounded))
            .gradientText(colors)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 4)
            .accessibilityAddTraits(.isHeader)
    }
}
