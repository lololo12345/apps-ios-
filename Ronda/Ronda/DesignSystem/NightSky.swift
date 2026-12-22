import SwiftUI
import UIKit

/// The night behind a screen, painted once as a small picture that the screen stretches like any photo: three soft lights
/// over the dark, or over a lilac dawn in light mode.
///
/// One pixel for every six points is plenty for lights that fade this slowly, and with 16 bits per colour no step shows
/// when it is stretched. Drawn at full size by the screen itself (`drawingGroup`), the night only covered what could be
/// seen: while a page slid in it was drawn again on every frame, always one frame late, with a black strip along its edge.
/// A picture is whole from the first frame, is never drawn again, and takes a hundredth of the memory.
struct NightSky: Hashable {
    /// The light of the top left corner.
    let near: Color
    /// The light of the bottom right corner.
    let far: Color
    let dark: Bool
    /// Ajustes → Luz tenue: the lights keep their colours but glow at about a third.
    let dim: Bool
    let columns: Int
    let rows: Int
    /// For the veil in front of a list (`NightVeil`): how tall the strip with the clock is. 0 paints the whole night.
    let clock: CGFloat

    static let pointsPerPixel: CGFloat = 6
    /// How far under the strip with the clock the veil is still clearing.
    static let veilFade: CGFloat = 10

    init(colors: [Color], dark: Bool, dim: Bool, size: CGSize, clock: CGFloat = 0) {
        near = colors.first ?? Neon.violet
        far = colors.last ?? Neon.cyan
        self.dark = dark
        self.dim = dim
        // A hair less: the same height added up in two ways (a veil and the night behind it) must not give one row more.
        columns = max(2, Int((size.width / Self.pointsPerPixel - 0.01).rounded(.up)))
        rows = max(2, Int((size.height / Self.pointsPerPixel - 0.01).rounded(.up)))
        self.clock = clock
    }

    /// The rows of the picture: all of them or, for a veil, down to the first one that hides nothing.
    var paintedRows: Int {
        guard clock > 0 else { return rows }
        return min(rows, Int(((clock + Self.veilFade) / Self.pointsPerPixel).rounded(.up)) + 1)
    }

    /// How much a row hides of what is behind it. A veil hides everything as far down as the clock goes, and from there on less
    /// and less.
    private func cover(_ row: Int) -> Float {
        guard clock > 0 else { return 1 }
        let start = clock * 0.6
        let way = ((CGFloat(row) + 0.5) * Self.pointsPerPixel - start) / (clock + Self.veilFade - start)
        let part = Float(min(max(way, 0), 1))
        return 1 - part * part * (3 - 2 * part)
    }

    /// One light: strongest at its centre, a third of that half-way out, nothing at its edge.
    private struct Light {
        let red, green, blue: Float
        let strength: Float
        let x, y, radius: Float

        init(_ color: Color, _ strength: Float, x: Float, y: Float, radius: Float) {
            let shown = color.resolve(in: EnvironmentValues())
            red = shown.red
            green = shown.green
            blue = shown.blue
            self.strength = strength
            self.x = x
            self.y = y
            self.radius = radius
        }

        func glow(_ column: Float, _ row: Float) -> Float {
            let across = column - x, down = row - y
            let far = (across * across + down * down).squareRoot() / radius
            guard far < 1 else { return 0 }
            return strength * (far < 0.5 ? 1 - 1.3 * far : 0.7 * (1 - far))
        }
    }

