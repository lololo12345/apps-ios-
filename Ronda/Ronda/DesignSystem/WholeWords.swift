import SwiftUI

/// Big letters with every word whole. SwiftUI makes a text smaller (`minimumScaleFactor`) for want of lines, never because a word is too long for
/// one: it goes on with it in the next, «velocirrap» and «tor» under it. A phrase that may have a word like that is laid out here as wide as the
/// word asks for, and drawn as much smaller as it takes to be back in its place.
struct WholeWords: View {
    let text: String
    let fits: Int
    @Environment(\.dynamicTypeSize) private var typeSize

    /// - Parameter fits: a word of this many letters goes on a line in the narrowest window, as big as the letters may get before the sizes of
    ///   accessibility. A phrase with no longer words is a text like any other.
    init(_ text: String, fits: Int = 10) {
        self.text = text.tied
        self.fits = fits
    }

    var body: some View {
        if Self.mayBreak(text, fits: typeSize.isAccessibilitySize ? min(fits, 6) : fits) {
            AsWideAsItsWords {
                Text(text).asMeasured().visualEffect { words, room in
                    // It lies in the middle: as much as it sticks out by one side, it does by the other.
                    let place = room.frame(in: .named(wordSpace))
                    return words.scaleEffect(min(1, 1 + 2 * place.minX / max(1, place.width)))
                }
                // One word under another: as wide as the widest. Never seen, only measured.
                Text(text.replacingOccurrences(of: " ", with: "\n")).lineLimit(nil).hidden()
            }
            .coordinateSpace(.named(wordSpace))
            // A new phrase in the same place may need the other way: at once, not one melting into the other.
            .transition(.identity)
        } else {
            Text(text).transition(.identity)
        }
    }

    nonisolated static func mayBreak(_ text: String, fits: Int) -> Bool {
        text.split(separator: " ").contains { $0.count > fits }
    }
}

private let wordSpace = "whole.words"

/// The first of the two in the middle, as wide as it is offered or, if the second one is wider, as that one.
private struct AsWideAsItsWords: Layout {
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let phrase = subviews.first else { return .zero }
        let scale = scale(in: proposal.width, subviews)
        let size = phrase.sizeThatFits(offer(proposal.width, proposal.height, scale))
        guard scale < 1, let width = proposal.width else { return size }
        return CGSize(width: width, height: size.height * scale)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let middle = CGPoint(x: bounds.midX, y: bounds.midY), scale = scale(in: bounds.width, subviews)
        // There and back it may have lost a crumb, and with it a line.
        let crumb: CGFloat = scale < 1 ? 0.5 : 0
        subviews.first?.place(at: middle, anchor: .center, proposal: offer(bounds.width, bounds.height + crumb, scale))
        subviews.last?.place(at: middle, anchor: .center, proposal: .unspecified)
    }

    /// How much smaller it has to be for its widest word to go on a line.
    private func scale(in width: CGFloat?, _ subviews: Subviews) -> CGFloat {
        guard let width, width > 1, width.isFinite, let widest = subviews.last?.sizeThatFits(.unspecified).width, widest > width else { return 1 }
        return width / widest
    }

    private func offer(_ width: CGFloat?, _ height: CGFloat?, _ scale: CGFloat) -> ProposedViewSize {
        ProposedViewSize(width: width.map { $0 / scale }, height: height.map { $0 / scale })
    }
}
