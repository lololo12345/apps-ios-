import UIKit
import SwiftUI

// MARK: - Colours

extension Color {
    init(hex32: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex32 >> 16) & 0xFF) / 255, green: Double((hex32 >> 8) & 0xFF) / 255,
                  blue: Double(hex32 & 0xFF) / 255, opacity: opacity)
    }
}

extension AppID {
    var gradient: LinearGradient {
        LinearGradient(colors: [Color(hex32: colors.0), Color(hex32: colors.1)], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    var tint: Color { Color(hex32: colors.1) }
}

/// Text colours that follow the desktop theme (the desktop has its own light/dark setting).
enum DeskInk {
    static let primary = Color.primary
    static let secondary = Color.secondary
}

// MARK: - Glass

extension View {
    /// Liquid Glass surface with an optional colour tint and a hairline border.
    func deskGlass(_ radius: CGFloat = 14, tint: Color? = nil, border: Double = 0.18) -> some View {
        modifier(DeskGlass(shape: RoundedRectangle(cornerRadius: radius), tint: tint, border: border))
    }

    /// Clear Liquid Glass like the macOS 26 Dock: see-through, a light frost and a specular rim
    /// that catches light on the top-left and bottom-right edges.
    /// `clear: false` uses the frostier glass, for panels full of text (menus, Control Centre).
    func liquidGlass(_ radius: CGFloat, clear: Bool = true) -> some View {
        modifier(LiquidGlass(radius: radius, clear: clear))
    }

    /// A tile inside a glass panel: a light frost with a specular rim (no nested glass, so it stays cheap).
    func glassTile(_ radius: CGFloat = 16, highlighted: Bool = false) -> some View {
        modifier(GlassTile(radius: radius, highlighted: highlighted))
    }

    /// Capsule-shaped glass.
    func deskGlassCapsule(tint: Color? = nil) -> some View {
        modifier(DeskGlass(shape: Capsule(), tint: tint, border: 0.16))
    }
}

/// How glass is drawn: Ajustes → Apariencia can make it solid or raise its contrast.
struct DeskLook: Equatable {
    var glass = GlassLevel.standard
    var blur = true
    var contrast = false
    /// Inside a window: buttons and fields sit on the window's own flat body, so live glass (which re-samples
    /// what is behind it on every frame the window moves) would look the same as a painted one. Painted it is.
    var flat = false
    /// Window sidebars in real Liquid Glass, showing the desktop behind the window (Ajustes → Cristal).
    var windowGlass = false

    var solid: Bool { glass == .solid }

    /// The «liquid» sheen of glass: a light catching the top edge. Painted, so it costs nothing per frame.
    var sheen: Bool { !solid && glass != .invisible }

    /// Share of the theme colour painted over the glass. Without blur the veil is all there is, so the
    /// see-through levels get a little more of it (except Invisible, which stays literally transparent).
    var veil: Double {
        if blur || glass == .invisible || glass == .solid { return glass.veil }
        switch glass {
        case .clear: return 0.06
        case .light: return 0.14
        case .standard: return 0.3
        case .frosted: return 0.5
        default: return 0.75
        }
    }
}

extension View {
    /// The see-through part of every glass surface, following Ajustes → Apariencia → Cristal:
    /// real Liquid Glass (blur and refraction) only when there is a level with glass and blur is on;
    /// otherwise just a veil of the theme colour, or nothing at all for «Invisible».
    @ViewBuilder
    func glassSurface<S: Shape>(_ shape: S, look: DeskLook, scheme: ColorScheme, tint: Color?, preferClear: Bool) -> some View {
        let theme = scheme == .dark ? Color(hex32: 0x1C1C20) : Color(hex32: 0xF4F4F7)
        let level = look.glass
        let veiled = self.background(shape.fill(theme.opacity(look.veil)))
        if level.hasGlass && look.flat {
            // Painted glass: a light frost (and the tint) under the rim the caller draws. No backdrop sampling.
            veiled
                .background(shape.fill(scheme == .dark ? Color.white.opacity(0.09) : Color.white.opacity(0.62)))
                .background { if let tint { shape.fill(tint.opacity(0.22)) } }
        } else if level.hasGlass && look.blur {
            let base: Glass = level.cleanGlass || (preferClear && level == .standard) ? .clear : .regular
            veiled.glassEffect(tint.map { base.tint($0.opacity(level.cleanGlass ? 0.18 : 0.28)) } ?? base, in: shape)
        } else if let tint, level != .invisible {
            veiled.background(shape.fill(tint.opacity(0.18)))
        } else {
            veiled
        }
    }
}

/// Light on the top of a glass pane and a thin bright line just inside its upper rim, like the edge of a lens.
struct GlassSheen<S: InsettableShape>: View {
    let shape: S
    var strength: Double = 1
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let k = strength * (scheme == .dark ? 1 : 0.7)
        ZStack {
            shape.fill(LinearGradient(stops: [.init(color: .white.opacity(0.16 * k), location: 0),
                                              .init(color: .white.opacity(0.04 * k), location: 0.32),
                                              .init(color: .clear, location: 0.55)],
                                      startPoint: .top, endPoint: .bottom))
            shape.inset(by: 1.2).strokeBorder(LinearGradient(colors: [.white.opacity(0.35 * k), .clear, .clear, .white.opacity(0.12 * k)],
                                                             startPoint: .top, endPoint: .bottom), lineWidth: 0.8)
        }
        .allowsHitTesting(false)
    }
}

private struct DeskLookKey: EnvironmentKey {
    static let defaultValue = DeskLook()
}

extension EnvironmentValues {
    var deskLook: DeskLook {
        get { self[DeskLookKey.self] }
        set { self[DeskLookKey.self] = newValue }
    }
}

private struct DeskGlass<S: InsettableShape>: ViewModifier {
    let shape: S
    let tint: Color?
    let border: Double
    @Environment(\.deskLook) private var look
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        if look.solid {
            content
                .background(shape.fill(scheme == .dark ? Color(hex32: 0x2A2A2E) : Color(hex32: 0xF2F2F5)))
                .background(shape.fill((tint ?? .clear).opacity(0.25)))
                .overlay(shape.strokeBorder(Color.primary.opacity(look.contrast ? 0.6 : 0.15), lineWidth: look.contrast ? 1.2 : 0.7))
        } else {
            content
                .glassSurface(shape, look: look, scheme: scheme, tint: tint, preferClear: false)
                .overlay { if look.sheen && !look.flat { GlassSheen(shape: shape, strength: 0.8) } }
                .overlay(shape.strokeBorder(look.contrast ? AnyShapeStyle(Color.primary.opacity(0.55))
                                            : AnyShapeStyle(LinearGradient(colors: [.white.opacity(min(1, border * 3)), .white.opacity(border * 0.4), .white.opacity(border * 1.6)],
                                                                           startPoint: .topLeading, endPoint: .bottomTrailing)),
                                            lineWidth: look.contrast ? 1.2 : 0.8))
        }
    }
}

