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
    /// The one just chosen, while its lens is on its way.
    @State private var next: Appearance?
    @State private var change: Task<Void, Never>?
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        LensTrack(options: Appearance.allCases, selection: next ?? selection, spacing: 6,
                  bubble: TileLens.outline, liftScale: TileLens.liftScale, select: choose,
                  label: \.title, identifier: { "appearance.\($0.rawValue)" }) { option, highlighted, _ in
            tile(option, highlighted: highlighted)
        } lens: { _, lifted in
            TileLens(lifted: lifted)
        }
    }

    /// First the answer to the finger, and then the light. The whole app changes its colours at once, and until that is done nothing on the
    /// screen can move: with both in the same step, the lens did not set off until the end. It has a quarter of a second to get there.
    private func choose(_ option: Appearance) {
        change?.cancel()
        guard !LaunchOptions.holdsStill else { return selection = option }
        next = option
        change = Task {
            try? await Task.sleep(for: .milliseconds(270))
            guard !Task.isCancelled else { return }
            if option != selection {
                ScreenMelt.play()
                // With no animation: said out loud here, it reached every text of the page, that turned from white to black letter by letter
                // under the melting picture, where nobody could see it.
                selection = option
            }
            next = nil
        }
    }

    private func tile(_ option: Appearance, highlighted: Bool) -> some View {
        VStack(spacing: 8) {
            LittleScreen(option: option)
                .frame(height: 58)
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
}

/// The app in small, in each of its modes: painted once, as big as its place.
struct LittleScreen: View {
    let option: Appearance
    @Environment(\.colorScheme) private var scheme
    @Environment(\.displayScale) private var scale

    var body: some View {
        GeometryReader { place in
            let sketch = ScreenSketch(option: option, width: place.size.width, height: place.size.height, onDark: scheme == .dark, scale: max(1, scale))
            if let picture = sketch.picture {
                Image(decorative: picture, scale: sketch.scale)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct ScreenSketch: Hashable {
    let option: Appearance
    let width: CGFloat
    let height: CGFloat
    /// The page it lies on: its edge stands out from it.
    let onDark: Bool
    let scale: CGFloat

    @MainActor private static let album = Album<ScreenSketch>(room: 12)

    @MainActor var picture: CGImage? { Self.album.picture(of: self, paint: paint) }

    /// The modes it shows, side by side.
    private var darks: [Bool] {
        switch option {
        case .light: [false]
        case .dark: [true]
        case .system: [false, true]
        }
    }

    func paint() -> CGImage? {
        Easel.paint(width: Int((width * scale).rounded()), height: Int((height * scale).rounded()), scale: scale) { easel in
            let whole = CGRect(x: 0, y: 0, width: width, height: height)
            func outline(inset: CGFloat) -> Path { RoundedRectangle(cornerRadius: 12, style: .continuous).inset(by: inset).path(in: whole) }
            easel.inside(outline(inset: 0)) {
                let half = width / CGFloat(darks.count)
                for (index, dark) in darks.enumerated() {
                    screen(dark: dark, in: CGRect(x: CGFloat(index) * half, y: 0, width: half, height: height), on: easel)
                }
            }
            easel.stroke(outline(inset: 0.5), onDark ? .white.opacity(0.09) : .black.opacity(0.08), lineWidth: 1)
        }
    }

    private func screen(dark: Bool, in rect: CGRect, on easel: Easel) {
        let page = Path(rect)
        easel.fill(page, dark ? Neon.night : Neon.dawn)
        easel.glow(Neon.violet.opacity(dark ? 0.6 : 0.35), in: page, at: rect.origin, to: 60)
        easel.glow(Neon.cyan.opacity(dark ? 0.45 : 0.3), in: page, at: CGPoint(x: rect.maxX, y: rect.maxY), to: 50)
        // A title and two tiles.
        let title = CGRect(x: rect.minX + 8, y: rect.minY + 8, width: 26, height: 5)
        easel.fill(Capsule().path(in: title), [Neon.magenta, Neon.cyan], from: title.origin, to: CGPoint(x: title.maxX, y: title.minY))
        let tile = CGSize(width: max(0, (rect.width - 20) / 2), height: 20)
        for index in 0..<2 {
            let place = CGRect(origin: CGPoint(x: title.minX + CGFloat(index) * (tile.width + 4), y: title.maxY + 4), size: tile)
            easel.fill(RoundedRectangle(cornerRadius: 4).path(in: place), .white.opacity(dark ? 0.14 : 0.85))
        }
    }
}
