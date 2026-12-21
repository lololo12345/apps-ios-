import SwiftData
import SwiftUI
import UIKit

@main
struct RondaApp: App {
    @State private var session = PartySession()
    @State private var tipJar = TipJar()
    private let container: ModelContainer

    init() {
        let schema = Schema([CustomCard.self])
        let configuration = ModelConfiguration(schema: schema, isStoredInMemoryOnly: LaunchOptions.isUITesting, cloudKitDatabase: .none)
        if let container = try? ModelContainer(for: schema, configurations: configuration) {
            self.container = container
        } else {
            // Custom cards are a nice-to-have: if the store cannot be opened, keep playing with an in-memory one.
            // An in-memory store with a static schema cannot fail.
            self.container = try! ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true))
        }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .displaySettings(session)
                .environment(session)
                .environment(tipJar)
                // Listens for tips that arrive outside a tap and loads the prices before Ajustes opens.
                .task(priority: .utility) {
                    guard !LaunchOptions.isUnitTesting else { return }
                    await tipJar.start()
                }
                // Earlier builds let you pick another icon. They are no longer in the app: whoever chose one gets the
                // main icon back, once (iOS shows its «icon changed» notice).
                .task {
                    guard !LaunchOptions.isUnitTesting, !LaunchOptions.isUITesting,
                          UIApplication.shared.alternateIconName != nil else { return }
                    try? await UIApplication.shared.setAlternateIconName(nil)
                }
                // Ajustes → Apariencia: dark by default, light, or follow the iPhone (nil).
                .preferredColorScheme(session.appearance.colorScheme)
                .tint(Neon.violet)
        }
        .modelContainer(container)
    }
}

struct RootView: View {
    @Environment(PartySession.self) private var session
    @Environment(\.calmMotion) private var calmMotion

    var body: some View {
        ZStack {
            if session.ageStatus == nil {
                AgeGateView()
                    .transition(.screen(calm: calmMotion))
            } else if !session.tutorialSeen {
                TutorialView { session.tutorialSeen = true }
                    .transition(.screen(calm: calmMotion))
            } else if !session.setupDone || session.players.count < 2 {
                NavigationStack {
                    PlayersView(isFirstRun: true)
                }
                .transition(.screen(calm: calmMotion))
            } else {
                HomeView()
                    .transition(.screen(calm: calmMotion))
            }
        }
        // The pace of a page turned by hand: quick to start, settling softly, with no bounce.
        .motion(.spring(duration: 0.55, bounce: 0), value: session.ageStatus)
        .motion(.spring(duration: 0.55, bounce: 0), value: session.tutorialSeen)
        .motion(.spring(duration: 0.55, bounce: 0), value: session.setupDone && session.players.count >= 2)
    }
}
