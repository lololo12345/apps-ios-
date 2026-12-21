import SwiftData
import SwiftUI

struct GameRouter: View {
    let game: ActiveGame
    @Environment(PartySession.self) private var session

    var body: some View {
        content
            // Set again at the root of the full-screen cover, so every game gets the display settings.
            .displaySettings(session)
            // Ajustes → Pantalla completa: no time or battery over the game, and a dimmed home bar.
            .statusBarHidden(session.fullScreenGames)
            .persistentSystemOverlays(session.fullScreenGames ? .hidden : .automatic)
    }

    @ViewBuilder
    private var content: some View {
        switch game.kind {
        case .neverHave, .mostLikely, .truthOrDrink, .dares:
            // The only games that mix in the group's own cards.
            PromptGameView(kind: game.kind, mode: game.mode)
                .modelContainer(CardStore.container)
        case .bomb:
            BombGameView(mode: game.mode)
        case .higherLower:
            HigherLowerGameView()
        case .circle:
            CircleGameView(mode: game.mode)
        case .duels:
            DuelsGameView()
        case .roulette:
            RouletteGameView(mode: game.mode)
        case .wouldRather:
            WouldRatherGameView(mode: game.mode)
        case .paranoia:
            ParanoiaGameView(mode: game.mode)
        case .charades:
            CharadesGameView(mode: game.mode)
        case .impostor:
            ImpostorGameView(mode: game.mode)
        case .forehead:
            ForeheadGameView(mode: game.mode)
        case .thermometer:
            ThermometerGameView(mode: game.mode)
        case .jury:
            JuryGameView(mode: game.mode)
        case .finger:
            FingerGameView(mode: game.mode)
        case .confessions:
            ConfessionsGameView(mode: game.mode)
        }
    }
}
