import SwiftUI

/// The tiles of the home, made a few at a time.
///
/// Each one takes its while to make, and a screen has room for six or seven: the first ones come with the home, which shows up all the
/// sooner, and the rest follow by threes once it has settled, before anybody gets down to them. The Hot section is made in the same way
/// while nobody asks for it, and a finger on the picker finds it there.
@MainActor
@Observable
final class TileSupply: SaidTwice {
    /// Those under the picker in the tallest iPhone, and some more.
    nonisolated static let screenful = 8
    /// Setting them out costs almost the same whatever their number: by threes, the lot takes about half the work of one by one, and a finger
    /// that lands meanwhile hardly waits.
    nonisolated static let batch = 3

    /// The sections already made, whole or in part.
    private(set) var sections: Set<PartyMode> = [] { didSet { said(\.sections) } }
    /// How many tiles of each one there are, when they are not all there. Apart from the rest: one more tile concerns nobody but the grid.
    private var counts: [PartyMode: Int] = [:] { didSet { said(\.counts) } }

    /// The tiles of `section` there may be by now, from the first one. A section nobody has prepared comes with a screenful.
    func count(in section: PartyMode) -> Int {
        // A screenshot must never catch the home half made.
        LaunchOptions.holdsStill ? .max : counts[section] ?? Self.screenful
    }

    /// `section` will be needed soon: there it is, with none of its tiles yet.
    func start(_ section: PartyMode) {
        guard !sections.contains(section) else { return }
        counts[section] = 0
        sections.insert(section)
    }

    /// `section` is about to show.
    func need(_ section: PartyMode) {
        if let count = counts[section], count < Self.screenful { counts[section] = Self.screenful }
        if !sections.contains(section) { sections.insert(section) }
    }

    /// Some more tiles for `section`.
    func add(_ tiles: Int, to section: PartyMode) {
        let count = counts[section] ?? Self.screenful
        if count != .max { counts[section] = count + tiles }
    }

    /// Everything in `section`, now: the list is on the move, and nobody must ever see a hole in it.
    func complete(_ section: PartyMode) {
        if counts[section] != .max { counts[section] = .max }
    }

    /// Makes whatever these sections lack, the first one first, until the task is cancelled: somebody needs the phone for something else.
    /// - Parameters:
    ///   - games: how many each of them has.
    ///   - isGoodMoment: with a finger on the screen, the next ones wait; not for long, since it may be carrying a tile to where they are missing.
    func fill(_ sections: [PartyMode], games: [PartyMode: Int], pause: Duration = .milliseconds(30), isGoodMoment: () -> Bool = { true }) async {
        for section in sections {
            start(section)
            while counts[section] ?? Self.screenful < games[section] ?? 0 {
                // Between some and the next, whatever is moving moves on.
                var patience = 25
                repeat {
                    guard (try? await Task.sleep(for: pause)) != nil else { return }
                    patience -= 1
                } while !isGoodMoment() && patience > 0
                add(Self.batch, to: section)
            }
            complete(section)
        }
    }
}
