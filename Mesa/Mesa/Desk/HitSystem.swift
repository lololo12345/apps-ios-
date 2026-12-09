import SwiftUI

/// The coordinate space of the desktop canvas: every frame the pointer can hit is measured in it.
let deskSpace = "desk"

/// Layers: windows use their z; chrome sits half a step above its window's content; overlays far above.
enum DeskLayer {
    static let desktop: Double = 0
    static let icons: Double = 0.2
    static let widgets: Double = 0.3
    static let windowBase: Double = 10
    static let dock: Double = 1_000_000
    static let menuBar: Double = 1_000_001
    static let panel: Double = 2_000_000          // control centre, notification centre
    static let overlay: Double = 3_000_000        // launcher, mission control, shortcuts
    static let menu: Double = 4_000_000           // drop-down and context menus
    static let lock: Double = 5_000_000

    static func window(_ z: Int) -> Double { windowBase + Double(z) * 2 }
}

enum DragPhase {
    case began(CGPoint)
    case changed(CGPoint, CGSize)
    case ended(CGPoint)
}

/// What an element does when the pointer clicks, drags, scrolls or right-clicks it.
struct HitHandlers {
    var click: ((CGPoint) -> Void)?             // point relative to the element
    var doubleClick: ((CGPoint) -> Void)?
    var rightClick: (() -> [MenuEntry])?
    var drag: ((DragPhase) -> Void)?
    var scroll: ((CGSize) -> Void)?
    var hoverable = false
}

struct MenuEntry: Identifiable {
    let id = UUID()
    var title: String
    var symbol: String?
    var shortcut: String?
    var destructive = false
    var enabled = true
    var divider = false
    var action: () -> Void = {}

    static var divider: MenuEntry { MenuEntry(title: "", divider: true) }
}

/// Every clickable thing on the desktop, kept outside SwiftUI's observation so updating frames never
/// re-renders anything.
///
/// Elements inside a window are measured in the window's own coordinates and the window's position is
/// kept apart (`setOrigin`): dragging a window moves one point instead of re-measuring every button,
/// row and cell inside it on every frame.
@MainActor
final class HitRegistry {
    struct Entry {
        var frame: CGRect
        var clip: CGRect?
        var layer: Double
        var handlers: HitHandlers
        /// Window the frame is relative to (nil = desktop coordinates).
        var container: String?
        /// The view that registered it last: only that one may remove it.
        var owner = UUID()

        var effectiveFrame: CGRect { clip.map { frame.intersection($0) } ?? frame }
    }

    private(set) var entries: [String: Entry] = [:]
    private var origins: [String: CGPoint] = [:]

    func update(_ id: String, owner: UUID, layer: Double, clip: CGRect?, container: String?, handlers: HitHandlers) {
        if var e = entries[id] {
            e.layer = layer
            e.clip = clip
            e.container = container
            e.handlers = handlers
            e.owner = owner
            entries[id] = e
        } else {
            entries[id] = Entry(frame: frames[id] ?? .zero, clip: clip, layer: layer, handlers: handlers, container: container, owner: owner)
        }
    }

    /// Last measured frames, kept so an element that re-registers (after a transition) is clickable at once.
    private var frames: [String: CGRect] = [:]

    func setFrame(_ id: String, _ frame: CGRect) {
        frames[id] = frame
        entries[id]?.frame = frame
    }

    /// Where a window's top-left corner is on the desktop.
    func setOrigin(_ container: String, _ p: CGPoint) {
        origins[container] = p
    }

    /// Removes an element, unless another view has registered the same id since (a view that disappears
    /// after its replacement appeared must not take the replacement's entry with it).
    func remove(_ id: String, owner: UUID) {
        guard entries[id]?.owner == owner else { return }
        entries[id] = nil
        frames[id] = nil
    }

    /// The entry with its frame and clip in desktop coordinates.
    private func absolute(_ e: Entry) -> Entry {
        guard let c = e.container, let o = origins[c] else { return e }
        var a = e
        a.frame = e.frame.offsetBy(dx: o.x, dy: o.y)
        a.clip = e.clip?.offsetBy(dx: o.x, dy: o.y)
        a.container = nil
        return a
    }

    func frame(_ id: String) -> CGRect? { entries[id].map { absolute($0).effectiveFrame } }

    /// Topmost element under a point, optionally only those that handle something specific.
    /// Runs on every pointer move over every clickable thing (thousands with a big spreadsheet open), so it
    /// only does rectangle maths in the loop and copies the winning entry once at the end.
    func top(at p: CGPoint, where filter: (HitHandlers) -> Bool = { _ in true }) -> (String, Entry)? {
        var bestID: String?
        var bestLayer = -Double.infinity
        var bestArea = CGFloat.infinity
        for (id, e) in entries {
            guard e.layer >= bestLayer else { continue }
            var f = e.frame
            var clip = e.clip
            if let c = e.container, let o = origins[c] {
                f = f.offsetBy(dx: o.x, dy: o.y)
                clip = clip?.offsetBy(dx: o.x, dy: o.y)
            }
            if let clip { f = f.intersection(clip) }
            guard !f.isNull, f.contains(p) else { continue }
            let area = f.width * f.height
            guard e.layer > bestLayer || area < bestArea, filter(e.handlers) else { continue }
            bestID = id; bestLayer = e.layer; bestArea = area
        }
        guard let bestID, let e = entries[bestID] else { return nil }
        return (bestID, absolute(e))
    }
}

