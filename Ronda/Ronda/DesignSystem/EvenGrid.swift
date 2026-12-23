import SwiftUI

/// Cells in columns of the same width, all the cells of a row as tall as the tallest one. Everything is made at once, on
/// purpose: with a couple of dozen cells at most, a lazy grid only puts the work off until the worst moment, when the list
/// flies by or the screen is coming in.
struct EvenGrid: Layout {
    enum Columns: Equatable {
        case fixed(Int)
        /// As many as fit, none narrower than this.
        case atLeast(CGFloat)
    }

    var columns: Columns
    var spacing: CGFloat
    /// Where the cells end up, for whoever needs to know which one is under a finger.
    var places: PlaceMap?

    /// How tall each cell is by itself, measured once for each width.
    struct Cache {
        var width: CGFloat?
        var heights: [CGFloat] = []
    }

    func makeCache(subviews: Subviews) -> Cache { Cache() }

    /// The cells have changed: they are measured again.
    func updateCache(_ cache: inout Cache, subviews: Subviews) { cache = Cache() }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        let width = proposal.replacingUnspecifiedDimensions().width
        measure(subviews, width: width, cache: &cache)
        let rows = rows(subviews.count, width: width)
        let cells = rows.reduce(CGFloat.zero) { $0 + tallest($1, cache) }
        return CGSize(width: width, height: cells + spacing * CGFloat(max(0, rows.count - 1)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        measure(subviews, width: bounds.width, cache: &cache)
        let cell = cellWidth(bounds.width)
        var top = bounds.minY
        var cells: [CGRect] = []
        for row in rows(subviews.count, width: bounds.width) {
            let height = tallest(row, cache)
            for index in row {
                let left = bounds.minX + CGFloat(index - row.lowerBound) * (cell + spacing)
                // The tallest stays as it measured itself; those beside it stretch to match.
                let stretched = cache.heights[index] < height ? height : nil
                subviews[index].place(at: CGPoint(x: left, y: top), anchor: .topLeading,
                                      proposal: ProposedViewSize(width: cell, height: stretched))
                if places != nil { cells.append(CGRect(x: left - bounds.minX, y: top - bounds.minY, width: cell, height: height)) }
            }
            top += height + spacing
        }
        places?.write(cells)
    }

    // MARK: - Measuring

    /// How many columns there are in `width`.
    func count(in width: CGFloat) -> Int {
        switch columns {
        case .fixed(let count): max(1, count)
        // Asked how wide it could get, it is one endless row: there is no counting its columns.
        case .atLeast(let minimum): width.isFinite ? max(1, Int((width + spacing) / (max(1, minimum) + spacing))) : 1
        }
    }

    func cellWidth(_ width: CGFloat) -> CGFloat {
        let count = CGFloat(count(in: width))
        return max(0, (width - spacing * (count - 1)) / count)
    }

    func rows(_ cells: Int, width: CGFloat) -> [Range<Int>] {
        let count = count(in: width)
        return stride(from: 0, to: cells, by: count).map { $0..<min($0 + count, cells) }
    }

    private func tallest(_ row: Range<Int>, _ cache: Cache) -> CGFloat { cache.heights[row].max() ?? 0 }

    private func measure(_ subviews: Subviews, width: CGFloat, cache: inout Cache) {
        guard cache.width != width || cache.heights.count != subviews.count else { return }
        let cell = ProposedViewSize(width: cellWidth(width), height: nil)
        cache = Cache(width: width, heights: subviews.map { $0.sizeThatFits(cell).height })
    }
}

extension View {
    /// As wide as it is offered and at least this tall, with what it holds in the middle; and never shorter than that. A frame with only a minimum
    /// says it is as short as it is asked to be, though its words don't fit in there: with very large letters they came out over the edges of the
    /// card, and nobody made it all smaller (`FitsBetween`), because nobody knew.
    func atLeast(_ height: CGFloat) -> some View { AtLeast(height: height) { self } }
}

private struct AtLeast: Layout {
    let height: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let size = subviews.first?.sizeThatFits(offer(proposal)) ?? .zero
        return CGSize(width: max(size.width, proposal.width ?? 0), height: max(size.height, height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: CGPoint(x: bounds.midX, y: bounds.midY), anchor: .center, proposal: offer(proposal))
    }

    private func offer(_ proposal: ProposedViewSize) -> ProposedViewSize {
        ProposedViewSize(width: proposal.width, height: proposal.height.map { max($0, height) })
    }
}

/// As tall as what it holds while there is room for it; from there on, it scrolls.
///
/// Not a `ViewThatFits` with a `ScrollView` for when the rest is too tall. It makes each of its alternatives the moment it needs it, in the middle
/// of laying the screen out, and while something moves that happens in a thread of SwiftUI's own. A `ForEach` in there is asked for its cells from
/// that thread, which only the main one may give, and Swift closes the app on the spot (it did, at the end of every round of «En la frente»).
/// So in a `ViewThatFits` there is nothing but words and images: not a list, and not a view of ours that may have one inside (`Rolling`).
struct ScrollsIfNeeded<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        NoTallerThanItsContent {
            ScrollView { content }
                .scrollIndicators(.hidden)
                .scrollBounceBehavior(.basedOnSize)
        }
    }
}

private struct NoTallerThanItsContent: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let list = subviews.first else { return .zero }
        // Asked with no height in mind, a scroll view says how tall all that it holds is.
        let whole = list.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil))
        return CGSize(width: whole.width, height: min(whole.height, proposal.height ?? whole.height))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}
