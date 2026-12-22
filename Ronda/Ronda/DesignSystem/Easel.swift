import SwiftUI

/// Where the app paints the pictures it is going to use again and again: the plate under an icon, the little screens of Apariencia. In points,
/// from the top left corner downwards, with the colours and the shapes of SwiftUI.
struct Easel {
    private let context: CGContext
    private let space: CGColorSpace

    /// - Parameters:
    ///   - width: of the picture, in pixels, like its height.
    ///   - origin: the pixel, from the top left corner, where the painting starts to count.
    static func paint(width: Int, height: Int, scale: CGFloat, origin: (x: Int, y: Int) = (0, 0), _ painting: (Easel) -> Void) -> CGImage? {
        guard width > 0, height > 0, let space = CGColorSpace(name: CGColorSpace.sRGB),
              let context = CGContext(data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0, space: space,
                                      bitmapInfo: CGImageAlphaInfo.premultipliedFirst.rawValue | CGBitmapInfo.byteOrder32Little.rawValue)
        else { return nil }
        context.translateBy(x: CGFloat(origin.x), y: CGFloat(height - origin.y))
        context.scaleBy(x: scale, y: -scale)
        painting(Easel(context: context, space: space))
        return context.makeImage()
    }

    private func gradient(_ colors: [Color]) -> CGGradient? {
        // Ours, that are the same in light and in dark.
        let shown = colors.map { color in
            let color = color.resolve(in: EnvironmentValues())
            return CGColor(srgbRed: CGFloat(color.red), green: CGFloat(color.green), blue: CGFloat(color.blue), alpha: CGFloat(color.opacity))
        }
        return CGGradient(colorsSpace: space, colors: (shown.count > 1 ? shown : shown + shown) as CFArray, locations: nil)
    }

    /// Fills a shape with colours that turn into one another on the way from a point to another one. Whatever has to fade away ends in the same
    /// colour with no opacity, not in `.clear`, which is black.
    func fill(_ path: Path, _ colors: [Color], from start: CGPoint = .zero, to end: CGPoint) {
        guard let gradient = gradient(colors) else { return }
        inside(path) { context.drawLinearGradient(gradient, start: start, end: end, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]) }
    }

    func fill(_ path: Path, _ color: Color) { fill(path, [color], to: CGPoint(x: 1, y: 0)) }

    /// A round light that goes out on its way from one distance of its centre to another.
    func glow(_ color: Color, in path: Path? = nil, at centre: CGPoint, from near: CGFloat = 0, to far: CGFloat) {
        guard let gradient = gradient([color, color.opacity(0)]) else { return }
        inside(path) {
            context.drawRadialGradient(gradient, startCenter: centre, startRadius: near, endCenter: centre, endRadius: far, options: .drawsBeforeStartLocation)
        }
    }

    func stroke(_ path: Path, _ color: Color, lineWidth: CGFloat) {
        let color = color.resolve(in: EnvironmentValues())
        context.setStrokeColor(CGColor(srgbRed: CGFloat(color.red), green: CGFloat(color.green), blue: CGFloat(color.blue), alpha: CGFloat(color.opacity)))
        context.setLineWidth(lineWidth)
        context.addPath(path.cgPath)
        context.strokePath()
    }

    /// Whatever is painted meanwhile stays inside a shape.
    func inside(_ path: Path?, _ painting: () -> Void) {
        context.saveGState()
        if let path {
            context.addPath(path.cgPath)
            context.clip()
        }
        painting()
        context.restoreGState()
    }
}

/// Pictures already painted. When there is no room for one more, the one nobody has asked for in the longest time leaves.
@MainActor
final class Album<Sketch: Hashable> {
    private struct Page {
        let picture: CGImage
        var used: Int
    }

    private var pages: [Sketch: Page] = [:]
    private var uses = 0
    private let room: Int

    init(room: Int) { self.room = room }

    /// The picture of a sketch, painted the first time.
    func picture(of sketch: Sketch, paint: () -> CGImage?) -> CGImage? {
        uses += 1
        if let known = pages[sketch]?.picture {
            pages[sketch]?.used = uses
            return known
        }
        guard let picture = paint() else { return nil }
        if pages.count >= room, let oldest = pages.min(by: { $0.value.used < $1.value.used })?.key { pages[oldest] = nil }
        pages[sketch] = Page(picture: picture, used: uses)
        return picture
    }
}
