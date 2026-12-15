import SwiftData
import SwiftUI

struct GameRouter: View {
    let game: ActiveGame

    var body: some View {
        switch game.kind {
        case .neverHave, .mostLikely, .truthOrDrink, .dares:
            PromptGameView(kind: game.kind, mode: game.mode)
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
