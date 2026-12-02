import SwiftUI

@main
struct CotoApp: App {
    @State private var model = AppModel()
    @State private var game = GameModel()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            GameScreen(game: game)
                .environment(model)
                // Automático / Claro / Oscuro, chosen in Ajustes → Apariencia (nil follows the iPhone).
                .preferredColorScheme(model.appearance.colorScheme)
                .tint(Palette.accent)
        }
        .onChange(of: phase) { _, newPhase in
            // Save when leaving; on return, cashiers and hunters catch up on the time away.
            game.suspended = newPhase != .active
            if newPhase == .background { game.save() }
            if newPhase == .active && !LaunchOptions.isUITesting, let report = game.state.catchUp() {
                game.offline = report
                game.refreshHUD()
            }
        }
    }
}
