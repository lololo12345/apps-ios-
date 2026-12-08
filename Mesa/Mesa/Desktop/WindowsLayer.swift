import SwiftUI

/// Every visible window of the current desktop, back to front. In Mission Control the same windows
/// shrink into a grid (no copies, so web pages and videos keep running).
struct WindowsLayer: View {
    var body: some View {
        let desk = Desk.shared
        let mission = desk.overlay == .missionControl
        let overview = Dictionary(uniqueKeysWithValues: desk.wm.overviewFrames(in: missionBox(desk)).map { ($0.0, $0.1) })
        ZStack(alignment: .topLeading) {
            ForEach(desk.wm.visible) { window in
                WindowView(window: window, focused: desk.wm.focused?.id == window.id && desk.overlay == nil)
                    .modifier(MissionTransform(window: window, target: mission ? overview[window.id] : nil))
                    .transition(.asymmetric(
                        insertion: .scale(scale: 0.86).combined(with: .opacity),
                        removal: .scale(scale: 0.3, anchor: .bottom).combined(with: .opacity)))
                    .zIndex(Double(window.z))
            }
        }
        .id(desk.wm.space)
        .transition(.push(from: desk.spaceSwitchDirection))
    }

    private func missionBox(_ desk: Desk) -> DRect {
        // Between the spaces bar and the Dock.
        DRect(x: 40, y: 150, width: desk.size.width - 80, height: desk.size.height - 150 - Double(desk.dockThickness) - 24)
    }
}

/// Moves and scales a window into its Mission Control slot.
private struct MissionTransform: ViewModifier {
    let window: DesktopWindow
    let target: DRect?

    func body(content: Content) -> some View {
        let f = window.frame
        if let t = target {
            let k = t.width / max(1, f.width)
            content
                // WindowView places itself with an offset, which the scale also shrinks: compensate.
                .scaleEffect(k, anchor: .topLeading)
                .offset(x: t.x - f.x * k, y: t.y - f.y * k)
                .allowsHitTesting(false)
        } else {
            content
        }
    }
}

struct WindowView: View {
    let window: DesktopWindow
    let focused: Bool

    static let titleHeight: CGFloat = 40
    static let radius: CGFloat = 16

    var body: some View {
        let desk = Desk.shared
        let f = frame
        let layer = DeskLayer.window(window.z)
        let content = CGRect(x: f.minX, y: f.minY + Self.titleHeight, width: f.width, height: f.height - Self.titleHeight)
        VStack(spacing: 0) {
            TitleBar(window: window, focused: focused)
                .frame(height: Self.titleHeight)
                .hitLayer(layer + 1, clip: f)
            AppContentView(window: window)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .hitLayer(layer, clip: content)
        }
        .environment(\.hitPrefix, window.id.uuidString + ".")
        .frame(width: f.width, height: f.height)
        .background(WindowBackground(app: window.app, focused: focused))
        .clipShape(RoundedRectangle(cornerRadius: window.fullScreen ? 0 : Self.radius, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: window.fullScreen ? 0 : Self.radius, style: .continuous)
                .strokeBorder(LinearGradient(colors: [.white.opacity(focused ? 0.38 : 0.16), .white.opacity(focused ? 0.1 : 0.05)], startPoint: .top, endPoint: .bottom), lineWidth: 1)
                .allowsHitTesting(false)
        )
        .shadow(color: .black.opacity(desk.settings.windowShadows ? (focused ? 0.5 : 0.28) : 0), radius: focused ? 28 : 14, y: focused ? 16 : 8)
        .overlay { if !window.fullScreen { ResizeHandles(window: window).hitLayer(layer + 1.5) } }
        .environment(\.hitPrefix, window.id.uuidString + ".")
        .offset(x: f.minX, y: f.minY)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("window.\(window.app.rawValue)")
    }

    private var frame: CGRect {
        if window.fullScreen {
            return CGRect(origin: .zero, size: Desk.shared.size)
        }
        return CGRect(x: window.frame.x, y: window.frame.y, width: window.frame.width, height: window.frame.height)
    }
}

