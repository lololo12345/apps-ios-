import SwiftUI

/// The glossy plate under an icon: its colours, a light on its upper half, a thin edge and, round a badge, the glow it gives off.
///
/// Those are four gradients one over another, always the same. They are painted once for each pair of colours, and from then on the plate is a
/// picture like any other: the home has some thirty of them and Ajustes nearly as many, and a picture takes next to nothing to put up and to
/// move.
struct IconPlate: View {
    enum Kind: Hashable {
        /// Round, over its own light (`NeonBadge`).
        case badge
        /// A small tile with round corners, like those of the iPhone's own Ajustes (`RowLabel`).
        case tile
    }

    let kind: Kind
    let side: CGFloat
    let colors: [Color]
    @Environment(\.displayScale) private var scale
    @Environment(\.dimLights) private var dimLights

    /// - Parameter colors: ours, that are the same in light and in dark.
    init(_ kind: Kind, side: CGFloat, colors: [Color]) {
        self.kind = kind
        self.side = side
        self.colors = colors
    }

    var body: some View {
        // A tile gives off no light, so Luz tenue changes nothing in it.
        let sketch = PlateSketch(kind: kind, side: side, colors: colors, dim: dimLights && kind == .badge, scale: max(1, scale))
        if let picture = sketch.picture {
            // As big as it was painted, round the middle of the icon.
            Image(decorative: picture, scale: sketch.scale)
                .allowsHitTesting(false)
        }
    }
}

/// What the picture of a plate depends on.
struct PlateSketch: Hashable {
    let kind: IconPlate.Kind
    let side: CGFloat
    let colors: [Color]
    /// Ajustes → Luz tenue: only a hint of light around it.
    let dim: Bool
    let scale: CGFloat

    @MainActor private static let album = Album<PlateSketch>(room: 96)

    /// The picture, painted the first time somebody asks for it.
    @MainActor var picture: CGImage? { Self.album.picture(of: self, paint: paint) }

    /// How far the light of a badge reaches over its edge: it is one and a half times as wide as the badge, and it falls a little.
    private var reach: CGSize { kind == .badge ? CGSize(width: side * 0.3, height: side * 0.38) : .zero }

    private func outline(inset: CGFloat) -> Path {
        let rect = CGRect(x: 0, y: 0, width: side, height: side)
        return switch kind {
        case .badge: Circle().inset(by: inset).path(in: rect)
        case .tile: RoundedRectangle(cornerRadius: side * 0.3, style: .continuous).inset(by: inset).path(in: rect)
        }
    }

    func paint() -> CGImage? {
        guard let first = colors.first else { return nil }
        // The same whole number of pixels on each side of the plate, or it would lie between two of them, and blur.
        let plate = Int((side * scale).rounded())
        let across = Int((reach.width * scale).rounded(.up)), down = Int((reach.height * scale).rounded(.up))
        let badge = kind == .badge
        return Easel.paint(width: plate + 2 * across, height: plate + 2 * down, scale: scale, origin: (across, down)) { easel in
            // The light around it, from under its edge outwards.
            if badge {
                easel.glow(first.opacity(dim ? 0.18 : 0.5), at: CGPoint(x: side / 2, y: side * 0.58), from: side * 0.35, to: side * 0.8)
            }
            // Its colours, from one corner to the other.
            easel.fill(outline(inset: 0), colors, to: CGPoint(x: side, y: side))
            // Light from above, down to the middle.
            let inset = badge ? side * 0.06 : 0
            easel.fill(outline(inset: inset), [.white.opacity(badge ? 0.45 : 0.35), .white.opacity(0)],
                       from: CGPoint(x: 0, y: inset), to: CGPoint(x: 0, y: side / 2))
            // The edge, inside.
            let line: CGFloat = badge ? 1 : 0.8
            easel.stroke(outline(inset: line / 2), .white.opacity(badge ? 0.35 : 0.3), lineWidth: line)
        }
    }
}
