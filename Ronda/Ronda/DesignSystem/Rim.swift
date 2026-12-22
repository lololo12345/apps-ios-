import SwiftUI

/// The coloured edge of a pane of glass: a thin line that turns from one colour into another as it goes round.
///
/// Stroked with a gradient, the processor paints it, as big as the whole pane and on the main thread: ten milliseconds for each card
/// that is dealt, and again on every frame while a lens stretches. This one is a small picture, painted once: the corners as they
/// are and a short piece of each side. The screen stretches the sides to whatever the pane measures, and nothing is drawn again.
struct Rim: View {
    enum Outline: Hashable {
        case rounded(CGFloat)
        case capsule

        var shape: AnyShape {
            switch self {
            case .rounded(let radius): AnyShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
            case .capsule: AnyShape(Capsule())
            }
        }

        /// The same outline, this much further out.
        func grown(by margin: CGFloat) -> Outline {
            switch self {
            case .rounded(let radius): .rounded(radius + margin)
            case .capsule: .capsule
            }
        }
    }

    private let colors: [Color]
    private let outline: Outline
    private let lineWidth: CGFloat
    private let from: UnitPoint
    private let to: UnitPoint
    @Environment(\.displayScale) private var scale

    /// - Parameters:
    ///   - colors: evenly spread along the way. Ours, that are the same in light and in dark.
    ///   - lineWidth: the line lies inside the outline.
    init(_ colors: [Color], in outline: Outline, lineWidth: CGFloat = 1, from: UnitPoint = .topLeading, to: UnitPoint = .bottomTrailing) {
        self.colors = colors
        self.outline = outline
        self.lineWidth = lineWidth
        self.from = from
        self.to = to
    }

    var body: some View {
        GeometryReader { proxy in
            let sketch = RimSketch(colors: colors, outline: outline, lineWidth: lineWidth, from: from, to: to, size: proxy.size, scale: scale)
            if sketch.fits(proxy.size), let picture = sketch.picture {
                Image(decorative: picture, scale: scale)
                    .resizable(capInsets: EdgeInsets(top: sketch.cap.height, leading: sketch.cap.width,
                                                     bottom: sketch.cap.height, trailing: sketch.cap.width))
            } else {
                // Too small for its corners.
                line
            }
        }
        .allowsHitTesting(false)
    }

    private var line: some View {
        let paint = LinearGradient(colors: colors, startPoint: from, endPoint: to)
        return ZStack {
            switch outline {
            case .rounded(let radius):
                RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(paint, lineWidth: lineWidth)
            case .capsule:
                Capsule().strokeBorder(paint, lineWidth: lineWidth)
            }
        }
    }
}

/// What the picture of an edge depends on.
private struct RimSketch: Hashable {
    let colors: [Color]
    let outline: Rim.Outline
    let lineWidth: CGFloat
    let from: UnitPoint
    let to: UnitPoint
    /// What the whole edge measures. It says how far along its way each colour is at each point, and that needs no more than a rough idea:
    /// cards of about the same size share their picture. Only the height of a capsule has to be right, since it is what makes its ends round.
    let width: CGFloat
    let height: CGFloat
    let scale: CGFloat

    /// Between the corners, in points: enough for the colours of a whole side.
    private static let middle: CGFloat = 8
    private static let step: CGFloat = 16

    init(colors: [Color], outline: Rim.Outline, lineWidth: CGFloat, from: UnitPoint, to: UnitPoint, size: CGSize, scale: CGFloat) {
        self.colors = colors
        self.outline = outline
        self.lineWidth = lineWidth
        self.from = from
        self.to = to
        self.scale = max(1, scale)
        width = (size.width / Self.step).rounded() * Self.step
        height = switch outline {
        case .rounded: (size.height / Self.step).rounded() * Self.step
        case .capsule: (size.height * max(1, scale)).rounded() / max(1, scale)
        }
    }

    /// How much of each side belongs to the corners and is never stretched. A continuous corner starts to bend one and a half times its
    /// radius away.
    var cap: CGSize {
        switch outline {
        case .rounded(let radius):
            let side = (radius * 1.53).rounded(.up) + 1
            return CGSize(width: side, height: side)
        case .capsule:
            return CGSize(width: (height * 0.765).rounded(.up) + 1, height: 0)
        }
    }

    /// There is room for the corners in a pane of this size.
    func fits(_ size: CGSize) -> Bool {
        size.width >= cap.width * 2 && size.height >= max(1, cap.height * 2) && size.width < 2000 && size.height < 2000
    }

    private var small: CGSize {
        CGSize(width: cap.width * 2 + Self.middle, height: cap.height > 0 ? cap.height * 2 + Self.middle : height)
    }

    /// Where a point of the small picture falls in the whole edge.
    private static func stretched(_ point: CGFloat, cap: CGFloat, from small: CGFloat, to whole: CGFloat) -> CGFloat {
        if point < cap { return point }
        if point > small - cap { return whole - (small - point) }
        return cap + (point - cap) / (small - 2 * cap) * (whole - 2 * cap)
    }