    /// Paints the picture. A fraction of a millisecond: some ten thousand pixels.
    func paint() -> CGImage? {
        let alpha = clock > 0 ? CGImageAlphaInfo.premultipliedLast : .noneSkipLast
        guard let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: columns, height: paintedRows, bitsPerComponent: 16, bytesPerRow: 0, space: space,
                                      bitmapInfo: alpha.rawValue | CGBitmapInfo.floatComponents.rawValue
                                          | CGBitmapInfo.byteOrder16Little.rawValue),
              let memory = context.data else { return nil }
        let width = Float(columns), height = Float(rows)
        let longest = max(width, height)
        let power: Float = dim ? 0.35 : 1
        let lights = [
            Light(near, (dark ? 0.42 : 0.32) * power, x: 0.1 * width, y: 0.05 * height, radius: longest * 0.62),
            Light(far, (dark ? 0.32 : 0.26) * power, x: 0.95 * width, y: 0.95 * height, radius: longest * 0.58),
            // Third, fainter light in between: more colour for the glass to refract.
            Light(Neon.magenta, (dark ? 0.15 : 0.12) * power, x: 0.95 * width, y: 0.35 * height, radius: longest * 0.45),
        ]
        let top = (dark ? Neon.night : Neon.dawn).resolve(in: EnvironmentValues())
        let bottom = (dark ? Neon.night : Neon.dawnDeep).resolve(in: EnvironmentValues())
        let stride = context.bytesPerRow / MemoryLayout<Float16>.stride
        let pixels = memory.bindMemory(to: Float16.self, capacity: stride * paintedRows)
        for row in 0..<paintedRows {
            let cover = cover(row)
            let y = Float(row) + 0.5
            let down = y / height
            let skyRed = top.red + (bottom.red - top.red) * down
            let skyGreen = top.green + (bottom.green - top.green) * down
            let skyBlue = top.blue + (bottom.blue - top.blue) * down
            var pixel = pixels + row * stride
            for column in 0..<columns {
                let x = Float(column) + 0.5
                var red = skyRed, green = skyGreen, blue = skyBlue
                for light in lights {
                    let glow = light.glow(x, y)
                    red += (light.red - red) * glow
                    green += (light.green - green) * glow
                    blue += (light.blue - blue) * glow
                }
                pixel[0] = Float16(red * cover)
                pixel[1] = Float16(green * cover)
                pixel[2] = Float16(blue * cover)
                pixel[3] = Float16(cover)
                pixel += 4
            }
        }
        return context.makeImage()
    }

    // MARK: - The ones already painted

    /// The latest nights shown, the last one first: going back to a screen, or opening the same game again, paints nothing.
    @MainActor private static var painted: [(sky: NightSky, picture: CGImage)] = []

    /// The picture, painted the first time somebody asks for it.
    @MainActor var picture: CGImage? {
        if let index = Self.painted.firstIndex(where: { $0.sky == self }) {
            let known = Self.painted.remove(at: index)
            Self.painted.insert(known, at: 0)
            return known.picture
        }
        guard let picture = paint() else { return nil }
        Self.painted.insert((self, picture), at: 0)
        // A page with its veil, in the light and in the dark, takes four.
        if Self.painted.count > 24 { Self.painted.removeLast() }
        return picture
    }
}

/// The night behind a screen (see `NightSky`): one still picture, stretched. Nothing on it is ever drawn or blurred while
/// something moves on top, so everything stays at the display's full refresh rate.
struct NightBackground: View {
    var colors: [Color]
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dimLights) private var dimLights

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                sky(dim: false, size: proxy.size)
                // Luz tenue goes down (and back up) like a dimmer: the soft night fades in over the bright one.
                if dimLights {
                    sky(dim: true, size: proxy.size)
                        .transition(.opacity)
                }
            }
            .motion(.smooth(duration: 0.45), value: dimLights)
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    @ViewBuilder
    private func sky(dim: Bool, size: CGSize) -> some View {
        if size.width > 0, let picture = NightSky(colors: colors, dark: scheme == .dark, dim: dim, size: size).picture {
            Image(decorative: picture, scale: 1).resizable()
        } else {
            Neon.canvas
        }
    }
}

extension View {
    /// The night behind a page that scrolls under a bar, and the veil in front of it, right under the bar (see `NightVeil`). It takes
    /// the place of the haze iOS puts there: that one is worked out again on every frame, and going from the dark to the light with
    /// the page open it stayed dark, a grey smear across the top.
    func nightPage(_ colors: [Color]) -> some View {
        scrollEdgeEffectHidden(true, for: .top)
            .overlay { NightVeil(colors: colors) }
            .background(NightBackground(colors: colors))
    }
}

/// The top of the night once more, in front of a list: whatever slides up behind the clock and the battery, or behind the buttons
/// of a bar, melts into the night, instead of running into them until neither can be read. Where nothing is behind, nobody can
/// tell it is there: it is the very same picture. Painted once too, so scrolling under it costs next to nothing (the blur iOS
/// puts under its bars is worked out again on every frame).
struct NightVeil: View {
    var colors: [Color]
    @Environment(\.colorScheme) private var scheme
    @Environment(\.dimLights) private var dimLights

    var body: some View {
        GeometryReader { proxy in
            // The strip with the clock or, in a sheet, its bar.
            let clock = proxy.safeAreaInsets.top
            let screen = CGSize(width: proxy.size.width, height: clock + proxy.size.height + proxy.safeAreaInsets.bottom)
            ZStack(alignment: .top) {
                let sky = NightSky(colors: colors, dark: scheme == .dark, dim: dimLights, size: screen, clock: clock)
                if clock > 0, screen.width > 0, let picture = sky.picture {
                    Image(decorative: picture, scale: 1).resizable()
                        .frame(width: screen.width, height: screen.height * CGFloat(sky.paintedRows) / CGFloat(sky.rows))
                        // Luz tenue: one fades into the other and is gone. Left behind it, it would show where this one clears.
                        .id(dimLights)
                        .transition(.opacity)
                }
            }
            .motion(.smooth(duration: 0.45), value: dimLights)
            .offset(y: -clock)
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }
}
