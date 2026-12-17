import SwiftUI

struct AgeGateView: View {
    @Environment(PartySession.self) private var session
    @Environment(\.calmMotion) private var calmMotion
    /// The glow behind the title breathes slowly (a transform on a fixed gradient, nothing redrawn).
    @State private var breathing = false

    var body: some View {
        ZStack {
            NightBackground(colors: [Neon.magenta, Neon.cyan])
            VStack(spacing: 28) {
                Spacer()
                VStack(spacing: 10) {
                    Text("Ronda")
                        .font(.system(size: 64, weight: .black, design: .rounded))
                        .gradientText([Neon.magenta, Neon.violet, Neon.cyan])
                        // Glow as a gradient behind the title, not a blurred shadow: no blur pass while the screen animates.
                        .background {
                            Ellipse()
                                .fill(RadialGradient(colors: [Neon.magenta.opacity(0.45), Neon.violet.opacity(0.15), .clear],
                                                     center: .center, startRadius: 0, endRadius: 150))
                                .frame(width: 320, height: 150)
                                .scaleEffect(breathing ? 1.12 : 0.92)
                                .opacity(breathing ? 1 : 0.7)
                                .motion(breathing ? .easeInOut(duration: 2.8).repeatForever(autoreverses: true) : nil, value: breathing)
                                .allowsHitTesting(false)
                        }
                        .appearAnimation(order: 0)
                    Text("Juegos para la previa")
                        .font(.title3.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .appearAnimation(order: 1)
                }

                VStack(spacing: 14) {
                    Text("¿Tienes 18 años o más?")
                        .font(.title2.weight(.bold))
                    Text("Ronda incluye juegos con alcohol. Si eres menor, puedes jugar en modo sin alcohol: los sorbos se convierten en puntos.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
                .neonCard([Neon.magenta, Neon.cyan])
                .appearAnimation(order: 3)

                Spacer()

                VStack(spacing: 12) {
                    BigButton(title: "Sí, tengo 18 o más", symbol: "checkmark", tint: Neon.magenta, identifier: "age.adult") {
                        Haptics.success()
                        session.ageStatus = .adult
                    }
                    BigButton(title: "No, soy menor", tint: Neon.cyan, prominent: false, identifier: "age.minor") {
                        session.ageStatus = .minor
                    }
                }
                .appearAnimation(order: 5)
                Text("Bebe con responsabilidad. Si vas a conducir, no bebas.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 12)
        }
        .onAppear { breathing = !calmMotion && !LaunchOptions.isUITesting }
        .onChange(of: calmMotion) { _, calm in breathing = !calm && !LaunchOptions.isUITesting }
    }
}
