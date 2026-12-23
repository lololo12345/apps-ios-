import SwiftUI

struct AgeGateView: View {
    @Environment(PartySession.self) private var session
    @MovesByItself private var idleMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    /// The glow behind the title breathes slowly (a transform on a fixed gradient, nothing redrawn).
    @State private var breathing = false

    var body: some View {
        ZStack {
            NightBackground(colors: [Neon.magenta, Neon.cyan])
            if typeSize.isAccessibilitySize {
                // With very large letters it doesn't all fit: what it says scrolls, and the two answers stay at hand.
                ScrollView {
                    VStack(spacing: 28) {
                        welcome
                        responsibility
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 24)
                    .padding(.vertical, 20)
                }
                .safeAreaBar(edge: .bottom, spacing: 0) {
                    answers
                        .padding(.horizontal, 24)
                        .padding(.top, 8)
                        .padding(.bottom, 12)
                }
            } else {
                VStack(spacing: 28) {
                    Spacer()
                    welcome
                    Spacer()
                    answers
                    responsibility
                }
                .padding(.horizontal, 24)
                .padding(.bottom, 12)
            }
        }
        .multilineTextAlignment(.center)
        .onChange(of: idleMotion, initial: true) { breathing = idleMotion }
    }

    private var welcome: some View {
        VStack(spacing: 28) {
            VStack(spacing: 10) {
                Text("Ronda")
                    .font(.system(size: 64, weight: .black, design: .rounded))
                    .gradientText([Neon.magenta, Neon.violet, Neon.cyan])
                    // Glow as a gradient behind the title, not a blurred shadow: no blur pass while the screen animates.
                    .background {
                        SoftLight(colors: [Neon.magenta.opacity(0.45), Neon.violet.opacity(0.15)])
                            .frame(width: 340, height: 200)
                            .scaleEffect(breathing ? 1.12 : 0.92)
                            .opacity(breathing ? 1 : 0.7)
                            .motion(breathing ? .easeInOut(duration: 2.8).repeatForever(autoreverses: true) : nil, value: breathing)
                    }
                    .appearAnimation(order: 0)
                Text("Juegos para la previa")
                    .font(.title3.weight(.semibold))
                    .foregroundStyle(.quiet)
                    .appearAnimation(order: 1)
            }

            VStack(spacing: 14) {
                Text("¿Tienes 18 años o más?")
                    .font(.title2.weight(.bold))
                Text("Ronda incluye juegos con alcohol. Si eres menor, puedes jugar en modo sin alcohol: los sorbos se convierten en puntos.")
                    .font(.callout)
                    .foregroundStyle(.quiet)
            }
            .neonCard([Neon.magenta, Neon.cyan])
            .appearAnimation(order: 3)
        }
    }

    private var answers: some View {
        VStack(spacing: 12) {
            BigButton(title: "Sí, tengo 18 o más", symbol: "checkmark", tint: Neon.magenta, identifier: "age.adult") {
                Haptics.success()
                session.ageStatus = .adult
            }
            BigButton(title: "No, soy menor", tint: Neon.cyan, prominent: false, identifier: "age.minor") {
                session.ageStatus = .minor
            }
        }
        .preparesNextPage()
        .appearAnimation(order: 5)
    }

    private var responsibility: some View {
        Text("Bebe con responsabilidad. Si vas a conducir, no bebas.")
            .font(.footnote)
            .foregroundStyle(.quiet)
    }
}
