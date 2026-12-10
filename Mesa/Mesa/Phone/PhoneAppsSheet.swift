import SwiftUI

/// All the apps of the iPhone. Tapping one opens the real app; while Mesa is in the background iOS duplicates
/// the screen, so the app shows on the monitor. Back in Mesa, the desktop returns.
struct PhoneAppsSheet: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(AppModel.self) private var model
    @State private var query = ""
    @State private var taps = 0

    var body: some View {
        let desk = Desk.shared
        let apps = PhoneApp.matching(query, in: desk.phoneApps)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if query.isEmpty { explainer(desk) }
                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 72), spacing: 8)], spacing: 16) {
                        ForEach(apps) { app in
                            Button {
                                taps += 1
                                desk.openPhoneApp(app.id)
                            } label: {
                                VStack(spacing: 6) {
                                    PhoneAppIcon(app: app, size: 56)
                                    Text(app.name).font(.caption2.weight(.medium)).lineLimit(1).minimumScaleFactor(0.75)
                                }
                            }
                            .buttonStyle(PressableStyle())
                            .accessibilityIdentifier("phone.app.\(app.id)")
                        }
                    }
                    .card()
                    if apps.isEmpty {
                        EmptyState(systemImage: "magnifyingglass", title: "Sin resultados", message: "Ninguna app se llama así.")
                    }
                }
                .padding(.horizontal, Metrics.gutter)
                .padding(.bottom, 24)
            }
            .screenBackground(glow: Palette.secondary)
            .navigationTitle("Apps del iPhone")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $query, prompt: "Buscar app")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cerrar") { dismiss() }.accessibilityIdentifier("phone.close")
                }
            }
            .sensoryFeedback(.impact(weight: .light), trigger: taps) { _, _ in model.hapticsOn }
        }
        .onAppear { desk.loadPhoneApps() }
    }

    private func explainer(_ desk: Desk) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                IconBadge(systemImage: "rectangle.on.rectangle", tint: Palette.secondary, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(desk.phoneApps.count) apps").font(.system(.title3, design: .rounded, weight: .bold))
                        .contentTransition(.numericText())
                    Text(desk.phoneAppsAreReal ? "Todas las de tu iPhone" : "Las más conocidas (iOS no ha dado la lista completa)")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            tip("1", "Toca una app", "Se abre la app de verdad, con todo lo tuyo, y el monitor la muestra en grande.")
            tip("2", "Ratón y teclado en cualquier app", "Conecta un ratón Bluetooth y activa Ajustes → Accesibilidad → Tocar → AssistiveTouch: tendrás puntero en todas las apps. El teclado Bluetooth funciona solo.")
            tip("3", "Volver al escritorio", "Vuelve a Mesa (desliza la barra de abajo) y el escritorio aparece otra vez en el monitor, tal como lo dejaste.")
            Button {
                let url = URL(string: "App-prefs:ACCESSIBILITY") ?? URL(string: UIApplication.openSettingsURLString)!
                UIApplication.shared.open(url) { ok in
                    if !ok, let fallback = URL(string: UIApplication.openSettingsURLString) {
                        Task { @MainActor in UIApplication.shared.open(fallback) }
                    }
                }
            } label: {
                Label("Abrir Accesibilidad", systemImage: "cursorarrow.rays").frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
            .accessibilityIdentifier("phone.pointer")
        }
        .heroCard()
    }

    private func tip(_ n: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 10) {
            Text(n).font(.caption.weight(.bold)).foregroundStyle(Palette.secondary.ink)
                .frame(width: 22, height: 22)
                .glassEffect(.regular.tint(Palette.secondary.opacity(0.25)), in: .circle)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.bold))
                Text(detail).font(.footnote).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}
