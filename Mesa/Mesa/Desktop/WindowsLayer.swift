import SwiftUI
import QuartzCore

/// Every visible window of the current desktop, back to front. In Mission Control the same windows
/// shrink into a grid (no copies, so web pages and videos keep running).
struct WindowsLayer: View {
    var body: some View {
        let desk = Desk.shared
        let mission = desk.overlay == .missionControl
        // Only worked out while Mission Control is open (not on every frame of a window drag).
        let overview = mission ? Dictionary(uniqueKeysWithValues: desk.wm.overviewFrames(in: missionBox(desk)).map { ($0.0, $0.1) }) : [:]
        ZStack(alignment: .topLeading) {
            ForEach(desk.wm.visible) { window in
                WindowView(window: window, focused: desk.wm.focused?.id == window.id && desk.overlay == nil, morph: desk.morphs[window.id])
                    .equatable()
                    .modifier(MissionTransform(window: window, target: mission ? overview[window.id] : nil))
                    .transition(.asymmetric(
                        insertion: .scale(scale: 0.88).combined(with: .opacity).combined(with: .offset(y: 24)),
                        removal: desk.settings.minimizeEffect == .genie
                            ? .scale(scale: 0.2, anchor: .bottom).combined(with: .opacity).combined(with: .offset(y: 60))
                            : .scale(scale: 0.6).combined(with: .opacity)))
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

/// Zoom, snap and full screen: the window is laid out once at its new size and only its *transform* animates
/// from the old frame (GPU work only). Animating the frame itself would lay the app out again on every frame.
private struct MorphTransform: ViewModifier {
    let from: CGRect?
    let to: CGRect

    func body(content: Content) -> some View {
        let o = from ?? to
        content
            .scaleEffect(x: o.width / max(1, to.width), y: o.height / max(1, to.height), anchor: .topLeading)
            .offset(x: o.minX - to.minX, y: o.minY - to.minY)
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

struct WindowView: View, Equatable {
    let window: DesktopWindow
    let focused: Bool
    /// Where the window was drawn before a zoom/snap/full-screen change (see `Desk.reframe`).
    var morph: CGRect? = nil

    /// Dragging one window leaves the others untouched: SwiftUI skips them when nothing of theirs changed.
    nonisolated static func == (a: WindowView, b: WindowView) -> Bool {
        a.window == b.window && a.focused == b.focused && a.morph == b.morph
    }

    /// Height of the unified title/toolbar row (macOS 26 windows).
    static let titleHeight: CGFloat = 46
    static let radius: CGFloat = 22

    @Environment(\.deskLook) private var look

    /// Apps whose sidebar is a `DeskSidebar`, which can be real glass over the desktop.
    private var glassSidebar: Bool {
        // Only the front window samples the desktop live; the others get the painted sidebar (looks the same
        // at a glance, costs nothing while windows move).
        look.windowGlass && focused && !window.fullScreen && [.notes, .files, .settings, .contacts].contains(window.app)
    }

    var body: some View {
        let desk = Desk.shared
        let f = frame
        let layer = DeskLayer.window(window.z)
        let sidebar = window.app.sidebarWidth != nil && !window.fullScreen
        let top = sidebar ? 0 : Self.titleHeight
        let radius = window.fullScreen ? 0 : CGFloat(desk.settings.windowCornerRadius)
        // Clips are in the window's own coordinates (they stay the same while the window moves).
        let content = CGRect(x: 0, y: top, width: f.width, height: f.height - top)
        let space = "win." + window.id.uuidString
        let _ = desk.hits.setOrigin(space, CGPoint(x: f.minX, y: f.minY))
        ZStack(alignment: .top) {
            // Apps with a sidebar run it from the very top (the traffic lights sit on it);
            // the rest start below the title row.
            AppContentView(window: window)
                .equatable()
                .environment(\.toolbarInset, sidebar ? Self.titleHeight : 0)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.top, top)
                .hitLayer(layer, clip: content)
            TitleBar(window: window, focused: focused)
                .equatable()
                .frame(height: Self.titleHeight)
                .hitLayer(layer + 1, clip: CGRect(x: 0, y: 0, width: f.width, height: Self.titleHeight))
        }
        .environment(\.hitPrefix, window.id.uuidString + ".")
        .transformEnvironment(\.deskLook) { [glass = glassSidebar] look in
            look.flat = true
            look.windowGlass = glass
        }
        .frame(width: f.width, height: f.height)
        .background(WindowBackground(focused: focused, sidebar: glassSidebar ? window.app.sidebarWidth : nil))
        .clipShape(RoundedRectangle(cornerRadius: radius, style: .continuous))
        .overlay { WindowEdge(radius: radius, focused: focused).allowsHitTesting(false) }
        // The shadow is a bitmap blurred once (ShadowImages) and stretched to the window: moving or resizing
        // a window never blurs anything, and its content (web pages, videos, maps) is never re-rendered for it.
        .background {
            if desk.settings.windowShadows && !window.fullScreen {
                // With a glass sidebar the shadow has the window's own shape cut out of it (baked into the
                // bitmap), so the glass shows the desktop, not the shadow, and nothing is masked per frame.
                ZStack {
                    SoftShadow(corner: radius, radius: focused ? 34 : 16, y: focused ? 20 : 8, opacity: focused ? 0.55 : 0.28, hollow: glassSidebar)
                    SoftShadow(corner: radius, radius: 3, y: 1, opacity: focused ? 0.25 : 0.12, hollow: glassSidebar)
                }
            }
        }
        .overlay { if !window.fullScreen { ResizeHandles(window: window).hitLayer(layer + 1.5) } }
        .modifier(MorphTransform(from: morph, to: f))
        .coordinateSpace(.named(space))
        .environment(\.hitSpace, space)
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

/// The edge of a macOS 26 window: a dark hairline outside and, inside, a light rim that catches the light
/// at the top and fades towards the bottom (the glass look of the window frame).
struct WindowEdge: View {
    let radius: CGFloat
    let focused: Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.deskLook) private var look

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let dark = scheme == .dark
        ZStack {
            shape.strokeBorder(Color.black.opacity(look.contrast ? 0.9 : (dark ? 0.6 : 0.22)), lineWidth: look.contrast ? 1.2 : 0.5)
            RoundedRectangle(cornerRadius: max(0, radius - 0.5), style: .continuous)
                .strokeBorder(LinearGradient(colors: [.white.opacity(dark ? (focused ? 0.30 : 0.14) : 0.9),
                                                      .white.opacity(dark ? 0.06 : 0.35),
                                                      .white.opacity(dark ? (focused ? 0.12 : 0.05) : 0.5)],
                                             startPoint: .top, endPoint: .bottom), lineWidth: 0.8)
                .padding(0.5)
        }
    }
}

/// Neutral window body, like macOS: dark grey or light grey, no colour tint.
struct WindowBackground: View {
    let focused: Bool
    /// Width of a glass sidebar: its place is left open so the glass shows what is behind the window.
    var sidebar: CGFloat? = nil
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let color = scheme == .dark ? Color(hex32: focused ? 0x242426 : 0x1E1E20) : Color(hex32: focused ? 0xF6F6F7 : 0xEFEFF1)
        if let sidebar {
            GeometryReader { geo in
                Path { p in
                    p.addRect(CGRect(origin: .zero, size: geo.size))
                    p.addRoundedRect(in: CGRect(x: 8, y: 8, width: sidebar, height: max(0, geo.size.height - 16)),
                                     cornerSize: CGSize(width: 16, height: 16), style: .continuous)
                }
                .fill(color, style: FillStyle(eoFill: true))
            }
        } else {
            color
        }
    }
}

// MARK: - Title bar

struct TitleBar: View, Equatable {
    let window: DesktopWindow
    let focused: Bool

    /// The title row only shows the app, the title and the focus state: moving the window (which changes
    /// its frame) no longer rebuilds it on every frame of the drag.
    nonisolated static func == (a: Self, b: Self) -> Bool {
        a.window.id == b.window.id && a.window.app == b.window.app && a.window.title == b.window.title
            && a.window.zoomed == b.window.zoomed && a.window.fullScreen == b.window.fullScreen && a.focused == b.focused
    }

    var body: some View {
        let desk = Desk.shared
        let sidebar = window.app.sidebarWidth.map { $0 + 8 }
        ZStack(alignment: .leading) {
            if let sidebar {
                // macOS 26: with a sidebar the title sits on the left of the content area, large and bold.
                Text(window.title)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(focused ? .primary : .secondary)
                    .lineLimit(1)
                    .padding(.leading, sidebar + 18)
                    .padding(.trailing, 20)
            } else {
                Text(window.title)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(focused ? .primary : .secondary)
                    .lineLimit(1)
                    .padding(.horizontal, 90)
                    .frame(maxWidth: .infinity)
            }
            TrafficLights(window: window, focused: focused)
                .padding(.leading, 17)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .hit("titlebar", doubleClick: { _ in
            switch desk.settings.titleDoubleClick {
            case .zoom: desk.reframe { desk.wm.toggleZoom(window.id) }
            case .minimize: desk.minimize(window.id)
            case .fill: desk.reframe { desk.wm.snap(window.id, to: .maximize) }
            case .nothing: break
            }
        }, rightClick: { windowMenu(window) }, drag: { phase in
            switch phase {
            case .began:
                desk.focusWindow(window.id)
            case .changed(let p, let d):
                desk.wm.move(window.id, by: DPoint(x: d.width, y: d.height), grab: DPoint(x: p.x, y: p.y))
                let zone = desk.settings.snapToEdges
                    ? SnapZone.zone(for: DPoint(x: p.x, y: p.y), screen: DSize(width: desk.size.width, height: desk.size.height)) : nil
                if zone != desk.snapPreview {
                    withAnimation(.spring(duration: 0.3, bounce: 0.15)) { desk.snapPreview = zone }
                }
            case .ended:
                if let zone = desk.snapPreview {
                    withAnimation(.spring(duration: 0.3)) { desk.snapPreview = nil }
                    desk.reframe { desk.wm.snap(window.id, to: zone) }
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
            desk.reframe { desk.wm.toggleZoom(window.id) }
        },
        MenuEntry(title: "Pantalla completa", symbol: "rectangle.inset.filled", shortcut: "⌃⌘F") {
            desk.reframe { desk.wm.toggleFullScreen(window.id) }
        },
        MenuEntry(title: "Centrar", symbol: "dot.squareshape") { withAnimation(.spring(duration: 0.35)) { desk.wm.center(window.id) } },
        .divider,
    ]
    for zone in [SnapZone.left, .right, .topLeft, .topRight, .bottomLeft, .bottomRight, .leftThird, .centerThird, .rightThird] {
        list.append(MenuEntry(title: zone.title, symbol: zone.symbol) {
            desk.reframe { desk.wm.snap(window.id, to: zone) }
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
        HStack(spacing: 4) {
            light("light.close", 0xFF5F57, "xmark", show: group) { desk.close(window.id) }
            light("light.min", 0xFEBC2E, "minus", show: group) { desk.minimize(window.id) }
            light("light.zoom", 0x28C840, window.zoomed ? "arrow.down.right.and.arrow.up.left" : "arrow.up.left.and.arrow.down.right", show: group) {
                desk.reframe { desk.wm.toggleZoom(window.id) }
            }
        }
    }

    private func light(_ id: String, _ hex: UInt32, _ symbol: String, show: Bool, action: @escaping () -> Void) -> some View {
        let lit = focused || show
        let pressed = Hovering.isHovered(id, prefix: prefix) && Desk.shared.pointer.pressed
        // macOS (since Big Sur): flat discs with a hairline darker rim; grey when the window is in the background.
        return Circle()
            .fill(lit ? Color(hex32: hex) : Color.primary.opacity(0.18))
            .overlay(Circle().strokeBorder(lit ? Color.black.opacity(0.12) : Color.primary.opacity(0.06), lineWidth: 0.5))
            .brightness(pressed ? -0.15 : 0)
            .overlay {
                if show {
                    Image(systemName: symbol).font(.system(size: 6.5, weight: .heavy)).foregroundStyle(.black.opacity(0.55))
                }
            }
            .frame(width: 12, height: 12)
            .animation(.snappy(duration: 0.15), value: show)
            .padding(.horizontal, 2)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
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
                switch phase {
                case .changed(_, let d):
                    // The app inside is laid out again on every size change: at most 60 times a second, with the
                    // movement in between added up (so the edge still ends exactly under the pointer).
                    ResizeThrottle.pending.width += d.width
                    ResizeThrottle.pending.height += d.height
                    let now = CACurrentMediaTime()
                    if now - ResizeThrottle.last >= 1.0 / 60 {
                        ResizeThrottle.flush(window.id, edge)
                        ResizeThrottle.last = now
                    }
                case .ended:
                    ResizeThrottle.flush(window.id, edge)
                case .began:
                    ResizeThrottle.pending = .zero
                }
            }, hover: true)
    }
}

@MainActor
private enum ResizeThrottle {
    static var pending = CGSize.zero
    static var last: CFTimeInterval = 0

    static func flush(_ id: UUID, _ edge: ResizeEdge) {
        guard pending != .zero else { return }
        Desk.shared.wm.resize(id, edge: edge, by: DPoint(x: pending.width, y: pending.height))
        pending = .zero
    }
}