private struct GlassTile: ViewModifier {
    let radius: CGFloat
    let highlighted: Bool
    @Environment(\.colorScheme) private var scheme
    @Environment(\.deskLook) private var look

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        let dark = scheme == .dark
        content
            .background(shape.fill(dark ? Color.white.opacity(highlighted ? 0.16 : 0.09) : Color.white.opacity(highlighted ? 0.75 : 0.5)))
            .overlay(shape.strokeBorder(look.contrast ? AnyShapeStyle(Color.primary.opacity(0.5))
                                        : AnyShapeStyle(LinearGradient(colors: [.white.opacity(dark ? 0.28 : 0.95), .white.opacity(dark ? 0.04 : 0.3), .white.opacity(dark ? 0.12 : 0.7)],
                                                                       startPoint: .topLeading, endPoint: .bottomTrailing)), lineWidth: look.contrast ? 1 : 0.7))
            .animation(.snappy(duration: 0.15), value: highlighted)
    }
}

private struct LiquidGlass: ViewModifier {
    let radius: CGFloat
    var clear = true
    @Environment(\.deskLook) private var look
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        if look.solid {
            content
                .background(shape.fill(scheme == .dark ? Color(hex32: 0x26262A) : Color(hex32: 0xEDEDF1)))
                .overlay(shape.strokeBorder(Color.primary.opacity(look.contrast ? 0.6 : 0.14), lineWidth: look.contrast ? 1.2 : 0.7))
                .softShadow(corner: radius, radius: 18, y: 8, opacity: 0.25)
        } else {
            content
                .glassSurface(shape, look: look, scheme: scheme, tint: nil, preferClear: clear)
                .overlay { if look.sheen { GlassSheen(shape: shape, strength: 1) } }
                .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.75), .white.opacity(0.12), .white.opacity(0.05), .white.opacity(0.45)],
                                                           startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.1))
                .overlay(shape.inset(by: 1.5).strokeBorder(.white.opacity(0.08), lineWidth: 0.6))
                .overlay { if look.contrast { shape.strokeBorder(Color.primary.opacity(0.5), lineWidth: 1) } }
                // Invisible glass has nothing to cast a shadow. The others cast the shadow of their shape
                // (a cached bitmap), not of their content: the Dock no longer blurs every icon while it magnifies.
                .softShadow(corner: radius, radius: 18, y: 8, opacity: look.glass == .invisible ? 0 : 0.25)
        }
    }
}

