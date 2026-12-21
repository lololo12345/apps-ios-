import Foundation

/// The order of the games on the home screen, as the group leaves it (Ajustes → Juegos visibles, or dragging a tile).
/// One order for every game: each section shows its own games in it.
enum GameOrder {
    /// `custom` as a whole order: every game once. A game it doesn't name (one new in an update) goes right after the
    /// game it follows in the app's own order, or first if none of those is there.
    static func complete(_ custom: [GameKind]) -> [GameKind] {
        var order: [GameKind] = []
        for kind in custom where !order.contains(kind) { order.append(kind) }
        let standard = GameKind.standardOrder
        for (index, kind) in standard.enumerated() where !order.contains(kind) {
            if let previous = standard[..<index].last(where: order.contains), let at = order.firstIndex(of: previous) {
                order.insert(kind, at: at + 1)
            } else {
                order.insert(kind, at: 0)
            }
        }
        return order
    }

    /// The games of a section, in the group's order.
    static func games(for mode: PartyMode, order custom: [GameKind]) -> [GameKind] {
        complete(custom).filter { $0.belongs(to: mode) }
    }

    /// `kind` moved to where `target` is, as a tile dragged onto another: the games in between shift one place
    /// towards where `kind` was. Moving a game onto itself changes nothing.
    static func moving(_ kind: GameKind, to target: GameKind, in custom: [GameKind]) -> [GameKind] {
        var order = complete(custom)
        guard kind != target, let from = order.firstIndex(of: kind), let to = order.firstIndex(of: target) else { return order }
        order.remove(at: from)
        let place = order.firstIndex(of: target) ?? to
        order.insert(kind, at: from < to ? place + 1 : place)
        return order
    }

    /// The order is the one the app comes with.
    static func isStandard(_ custom: [GameKind]) -> Bool {
        complete(custom) == GameKind.standardOrder
    }
}