private struct HitLayerKey: EnvironmentKey {
    static let defaultValue: Double = 0
}

private struct HitClipKey: EnvironmentKey {
    static let defaultValue: CGRect? = nil
}

private struct HitPrefixKey: EnvironmentKey {
    static let defaultValue: String = ""
}

private struct HitSpaceKey: EnvironmentKey {
    static let defaultValue: String? = nil
}

extension EnvironmentValues {
    /// Layer of the container (window z, dock, menu…) the element sits in.
    var hitLayer: Double {
        get { self[HitLayerKey.self] }
        set { self[HitLayerKey.self] = newValue }
    }

    /// Visible area of the container (a window's content), so scrolled-away rows cannot be clicked.
    var hitClip: CGRect? {
        get { self[HitClipKey.self] }
        set { self[HitClipKey.self] = newValue }
    }

    /// Window whose coordinate space the elements are measured in (nil = the desktop).
    var hitSpace: String? {
        get { self[HitSpaceKey.self] }
        set { self[HitSpaceKey.self] = newValue }
    }

    /// Prefix that keeps ids unique per window.
    var hitPrefix: String {
        get { self[HitPrefixKey.self] }
        set { self[HitPrefixKey.self] = newValue }
    }
}

private struct HitModifier: ViewModifier {
    let id: String
    let layerBoost: Double
    let handlers: HitHandlers
    @Environment(\.hitLayer) private var layer
    @Environment(\.hitClip) private var clip
    @Environment(\.hitPrefix) private var prefix
    @Environment(\.hitSpace) private var space
    @State private var owner = UUID()

    func body(content: Content) -> some View {
        let key = prefix + id
        let registry = Desk.shared.hits
        let register = { [owner, layer, layerBoost, clip, space, handlers] in
            registry.update(key, owner: owner, layer: layer + layerBoost, clip: clip, container: space, handlers: handlers)
        }
        register()
        return content
            // A view can come back on screen (lazy grids, tabs) without its body running again.
            .onAppear { register() }
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(space ?? deskSpace)) } action: { registry.setFrame(key, $0) }
            .onDisappear { [owner] in registry.remove(key, owner: owner) }
    }
}

extension View {
    /// Makes this view clickable by the desktop pointer (and by touch in the preview).
    func hit(_ id: String, boost: Double = 0, click: ((CGPoint) -> Void)? = nil, doubleClick: ((CGPoint) -> Void)? = nil,
             rightClick: (() -> [MenuEntry])? = nil, drag: ((DragPhase) -> Void)? = nil, scroll: ((CGSize) -> Void)? = nil,
             hover: Bool = false) -> some View {
        modifier(HitModifier(id: id, layerBoost: boost, handlers: HitHandlers(
            click: click, doubleClick: doubleClick, rightClick: rightClick, drag: drag, scroll: scroll, hoverable: hover)))
    }

    /// Shorthand for a plain button.
    func onDeskClick(_ id: String, boost: Double = 0, _ action: @escaping () -> Void) -> some View {
        hit(id, boost: boost, click: { _ in action() }, hover: true)
    }

    func hitLayer(_ layer: Double, clip: CGRect? = nil) -> some View {
        environment(\.hitLayer, layer).environment(\.hitClip, clip)
    }
}

/// The pointer, kept in its own object so moving it only redraws the pointer (and hover effects).
@Observable
@MainActor
final class PointerState {
    var location = CGPoint(x: 640, y: 360)
    var pressed = false
    /// Not observed: views watch their own `HoverFlag` instead, so a hover change redraws two views, not all.
    @ObservationIgnored var hovered: String?
    var visible = true
    /// What the pointer looks like right now.
    var shape: PointerShape = .arrow
    @ObservationIgnored var lastMove = Date()
}

enum PointerShape: Sendable, Equatable {
    case arrow, hand, move, resizeH, resizeV, resizeDiagonal, text
}

/// Hover state for one element. Each id has its own observable flag, so when the pointer moves from
/// one button to the next only those two redraw (instead of every hoverable view on screen).
@MainActor
struct Hovering {
    static func isHovered(_ id: String, prefix: String = "") -> Bool {
        Desk.shared.hover.flag(prefix + id).on
    }
}

@Observable
@MainActor
final class HoverFlag {
    var on = false
}

@MainActor
final class HoverFlags {
    private var flags: [String: HoverFlag] = [:]

    func flag(_ id: String) -> HoverFlag {
        if let f = flags[id] { return f }
        let f = HoverFlag()
        flags[id] = f
        return f
    }

    func move(from old: String?, to new: String?) {
        if let old { flags[old]?.on = false }
        if let new { flag(new).on = true }
    }
}
