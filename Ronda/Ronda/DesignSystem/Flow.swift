import SwiftUI

/// Each as wide as it needs, as many in a row as fit, and every row in the middle: for words of any length, which in columns would have to shrink
/// or be cut. What is wider than a whole row takes one for itself, and its words go on in a second line.
struct Flow: Layout {
    var spacing: CGFloat

    /// Where each one goes, worked out once for each width.
    struct Cache {
        var width: CGFloat?
        var places: [CGRect] = []
    }

    func makeCache(subviews: Subviews) -> Cache { Cache() }

    func updateCache(_ cache: inout Cache, subviews: Subviews) { cache = Cache() }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        // Asked how wide it would like to be, it is a single row.
        let width = proposal.width.flatMap { $0.isFinite ? $0 : nil }
            ?? subviews.reduce(spacing * CGFloat(max(0, subviews.count - 1))) { $0 + $1.sizeThatFits(.unspecified).width }
        arrange(subviews, in: width, cache: &cache)
        return CGSize(width: width, height: cache.places.map(\.maxY).max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        arrange(subviews, in: bounds.width, cache: &cache)
        for (subview, place) in zip(subviews, cache.places) {
            subview.place(at: CGPoint(x: bounds.minX + place.minX, y: bounds.minY + place.minY), anchor: .topLeading, proposal: ProposedViewSize(place.size))
        }
    }

    private func arrange(_ subviews: Subviews, in width: CGFloat, cache: inout Cache) {
        guard cache.width != width || cache.places.count != subviews.count else { return }
        let sizes = subviews.map { each in
            let size = each.sizeThatFits(.unspecified)
            return size.width <= width ? size : each.sizeThatFits(ProposedViewSize(width: width, height: nil))
        }
        cache = Cache(width: width, places: Self.places(sizes, in: width, spacing: spacing))
    }

    static func places(_ sizes: [CGSize], in width: CGFloat, spacing: CGFloat) -> [CGRect] {
        var places: [CGRect] = [], top: CGFloat = 0
        while places.count < sizes.count {
            var row = [sizes[places.count]], long = row[0].width
            while places.count + row.count < sizes.count, case let next = sizes[places.count + row.count], long + spacing + next.width <= width {
                row.append(next)
                long += spacing + next.width
            }
            let height = row.map(\.height).max() ?? 0
            var left = (width - long) / 2
            for size in row {
                places.append(CGRect(x: left, y: top + (height - size.height) / 2, width: size.width, height: size.height))
                left += size.width + spacing
            }
            top += height + spacing
        }
        return places
    }
}
