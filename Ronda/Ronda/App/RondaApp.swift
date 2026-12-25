import Metal
import SwiftUI
import UIKit

@main
struct RondaApp: App {
    @State private var session = PartySession()
    @State private var tipJar = TipJar()

    init() {
        LetterCap.start()
        CardStore.warmUp()
        // The first thing drawn on screen wakes up the driver of the graphics chip, and everything waits for it. It starts here,
        // away from the main thread, while the first screen is being put together.
        Task.detached(priority: .userInitiated) { _ = MTLCreateSystemDefaultDevice() }
        SymbolShelf.warmUp()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .background { KeepsItsTint().frame(width: 0, height: 0) }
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
                .tint(Neon.action)
        }
    }
}