// MARK: - App icon

/// macOS-style icon: a continuous squircle inset in its square (the system icon grid leaves a margin),
/// glassy top light, a fine rim and a soft drop shadow.
struct AppIconView: View {
    let app: AppID
    var size: CGFloat = 54
    /// Picks another picture of the same app (e.g. "trash-full").
    var variant: String?

    var body: some View {
        if let custom = CustomIcons.image(variant ?? app.rawValue) {
            CustomIconImage(image: custom, size: size)
        } else {
            builtIn
        }
    }

    @ViewBuilder private var builtIn: some View {
        let s = size * 0.84
        let shape = RoundedRectangle(cornerRadius: s * 0.225, style: .continuous)
        ZStack {
            if app == .calendar {
                shape.fill(.white)
                VStack(spacing: 0) {
                    Text(Date.now.formatted(.dateTime.weekday(.abbreviated).locale(Locale(identifier: "es_ES"))).uppercased())
                        .font(.system(size: s * 0.16, weight: .bold))
                        .foregroundStyle(Color(hex32: 0xFF3B30))
                        .padding(.top, s * 0.1)
                    Text(Date.now.formatted(.dateTime.day()))
                        .font(.system(size: s * 0.5, weight: .regular))
                        .foregroundStyle(Color(hex32: 0x1C1C1E))
                        .offset(y: -s * 0.04)
                    Spacer(minLength: 0)
                }
                .frame(width: s, height: s)
            } else {
                shape.fill(app.gradient)
                // Soft light from above, like the layered glass icons of macOS 26.
                shape.fill(RadialGradient(colors: [.white.opacity(0.38), .clear], center: UnitPoint(x: 0.3, y: 0.0), startRadius: 0, endRadius: s * 0.85))
                // Glass glyph: frosted white over a faint copy that reads as its shadow. Plain glyphs instead of
                // two blurred shadows: dozens of icons (Dock, Launchpad) no longer blur on every frame.
                Image(systemName: app.symbol)
                    .font(.system(size: s * 0.48, weight: .semibold))
                    .foregroundStyle(.black.opacity(0.16))
                    .offset(y: s * 0.03)
                Image(systemName: app.symbol)
                    .font(.system(size: s * 0.48, weight: .semibold))
                    .foregroundStyle(LinearGradient(colors: [.white, .white.opacity(0.78)], startPoint: .top, endPoint: .bottom))
            }
            // Specular rim: bright on the top-left and bottom-right corners, as light hits a glass edge.
            shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.85), .white.opacity(0.1), .white.opacity(0.0), .white.opacity(0.5)],
                                              startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: max(0.8, s * 0.022))
            shape.inset(by: max(0.8, s * 0.022)).strokeBorder(.black.opacity(0.08), lineWidth: 0.5)
        }
        .frame(width: s, height: s)
        .softShadow(corner: s * 0.225, radius: s * 0.035, y: s * 0.025, opacity: 0.28)
        .frame(width: size, height: size)
    }
}

// MARK: - Custom icons

