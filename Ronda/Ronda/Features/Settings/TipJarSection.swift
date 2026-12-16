import StoreKit
import SwiftUI

/// Ajustes → «Invítame a un café»: four optional tips paid through Apple (in-app purchases). The buyer never sees
/// the developer's details and the developer never sees the buyer's; nothing is unlocked.
struct TipJarSection: View {
    @Environment(TipJar.self) private var jar
    @Environment(\.purchase) private var purchase

    var body: some View {
        GlassSection(title: "Invítame a un café", footer: footer, tint: Neon.amber) {
            ForEach(Tip.allCases) { tip in
                row(tip)
            }
            if jar.given > 0 {
                thanks
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
            }
            if let notice = jar.notice {
                Label(notice, systemImage: "info.circle.fill")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .transition(.opacity)
            }
        }
        .animation(.snappy, value: jar.given)
        .animation(.smooth, value: jar.notice)
        .task { await jar.load() }
    }

    private var footer: String {
        switch jar.status {
        case .unavailable:
            "Las invitaciones funcionan en la versión de la App Store. Ronda es gratis y sin anuncios igualmente."
        case .loading, .ready:
            "Ronda es gratis y sin anuncios. Si os alegra la noche, puedes invitarme a algo: lo cobra Apple como cualquier compra, es una propina y no desbloquea nada."
        }
    }

    private func row(_ tip: Tip) -> some View {
        let price = jar.price(for: tip)
        let buying = jar.purchasing == tip
        let tint = tip.colors.first ?? Neon.amber
        return HStack(spacing: 10) {
            RowLabel(title: tip.title, symbol: tip.symbol, colors: tip.colors, detail: tip.detail)
            Spacer(minLength: 0)
            Button {
                Task { await jar.buy(tip, with: purchase) }
            } label: {
                ZStack {
                    Text(price)
                        .opacity(buying ? 0 : 1)
                    if buying {
                        ProgressView()
                            .controlSize(.small)
                            .tint(tint.isBright ? Neon.ink : .white)
                    }
                }
                .font(.subheadline.weight(.bold))
                .monospacedDigit()
                .lineLimit(1)
                .foregroundStyle(tint.isBright ? Neon.ink : Color.white)
                .frame(minWidth: 62)
            }
            .buttonStyle(.glassProminent)
            .tint(tint)
            .disabled(!jar.canBuy(tip))
            .accessibilityLabel("\(tip.title), \(price)")
            .accessibilityIdentifier("tip.\(tip.rawValue)")
        }
    }

    private var thanks: some View {
        HStack(spacing: 12) {
            Image(systemName: "heart.fill")
                .font(.system(size: 20, weight: .bold))
                .foregroundStyle(LinearGradient(colors: [Neon.rose, Neon.magenta], startPoint: .top, endPoint: .bottom))
                .symbolEffect(.bounce, value: jar.given)
                .frame(width: 30)
            VStack(alignment: .leading, spacing: 1) {
                Text("¡Gracias de corazón!")
                    .font(.headline)
                Text(jar.given == 1 ? "Ya me has invitado una vez." : "Ya me has invitado \(jar.given) veces.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .contentTransition(.numericText())
            }
            .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("tips.thanks")
    }
}
