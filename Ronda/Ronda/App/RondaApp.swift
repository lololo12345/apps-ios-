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
                .onAppear { Haptics.prepare() }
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
