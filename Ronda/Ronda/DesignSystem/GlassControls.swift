import SwiftUI

/// Liquid Glass segmented control: a clear glass track and a coloured lens that glides, with a little bounce,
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
                Image(systemName: symbol)
                    .modifier(tone)
                    .iconMotion(.fitting(symbol), whenever: highlighted)
                    // The Hot flame of Normal ⇄ Hot is always alight.
                    .flameFlicker(symbol)
            }
            // Shrinks rather than cutting a word («Nor…») when the row is tight or the text is big.
            Text(title(option))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .modifier(tone)
        }
        .font(compact ? .subheadline.weight(.semibold) : .headline)
        // On the lifted bubble the label looks magnified, as through a lens.
        .scaleEffect(magnified ? 1.12 : 1)
        .frame(maxWidth: .infinity)
        .padding(.vertical, compact ? 7 : 12)
        .padding(.horizontal, compact ? 8 : 6)
        .motion(.snappy(duration: 0.2), value: highlighted)
        .motion(.snappy(duration: 0.24), value: magnified)
        .contentShape(.capsule)
    }
}

/// The colour of a label under a lens: faint at rest, dark or white over the tinted glass and, on the clear bubble, which has
/// next to no colour, that of the page's own text. The label is there in each of them, one over another, and all that changes
/// is which ones show: a colour that turns into another little by little draws the words again on every frame, right while the
/// lens travels.
struct LensTone: ViewModifier {
    let highlighted: Bool
    let magnified: Bool
    let onLens: Color

    func body(content: Content) -> some View {
        ZStack {
            content.foregroundStyle(Color.secondary)
                .opacity(highlighted ? 0 : 1)
            // It stays under the next one while the lens is in the air. When the bubble bursts, that one fades and this one is
            // already there: coming in only then, the word would blink as the lens lands.
            content.foregroundStyle(onLens)
                .opacity(highlighted ? 1 : 0)
            content.foregroundStyle(Color.primary)
                .opacity(magnified ? 1 : 0)
        }
    }
}

/// The coloured lens under the chosen option. Lifted (dragged, or on its way to a tapped option), the clear bubble goes on it
/// and it keeps only a hint of its colour, like the iOS 26 switches.
private struct GlassLens: View {
    let colors: [Color]
    var lifted = false

    var body: some View {
        let first = colors.first ?? Neon.violet
        let last = colors.last ?? first
        // All the colour is painted over the glass, once for each option. On the way to another one the first fades into the
        // second, in the air it fades almost away and it pours back in as the lens lands. Glass that changes its own tint does
        // it at once, in a flash.
        ZStack {
            Capsule()
                .fill(LinearGradient(colors: [first.opacity(0.87), last.mix(with: first, by: 0.36).opacity(0.94)],
                                     startPoint: .leading, endPoint: .trailing))
                .id(colors)
                .transition(.opacity)
        }
        .opacity(lifted ? 0.2 : 1)
        .overlay {
            Capsule()
                .strokeBorder(LinearGradient(colors: [.white.opacity(0.7), .white.opacity(0.08)],
                                             startPoint: .top, endPoint: .bottom),
                              lineWidth: 1)
                .opacity(lifted ? 0 : 1)
        }
        .glassPane(in: .capsule)
        .allowsHitTesting(false)
    }
}

/// A group of settings on a pane of tinted Liquid Glass, with a small title above and an optional note below.
/// Rows are separated by hairlines automatically.
struct GlassSection<Content: View>: View {
    let title: String
    var footer: String?
    var tint: Color = Neon.violet
    /// Where the hairlines start: under the titles of rows with an icon; 0 where the text starts at the edge.
    var lineInset: CGFloat = 44
    @ViewBuilder let content: Content

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        VStack(alignment: .leading, spacing: 8) {
            Text(title.uppercased())
                .font(.footnote.weight(.heavy))
                .tracking(0.8)
                .foregroundStyle(.secondary)
                // «3 CARTAS TUYAS»: the number rolls when it changes.
                .contentTransition(.numericText())
                .padding(.horizontal, 8)
                .accessibilityAddTraits(.isHeader)
            VStack(spacing: 0) {
                Group(subviews: content) { rows in
                    ForEach(rows) { row in
                        if row.id != rows.first?.id {
                            Rectangle()
                                .fill(Neon.hairline)
                                .frame(height: 0.5)
                                .padding(.leading, lineInset)
                        }
                        row.padding(.vertical, 11)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 3)
            .glassPane(tint.opacity(scheme == .dark ? 0.10 : 0.06), in: shape)
            .overlay {
                shape.strokeBorder(LinearGradient(colors: [tint.opacity(0.45), .white.opacity(scheme == .dark ? 0.12 : 0.45), tint.opacity(0.2)],
                                                  startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
                    .allowsHitTesting(false)
            }
            if let footer {
                // A note that says something else melts into it instead of jumping.
                Text(footer)
                    .contentTransition(.opacity)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 8)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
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
            Image(systemName: symbol)
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle((colors.first ?? Neon.violet).isBright ? Neon.ink : Color.white)
                .iconMotion(.fitting(symbol), trigger: trigger)
                .flameFlicker(symbol, rest: 5)
                .frame(width: 30, height: 30)
                .background {
                    RoundedRectangle(cornerRadius: 9, style: .continuous)
                        .fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing))
                        .overlay {
                            RoundedRectangle(cornerRadius: 9, style: .continuous)
                                .fill(LinearGradient(colors: [.white.opacity(0.35), .clear], startPoint: .top, endPoint: .center))
                        }
                        .overlay {
                            RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(.white.opacity(0.3), lineWidth: 0.8)
                        }
                }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .foregroundStyle(.primary)
                if let detail {
                    Text(detail)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
            .fixedSize(horizontal: false, vertical: true)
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
        NavigationLink(destination: destination) {
            HStack(spacing: 8) {
                RowLabel(title: title, symbol: symbol, colors: colors)
                Spacer(minLength: 8)
                if let value {
                    Text(value).foregroundStyle(.secondary)
                }
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(.tertiary)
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