/// Icon pictures chosen by the person in Ajustes → Iconos (saved in Application Support/CustomIcons),
/// or shipped in the bundle as `MacIcons/<slot>.png`. Slots are listed in `IconSlots`. Without a
/// picture, every icon is drawn by `AppIconView` itself.
@Observable @MainActor
final class CustomIcons {
    static let shared = CustomIcons()

    /// Bumped on every change so icons on both screens redraw at once.
    private(set) var version = 0
    @ObservationIgnored private var cache: [String: UIImage] = [:]
    @ObservationIgnored private var missing: Set<String> = []

    static func image(_ name: String) -> UIImage? { shared.image(name) }

    private var folder: URL {
        let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        return base.appendingPathComponent("CustomIcons", isDirectory: true)
    }

    private func fileURL(_ name: String) -> URL { folder.appendingPathComponent("\(name).png") }

    func image(_ name: String) -> UIImage? {
        _ = version
        if let hit = cache[name] { return hit }
        if missing.contains(name) || LaunchOptions.isUITesting { return nil }
        let own = UIImage(contentsOfFile: fileURL(name).path)
        let bundled = Bundle.main.url(forResource: name, withExtension: "png", subdirectory: "MacIcons")
            .flatMap { UIImage(contentsOfFile: $0.path) }
        guard let picture = own ?? bundled.map(Self.downsample) else {
            missing.insert(name)
            return nil
        }
        cache[name] = picture
        return picture
    }

    /// Names with a picture of the person's own, read from disk once (not on every redraw of the Iconos grid).
    @ObservationIgnored private var customNames: Set<String>?

    private var customSet: Set<String> {
        if let customNames { return customNames }
        let files = (try? FileManager.default.contentsOfDirectory(atPath: folder.path)) ?? []
        let names = Set(files.filter { $0.hasSuffix(".png") }.map { String($0.dropLast(4)) })
        customNames = names
        return names
    }

    /// Whether the person picked their own picture for this slot.
    func isCustom(_ name: String) -> Bool {
        _ = version
        return customSet.contains(name)
    }

    var customCount: Int {
        _ = version
        let names = customSet
        return IconSlots.all.filter { names.contains($0.id) }.count
    }

    /// Saves the picture at `url` (from the Files picker) as the icon for `name`.
    @discardableResult
    func set(_ name: String, from url: URL) -> Bool {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        guard let data = try? Data(contentsOf: url), let picture = UIImage(data: data) else { return false }
        let small = Self.downsample(picture)
        guard let png = small.pngData() else { return false }
        do {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
            try png.write(to: fileURL(name), options: .atomic)
        } catch {
            return false
        }
        cache[name] = small
        missing.remove(name)
        customNames?.insert(name)
        version += 1
        return true
    }

    /// Imports several pictures at once, matching each one to a slot by its file name.
    func importMatching(_ urls: [URL]) -> (placed: [String], unmatched: [String]) {
        var placed: [String] = []
        var unmatched: [String] = []
        for url in urls {
            if let slot = IconSlots.slot(forFileName: url.lastPathComponent), set(slot, from: url) {
                placed.append(slot)
            } else {
                unmatched.append(url.lastPathComponent)
            }
        }
        return (placed, unmatched)
    }

    func remove(_ name: String) {
        try? FileManager.default.removeItem(at: fileURL(name))
        cache[name] = nil
        missing.remove(name)
        customNames?.remove(name)
        version += 1
    }

    func removeAll() {
        try? FileManager.default.removeItem(at: folder)
        cache = [:]
        missing = []
        customNames = []
        version += 1
    }

    /// Square, 256 px: the Dock magnifies up to ~110 pt, so this is plenty and keeps memory low.
    private static func downsample(_ full: UIImage) -> UIImage {
        let side: CGFloat = 256
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let w = full.size.width, h = full.size.height
        let k = side / max(w, h, 1)
        let rect = CGRect(x: (side - w * k) / 2, y: (side - h * k) / 2, width: w * k, height: h * k)
        return UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { _ in
            full.draw(in: rect)
        }
    }
}

/// A bundled icon picture, sized and shadowed like the drawn ones.
struct CustomIconImage: View {
    let image: UIImage
    let size: CGFloat

