import SwiftUI
import UIKit

@main
struct RondaApp: App {
    @State private var session = PartySession()
    @State private var tipJar = TipJar()

    init() {
        CardStore.warmUp()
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
                // The phone's vibration motor wakes up once the first screen has settled: the first tap finds it
                // ready, and opening a game never stops for it.
                .task {
                    try? await Task.sleep(for: .milliseconds(700))
                    Haptics.prepare()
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
