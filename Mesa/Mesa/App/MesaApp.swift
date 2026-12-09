import SwiftUI
import UIKit
import UniformTypeIdentifiers

@main
struct MesaApp: App {
    @UIApplicationDelegateAdaptor(MesaAppDelegate.self) private var delegate
    @State private var model = AppModel()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                // Automático / Claro / Oscuro, chosen in Ajustes → Apariencia (nil follows the iPhone).
                .preferredColorScheme(model.appearance.colorScheme)
                .tint(Palette.accent)
                .onChange(of: phase) { _, new in
                    if new != .active { Desk.shared.save() }
                }
        }
    }
}

// MARK: - External display

/// Gives the monitor its own scene (the desktop) instead of mirroring the iPhone.
final class MesaAppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, configurationForConnecting connectingSceneSession: UISceneSession,
                     options: UIScene.ConnectionOptions) -> UISceneConfiguration {
        if connectingSceneSession.role == .windowExternalDisplayNonInteractive {
            let config = UISceneConfiguration(name: "Mesa Desk", sessionRole: connectingSceneSession.role)
            config.delegateClass = ExternalSceneDelegate.self
            return config
        }
        return UISceneConfiguration(name: nil, sessionRole: connectingSceneSession.role)
    }
}

/// The desktop drawn on the external screen. The iPhone stays the controller.
final class ExternalSceneDelegate: UIResponder, UIWindowSceneDelegate {
    var window: UIWindow?

    func scene(_ scene: UIScene, willConnectTo session: UISceneSession, options connectionOptions: UIScene.ConnectionOptions) {
        guard let windowScene = scene as? UIWindowScene else { return }
        MainActor.assumeIsolated {
            let window = UIWindow(windowScene: windowScene)
            let size = windowScene.screen.bounds.size
            let host = UIHostingController(rootView: ExternalRoot(initial: size))
            host.view.backgroundColor = .black
            window.rootViewController = host
            window.isHidden = false
            self.window = window

            let desk = Desk.shared
            withAnimation(.smooth) {
                desk.externalConnected = true
                desk.externalName = Self.name(for: windowScene.screen)
                desk.previewOpen = false
            }
            desk.captureDesktop = { [weak window] in
                guard let window else { return nil }
                let renderer = UIGraphicsImageRenderer(bounds: window.bounds)
                return renderer.image { _ in window.drawHierarchy(in: window.bounds, afterScreenUpdates: false) }
            }
            desk.notify(.settings, "Pantalla conectada", "Usa el iPhone como trackpad y teclado.")
        }
    }

    func sceneDidDisconnect(_ scene: UIScene) {
        MainActor.assumeIsolated {
            let desk = Desk.shared
            withAnimation(.smooth) { desk.externalConnected = false }
            desk.captureDesktop = nil
            desk.save()
            window = nil
        }
    }

    private static func name(for screen: UIScreen) -> String {
        let s = screen.nativeBounds.size
        let w = Int(max(s.width, s.height)), h = Int(min(s.width, s.height))
        return "Pantalla \(w)×\(h)"
    }
}

/// Fills the external screen and follows resolution changes.
private struct ExternalRoot: View {
    let initial: CGSize

    var body: some View {
        GeometryReader { geo in
            let size = geo.size.width > 10 ? geo.size : initial
            DesktopView(canvas: size)
        }
        .ignoresSafeArea()
        .persistentSystemOverlays(.hidden)
    }
}

// MARK: - iPhone

enum AppTab: Hashable {
    case home, trackpad, keyboard, remote, settings
}

struct RootView: View {
    @Environment(AppModel.self) private var model
    @State private var tab: AppTab = LaunchOptions.initialTab

    var body: some View {
        let desk = Desk.shared
        // Native iOS 26 tab bar: Liquid Glass, drag across it to switch tabs, and it shrinks into a capsule
        // while scrolling (kept full-size under UI tests so every tab stays tappable).
        TabView(selection: $tab) {
            Tab("Inicio", systemImage: "display", value: AppTab.home) { HomeView(tab: $tab) }
            Tab("Trackpad", systemImage: "rectangle.and.hand.point.up.left.fill", value: AppTab.trackpad) { TrackpadTab() }
            Tab("Teclado", systemImage: "keyboard.fill", value: AppTab.keyboard) { KeyboardTab() }
            Tab("Mando", systemImage: "av.remote.fill", value: AppTab.remote) { RemoteTab() }
            Tab("Ajustes", systemImage: "gearshape.fill", value: AppTab.settings) { SettingsView() }
        }
        .tabBarMinimizeBehavior(LaunchOptions.isUITesting ? .never : .onScrollDown)
        // A keyboard connected to the iPhone types on the desktop from any tab (the Teclado tab has its own).
        .background {
            KeyCapture(active: Accessories.shared.keyboard != nil && desk.settings.useAccessories && !desk.previewOpen
                       && (tab == .home || tab == .trackpad || tab == .remote))
                .frame(width: 1, height: 1)
                .opacity(0.01)
                .accessibilityHidden(true)
        }
        .onAppear { Accessories.shared.start() }
        .sensoryFeedback(.selection, trigger: tab) { _, _ in model.hapticsOn }
        .fullScreenCover(isPresented: Binding(get: { desk.previewOpen }, set: { desk.previewOpen = $0 })) {
            PreviewScreen()
        }
        .fileImporter(isPresented: Binding(get: { desk.services.pickerRequested }, set: { desk.services.pickerRequested = $0 }),
                      allowedContentTypes: desk.services.pickerPurpose == .files ? [.item] : [.image],
                      allowsMultipleSelection: { if case .icon = desk.services.pickerPurpose { false } else { true } }()) { result in
            let purpose = desk.services.pickerPurpose
            desk.services.pickerPurpose = .files
            guard case .success(let urls) = result, !urls.isEmpty else { return }
            switch purpose {
            case .files:
                _ = desk.services.importFiles(urls)
            case .icon(let slot):
                let ok = CustomIcons.shared.set(slot, from: urls[0])
                desk.notify(.settings, "Iconos", ok ? "Icono de \(IconSlots.title(slot)) cambiado." : "No se ha podido leer esa imagen.")
            case .icons:
                let (placed, unmatched) = CustomIcons.shared.importMatching(urls)
                var text = placed.count == 1 ? "1 icono cambiado." : "\(placed.count) iconos cambiados."
                if !unmatched.isEmpty { text += " \(unmatched.count) sin app." }
                desk.notify(.settings, "Iconos", text)
            }
        }
        .onAppear {
            Desk.shared.boot()
            if LaunchOptions.arguments.contains("-preview") { desk.previewOpen = true }
        }
        .onOpenURL { url in
            guard url.scheme == "mesa" else { return }
            switch url.host() {
            case "settings": tab = .settings
            case "trackpad": tab = .trackpad
            case "keyboard": tab = .keyboard
            case "preview": desk.previewOpen = true
            default: tab = .home
            }
        }
    }
}