    var body: some View {
        // The drop shadow is painted into the picture once: a live `.shadow` would blur the icon's alpha on
        // every frame (the whole Dock while it magnifies, the whole Launchpad while it opens).
        Image(uiImage: ShadowedIcons.image(image))
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .frame(width: size, height: size)
    }
}

@MainActor
enum ShadowedIcons {
    private static let cache: NSCache<UIImage, UIImage> = {
        let c = NSCache<UIImage, UIImage>()
        c.countLimit = 120
        return c
    }()

    /// The picture at 86 % of a square canvas with a soft shadow below, like the drawn icons.
    static func image(_ picture: UIImage) -> UIImage {
        if let hit = cache.object(forKey: picture) { return hit }
        let side = max(picture.size.width, picture.size.height, 1)
        let format = UIGraphicsImageRendererFormat()
        format.scale = picture.scale
        format.opaque = false
        let inner = side * 0.86
        let rect = CGRect(x: (side - inner) / 2, y: (side - inner) / 2, width: inner, height: inner)
        let shadowed = UIGraphicsImageRenderer(size: CGSize(width: side, height: side), format: format).image { ctx in
            let g = ctx.cgContext
            // Shadow pass: the picture drawn far to the left, its shadow pushed back (lower by drawing lower).
            let far: CGFloat = 10_000
            g.saveGState()
            g.setShadow(offset: CGSize(width: far, height: 0), blur: side * 0.06, color: UIColor.black.withAlphaComponent(0.28).cgColor)
            picture.draw(in: rect.offsetBy(dx: -far, dy: side * 0.022))
            g.restoreGState()
            picture.draw(in: rect)
        }
        cache.setObject(shadowed, forKey: picture)
        return shadowed
    }
}

// MARK: - Buttons

/// Small glass button used in window toolbars and panels.
struct DeskButton: View {
    let id: String
    var symbol: String?
    var title: String?
    var tint: Color?
    var prominent = false
    var enabled = true
    let action: () -> Void

    @Environment(\.hitPrefix) private var prefix

    var body: some View {
        let hovered = Hovering.isHovered(id, prefix: prefix)
        HStack(spacing: 6) {
            if let symbol { Image(systemName: symbol).font(.system(size: 13, weight: .medium)) }
            if let title { Text(title).font(.system(size: 13, weight: .medium)).lineLimit(1) }
        }
        .foregroundStyle(prominent ? Color.white : (tint ?? .primary))
        .padding(.horizontal, title == nil ? 8 : 12)
        .frame(minWidth: 30, minHeight: 28)
        .background {
            Capsule().fill(prominent ? AnyShapeStyle((tint ?? .accentColor).gradient) : AnyShapeStyle(Color.primary.opacity(hovered ? 0.14 : 0.07)))
        }
        .overlay(Capsule().strokeBorder(.white.opacity(prominent ? 0.3 : 0.1), lineWidth: 0.6))
        .scaleEffect(hovered && enabled ? 1.04 : 1)
        .opacity(enabled ? 1 : 0.4)
        .animation(.snappy(duration: 0.15), value: hovered)
        .contentShape(Capsule())
        .hit(id, click: enabled ? { _ in action() } : nil, hover: enabled)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
        .accessibilityAddTraits(.isButton)
    }
}

/// Plain clickable row (lists, menus, sidebars).
struct DeskRow<Content: View>: View {
    let id: String
    var selected = false
    var tint: Color = .accentColor
    var radius: CGFloat = 8
    /// Selection drawn in the tint with white text (Spotlight's chosen result, focused lists) instead of grey.
    var prominent = false
    let action: () -> Void
    var doubleAction: (() -> Void)?
    var menu: (() -> [MenuEntry])?
    @ViewBuilder let content: () -> Content

    @Environment(\.hitPrefix) private var prefix

