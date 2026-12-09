import UniformTypeIdentifiers
import SwiftUI

struct SettingsView: View {
    @Environment(AppModel.self) private var model
    @State private var confirmReset = false

    var body: some View {
        @Bindable var model = model
        NavigationStack {
            ScrollView {
                GlassEffectContainer(spacing: 16) {
                    VStack(alignment: .leading, spacing: 16) {
                        VStack(alignment: .leading, spacing: 12) {
                            SectionHeader(title: "Apariencia", subtitle: "Claro, oscuro o como tengas el iPhone.")
                            AppearancePicker(selection: $model.appearance)
                        }
                        .card()

                        DeskSettingsCards()

                        IconSettingsCard()

                        VStack(alignment: .leading, spacing: 8) {
                            SectionHeader(title: "Preferencias")
                            GlassRow(title: "Vibración", systemImage: "iphone.radiowaves.left.and.right") {
                                Toggle("Vibración", isOn: $model.hapticsOn)
                                    .labelsHidden()
                                    .accessibilityIdentifier("hapticsToggle")
                            }
                        }
                        .card()

                        Button(role: .destructive) {
                            confirmReset = true
                        } label: {
                            Label("Restablecer ajustes", systemImage: "arrow.counterclockwise")
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 4)
                        }
                        .buttonStyle(.glass)

                        Text("Mesa · versión \(Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "1.0"). Todo se guarda solo en este iPhone.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 4)
                    }
                }
                .padding(.horizontal, Metrics.gutter)
                .padding(.bottom, 24)
            }
            .screenBackground()
            .navigationTitle("Ajustes")
            .sensoryFeedback(.selection, trigger: model.appearance) { _, _ in model.hapticsOn }
            .confirmationDialog("¿Restablecer los ajustes?", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Restablecer", role: .destructive) { model.reset() }
            }
        }
    }
}

/// Three tiles with a small preview of each mode; the accent ring slides to the chosen one.
struct AppearancePicker: View {
    @Binding var selection: Appearance
    @Namespace private var ring

    var body: some View {
        HStack(spacing: 10) {
            ForEach(Appearance.allCases) { option in
                let selected = selection == option
                Button {
                    withAnimation(.snappy(duration: 0.3)) { selection = option }
                } label: {
                    VStack(spacing: 8) {
                        preview(option)
                            .frame(height: 64)
                            .clipShape(.rect(cornerRadius: 14))
                            .overlay {
                                RoundedRectangle(cornerRadius: 14).strokeBorder(.primary.opacity(0.12), lineWidth: 1)
                            }
                            .overlay {
                                if selected {
                                    RoundedRectangle(cornerRadius: 16)
                                        .strokeBorder(Palette.accent, lineWidth: 2.5)
                                        .padding(-4)
                                        .matchedGeometryEffect(id: "ring", in: ring)
                                }
                            }
                        Label(option.title, systemImage: option.symbol)
                            .font(.caption.weight(.semibold))
                            .labelStyle(.titleAndIcon)
                            .foregroundStyle(selected ? AnyShapeStyle(Palette.accent.ink) : AnyShapeStyle(HierarchicalShapeStyle.secondary))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    .padding(.vertical, 4)
                    .contentShape(.rect)
                }
                .buttonStyle(PressableStyle())
                .accessibilityLabel(option.title)
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityIdentifier("appearance.\(option.rawValue)")
            }
        }
    }

    /// Mini screen: light, dark, or half and half for «Automático».
    @ViewBuilder
    private func preview(_ option: Appearance) -> some View {
        switch option {
        case .light: miniScreen(dark: false)
        case .dark: miniScreen(dark: true)
        case .system:
            HStack(spacing: 0) {
                miniScreen(dark: false)
                miniScreen(dark: true)
            }
        }
    }

    private func miniScreen(dark: Bool) -> some View {
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: dark ? [Palette.background, Palette.backgroundDeep] : [Palette.lightTop, Palette.lightBottom],
                           startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [Palette.accent.opacity(0.45), .clear], center: .topTrailing, startRadius: 0, endRadius: 60)
            VStack(alignment: .leading, spacing: 4) {
                Capsule().fill(dark ? Color.white.opacity(0.85) : Color.black.opacity(0.7)).frame(width: 24, height: 4)
                RoundedRectangle(cornerRadius: 4).fill(dark ? Color.white.opacity(0.16) : Color.white.opacity(0.8)).frame(height: 14)
                RoundedRectangle(cornerRadius: 4).fill(dark ? Color.white.opacity(0.1) : Color.white.opacity(0.6)).frame(height: 10)
            }
            .padding(8)
        }
    }
}

