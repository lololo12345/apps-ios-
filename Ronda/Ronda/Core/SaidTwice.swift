import Observation

/// Something shared that says each of its changes twice: just before it is made, as `@Observable` does, and again once it is.
///
/// Just before is not enough. SwiftUI hears «this is about to change» from each of those who look at it, one after another, and for each of them it
/// may have to wait for its own thread, which is drawing whatever moves. If that thread needs to know right then what one of them looks like, it asks
/// there and then: the view reads what there still is, and by the time it looks at it again it is too late to be told. It stays like that for good:
/// one invitation out of three left one of the four tips half faded, as if somebody were still paying.
///
/// So every property that a view may look at says it again: `var page = 0 { didSet { said(\.page) } }`. Whoever has read too early hears of it now;
/// the rest are not looking until they are drawn again, and for them it costs nothing. `HeardTests` makes sure that none is forgotten.
@MainActor
protocol SaidTwice: AnyObject, Observable {
    /// Written by `@Observable`.
    func withMutation<Member, Result>(keyPath: KeyPath<Self, Member>, _ mutation: () throws -> Result) rethrows -> Result
}

extension SaidTwice {
    func said<Member>(_ what: KeyPath<Self, Member>) {
        withMutation(keyPath: what) {}
    }
}