/// Opaque-ish window body (glass only on bars, so many windows stay cheap to draw).
struct WindowBackground: View {
    let app: AppID
    let focused: Bool
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        ZStack {
            (scheme == .dark ? Color(hex32: 0x14161D) : Color(hex32: 0xF7F8FB))
                .opacity(focused ? 0.96 : 0.9)
            LinearGradient(colors: [app.tint.opacity(scheme == .dark ? 0.16 : 0.08), .clear], startPoint: .top, endPoint: .center)
        }
    }
}

// MARK: - Title bar

struct TitleBar: View {
    let window: DesktopWindow
    let focused: Bool

    var body: some View {
        let desk = Desk.shared
        HStack(spacing: 8) {
            TrafficLights(window: window, focused: focused)
            Spacer(minLength: 8)
            Image(systemName: window.app.symbol)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(window.app.tint)
            Text(window.title)
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(focused ? .primary : .secondary)
                .lineLimit(1)
            Spacer(minLength: 8)
            // Balance the traffic lights so the title stays centred.
            Color.clear.frame(width: 62, height: 1)
        }
        .padding(.horizontal, 14)
        .frame(maxHeight: .infinity)
        .background(.clear)
        .glassEffect(.regular.tint(window.app.tint.opacity(focused ? 0.18 : 0.06)), in: .rect)
        .contentShape(Rectangle())
        .hit("titlebar", doubleClick: { _ in
            withAnimation(.spring(duration: 0.4, bounce: 0.12)) { desk.wm.toggleZoom(window.id) }
        }, rightClick: { windowMenu(window) }, drag: { phase in
            switch phase {
            case .began:
                desk.focusWindow(window.id)
            case .changed(let p, let d):
                desk.wm.move(window.id, by: DPoint(x: d.width, y: d.height))
                let zone = SnapZone.zone(for: DPoint(x: p.x, y: p.y), screen: DSize(width: desk.size.width, height: desk.size.height))
                if zone != desk.snapPreview {
                    withAnimation(.spring(duration: 0.3, bounce: 0.15)) { desk.snapPreview = zone }
                }
            case .ended:
                if let zone = desk.snapPreview {
                    withAnimation(.spring(duration: 0.4, bounce: 0.15)) {
                        desk.wm.snap(window.id, to: zone)
                        desk.snapPreview = nil
                    }
                }
            }
        })
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("titlebar.\(window.app.rawValue)")
    }
}

/// Right-click menu of a window's title bar.
@MainActor
func windowMenu(_ window: DesktopWindow) -> [MenuEntry] {
    let desk = Desk.shared
    var list: [MenuEntry] = [
        MenuEntry(title: "Minimizar", symbol: "minus", shortcut: "⌘M") { desk.minimize(window.id) },
        MenuEntry(title: window.zoomed ? "Restaurar tamaño" : "Ampliar", symbol: "arrow.up.left.and.arrow.down.right") {
            withAnimation(.spring(duration: 0.4, bounce: 0.12)) { desk.wm.toggleZoom(window.id) }
        },
        MenuEntry(title: "Pantalla completa", symbol: "rectangle.inset.filled", shortcut: "⌃⌘F") {
            withAnimation(.spring(duration: 0.45)) { desk.wm.toggleFullScreen(window.id) }
        },
        MenuEntry(title: "Centrar", symbol: "dot.squareshape") { withAnimation(.spring(duration: 0.35)) { desk.wm.center(window.id) } },
        .divider,
    ]
    for zone in [SnapZone.left, .right, .topLeft, .topRight, .bottomLeft, .bottomRight, .leftThird, .centerThird, .rightThird] {
        list.append(MenuEntry(title: zone.title, symbol: zone.symbol) {
            withAnimation(.spring(duration: 0.4, bounce: 0.12)) { desk.wm.snap(window.id, to: zone) }
        })
    }
    list.append(.divider)
    for s in 0..<desk.wm.spaceCount where s != window.space {
        list.append(MenuEntry(title: "Mover al escritorio \(s + 1)", symbol: "rectangle.on.rectangle") {
            withAnimation(.spring(duration: 0.4)) { desk.wm.moveWindow(window.id, toSpace: s) }
        })
    }
    list.append(.divider)
    list.append(MenuEntry(title: "Cerrar", symbol: "xmark", shortcut: "⌘W", destructive: true) { desk.close(window.id) })
    return list
}