    var body: some View {
        let hovered = Hovering.isHovered(id, prefix: prefix)
        content()
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity, alignment: .leading)
            // macOS selection: a quiet grey pill (sidebars and lists), lighter grey on hover.
            .foregroundStyle(prominent && selected ? AnyShapeStyle(Color.white) : AnyShapeStyle(.primary))
            .background(RoundedRectangle(cornerRadius: radius, style: .continuous)
                .fill(prominent && selected ? AnyShapeStyle(tint) : AnyShapeStyle(Color.primary.opacity(selected ? 0.13 : hovered ? 0.06 : 0))))
            .contentShape(Rectangle())
            .hit(id, click: { _ in action() }, doubleClick: doubleAction.map { d in { _ in d() } }, rightClick: menu, hover: true)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier(id)
            .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Text field

/// A text field typed into from the iPhone (or a physical keyboard). Shows a blinking caret when focused.
struct DeskField: View {
    let id: String
    let text: String
    var placeholder = ""
    let target: FocusTarget
    var font: Font = .system(size: 14)
    var multiline = false
    var symbol: String?

    @Environment(\.hitPrefix) private var prefix

    var body: some View {
        let desk = Desk.shared
        let focused = desk.focus == target
        HStack(alignment: multiline ? .top : .center, spacing: 6) {
            if let symbol { Image(systemName: symbol).foregroundStyle(.secondary).font(.system(size: 13)) }
            Group {
                if text.isEmpty && !focused {
                    Text(placeholder).foregroundStyle(.secondary)
                } else {
                    Text(text).foregroundStyle(.primary)
                }
            }
            .font(font)
            .lineLimit(multiline ? nil : 1)
            .truncationMode(.head)
            .background(alignment: .leading) {
                if focused && desk.selectAllPending && !text.isEmpty {
                    RoundedRectangle(cornerRadius: 3).fill(Color.accentColor.opacity(0.35))
                }
            }
            if focused { Caret(height: multiline ? 18 : 16) }
            if !multiline { Spacer(minLength: 0) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
        .hit(id + ".text", click: { _ in desk.focus = target }, hover: true)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
        .accessibilityValue(text)
    }
}

/// Blinking text caret.
struct Caret: View {
    var height: CGFloat = 16

    var body: some View {
        TimelineView(.periodic(from: .now, by: 0.53)) { ctx in
            let on = Int(ctx.date.timeIntervalSinceReferenceDate / 0.53) % 2 == 0
            RoundedRectangle(cornerRadius: 1)
                .fill(Color.accentColor)
                .frame(width: 2, height: height)
                .opacity(on || LaunchOptions.isUITesting ? 1 : 0)
        }
    }
}

/// Glass search/address capsule containing a DeskField.
struct DeskSearchField: View {
    let id: String
    let text: String
    var placeholder = "Buscar"
    let target: FocusTarget
    var symbol = "magnifyingglass"

    var body: some View {
        DeskField(id: id, text: text, placeholder: placeholder, target: target, symbol: symbol)
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(Capsule().fill(Color.primary.opacity(Desk.shared.focus == target ? 0.12 : 0.07)))
            .overlay(Capsule().strokeBorder(Desk.shared.focus == target ? Color.accentColor.opacity(0.7) : .white.opacity(0.1), lineWidth: 1))
    }
}

// MARK: - Scrolling

/// A ScrollView the pointer can scroll (two fingers on the trackpad, or dragging in the preview).
struct DeskScroll<Content: View>: View {
    let id: String
    var axis: Axis.Set = .vertical
    @ViewBuilder let content: () -> Content

    @State private var position = ScrollPosition(edge: .top)
    /// Kept in a plain box (not observed): scrolling updates it on every frame, and storing it in view
    /// state would rebuild the whole scrolled content each time.
    @State private var geometry = GeometryBox()
    /// Where the scroll view sits (in the window): rows scrolled out of it can't be clicked through
    /// a header or toolbar above it.
    @State private var frame: CGRect?
    @Environment(\.hitClip) private var parentClip
    @Environment(\.hitSpace) private var space

    final class GeometryBox {
        var value = ScrollState()
    }

    struct ScrollState: Equatable {
        var offset: CGPoint = .zero
        var content: CGSize = .zero
        var container: CGSize = .zero
    }

    var body: some View {
        ScrollView(axis, showsIndicators: true) {
            content()
                .environment(\.hitClip, contentClip)
        }
        .scrollPosition($position)
        .scrollDisabled(true)
        .onGeometryChange(for: CGRect.self) { $0.frame(in: .named(space ?? deskSpace)) } action: { frame = $0 }
        .onScrollGeometryChange(for: ScrollState.self) { g in
            ScrollState(offset: g.contentOffset, content: g.contentSize, container: g.containerSize)
        } action: { _, new in
            geometry.value = new
        }
        .hit(id + ".scroll", scroll: { delta in
            let g = geometry.value
            if axis.contains(.vertical) {
                let maxY = max(0, g.content.height - g.container.height)
                position.scrollTo(y: min(max(0, g.offset.y + delta.height), maxY))
            } else {
                let maxX = max(0, g.content.width - g.container.width)
                position.scrollTo(x: min(max(0, g.offset.x + delta.width), maxX))
            }
        })
    }

    private var contentClip: CGRect? {
        guard let frame else { return parentClip }
        return parentClip.map { $0.intersection(frame) } ?? frame
    }
}

// MARK: - Slider and toggle

struct DeskSlider: View {
    let id: String
    let value: Double            // 0…1
    var symbolLow: String?
    var symbolHigh: String?
    var tint: Color = .accentColor
    let onChange: (Double) -> Void

    @Environment(\.hitPrefix) private var prefix
    /// While dragging, the knob follows this local value every frame; the setting itself (which many views
    /// read) is only written about 30 times a second and once more when the finger lifts.
    @State private var live: Double?
    @State private var lastSent: TimeInterval = 0

    var body: some View {
        let value = live ?? self.value
        HStack(spacing: 8) {
            if let symbolLow { Image(systemName: symbolLow).font(.system(size: 12)).foregroundStyle(.secondary) }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Color.primary.opacity(0.12))
                    Capsule().fill(tint.gradient).frame(width: max(14, geo.size.width * value))
                    Circle().fill(.white).frame(width: 16, height: 16).shadow(color: .black.opacity(0.25), radius: 2, y: 1)
                        .offset(x: max(0, geo.size.width * value - 16))
                }
                .frame(height: 16)
                .frame(maxHeight: .infinity)
            }
            .frame(height: 22)
            .contentShape(Rectangle())
            .hit(id, click: { local in
                guard let f = Desk.shared.hits.frame(prefix + id) else { return }
                onChange(min(1, max(0, local.x / max(1, f.width))))
            }, drag: { phase in
                guard let f = Desk.shared.hits.frame(prefix + id) else { return }
                let p: CGPoint
                var finished = false
                switch phase {
                case .began(let q): p = q
                case .ended(let q): p = q; finished = true
                case .changed(let q, _): p = q
                }
                let v = min(1, max(0, (p.x - f.minX) / max(1, f.width)))
                let now = CACurrentMediaTime()
                if finished {
                    live = nil
                    onChange(v)
                } else {
                    live = v
                    if now - lastSent > 1.0 / 30 { lastSent = now; onChange(v) }
                }
            }, hover: true)
            if let symbolHigh { Image(systemName: symbolHigh).font(.system(size: 12)).foregroundStyle(.secondary) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier(id)
        .accessibilityValue("\(Int(value * 100))")
    }
}

struct DeskToggle: View {
    let id: String
    let title: String
    var symbol: String?
    let isOn: Bool
    let onChange: (Bool) -> Void

