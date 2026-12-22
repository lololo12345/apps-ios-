import SwiftUI

/// Light or dark, or whatever the iPhone uses. Ronda starts dark (it is played at night), but the group
/// can switch to light for an afternoon on the terrace. Chosen in Ajustes → Apariencia.
enum Appearance: String, CaseIterable, Identifiable, Sendable {
    case system, light, dark

    static let standard: Appearance = .dark

    var id: String { rawValue }

    var title: String {
        switch self {
        case .system: "Automático"
        case .light: "Claro"
        case .dark: "Oscuro"
        }
    }

    var symbol: String {
        switch self {
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max.fill"
        case .dark: "moon.stars.fill"
        }
    }

    /// nil = follow the iPhone.
    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

/// Three tiles with a mini preview of each mode under a glass lens that can be tapped or dragged (`LensTrack`).
struct AppearancePicker: View {
    @Binding var selection: Appearance
    @Environment(\.calmMotion) private var calmMotion
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        LensTrack(options: Appearance.allCases, selection: selection, spacing: 6,
                  bubble: AnyShape(TileLens.shape), liftScale: TileLens.liftScale,
                  select: { option in
                      ScreenMelt.play()
                      withAnimation(calmMotion ? .smooth(duration: 0.2) : .lens) {
                          selection = option
                      }
                  },
                  label: \.title, identifier: { "appearance.\($0.rawValue)" }) { option, highlighted, _ in
            tile(option, highlighted: highlighted)
        } lens: { _, lifted in
            TileLens(lifted: lifted)
        }
    }

    private func tile(_ option: Appearance, highlighted: Bool) -> some View {
        VStack(spacing: 8) {
            preview(option)
                .frame(height: 58)
                // Five static layers flattened into one texture: nothing to recomposite while the lens slides
                // or the sheet scrolls.
                .drawingGroup()
                .clipShape(.rect(cornerRadius: 12, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Neon.hairline, lineWidth: 1)
                }
            HStack(spacing: 8) {
                // With big text the names take its place: «Automático» would have to shrink next to «Claro» and «Oscuro».
                if typeSize <= .xLarge { Image(systemName: option.symbol) }
                Text(option.title)
            }
            .font(.caption.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.6)
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
            .modifier(LensTone(highlighted: highlighted, magnified: false, onLens: .primary))
            .motion(.snappy(duration: 0.2), value: highlighted)
        }
        .padding(7)
        .contentShape(.rect)
    }

    @ViewBuilder
    private func preview(_ option: Appearance) -> some View {
        switch option {
        case .light: miniScreen(dark: false)
        case .dark: miniScreen(dark: true)
        case .system:
            HStack(spacing: 0) {
                miniScreen(dark: false)
                miniScreen(dark: true)
            }
        }
    }

    private func miniScreen(dark: Bool) -> some View {
        ZStack(alignment: .topLeading) {
            (dark ? Neon.night : Neon.dawn)
            RadialGradient(colors: [Neon.violet.opacity(dark ? 0.6 : 0.35), .clear], center: .topLeading, startRadius: 0, endRadius: 60)
            RadialGradient(colors: [Neon.cyan.opacity(dark ? 0.45 : 0.3), .clear], center: .bottomTrailing, startRadius: 0, endRadius: 50)
            VStack(alignment: .leading, spacing: 4) {
                Capsule().fill(LinearGradient(colors: [Neon.magenta, Neon.cyan], startPoint: .leading, endPoint: .trailing))
                    .frame(width: 26, height: 5)
                HStack(spacing: 4) {
                    RoundedRectangle(cornerRadius: 4).fill(dark ? Color.white.opacity(0.14) : Color.white.opacity(0.85))
                    RoundedRectangle(cornerRadius: 4).fill(dark ? Color.white.opacity(0.14) : Color.white.opacity(0.85))
                }
                .frame(height: 20)
            }
            .padding(8)
        }
    }
}
