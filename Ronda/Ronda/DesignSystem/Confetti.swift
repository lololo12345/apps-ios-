import SwiftUI

/// A burst of neon confetti for the big moments: «¡Acertado!», a winner, the impostor caught. It fires once, when it
/// appears (give it a new `.id` to fire again).
///
/// Each piece flies up and out, then falls, spins and fades. The arc is two offsets with their own curves added
/// together (a quick burst up, a slow fall), so every property is a transform or an opacity with a single animation:
/// nothing is redrawn per frame, and the screen keeps its full 120 Hz. It never takes a touch. Off with Reduce Motion,
/// Animaciones → Sin or Efectos ligeros, and in UI tests, unless they ask for it with `-showConfetti`: then it
/// stays frozen in mid-air (a UI test waits for animations to end, so a moving burst would be gone by the screenshot).
struct ConfettiBurst: View {
    let colors: [Color]
    var count = 36

    @Environment(\.calmMotion) private var calmMotion
    @Environment(\.paintedPanes) private var painted

    var body: some View {
        if !calmMotion && !painted && (!LaunchOptions.holdsStill || LaunchOptions.showsConfetti) {
            ConfettiPieces(colors: colors, count: count)
                .allowsHitTesting(false)
                .accessibilityHidden(true)
        }
    }
}

private struct ConfettiPieces: View {
    /// Drawn once, the first time: a redraw of the screen around it never reshuffles the pieces in the air.
    @State private var pieces: [ConfettiPiece]
    @State private var fired = false

    init(colors: [Color], count: Int) {
        var generator = SystemRandomNumberGenerator()
        let palette = colors.isEmpty ? [Neon.magenta, Neon.cyan] : colors + [Neon.glint]
        _pieces = State(initialValue: (0..<count).map { ConfettiPiece(id: $0, palette: palette, using: &generator) })
    }

    var body: some View {
        ZStack {
            ForEach(pieces) { piece in
                if LaunchOptions.holdsStill {
                    ConfettiPieceView.frozen(piece)
                } else {
                    ConfettiPieceView(piece: piece, fired: fired)
                }
            }
        }
        .onAppear { fired = true }
    }
}

private struct ConfettiPiece: Identifiable {
    let id: Int
    let color: Color
    let round: Bool
    let size: CGSize
    /// How far sideways, up first and then down it travels.
    let drift: CGFloat
    let rise: CGFloat
    let fall: CGFloat
    /// Turns in the plane, and flips like a strip of paper.
    let spin: Double
    let flips: Double
    let life: Double

    init(id: Int, palette: [Color], using generator: inout some RandomNumberGenerator) {
        self.id = id
        color = palette.randomElement(using: &generator) ?? Neon.magenta
        round = Int.random(in: 0..<4, using: &generator) == 0
        let width = CGFloat.random(in: 6...9, using: &generator)
        size = round ? CGSize(width: width, height: width) : CGSize(width: width, height: width * CGFloat.random(in: 1.5...2.2, using: &generator))
        drift = CGFloat.random(in: -180...180, using: &generator)
        rise = CGFloat.random(in: 120...260, using: &generator)
        fall = CGFloat.random(in: 340...600, using: &generator)
        spin = Double.random(in: -540...540, using: &generator)
        flips = Double(Int.random(in: 1...4, using: &generator))
        life = Double.random(in: 1.3...1.9, using: &generator)
    }
}

private struct ConfettiPieceView: View {
    let piece: ConfettiPiece
    let fired: Bool

    var body: some View {
        Self.shape(piece)
        // Each property with its own curve: they add up to a burst that arcs over and drifts down.
        .animation(.linear(duration: piece.life)) {
            $0.rotation3DEffect(.degrees(fired ? piece.flips * 360 : 0), axis: (x: 1, y: 0, z: 0))
                .rotationEffect(.degrees(fired ? piece.spin : 0))
        }
        .animation(.easeOut(duration: piece.life * 0.75)) {
            $0.offset(x: fired ? piece.drift : 0)
        }
        .animation(.easeOut(duration: 0.55)) {
            $0.offset(y: fired ? -piece.rise : 0)
        }
        .animation(.easeIn(duration: piece.life)) {
            $0.offset(y: fired ? piece.fall : 0)
                .opacity(fired ? 0 : 1)
        }
    }

    /// The piece about a third of the way through its flight, still: for UI test screenshots.
    static func frozen(_ piece: ConfettiPiece) -> some View {
        shape(piece)
            .rotation3DEffect(.degrees(piece.flips * 120), axis: (x: 1, y: 0, z: 0))
            .rotationEffect(.degrees(piece.spin * 0.35))
            .offset(x: piece.drift * 0.7, y: -piece.rise * 0.85 + piece.fall * 0.12)
    }

    private static func shape(_ piece: ConfettiPiece) -> some View {
        Group {
            if piece.round {
                Circle().fill(piece.color)
            } else {
                RoundedRectangle(cornerRadius: 1.5, style: .continuous).fill(piece.color)
            }
        }
        .frame(width: piece.size.width, height: piece.size.height)
    }
}