extension SnapZone {
    var symbol: String {
        switch self {
        case .left: "rectangle.lefthalf.filled"
        case .right: "rectangle.righthalf.filled"
        case .top: "rectangle.tophalf.filled"
        case .bottom: "rectangle.bottomhalf.filled"
        case .topLeft: "rectangle.inset.topleft.filled"
        case .topRight: "rectangle.inset.topright.filled"
        case .bottomLeft: "rectangle.inset.bottomleft.filled"
        case .bottomRight: "rectangle.inset.bottomright.filled"
        case .maximize: "rectangle.inset.filled"
        case .leftThird, .leftTwoThirds: "rectangle.leadingthird.inset.filled"
        case .centerThird: "rectangle.center.inset.filled"
        case .rightThird, .rightTwoThirds: "rectangle.trailingthird.inset.filled"
        }
    }
}

struct TrafficLights: View {
    let window: DesktopWindow
    let focused: Bool

    @Environment(\.hitPrefix) private var prefix

    var body: some View {
        let desk = Desk.shared
        let group = Hovering.isHovered("light.close", prefix: prefix) || Hovering.isHovered("light.min", prefix: prefix) || Hovering.isHovered("light.zoom", prefix: prefix)
        HStack(spacing: 8) {
            light("light.close", 0xFF5F57, "xmark", show: group) { desk.close(window.id) }
            light("light.min", 0xFEBC2E, "minus", show: group) { desk.minimize(window.id) }
            light("light.zoom", 0x28C840, window.zoomed ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right", show: group) {
                withAnimation(.spring(duration: 0.4, bounce: 0.12)) { desk.wm.toggleZoom(window.id) }
            }
        }
    }

    private func light(_ id: String, _ hex: UInt32, _ symbol: String, show: Bool, action: @escaping () -> Void) -> some View {
        Circle()
            .fill(focused || show ? Color(hex32: hex) : Color.primary.opacity(0.22))
            .overlay(Circle().strokeBorder(.black.opacity(0.18), lineWidth: 0.5))
            .overlay {
                if show {
                    Image(systemName: symbol).font(.system(size: 7, weight: .black)).foregroundStyle(.black.opacity(0.6))
                }
            }
            .frame(width: 13, height: 13)
            .padding(3)
            .contentShape(Circle())
            .hit(id, click: { _ in action() }, hover: true)
            .accessibilityElement()
            .accessibilityIdentifier("\(id).\(window.app.rawValue)")
            .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Resize handles

struct ResizeHandles: View {
    let window: DesktopWindow

    var body: some View {
        GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            let t: CGFloat = 8, c: CGFloat = 18
            ZStack(alignment: .topLeading) {
                handle("resize.l", .leftEdge).frame(width: t, height: h - 2 * c).offset(x: -t / 2, y: c)
                handle("resize.r", .rightEdge).frame(width: t, height: h - 2 * c).offset(x: w - t / 2, y: c)
                handle("resize.t", .topEdge).frame(width: w - 2 * c, height: t).offset(x: c, y: -t / 2)
                handle("resize.b", .bottomEdge).frame(width: w - 2 * c, height: t).offset(x: c, y: h - t / 2)
                handle("resize.tl", .topLeft).frame(width: c, height: c).offset(x: -t / 2, y: -t / 2)
                handle("resize.tr", .topRight).frame(width: c, height: c).offset(x: w - c + t / 2, y: -t / 2)
                handle("resize.bl", .bottomLeft).frame(width: c, height: c).offset(x: -t / 2, y: h - c + t / 2)
                handle("resize.br", .bottomRight).frame(width: c, height: c).offset(x: w - c + t / 2, y: h - c + t / 2)
            }
        }
        .allowsHitTesting(false)
    }

    private func handle(_ id: String, _ edge: ResizeEdge) -> some View {
        let desk = Desk.shared
        return Color.clear
            .contentShape(Rectangle())
            .hit(id, drag: { phase in
                if case .changed(_, let d) = phase {
                    desk.wm.resize(window.id, edge: edge, by: DPoint(x: d.width, y: d.height))
                }
            }, hover: true)
    }
}
