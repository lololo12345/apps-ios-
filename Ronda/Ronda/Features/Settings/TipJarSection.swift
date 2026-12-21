import StoreKit
import SwiftUI

/// Ajustes → «Invítame a un café»: four optional tips paid through Apple (in-app purchases). The buyer never sees
/// the developer's details and the developer never sees the buyer's; nothing is unlocked.
/// Its own view, so a price loading or a purchase finishing redraws this section only, not the whole of Ajustes.
struct TipJarSection: View {
    @Environment(TipJar.self) private var jar
    @Environment(\.purchase) private var purchase
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.calmMotion) private var calmMotion
    /// Tips already given when Ajustes opened: only a new one gets confetti.
    @State private var givenBefore: Int?
    /// The tip tapped last: the confetti of its thanks bursts out of that tile.
    @State private var tapped: Tip?

    var body: some View {
        // Confetti for a tip given while Ajustes is open, not for the ones from before.
        let celebrating = givenBefore.map { jar.given > $0 } ?? false
        GlassSection(title: "Invítame a un café", footer: footer, tint: Neon.amber) {
            TipHero()
            menu(celebrating: celebrating)
            if jar.status == .offline {
                retry
            }
            if jar.given > 0 {
                thanks
                    // A tip that arrives without a tap (an Ask to Buy approved later) celebrates from the heart.
                    .overlay(alignment: .leading) {
                        if celebrating && tapped == nil {
                            ConfettiBurst(colors: [Neon.rose, Neon.magenta, Neon.amber], count: 30)
                                .frame(width: 30)
                                .id(jar.given)
                        }
                    }
                    .transition(.pop(calm: calmMotion))
            }
            if let notice = jar.notice {
                Label(notice, systemImage: "info.circle.fill")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity)
                    .accessibilityIdentifier("tips.notice")
            }
        }
        .motion(.snappy, value: jar.given)
        .motion(.smooth, value: jar.notice)
        .motion(.smooth, value: jar.status)
        // Normally already loaded at launch; this retries when Ajustes opens after a failed or empty answer.
        .task { await jar.load() }
        .onAppear {
            if givenBefore == nil { givenBefore = jar.given }
        }
        .alert(jar.explanation?.title ?? "", isPresented: explaining, presenting: jar.explanation) { _ in
            Button("Vale", role: .cancel) {}
                .accessibilityIdentifier("tips.explanation.ok")
        } message: { why in
            Text(why.message)
        }
    }

    /// The four invitations as a little bar menu, two by two; one per line with the largest text sizes.
    private func menu(celebrating: Bool) -> some View {
        let perRow = typeSize.isAccessibilitySize ? 1 : 2
        let rows = stride(from: 0, to: Tip.allCases.count, by: perRow).map { Array(Tip.allCases[$0..<min($0 + perRow, Tip.allCases.count)]) }
        return VStack(spacing: 10) {
            ForEach(rows, id: \.first) { row in
                // Both tiles of a line as tall as the taller one.
                HStack(spacing: 10) {
                    ForEach(row) { tip in
                        // Always tappable: it buys, asks the App Store again, or explains why it can't.
                        TipTile(tip: tip, price: jar.price(for: tip), open: jar.isOpen,
                                enabled: jar.purchasing == nil, buying: jar.purchasing == tip) {
                            tapped = tip
                            Task { await jar.buy(tip) { try await purchase($0) } }
                        }
                        .overlay {
                            if celebrating && tapped == tip {
                                ConfettiBurst(colors: tip.colors + [Neon.rose], count: 30)
                                    .id(jar.given)
                            }
                        }
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 2)
    }

    private var explaining: Binding<Bool> {
        Binding {
            jar.explanation != nil
        } set: { shown in
            if !shown { jar.explanation = nil }
        }
    }

    private var footer: String {
        switch jar.status {
        case .unavailable:
            return "Las invitaciones se pagan con Apple y ahora mismo la App Store no las ofrece aquí. Ronda es gratis y sin anuncios igualmente."
        case .offline:
            return "No se ha podido conectar con la App Store. Ronda es gratis y sin anuncios igualmente."
        case .loading, .ready:
            if !jar.paymentsAllowed {
                return "Las compras están desactivadas en este iPhone (Ajustes → Tiempo de uso). Ronda es gratis y sin anuncios igualmente."
            }
            return "Lo cobra Apple como cualquier compra. Es una propina: no desbloquea nada y Ronda sigue igual."
        }
    }

    private var retry: some View {
        Button {
            Task { await jar.retry() }
        } label: {
            HStack {
                RowLabel(title: "Volver a intentarlo", symbol: "arrow.clockwise", colors: [Neon.cyan, Neon.violet])
                Spacer(minLength: 0)
                if jar.fetching {
                    ProgressView()
                        .controlSize(.small)
                }
            }
            .contentShape(.rect)
        }
        .buttonStyle(PressableStyle())
        .disabled(jar.fetching)
        .accessibilityIdentifier("tips.retry")
    }

    private var thanks: some View {
        HStack(spacing: 12) {
            Image(systemName: "heart.fill")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(LinearGradient(colors: [Neon.rose, Neon.magenta], startPoint: .top, endPoint: .bottom))
                .iconMotion(.heartbeat, trigger: jar.given)
                .frame(width: 30)
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 1) {
                Text("¡Gracias de corazón!")
                    .font(.headline)
                Text(jar.given == 1 ? "Ya me has invitado una vez." : "Ya me has invitado \(jar.given) veces.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText(value: Double(jar.given)))
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("tips.thanks")
    }
}

/// The top of the section: a cup that steams and why an invitation helps.
private struct TipHero: View {
    var body: some View {
        HStack(spacing: 14) {
            SteamingCup()
            VStack(alignment: .leading, spacing: 3) {
                Text("Ronda es gratis y sin anuncios")
                    .font(.headline)
                Text("Si os ha alegrado la noche, puedes invitarme a algo: me ayuda a seguir escribiendo cartas y juegos nuevos.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("tips.hero")
    }
}

/// A neon coffee cup with three wisps of steam that rise and fade, one after the other. Only tiny shapes move
/// (an offset and an opacity each); still with calm motion and in UI tests. It only steams while it is on screen:
/// the section sits at the bottom of Ajustes, and an endless animation nobody sees would keep the iPhone redrawing
/// 120 times a second while you change other settings.
private struct SteamingCup: View {
    @Environment(\.calmMotion) private var calmMotion
    @State private var rising = false
    @State private var onScreen = false

    var body: some View {
        let moving = !calmMotion && !LaunchOptions.isUITesting
        NeonBadge(symbol: "cup.and.saucer.fill", colors: [Neon.amber, Neon.orange], size: 50, motion: .tip, idleRest: 6, startDelay: 1)
            .overlay(alignment: .top) {
                HStack(spacing: 5) {
                    ForEach(0..<3, id: \.self) { index in
                        Capsule()
                            .fill(Color.primary.opacity(0.55))
                            .frame(width: 2.5, height: index == 1 ? 11 : 8)
                            .offset(y: rising ? -14 : 0)
                            .opacity(moving ? (rising ? 0 : 0.8) : 0.5)
                            // Leaving the screen sets `rising` back with no animation, which ends the endless one.
                            .animation(moving && onScreen ? .easeOut(duration: 1.7).repeatForever(autoreverses: false).delay(Double(index) * 0.55) : nil,
                                       value: rising)
                    }
                }
                .offset(y: -10)
            }
            .padding(.top, 10)
            .onScrollVisibilityChange(threshold: 0.2) { visible in
                onScreen = visible
                rising = moving && visible
            }
            .accessibilityHidden(true)
    }
}

/// One invitation on the menu: icon, name, a line about it and its price. The whole tile is the button. While the
/// store is not open (loading, outside the App Store, no connection, purchases off) the price sits on a clear tag
/// instead of the coloured one.
private struct TipTile: View {
    let tip: Tip
    let price: String
    let open: Bool
    let enabled: Bool
    let buying: Bool
    let action: () -> Void

    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        let first = tip.colors.first ?? Neon.amber
        let last = tip.colors.last ?? first
        let dark = scheme == .dark
        Button(action: action) {
            VStack(alignment: .leading, spacing: 10) {
                NeonBadge(symbol: tip.symbol, colors: tip.colors, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text(tip.title)
                        .font(.headline)
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                        .minimumScaleFactor(0.8)
                    Text(tip.detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(3)
                }
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                priceTag
            }
            .padding(12)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background {
                shape.fill(LinearGradient(colors: [first.opacity(dark ? 0.24 : 0.16), last.opacity(dark ? 0.07 : 0.05)],
                                          startPoint: .topLeading, endPoint: .bottomTrailing))
            }
            .overlay {
                shape.strokeBorder(LinearGradient(colors: [first.opacity(0.55), .white.opacity(dark ? 0.12 : 0.5), last.opacity(0.3)],
                                                  startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 0.8)
            }
            .contentShape(shape)
            // While another invitation is on its way, the rest wait, a little faded. Plain shapes, no glass: cheap.
            .opacity(enabled || buying ? 1 : 0.55)
        }
        .buttonStyle(PressableStyle())
        .disabled(!enabled)
        .accessibilityLabel("\(tip.title), \(price)")
        .accessibilityHint(open ? "Invitar con una compra de Apple" : "Explica por qué aún no se puede invitar")
        .accessibilityIdentifier("tip.\(tip.rawValue)")
    }

    private var tint: Color { tip.colors.first ?? Neon.amber }

    private var priceTag: some View {
        ZStack {
            Text(price)
                .contentTransition(.numericText())
                .opacity(buying ? 0 : 1)
            if buying {
                ProgressView()
                    .controlSize(.small)
                    .tint(open && !tint.isBright ? Color.white : Neon.ink)
            }
        }
        .font(.subheadline.weight(.bold))
        .monospacedDigit()
        .lineLimit(1)
        .foregroundStyle(open ? (tint.isBright ? Neon.ink : Color.white) : Color.secondary)
        .padding(.vertical, 7)
        .frame(maxWidth: .infinity)
        .background {
            Capsule().fill(open ? AnyShapeStyle(LinearGradient(colors: tip.colors, startPoint: .leading, endPoint: .trailing))
                                : AnyShapeStyle(Color.primary.opacity(0.08)))
        }
        .overlay {
            Capsule().strokeBorder(.white.opacity(open ? 0.4 : 0.14), lineWidth: 0.8)
        }
    }
}
