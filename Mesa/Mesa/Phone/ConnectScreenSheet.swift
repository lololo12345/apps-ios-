import SwiftUI

/// «Conectar pantalla»: walks through AirPlay screen mirroring (iOS only lets Control Center start it)
/// and watches for the monitor, closing itself once the desktop is on it.
struct ConnectScreenSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppModel.self) private var model

    var body: some View {
        let desk = Desk.shared
        let connected = desk.externalConnected
        NavigationStack {
            ScrollView {
                GlassEffectContainer(spacing: 14) {
                    VStack(alignment: .leading, spacing: 14) {
                        status(desk, connected: connected).appearAnimation(order: 0)
                        airplay.appearAnimation(order: 1)
                        cable.appearAnimation(order: 2)
                    }
                }
                .padding(.horizontal, Metrics.gutter)
                .padding(.bottom, 24)
            }
            .screenBackground(glow: connected ? Palette.secondary : Palette.accent)
            .navigationTitle("Conectar pantalla")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Listo") { dismiss() }
                        .accessibilityIdentifier("connect.close")
                }
            }
        }
        .sensoryFeedback(.success, trigger: connected) { _, new in new && model.hapticsOn }
        .task(id: connected) {
            // Leave the success message up for a moment, then get out of the way.
            guard connected else { return }
            try? await Task.sleep(for: .seconds(1.6))
            dismiss()
        }
    }

    private func status(_ desk: Desk, connected: Bool) -> some View {
        let tint = connected ? Color.green : Palette.accent
        return HStack(spacing: 14) {
            IconBadge(systemImage: connected ? "checkmark.circle.fill" : "airplayvideo", tint: tint, size: 52)
                .symbolEffect(.pulse, isActive: !connected)
                .contentTransition(.symbolEffect(.replace))
            VStack(alignment: .leading, spacing: 3) {
                Text(connected ? "Conectada" : "Buscando pantalla…")
                    .font(.caption.weight(.heavy))
                    .textCase(.uppercase)
                    .foregroundStyle(tint.ink)
                Text(connected ? "\(desk.externalName). El escritorio ya está en el monitor."
                               : "Sigue los pasos: en cuanto la tele o el monitor reciban la imagen, Mesa pone el escritorio.")
                    .font(.system(.headline, design: .rounded))
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            if !connected { ProgressView() }
        }
        .animation(.smooth, value: connected)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("connect.status")
        .heroCard(tint: tint)
    }

    private var airplay: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Por AirPlay", subtitle: "Apple TV o tele compatible con AirPlay, en la misma Wi‑Fi.")
            step(1, "Abre el Centro de control", "Desliza hacia abajo desde la esquina superior derecha de la pantalla.")
            step(2, "Toca «Duplicar pantalla»", "Es el botón de los dos rectángulos superpuestos.")
            step(3, "Elige tu tele o Apple TV", "Si pide un código, es el que aparece en la tele.")
            step(4, "Vuelve a Mesa", "Con Mesa abierta, el monitor deja de copiar el iPhone y muestra el escritorio.")
        }
        .card()
    }

    private var cable: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Por cable", subtitle: "Funciona solo, sin pasos.")
            HStack(alignment: .top, spacing: 12) {
                IconBadge(systemImage: "cable.connector", tint: Palette.secondary, size: 36)
                Text("USB‑C a HDMI o USB‑C a USB‑C en los iPhone con USB‑C; adaptador AV digital con Lightning. Conecta y abre Mesa.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .card()
    }

    private func step(_ n: Int, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Text("\(n)")
                .font(.system(.subheadline, design: .rounded, weight: .heavy))
                .foregroundStyle(Palette.accent.ink)
                .frame(width: 30, height: 30)
                .glassEffect(.regular.tint(Palette.accent.opacity(0.25)), in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.bold))
                Text(detail).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
