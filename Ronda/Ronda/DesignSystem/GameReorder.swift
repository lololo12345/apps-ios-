import SwiftUI
import UniformTypeIdentifiers

/// The game being dragged to another place, on the home screen or in Ajustes → Juegos visibles. Kept out of
/// observation: picking a game up never redraws the screen.
@MainActor
final class TileDrag {
    var kind: GameKind?

    /// What a dragged game carries: its name, as plain text.
    func pickUp(_ kind: GameKind) -> NSItemProvider {
        self.kind = kind
        Haptics.tap(.medium)
        return NSItemProvider(object: kind.rawValue as NSString)
    }

    /// For `.onDrop(isTargeted:)`: the moment the dragged game is over `target`, it takes that place and the others
    /// make room, live, like the icons of the iPhone's home screen.
    func dropTarget(_ target: GameKind, session: PartySession, calm: Bool, conductor: IconConductor? = nil) -> Binding<Bool> {
        Binding {
            false
        } set: { [weak self] isOver in
            guard isOver, let moving = self?.kind, moving != target else { return }
            conductor?.touched()
            withAnimation(calm ? nil : .snappy(duration: 0.32)) { session.moveGame(moving, to: target) }
            Haptics.select()
        }
    }

    /// The game was let go.
    func drop() -> Bool {
        kind = nil
        return true
    }
}

extension View {
    /// Hold and drag to move a game; drop it on another one to take its place.
    /// `shown` is the list the game is in, as it is on screen (VoiceOver moves it past its neighbours there).
    func reorderable<Preview: View>(_ kind: GameKind, among shown: [GameKind], drag: TileDrag, session: PartySession, calm: Bool,
                                    conductor: IconConductor? = nil, @ViewBuilder preview: () -> Preview) -> some View {
        self
            .onDrag {
                conductor?.touched()
                return drag.pickUp(kind)
            } preview: {
                preview()
            }
            // VoiceOver can't drag: it moves the game one place at a time instead.
            .accessibilityAction(named: "Mover antes") {
                withAnimation(calm ? nil : .snappy) { session.moveGame(kind, by: -1, among: shown) }
            }
            .accessibilityAction(named: "Mover después") {
                withAnimation(calm ? nil : .snappy) { session.moveGame(kind, by: 1, among: shown) }
            }
            .onDrop(of: [.plainText], isTargeted: drag.dropTarget(kind, session: session, calm: calm, conductor: conductor)) { _ in
                if let moved = drag.kind { conductor?.landed(moved) }
                return drag.drop()
            }
    }
}
