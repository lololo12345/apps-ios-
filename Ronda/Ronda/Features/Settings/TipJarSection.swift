import StoreKit
import SwiftUI

/// Ajustes → «Invítame a un café»: four optional tips paid through Apple (in-app purchases). The buyer never sees
/// the developer's details and the developer never sees the buyer's; nothing is unlocked.
/// Its own view, so a price loading or a purchase finishing redraws this section only, not the whole of Ajustes.
struct TipJarSection: View {
    @Environment(TipJar.self) private var jar
    @Environment(\.purchase) private var purchase
    /// Tips already given when Ajustes opened: only a new one gets confetti.
    @State private var givenBefore: Int?

    var body: some View {
        GlassSection(title: "Invítame a un café", footer: footer, tint: Neon.amber) {
            ForEach(Tip.allCases) { tip in
                // Always tappable: it buys, asks the App Store again, or explains why it can't.
                TipRow(tip: tip, price: jar.price(for: tip), open: jar.isOpen,
                       enabled: jar.purchasing == nil, buying: jar.purchasing == tip) {
                    Task { await jar.buy(tip) { try await purchase($0) } }
                }
            }
            if jar.status == .offline {
                retry
            }
            if jar.given > 0 {
                thanks
                    // Every new tip, a burst of confetti from the heart.
                    .overlay(alignment: .leading) {
                        if let givenBefore, jar.given > givenBefore {
                            ConfettiBurst(colors: [Neon.rose, Neon.magenta, Neon.amber], count: 30)
                                .frame(width: 30)
                                .id(jar.given)
                        }
                    }
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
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
            return "Las invitaciones se pagan con Apple y solo funcionan en Ronda descargada de la App Store. Ronda es gratis y sin anuncios igualmente."
        case .offline:
            return "No se ha podido conectar con la App Store. Ronda es gratis y sin anuncios igualmente."
        case .loading, .ready:
            if !jar.paymentsAllowed {
                return "Las compras están desactivadas en este iPhone (Ajustes → Tiempo de uso). Ronda es gratis y sin anuncios igualmente."
            }
            return "Ronda es gratis y sin anuncios. Si os alegra la noche, puedes invitarme a algo: lo cobra Apple como cualquier compra, es una propina y no desbloquea nada."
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
                .symbolEffect(.bounce, value: jar.given)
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

/// One tip: icon, name, a line about it and the price on a glass button. While the store is not open (loading,
/// outside the App Store, no connection, purchases off) the price sits on clear glass instead of the coloured one.
private struct TipRow: View {
    let tip: Tip
    let price: String
    let open: Bool
    let enabled: Bool
    let buying: Bool
    let action: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            RowLabel(title: tip.title, symbol: tip.symbol, colors: tip.colors, detail: tip.detail)
            Spacer(minLength: 0)
            Group {
                if open {
                    button.buttonStyle(.glassProminent)
                } else {
                    button.buttonStyle(.glass)
                }
            }
            .tint(tint)
            .disabled(!enabled)
        }
    }

    private var tint: Color { tip.colors.first ?? Neon.amber }

    private var button: some View {
        Button(action: action) {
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
            .fixedSize()
            .foregroundStyle(open ? (tint.isBright ? Neon.ink : Color.white) : Color.secondary)
            .frame(minWidth: 62)
        }
        .accessibilityLabel("\(tip.title), \(price)")
        .accessibilityHint(open ? "Invitar con una compra de Apple" : "Explica por qué aún no se puede invitar")
        .accessibilityIdentifier("tip.\(tip.rawValue)")
    }
}
