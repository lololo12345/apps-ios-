import SwiftUI

/// The pages of the first evening, one after another: the age question, «Cómo se juega», who is playing and the home, where
/// Ronda opens from then on.
///
/// Each one slides in as the one before leaves, side by side, like a page turned. The next one is made while the finger is
/// still on the button that turns to it (`preparesNextPage`) and waits, whole, beside the screen: letting go only has to
/// slide it in. A home full of glass made in the very moment it starts to move would eat up half the way.
struct RootView: View {
    @Environment(PartySession.self) private var session
    @State private var prepared = PreparedPage()

    var body: some View {
        let ahead = session.pagesAhead
        let current = ahead[0]
        // The one showing and, once asked for, the one that comes next.
        let pages = ahead.prefix(2).filter { $0 == current || $0 == prepared.page }
        ZStack {
            ForEach(pages) { page in
                content(of: page, waiting: page != current)
                    .modifier(TurningPage(waiting: page != current))
            }
        }
        .environment(prepared)
        // The pace of a page turned by hand: quick to start, settling softly, with no bounce.
        .motion(.spring(duration: 0.55, bounce: 0), value: current)
        .onChange(of: current) { prepared.page = nil }
    }

    @ViewBuilder
    private func content(of page: FirstPage, waiting: Bool) -> some View {
        switch page {
        case .age: AgeGateView()
        case .tutorial: TutorialView { session.tutorialSeen = true }
        case .players: PlayersView(isFirstRun: true)
        case .home: HomeView(arrivesWhole: waiting)
        }
    }
}

/// The screens before the first game, in order.
enum FirstPage: Int, Identifiable {
    case age
    case tutorial
    case players
    case home

    var id: Int { rawValue }
}

extension PartySession {
    /// What this group still has to go through. The first one shows; the home is always the last.
    var pagesAhead: [FirstPage] {
        var pages: [FirstPage] = []
        if ageStatus == nil { pages.append(.age) }
        if !tutorialSeen { pages.append(.tutorial) }
        if !setupDone || players.count < 2 { pages.append(.players) }
        return pages + [.home]
    }
}

/// The next page, once a finger has landed on the button that turns to it.
@MainActor
@Observable
final class PreparedPage {
    var page: FirstPage?
}

extension EnvironmentValues {
    /// This page has been made beforehand and waits beside the screen: no greetings, no keyboard, nothing of what a page does
    /// when it arrives, until it does.
    @Entry var pageWaiting = false
}

extension View {
    /// For the button that turns the page: the next one is made as soon as a finger lands on it.
    func preparesNextPage(when ready: Bool = true) -> some View {
        modifier(PreparesNextPage(ready: ready))
    }
}

private struct PreparesNextPage: ViewModifier {
    let ready: Bool
    @Environment(PartySession.self) private var session
    @Environment(PreparedPage.self) private var prepared: PreparedPage?
    @Environment(\.isEnabled) private var isEnabled

    func body(content: Content) -> some View {
        // It only watches: the tap goes on to the button as always.
        content.simultaneousGesture(DragGesture(minimumDistance: 0).onChanged { _ in
            guard ready, isEnabled, let prepared, prepared.page == nil else { return }
            prepared.page = session.pagesAhead.dropFirst().first
        })
    }
}

/// A page in its place, or waiting beside the screen, still and out of reach, until it is its turn to slide in.
private struct TurningPage: ViewModifier {
    let waiting: Bool
    @Environment(\.calmMotion) private var calmMotion
    @Environment(\.idleMotion) private var idleMotion

    func body(content: Content) -> some View {
        content
            .environment(\.pageWaiting, waiting)
            .environment(\.idleMotion, idleMotion && !waiting)
            .modifier(BesideScreen(away: waiting && !calmMotion ? 1 : 0))
            // With calm motion it fades in where it is.
            .opacity(waiting && calmMotion ? 0 : 1)
            .allowsHitTesting(!waiting)
            .accessibilityHidden(waiting)
            .transition(.screen(calm: calmMotion))
    }
}

/// Moves a page sideways by its own width: 0 in its place, 1 right beside it. The same movement as `move(edge:)`, for a page
/// that is already there.
private struct BesideScreen: GeometryEffect {
    var away: CGFloat

    nonisolated var animatableData: CGFloat {
        get { away }
        set { away = newValue }
    }

    nonisolated func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: size.width * away, y: 0))
    }
}