    @Environment(\.hitPrefix) private var prefix

    var body: some View {
        HStack(spacing: 10) {
            if let symbol {
                Image(systemName: symbol).font(.system(size: 13, weight: .semibold)).frame(width: 20)
                    .foregroundStyle(isOn ? Color.accentColor : .secondary)
                    .symbolEffect(.bounce, value: isOn)
            }
            Text(title).font(.system(size: 13))
            Spacer()
            // iOS 26 style switch: while held, the knob stretches into a wider pill.
            let held = Hovering.isHovered(id, prefix: prefix) && Desk.shared.pointer.pressed
            Capsule()
                .fill(isOn ? AnyShapeStyle(Color.green.gradient) : AnyShapeStyle(Color.primary.opacity(0.18)))
                .frame(width: 42, height: 24)
                .overlay(alignment: isOn ? .trailing : .leading) {
                    Capsule().fill(.white)
                        .frame(width: held ? 26 : 20, height: 20)
                        .padding(2)
                        .shadow(color: .black.opacity(0.2), radius: 1.5, y: 1)
                }
                .animation(.spring(duration: 0.3, bounce: 0.35), value: isOn)
                .animation(.snappy(duration: 0.15), value: held)
        }
        .contentShape(Rectangle())
        .hit(id, click: { _ in onChange(!isOn) }, hover: true)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(id)
        .accessibilityValue(isOn ? "1" : "0")
    }
}

/// Segmented control in glass.
struct DeskSegmented<T: Hashable>: View {
    let id: String
    let options: [(T, String)]
    let selection: T
    let onChange: (T) -> Void

