import UIKit

/// The symbols that come out later on: those of every game, of its buttons and of Ajustes.
///
/// The first time a symbol is drawn, iOS has to find it in its catalog, among thousands, and it does so on the main thread: right
/// as a game starts to grow out of its tile, or before the list of players can come up with its handles (almost half of
/// everything it did before moving). Read here in the background as Ronda opens, by then they are at hand.
enum SymbolShelf {
    /// iOS forgets the ones nobody holds on to.
    @MainActor private static var kept: [UIImage] = []

    static func warmUp() {
        Task.detached(priority: .utility) {
            let symbols = names.compactMap { UIImage(systemName: $0) }
            await MainActor.run { kept = symbols }
        }
    }

    /// In the order they may be needed. One that is missing here only means that it is looked up when it is drawn.
    static let names: [String] = GameKind.allCases.map(\.symbol) + [
        // The handles of the list of players, which iOS draws by itself.
        "minus.circle.fill", "line.3.horizontal",
        // Every game.
        "xmark", "questionmark", "flame.fill", "drop.fill", "star.fill", "wineglass.fill", "minus",
        "arrow.right", "arrow.clockwise", "arrow.counterclockwise", "checkmark", "checkmark.circle.fill", "circle", "timer", "shuffle",
        "play.fill", "sparkles", "eye.fill", "eye.slash.fill", "crown.fill", "trophy", "trophy.fill", "party.popper.fill",
        // One game or another.
        "hand.point.up.left.fill", "hand.point.down.fill", "hand.tap.fill", "hand.draw.fill", "rectangle.stack",
        "rectangle.stack.fill", "arrow.up", "arrow.down", "arrow.left", "arrow.uturn.left", "arrow.uturn.right",
        "arrow.uturn.right.circle.fill", "arrowtriangle.down.fill", "bolt.fill",
        "bubble.left.and.bubble.right.fill", "checkmark.seal.fill", "envelope.fill", "exclamationmark.bubble.fill",
        "figure.run", "flag.fill", "iphone.gen3.radiowaves.left.and.right", "lock.fill", "lock.open.fill", "megaphone.fill",
        "paintpalette.fill", "paperplane.fill", "pencil", "pencil.line", "person.2.fill", "questionmark.circle.fill", "scope",
        "theatermasks.fill",
        // Ajustes, from top to bottom.
        "chevron.right", "chevron.down", "burst.fill", "circle.lefthalf.filled", "sun.max.fill", "moon.stars.fill",
        "arrow.up.left.and.arrow.down.right", "textformat.size", "sun.min.fill", "leaf.fill", "music.note", "battery.25",
        "wand.and.stars", "square.grid.2x2.fill", "square.and.pencil", "iphone.radiowaves.left.and.right", "flame", "arrow.uturn.backward",
        "person.badge.shield.checkmark", "person.badge.shield.checkmark.fill", "heart.fill", "arrow.up.arrow.down",
        "cup.and.saucer.fill", "takeoutbag.and.cup.and.straw.fill", "info.circle.fill", "list.bullet.clipboard.fill", "plus", "trash",
        "exclamationmark.circle.fill", "keyboard.chevron.compact.down", "gearshape.fill", "hand.thumbsup.fill",
    ]
}
