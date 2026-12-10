import SwiftUI

/// «Añadir app»: any site or web service becomes an app of the desktop (its own icon, its own window), with an
/// optional link to the iPhone app. iOS lets no app run another app inside it, so the web version is what
/// can live in a window; the real app opens on the iPhone (and the monitor mirrors it).
struct AddWebAppSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var address = ""
    @State private var scheme = ""
    @State private var error: String?
    @FocusState private var field: Field?

    private enum Field { case name, address, scheme }

    private var preview: WebApp? { WebApp.custom(name: name, address: address, scheme: scheme) }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 14) {
                        if let preview {
                            WebAppIcon(app: preview, size: 56).transition(.scale.combined(with: .opacity))
                        } else {
                            IconBadge(systemImage: "globe", tint: Palette.accent, size: 56)
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text(preview?.name ?? "Tu app")
                                .font(.system(.title3, design: .rounded, weight: .bold))
                            Text(preview?.host ?? "Escribe su dirección web")
                                .font(.footnote).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                    }
                    .animation(.smooth, value: preview?.id)
                    .heroCard()

                    VStack(alignment: .leading, spacing: 12) {
                        field("Nombre", "Mi banco", text: $name, id: "add.name", focus: .name, next: .address)
                        field("Dirección web", "mibanco.es", text: $address, id: "add.address", focus: .address, next: .scheme)
                            .keyboardType(.URL)
                        field("Enlace a la app del iPhone (opcional)", "mibanco://", text: $scheme, id: "add.scheme", focus: .scheme, next: nil)
                            .keyboardType(.URL)
                        if let error {
                            Label(error, systemImage: "exclamationmark.triangle.fill")
                                .font(.footnote.weight(.semibold))
                                .foregroundStyle(.orange)
                        }
                    }
                    .card()

                    VStack(alignment: .leading, spacing: 8) {
                        SectionHeader(title: "Por qué en una ventana web")
                        Text("iOS no deja que una app muestre otra app dentro de ella (en Android sí se puede). Por eso Mesa abre la versión web en una ventana del escritorio, con tu sesión guardada. Desde el menú de cada app (mantén pulsado o clic derecho) puedes abrir la app de verdad en el iPhone, y el monitor la mostrará duplicando la pantalla.")
                            .font(.footnote).foregroundStyle(.secondary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .card()
                }
                .padding(.horizontal, Metrics.gutter)
                .padding(.bottom, 24)
            }
            .scrollDismissesKeyboard(.interactively)
            .screenBackground(glow: Palette.accent)
            .navigationTitle("Añadir app")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancelar") { dismiss() }.accessibilityIdentifier("add.cancel")
                }
                // In the bar, not under the fields: the keyboard never covers it.
                ToolbarItem(placement: .confirmationAction) {
                    Button("Añadir", action: add)
                        .disabled(address.trimmingCharacters(in: .whitespaces).isEmpty)
                        .accessibilityIdentifier("add.confirm")
                }
            }
            .onAppear { if !LaunchOptions.isUITesting { field = .name } }
        }
    }

    private func field(_ title: String, _ placeholder: String, text: Binding<String>, id: String, focus: Field, next: Field?) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            TextField(placeholder, text: text)
                .textInputAutocapitalization(focus == .name ? .words : .never)
                .autocorrectionDisabled()
                .focused($field, equals: focus)
                .submitLabel(next == nil ? .done : .next)
                .onSubmit { if let next { field = next } else { add() } }
                .padding(.horizontal, 12)
                .frame(height: 44)
                .background(RoundedRectangle(cornerRadius: 12, style: .continuous).fill(Color.primary.opacity(0.06)))
                .accessibilityIdentifier(id)
        }
    }

    private func add() {
        guard Desk.shared.addCustomWebApp(name: name, address: address, scheme: scheme) != nil else {
            withAnimation(.smooth) { error = "Esa dirección no vale. Prueba algo como «mibanco.es»." }
            return
        }
        dismiss()
    }
}