    var body: some View {
        HStack(spacing: 2) {
            ForEach(Array(options.enumerated()), id: \.offset) { i, option in
                let on = option.0 == selection
                Text(option.1)
                    .font(.system(size: 12, weight: on ? .semibold : .regular))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
                    .padding(.horizontal, 10)
                    .frame(height: 24)
                    .frame(maxWidth: .infinity)
                    .background {
                        if on { Capsule().fill(Color.primary.opacity(0.16)) }
                    }
                    .contentShape(Rectangle())
                    .hit("\(id).\(i)", click: { _ in onChange(option.0) }, hover: true)
                    .accessibilityIdentifier("\(id).\(i)")
            }
        }
        .padding(2)
        .background(Capsule().fill(Color.primary.opacity(0.07)))
        .animation(.snappy(duration: 0.2), value: selection)
    }
}

/// Empty state inside a window.
struct DeskEmpty: View {
    let symbol: String
    let title: String
    var message: String = ""

    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 40, weight: .light))
                .foregroundStyle(.secondary)
                .symbolEffect(.pulse, options: .repeating.speed(0.4))
            Text(title).font(.system(size: 16, weight: .semibold))
            if !message.isEmpty {
                Text(message).font(.system(size: 13)).foregroundStyle(.secondary).multilineTextAlignment(.center).frame(maxWidth: 320)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Formatting

/// Fires on every second or only on every minute boundary, so clocks without seconds sleep 59 s out of 60.
struct ClockSchedule: TimelineSchedule {
    var seconds: Bool

    func entries(from startDate: Date, mode: TimelineScheduleMode) -> AnyIterator<Date> {
        let step: TimeInterval = seconds ? 1 : 60
        var next = (startDate.timeIntervalSinceReferenceDate / step).rounded(.down) * step
        var first = true
        return AnyIterator {
            defer { first = false }
            if first { return startDate }
            next += step
            return Date(timeIntervalSinceReferenceDate: next)
        }
    }
}

enum DeskDate {
    static let locale = DateFormats.spanish

    /// For file names: «2026-12-09 a las 17.05.31».
    static func stamp(_ d: Date) -> String { DateFormats.string(d, "yyyy-MM-dd 'a las' H.mm.ss") }

    /// Menu-bar clock following Ajustes → Barra de menús.
    static func menuBar(_ d: Date, settings s: DeskSettings) -> String {
        let pattern = ClockFormat.pattern(weekday: s.showWeekday, date: s.showDate, seconds: s.showSeconds, h24: s.clock24h)
        return DateFormats.string(d, pattern).replacingOccurrences(of: ".", with: "")
    }

    static func menuBar(_ d: Date, seconds: Bool) -> String {
        // macOS in Spanish writes it in lower case: «mié 9 dic  0:06».
        DateFormats.string(d, seconds ? "EEE d MMM  H:mm:ss" : "EEE d MMM  H:mm").replacingOccurrences(of: ".", with: "")
    }

    static func long(_ d: Date) -> String { DateFormats.string(d, "EEEE, d 'de' MMMM").sentenceCased }

    static func time(_ d: Date) -> String { DateFormats.string(d, "HH:mm") }

    @MainActor private static let relativeFormatter: RelativeDateTimeFormatter = {
        let f = RelativeDateTimeFormatter()
        f.locale = locale
        f.unitsStyle = .short
        return f
    }()

    @MainActor static func relative(_ d: Date) -> String { relativeFormatter.localizedString(for: d, relativeTo: .now) }
}
