import SwiftUI
import UIKit

/// Soft shadows of rounded rectangles, blurred once into a small stretchable bitmap and then drawn as a
/// plain resizable image.
///
/// A SwiftUI `.shadow` blurs the alpha of everything it is applied to, on every frame the view changes or
/// moves: a 34 pt shadow under a window being dragged, or under the whole Dock (icons included) while it
/// magnifies, costs a full-size blur per frame. A nine-slice image costs one textured quad.
@MainActor
enum ShadowImages {
    private static var cache: [String: UIImage] = [:]

    /// Distance the blur reaches beyond the shape.
    nonisolated static func margin(_ radius: CGFloat) -> CGFloat { (radius * 2.6).rounded(.up) }

    /// Extra room kept unstretched around a hollow shadow, so the hole (shifted by the shadow's `y`) stays crisp.
    nonisolated static func pad(corner: CGFloat, hollowY: CGFloat?) -> CGFloat {
        max(0, corner.rounded()) + (hollowY.map { abs($0.rounded()) } ?? 0)
    }

    /// `hollowY`: the shape itself is cut out of the shadow (at the place the panel sits, given the shadow is
    /// drawn `y` points lower). Used under windows whose sidebar is see-through glass: no shadow under the glass,
    /// and no mask (which would cost an off-screen pass on every frame the window moves).
    static func image(corner: CGFloat, radius: CGFloat, opacity: Double, hollowY: CGFloat? = nil) -> UIImage {
        let c = max(0, corner.rounded())
        let r = max(0.5, radius.rounded())
        let key = "\(c)|\(r)|\(Int(opacity * 100))|\(hollowY.map { String(Int($0.rounded())) } ?? "-")"
        if let hit = cache[key] { return hit }
        let m = margin(r)
        let side = 2 * (m + pad(corner: c, hollowY: hollowY)) + 2
        let format = UIGraphicsImageRendererFormat.preferred()
        format.opaque = false
        let picture = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { ctx in
            let g = ctx.cgContext
            // Draw the shape far to the left and push only its shadow back onto the canvas (a horizontal
            // offset is not flipped by UIKit's coordinates), so the bitmap holds the shadow and nothing else.
            let far: CGFloat = 10_000
            let rect = CGRect(x: m - far, y: m, width: side - 2 * m, height: side - 2 * m)
            g.setShadow(offset: CGSize(width: far, height: 0), blur: r * 2,
                        color: UIColor.black.withAlphaComponent(opacity).cgColor)
            g.addPath(UIBezierPath(roundedRect: rect, cornerRadius: c).cgPath)
            g.setFillColor(UIColor.black.cgColor)
            g.fillPath()
            if let hollowY {
                g.setShadow(offset: .zero, blur: 0, color: nil)
                g.setBlendMode(.clear)
                let hole = CGRect(x: m, y: m - hollowY.rounded(), width: side - 2 * m, height: side - 2 * m)
                g.addPath(UIBezierPath(roundedRect: hole, cornerRadius: c).cgPath)
                g.fillPath()
            }
        }
        if cache.count > 300 { cache.removeAll() }
        cache[key] = picture
        return picture
    }
}

/// The cached shadow of a rounded rectangle the size of the view it sits behind.
struct SoftShadow: View {
    var corner: CGFloat
    var radius: CGFloat
    var y: CGFloat = 0
    var opacity: Double
    /// Leave the panel's own area empty (see `ShadowImages.image`).
    var hollow = false

    var body: some View {
        let m = ShadowImages.margin(max(0.5, radius.rounded()))
        let inset = m + ShadowImages.pad(corner: corner, hollowY: hollow ? y : nil)
        Image(uiImage: ShadowImages.image(corner: corner, radius: radius, opacity: opacity, hollowY: hollow ? y : nil))
            .resizable(capInsets: EdgeInsets(top: inset, leading: inset, bottom: inset, trailing: inset), resizingMode: .stretch)
            .padding(-m)
            .offset(y: y)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

extension View {
    /// A soft drop shadow for a rounded panel, drawn from a cached bitmap instead of blurring the panel's
    /// content (text, icons, glass) on every frame.
    func softShadow(corner: CGFloat, radius: CGFloat, y: CGFloat = 0, opacity: Double) -> some View {
        background { if opacity > 0 { SoftShadow(corner: corner, radius: radius, y: y, opacity: opacity) } }
    }
}