/// The desktop's own settings, also available from the iPhone.
struct DeskSettingsCards: View {
    var body: some View {
        let desk = Desk.shared
        @Bindable var d = desk
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Trackpad", subtitle: "Cómo se mueve el puntero en la pantalla.")
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Text("Velocidad")
                    Spacer()
                    Text(String(format: "%.1f×", d.settings.trackpadSpeed)).foregroundStyle(.secondary).monospacedDigit()
                }
                Slider(value: $d.settings.trackpadSpeed, in: 0.4...3)
                    .accessibilityIdentifier("settings.trackpadSpeed")
            }
            VStack(alignment: .leading, spacing: 4) {
                Text("Aceleración")
                Slider(value: $d.settings.trackpadAcceleration, in: 0...1.5)
            }
            GlassRow(title: "Tocar para hacer clic", systemImage: "hand.tap") {
                Toggle("Tocar para hacer clic", isOn: $d.settings.tapToClick).labelsHidden()
            }
            GlassRow(title: "Desplazamiento natural", systemImage: "arrow.up.arrow.down") {
                Toggle("Desplazamiento natural", isOn: $d.settings.naturalScroll).labelsHidden()
            }
            GlassRow(title: "Vibración al hacer clic", systemImage: "iphone.radiowaves.left.and.right") {
                Toggle("Vibración al hacer clic", isOn: $d.settings.clickHaptics).labelsHidden()
            }
        }
        .card()

        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Escritorio", subtitle: "Más opciones en la app Ajustes del propio escritorio.")
            Picker("Tema del escritorio", selection: $d.settings.theme) {
                ForEach(DeskSettings.Theme.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            .pickerStyle(.segmented)
            GlassRow(title: "Widgets", systemImage: "square.grid.2x2") {
                Toggle("Widgets", isOn: $d.settings.showWidgets).labelsHidden()
            }
            GlassRow(title: "Ocultar el Dock", systemImage: "dock.rectangle") {
                Toggle("Ocultar el Dock", isOn: $d.settings.dockAutoHide).labelsHidden()
            }
            GlassRow(title: "Modo concentración", systemImage: "moon.fill") {
                Toggle("Modo concentración", isOn: $d.settings.focusMode).labelsHidden()
            }
            Picker("Salvapantallas", selection: $d.settings.screenSaverMinutes) {
                Text("Nunca").tag(0)
                Text("2 min").tag(2)
                Text("5 min").tag(5)
                Text("10 min").tag(10)
                Text("30 min").tag(30)
            }
        }
        .card()
    }
}

/// Ajustes → Iconos: replace any app icon with a picture of your own, one by one or several at once
/// (each file goes to the app its name matches: «safari.png» → Navegador, «notas.png» → Notas…).
struct IconSettingsCard: View {
    @State private var importing = false
    /// The slot being changed; nil while importing several pictures at once.
    @State private var target: String?
    @State private var report: String?
    @State private var confirmReset = false

    private let columns = [GridItem(.adaptive(minimum: 72), spacing: 8)]