    private func path(in rect: CGRect) -> Path {
        switch outline {
        case .rounded(let radius): RoundedRectangle(cornerRadius: radius, style: .continuous).inset(by: lineWidth / 2).path(in: rect)
        case .capsule: Capsule().inset(by: lineWidth / 2).path(in: rect)
        }
    }

    /// One of the colours, from 0 to 255, in the order of the picture.
    private struct Stop {
        let blue, green, red, alpha: Float
    }

    /// A fraction of a millisecond: only what lies under the line is worked out.
    func paint() -> CGImage? {
        let columns = Int((small.width * scale).rounded()), rows = Int((small.height * scale).rounded())
        guard columns > 0, rows > 0, colors.count > 1, let space = CGColorSpace(name: CGColorSpace.sRGB),
              // How much of each pixel the line covers.
              let cover = CGContext(data: nil, width: columns, height: rows, bitsPerComponent: 8, bytesPerRow: 0,
                                    space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGImageAlphaInfo.none.rawValue),
              let context = CGContext(data: nil, width: columns, height: rows, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue),
              let covered = cover.data, let memory = context.data else { return nil }
        let canvas = CGRect(x: 0, y: 0, width: columns, height: rows)
        cover.setFillColor(gray: 0, alpha: 1)
        cover.fill(canvas)
        cover.scaleBy(x: scale, y: scale)
        cover.setStrokeColor(gray: 1, alpha: 1)
        cover.setLineWidth(lineWidth)
        cover.addPath(path(in: CGRect(origin: .zero, size: small)).cgPath)
        cover.strokePath()
        context.clear(canvas)

        // How far along the way each column and each row are.
        let start = CGPoint(x: from.x * width, y: from.y * height)
        let way = CGPoint(x: (to.x - from.x) * width, y: (to.y - from.y) * height)
        let length = max(1, way.x * way.x + way.y * way.y)
        let across = (0..<columns).map { column in
            let x = Self.stretched((CGFloat(column) + 0.5) / scale, cap: cap.width, from: small.width, to: width)
            return Float((x - start.x) * way.x / length)
        }
        let down = (0..<rows).map { row in
            let y = Self.stretched((CGFloat(row) + 0.5) / scale, cap: cap.height, from: small.height, to: height)
            return Float((y - start.y) * way.y / length)
        }
        // Each colour with its opacity already in it, which is how the system blends them too.
        let stops = colors.map { color in
            let shown = color.resolve(in: EnvironmentValues())
            let part = 255 * min(max(shown.opacity, 0), 1)
            return Stop(blue: min(max(shown.blue, 0), 1) * part, green: min(max(shown.green, 0), 1) * part,
                        red: min(max(shown.red, 0), 1) * part, alpha: part)
        }
        let last = Float(stops.count - 1)
        var row = 0
        while row < rows {
            let line = covered.advanced(by: row * cover.bytesPerRow).assumingMemoryBound(to: UInt8.self)
            let pixels = memory.advanced(by: row * context.bytesPerRow).assumingMemoryBound(to: UInt8.self)
            let below = down[row]
            row += 1
            var column = 0
            while column < columns {
                // Nearly all of it is empty: eight pixels at a time.
                if column + 8 <= columns, UnsafeRawPointer(line + column).loadUnaligned(as: UInt64.self) == 0 {
                    column += 8
                    continue
                }
                let share = Float(line[column]) / 255
                if share > 0 {
                    let place = min(max(across[column] + below, 0), 1) * last
                    let index = min(Int(place), stops.count - 2)
                    let part = place - Float(index)
                    let one = stops[index], next = stops[index + 1]
                    let pixel = pixels + column * 4
                    pixel[0] = UInt8((one.blue + (next.blue - one.blue) * part) * share + 0.5)
                    pixel[1] = UInt8((one.green + (next.green - one.green) * part) * share + 0.5)
                    pixel[2] = UInt8((one.red + (next.red - one.red) * part) * share + 0.5)
                    pixel[3] = UInt8((one.alpha + (next.alpha - one.alpha) * part) * share + 0.5)
                }
                column += 1
            }
        }
        return context.makeImage()
    }

    // MARK: - The ones already painted

    private struct Painted {
        let picture: CGImage
        var used: Int
    }

    /// The tiles of the home, in Normal and in Hot, their cards, the pages of Ajustes: there is room for all of them.
    @MainActor private static var painted: [RimSketch: Painted] = [:]
    @MainActor private static var uses = 0

    /// The picture, painted the first time somebody asks for it.
    @MainActor var picture: CGImage? {
        Self.uses += 1
        if let known = Self.painted[self]?.picture {
            Self.painted[self]?.used = Self.uses
            return known
        }
        guard let picture = paint() else { return nil }
        if Self.painted.count >= 96, let oldest = Self.painted.min(by: { $0.value.used < $1.value.used })?.key {
            Self.painted[oldest] = nil
        }
        Self.painted[self] = Painted(picture: picture, used: Self.uses)
        return picture
    }
}