    var body: some View {
        let icons = CustomIcons.shared
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Iconos",
                          subtitle: "Elige todas tus imágenes de golpe y Mesa sabe cuál es de cada app por el nombre del archivo, aunque traiga más cosas («macOS Safari icon 1024», «WhatsApp@2x», «System Settings»…). También vale para las apps web. O toca una app para cambiar solo esa.")
            Button {
                target = nil
                importing = true
            } label: {
                Label("Elegir todas las imágenes de golpe", systemImage: "square.and.arrow.down.on.square")
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.glassProminent)
            .accessibilityIdentifier("settings.icons.import")

            if let report {
                Text(report)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .transition(.opacity)
            }

            LazyVGrid(columns: columns, spacing: 12) {
                ForEach(IconSlots.all) { slot in
                    Button {
                        target = slot.id
                        importing = true
                    } label: {
                        VStack(spacing: 4) {
                            SlotIcon(slot: slot.id)
                                .overlay(alignment: .topTrailing) {
                                    if icons.isCustom(slot.id) {
                                        Image(systemName: "checkmark.circle.fill")
                                            .font(.system(size: 15))
                                            .foregroundStyle(.white, .green)
                                            .offset(x: 4, y: -4)
                                    }
                                }
                            Text(slot.title)
                                .font(.caption2)
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                                .minimumScaleFactor(0.7)
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.plain)
                    .contextMenu {
                        Button("Elegir imagen", systemImage: "photo") {
                            target = slot.id
                            importing = true
                        }
                        if icons.isCustom(slot.id) {
                            Button("Volver al original", systemImage: "arrow.uturn.backward", role: .destructive) {
                                withAnimation(.smooth) { icons.remove(slot.id) }
                            }
                        }
                    }
                    .accessibilityIdentifier("settings.icons.\(slot.id)")
                }
            }

            if icons.customCount > 0 {
                Button(role: .destructive) {
                    confirmReset = true
                } label: {
                    Label("Volver a los iconos originales", systemImage: "arrow.counterclockwise")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
            }
            Text("Mantén pulsada una app para quitar su icono. Las imágenes se guardan solo en este iPhone.")
                .font(.footnote)
                .foregroundStyle(.secondary)
        }
        .card()
        .fileImporter(isPresented: $importing, allowedContentTypes: [.image], allowsMultipleSelection: target == nil) { result in
            guard case .success(let urls) = result, !urls.isEmpty else { return }
            withAnimation(.smooth) {
                if let target {
                    report = icons.set(target, from: urls[0]) ? nil : "No se ha podido leer esa imagen."
                } else {
                    let (placed, unmatched) = icons.importMatching(urls)
                    var text = placed.count == 1 ? "1 icono cambiado." : "\(placed.count) iconos cambiados."
                    if !unmatched.isEmpty {
                        let names = unmatched.prefix(6).joined(separator: ", ")
                        text += " Sin app: \(names)\(unmatched.count > 6 ? "…" : "")."
                    }
                    report = text
                }
            }
        }
        .confirmationDialog("¿Volver a los iconos originales?", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Quitar mis iconos", role: .destructive) {
                withAnimation(.smooth) {
                    icons.removeAll()
                    report = nil
                }
            }
        }
    }
}

/// The current icon of a slot (custom picture or the drawn one).
private struct SlotIcon: View {
    let slot: String

    var body: some View {
        if let app = AppID(rawValue: slot) {
            AppIconView(app: app, size: 54)
        } else if let web = WebApp.named(slot) {
            WebAppIcon(app: web, size: 54)
        } else if slot == "trash-full" {
            AppIconView(app: .trash, size: 54, variant: "trash-full")
        } else if let custom = CustomIcons.image(slot) {
            CustomIconImage(image: custom, size: 54)
        } else {
            Image(systemName: "square.grid.3x3.fill")
                .font(.system(size: 22, weight: .semibold))
                .foregroundStyle(.white)
                .frame(width: 46, height: 46)
                .background(RoundedRectangle(cornerRadius: 11, style: .continuous).fill(Color.gray.gradient))
                .frame(width: 54, height: 54)
        }
    }
}
