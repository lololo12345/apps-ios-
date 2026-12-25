import SwiftUI
import UIKit

/// Ronda's identity: neon on near-black, like a club at night. It starts dark (it is played in dim rooms,
/// and a bright screen in the middle of the table ruins the atmosphere), but Ajustes → Apariencia offers
/// light mode too: the same neon over a soft lilac dawn.
enum Neon {
    static let cyan = Color(hex: 0x2EE6FF)
    static let violet = Color(hex: 0x8B5CFF)
    static let magenta = Color(hex: 0xFF3FD8)
    static let lime = Color(hex: 0xB6FF3B)
    static let orange = Color(hex: 0xFF7A2F)
    static let amber = Color(hex: 0xFFC234)
    static let crimson = Color(hex: 0xFF2E5E)
    static let rose = Color(hex: 0xFF6FA8)

    /// Always near-black: text and strokes on top of bright neon fills (roulette labels, «¡TOCA!»…).
    static let ink = Color(hex: 0x07060D)
    /// The two canvases, whatever the mode: for previews, and for painting the night behind the screens (`NightSky`).
    static let night = Color(hex: 0x07060D)
    static let dawn = Color(hex: 0xF3EEFF)
    static let dawnDeep = Color(hex: 0xE6F6FF)

    /// Screen background: night in dark mode, a soft lilac dawn in light mode.
    static let canvas = adaptive(dark: 0x07060D, light: 0xF3EEFF)
    static let surface = adaptive(dark: 0x15121F, light: 0xFFFFFF, lightOpacity: 0.78)
    static let surfaceRaised = adaptive(dark: 0x1E1A2C, light: 0xEFE9FF)
    static let hairline = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? UIColor.white.withAlphaComponent(0.09) : UIColor.black.withAlphaComponent(0.08)
    })

    /// What is painted on glass and has to stand out, like the needle of a gauge. The colour of the texts won't do: on glass, iOS turns
    /// a shape filled with `Color.primary` (or `.primary`) into a veil that can hardly be seen.
    static let mark = adaptive(dark: 0xFFFFFF, light: 0x07060D)
    /// The glint among the colours of a burst of confetti: white at night, and gold on a light screen, where white would not be seen.
    static let glint = adaptive(dark: 0xFFFFFF, light: 0xFFC234)

    /// What matters less: a hint, an option nobody has chosen. iOS's own `.secondary` is as strong as this only inside its glass; anywhere else
    /// it is too pale to be read at a glance by day (3.4 to 1 on the dawn of the screens: this, 5.4). Stronger still for whoever has asked iOS
    /// for more contrast.
    static let quiet = Color(uiColor: UIColor { traits in
        let more = traits.accessibilityContrast == .high
        return traits.userInterfaceStyle == .dark
            ? UIColor.white.withAlphaComponent(more ? 0.85 : 0.64)
            : UIColor.black.withAlphaComponent(more ? 0.8 : 0.6)
    })
    /// A pane that lies on another is a groove in its glass: a shade darker, with the light on its edge (see `GlassPane`).
    static let groove = Color(uiColor: UIColor { traits in
        UIColor.black.withAlphaComponent(traits.userInterfaceStyle == .dark ? 0.16 : 0.03)
    })
    static let grooveEdge = Color(uiColor: UIColor { traits in
        UIColor.white.withAlphaComponent(traits.userInterfaceStyle == .dark ? 0.11 : 0.6)
    })

    static func accent(for mode: PartyMode) -> Color { mode == .hot ? crimson : violet }

    /// The violet of the app as the words of a button: «Listo», «Saltar», the «Vale» of a notice. As it is, it falls short on iOS's glass (3 to 1 in
    /// a notice): darker by day and with some white at night, more than 5. The switches keep the neon itself (see `GlassSection`).
    static let action: Color = {
        let byDay = UIColor(violet.byDay), byNight = UIColor(violet.byNight)
        return Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? byNight : byDay })
    }()

    private static func adaptive(dark: UInt32, light: UInt32, lightOpacity: CGFloat = 1) -> Color {
        Color(uiColor: UIColor { traits in
            traits.userInterfaceStyle == .dark ? UIColor(hex: dark) : UIColor(hex: light).withAlphaComponent(lightOpacity)
        })
    }
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

/// Colours derived from the palette, worked out once. Views ask for `ink` and `isBright` in every body: the cache
/// hands back the very same Color each time, so SwiftUI sees nothing changed and skips the redraw.
private final class ColorCache: @unchecked Sendable {
    static let shared = ColorCache()
    private let lock = NSLock()
    private var inks: [Color: Inks] = [:]
    private var brightness: [Color: Bool] = [:]

    /// The colour as text: as it is at night and darker by day, only for the day, and only for small letters at night.
    struct Inks {
        let either: Color
        let byDay: Color
        let byNight: Color
    }

    func inks(of color: Color, make: () -> Inks) -> Inks {
        lock.lock(); defer { lock.unlock() }
        if let cached = inks[color] { return cached }
        let made = make()
        inks[color] = made
        return made
    }

    func isBright(_ color: Color, make: () -> Bool) -> Bool {
        lock.lock(); defer { lock.unlock() }
        if let cached = brightness[color] { return cached }
        let made = make()
        brightness[color] = made
        return made
    }
}

extension Color {
    /// Light colours (lime, cyan, amber…) need dark text on top to be comfortable to read.
    var isBright: Bool {
        ColorCache.shared.isBright(self) {
            var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
            guard UIColor(self).getRed(&r, green: &g, blue: &b, alpha: &a) else { return false }
            return 0.299 * r + 0.587 * g + 0.114 * b > 0.62
        }
    }

    /// The tint as text: at night as it is, and by day with less light, so it can be read.
    var ink: Color { ColorCache.shared.inks(of: self, make: makeInks).either }

    /// The tint as text on a light surface, whatever the mode.
    var byDay: Color { ColorCache.shared.inks(of: self, make: makeInks).byDay }

    /// The tint for small letters on a card at night.
    var byNight: Color { ColorCache.shared.inks(of: self, make: makeInks).byNight }

    /// By day the same colour, as vivid as it can be and still be read: with a third of its light, or less in lime, cyan and amber, which
    /// the eye takes for white. That gives the small titles of the cards a contrast of 4.5 to 1.
    ///
    /// At night it is the other way round: violet, crimson and magenta are almost as dark as the card of their own colour, and in letters this
    /// small they need some white in them. From 2.5 to 1, they go up to more than 4.
    private func makeInks() -> ColorCache.Inks {
        let own = resolve(in: EnvironmentValues())
        let light = 0.2126 * own.linearRed + 0.7152 * own.linearGreen + 0.0722 * own.linearBlue
        func with(_ change: (Float) -> Float) -> Color {
            Color(.sRGBLinear, red: Double(change(own.linearRed)), green: Double(change(own.linearGreen)), blue: Double(change(own.linearBlue)),
                  opacity: Double(own.opacity))
        }
        let left = min(0.314, 0.145 / max(light, 0.001))
        let day = with { $0 * left }
        let white = max(0, (0.42 - light) / (1 - light))
        let atNight = UIColor(self), byDay = UIColor(day)
        return ColorCache.Inks(either: Color(UIColor { $0.userInterfaceStyle == .light ? byDay : atNight }), byDay: day,
                               byNight: white > 0 ? with { $0 + (1 - $0) * white } : self)
    }

    init(hex: UInt32, opacity: Double = 1) {
        self.init(
            .sRGB,
            red: Double((hex >> 16) & 0xFF) / 255,
            green: Double((hex >> 8) & 0xFF) / 255,
            blue: Double(hex & 0xFF) / 255,
            opacity: opacity
        )
    }
}

extension EnvironmentValues {
    /// System Reduce Motion, or Ajustes → Animaciones → Sin: cards fade instead of flying, and icons keep still.
    @Entry var calmMotion = false
    /// Things may move by themselves while nobody touches the screen: flames, the light round the cards, icons that greet
    /// now and then. Off with calm motion, with Efectos ligeros and the battery saver, under a game, and in UI tests,
    /// where a screenshot must never catch one half-way. What answers a touch (a card dealt, a page turned, the gesture
    /// of the icon tapped) is over in an instant and costs next to nothing: only calm motion takes that away.
    ///
    /// The settings alone decide it. What comes and goes (a game over the home, the section that shows) is in `hush`: views
    /// ask for both at once with `@MovesByItself`.
    @Entry var idleMotion = true
    /// Whatever keeps this part of the screen still for now (see `Hush`).
    @Entry var hush: Hush?
    /// Ajustes → Efectos ligeros or, in Low Power Mode, Ahorro automático: no glows under the cards.
    @Entry var lightEffects = false
    /// Efectos ligeros chosen by hand, the lightest drawing there is for an old iPhone: panes are painted instead of made
    /// of Liquid Glass (`glassPane`), and there is no confetti.
    @Entry var paintedPanes = false
    /// Several panes are drawn in a single pass here (`GlassGroup`).
    @Entry var panesTogether = false
    /// Nobody can see the panes here: their glass is put out, and only what they carry is left.
    @Entry var panesAsleep = false
    /// This lies on a pane, whose glass is behind it: another pane here would be glass over glass (see `GlassPane`).
    @Entry var onPane = false
    /// Ajustes → Letra grande en las cartas.
    @Entry var largeCards = false
    /// Ajustes → Luz tenue: the coloured lights behind and under everything glow much less.
    @Entry var dimLights = false
    /// Ajustes → Animaciones.
    @Entry var motionSpeed = MotionSpeed.normal
    /// The button this view is part of (`GlassKeyStyle`): it lights up, and its badge gives way, while a finger is on it.
    @Entry var glassKey: GlassKeyPress?
}

/// Keeps still, for now, what moves by itself in one part of the screen: under a game or a sheet, in the section of the home that
/// does not show, on a page that waits for its turn.
///
/// An object handed down once, that only those who move look at. As a value of the environment it reached everybody, and each time
/// it changed the seventy texts of the home were drawn again: as a game started to open, as it closed, as a section slid in.
@MainActor
@Observable
final class Hush: SaidTwice {
    var isOn: Bool { didSet { said(\.isOn) } }
    /// Another one further out, that this part obeys too.
    @ObservationIgnored fileprivate var outer: Hush?

    init(_ isOn: Bool = false) {
        self.isOn = isOn
    }

    var reigns: Bool { isOn || outer?.reigns == true }
}

/// Whether things may move by themselves here and now: the settings let them (`idleMotion`) and nothing keeps this part of the
/// screen still (`Hush`).
@MainActor
@propertyWrapper
struct MovesByItself: DynamicProperty {
    @Environment(\.idleMotion) private var allowed
    @Environment(\.hush) private var hush

    var wrappedValue: Bool { allowed && hush?.reigns != true }
}

private struct KeptStill: ViewModifier {
    let still: Bool
    @State private var hush: Hush
    @Environment(\.hush) private var outer

    init(still: Bool) {
        self.still = still
        _hush = State(initialValue: Hush(still))
    }

    func body(content: Content) -> some View {
        // Before anybody in here looks at it: they keep an eye on both from the start.
        hush.outer = outer
        return content
            .environment(\.hush, hush)
            .onChange(of: still) { hush.isOn = still }
    }
}

extension View {
    /// Nothing in here moves by itself while `still`.
    func keptStill(_ still: Bool) -> some View {
        modifier(KeptStill(still: still))
    }
}

/// The finger on a `GlassKeyStyle` button. An object for the same reason as `Hush`: pressing a tile only lights it up, and none of its
/// words is drawn again.
@MainActor
@Observable
final class GlassKeyPress: SaidTwice {
    var isDown = false { didSet { said(\.isDown) } }
}

extension Transaction {
    /// Set by the animations that measure real time (a countdown ring, a wheel whose ticks follow it): Ajustes →
    /// Animaciones never speeds them up or removes them.
    @Entry var keepsTiming = false
    /// Set once Ajustes → Animaciones has been applied to a change, so a root inside another (a sheet or a
    /// full-screen game over the app) never applies it twice.
    @Entry var motionApplied = false
}

extension MotionSpeed {
    /// Explicit animations (`withAnimation`) that pass through a root with the display settings.
    func adjust(_ transaction: inout Transaction) {
        guard self != .normal, !transaction.keepsTiming, !transaction.motionApplied else { return }
        transaction.motionApplied = true
        if self == .fast {
            transaction.animation = transaction.animation?.speed(Self.fastFactor)
        } else {
            transaction.animation = nil
            // Also stops the implicit animations (`.animation(_:value:)`) further down.
            transaction.disablesAnimations = true
        }
    }

    /// Implicit animations (`.motion(_:value:)`).
    func adjust(_ animation: Animation?) -> Animation? {
        switch self {
        case .normal: animation
        case .fast: animation?.speed(Self.fastFactor)
        case .off: nil
        }
    }
}

/// Animates a change that measures real time with exactly the given timing, whatever Ajustes → Animaciones says.
@MainActor
func withTimedAnimation(_ animation: Animation, _ body: () -> Void) {
    var transaction = Transaction(animation: animation)
    transaction.keepsTiming = true
    withTransaction(transaction, body)
}

extension Animation {
    /// A card is dealt. The same spring in every game for the card that leaves, the one that comes, their buttons and the
    /// words around them, so the whole screen moves as one.
    static var dealing: Animation { .spring(duration: 0.42, bounce: 0.16) }
}

/// Passes the display settings down from a root view: the app itself, every sheet and every full-screen game.
struct DisplaySettings: ViewModifier {
    let lightEffects: Bool
    let paintedPanes: Bool
    let largeCards: Bool
    let dimLights: Bool
    let motion: MotionSpeed
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    /// The biggest letters of the app: twice the usual ones. iOS goes on to more than three times, and there the buttons were cut («Sí, tengo 18 o m…»),
    /// what is around a card left it so little room that its own words came out smaller than here, and in Ajustes words were broken («Jue-gos»).
    static let largestLetters = DynamicTypeSize.accessibility2

    func body(content: Content) -> some View {
        let speed = motion
        let calm = systemReduceMotion || speed == .off
        content
            .dynamicTypeSize(...Self.largestLetters)
            .environment(\.calmMotion, calm)
            .environment(\.idleMotion, !calm && !lightEffects && !LaunchOptions.holdsStill)
            .environment(\.lightEffects, lightEffects)
            .environment(\.paintedPanes, paintedPanes)
            .environment(\.largeCards, largeCards)
            .environment(\.dimLights, dimLights)
            .environment(\.motionSpeed, speed)
            // A text or a symbol that turns into another does it at once. Inside an animation iOS melts one into the other by itself, and
            // draws it again on every frame until it ends, though nothing in it may change but its place. Whatever has to change softly says
            // how, and only moves and fades (`phrase`, `Rolling`).
            .contentTransition(.identity)
            .transaction { @Sendable in speed.adjust(&$0) }
    }
}

/// `DisplaySettings.largestLetters`, for what iOS draws by itself: the «−» of a list, its alerts. They grew on without the words.
@MainActor
enum LetterCap {
    /// Before there is any window: a list that was already made kept its first «−» as big as it had been.
    static func start() {
        NotificationCenter.default.addObserver(forName: UIScene.willConnectNotification, object: nil, queue: nil) { note in
            nonisolated(unsafe) let scene = note.object
            MainActor.assumeIsolated { apply(to: scene as? UIWindowScene) }
        }
        NotificationCenter.default.addObserver(forName: UIContentSizeCategory.didChangeNotification, object: nil, queue: nil) { _ in
            MainActor.assumeIsolated { UIApplication.shared.connectedScenes.forEach { apply(to: $0 as? UIWindowScene) } }
        }
    }

    private static func apply(to scene: UIWindowScene?) {
        guard let scene else { return }
        if UIApplication.shared.preferredContentSizeCategory > .accessibilityLarge {
            scene.traitOverrides.preferredContentSizeCategory = .accessibilityLarge
        } else if scene.traitOverrides.contains(UITraitPreferredContentSizeCategory.self) {
            scene.traitOverrides.remove(UITraitPreferredContentSizeCategory.self)
        }
    }
}

/// Under a sheet, iOS turns whatever has the tint of the app to grey. Nobody sees it, behind the sheet, but it is a change for the whole
/// screen, and every word of the home was drawn again as the sheet came up and as it went down. This keeps the tint as it is.
///
/// Only for the home, that lies under all of them. In a sheet it did the opposite: iOS takes it back as the sheet goes away, and everything
/// in it was drawn once more on its way down.
struct KeepsItsTint: UIViewRepresentable {
    func makeUIView(context: Context) -> UIView {
        let view = Anchor()
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {}

    private final class Anchor: UIView {
        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil else { return }
            // The view of the screen it is on: everything on it takes the tint from there.
            var above: UIResponder? = next
            while let responder = above, !(responder is UIViewController) { above = responder.next }
            (above as? UIViewController)?.viewIfLoaded?.tintAdjustmentMode = .normal
        }
    }
}

extension View {
    func displaySettings(_ session: PartySession) -> some View {
        modifier(DisplaySettings(lightEffects: session.effectiveLightEffects, paintedPanes: session.lightEffects, largeCards: session.largeCards,
                                 dimLights: session.dimLights, motion: session.motionSpeed))
    }

    /// `.animation(_:value:)` that follows Ajustes → Animaciones (faster, or none).
    func motion<Value: Equatable>(_ animation: Animation?, value: Value) -> some View {
        modifier(MotionAnimation(animation: animation, value: value))
    }
}

private struct MotionAnimation<Value: Equatable>: ViewModifier {
    let animation: Animation?
    let value: Value
    @Environment(\.motionSpeed) private var speed

    func body(content: Content) -> some View {
        content.animation(speed.adjust(animation), value: value)
    }
}

enum Metrics {
    static let gutter: CGFloat = 16
    static let radius: CGFloat = 26
    /// Below this, a window is short: the smallest iPhones, and those that an iPad makes small.
    static let shortWindow: CGFloat = 820
}

/// A pane of Liquid Glass. With Efectos ligeros it is painted in the same colour instead: glass bends whatever lies behind
/// it, pane by pane and frame by frame, which is what an old iPhone struggles with when a screenful of them scrolls.
///
/// It lies behind what it carries, and never goes round it (`content.glassEffect`). Both look the same, but whatever is inside the glass
/// belongs to it: iOS puts together in the main thread every frame of anything that moves there, however small it is, and draws all of its
/// words again whenever a sheet comes up or goes down. Behind it, the glass is only one more thing on the screen.
///
/// On another pane (the track of a picker in a card, a label, a field) it is a groove in the glass of that one, and only painted. Glass over
/// glass throws a grey shadow on the very card it belongs to, and each one costs as much as the card.
private struct GlassPane<S: Shape>: ViewModifier {
    let tint: Color?
    let shape: S
    /// Painted, it lets nothing through (see `NeonCard.solid`).
    var solid = false
    /// Whatever lies on it brings its colour (see `TwoToneCard`): painted, it adds none, not even the grey of clear glass.
    var bare = false
    @Environment(\.paintedPanes) private var painted
    @Environment(\.panesTogether) private var together
    @Environment(\.panesAsleep) private var asleep
    @Environment(\.onPane) private var nested

    func body(content: Content) -> some View {
        if together && !painted && !nested {
            // A group draws all of its glass over everything else it holds: what a pane carries has to be part of it.
            content.glassEffect(glass, in: shape)
        } else {
            content
                .environment(\.onPane, true)
                .background {
                    // Switching from one to the other in the middle of a game loses nothing: what it carries stays the same.
                    if nested { groove } else if painted { paint } else { Color.clear.glassEffect(glass, in: shape) }
                }
                // A finger finds the whole pane, not only what is written on it.
                .contentShape(shape)
        }
    }

    private var glass: Glass {
        guard !asleep else { return .identity }
        guard let tint else { return .regular }
        return .regular.tint(tint)
    }

    private var paint: some View {
        ZStack {
            shape.fill(Neon.surface.opacity(solid ? 1 : 0.82))
            // Clear glass turns a shade lighter, to stand out from the pane it may lie on.
            shape.fill(tint ?? Color.primary.opacity(bare ? 0 : 0.08))
        }
    }

    private var groove: some View {
        ZStack {
            shape.fill(Neon.groove)
            if let tint { shape.fill(tint) }
            shape.stroke(Neon.grooveEdge, lineWidth: 0.8)
        }
    }
}

extension ShapeStyle where Self == Color {
    /// The ink of what matters less, on a pane or off it (see `Neon.quiet`).
    static var quiet: Color { Neon.quiet }
}

/// Several panes of glass drawn in a single pass instead of one each. Those that touch melt into one another, so its spacing stays under
/// the gap between them. For the many that scroll together or lie side by side; what moves by itself is better off on a pane of its own
/// (see `GlassPane`).
struct GlassGroup<Content: View>: View {
    let spacing: CGFloat
    let content: Content
    @Environment(\.onPane) private var onPane

    init(spacing: CGFloat, @ViewBuilder content: () -> Content) {
        self.spacing = spacing
        self.content = content()
    }

    var body: some View {
        if onPane {
            // Grooves in the glass of a card: there is nothing to put together.
            content
        } else {
            GlassEffectContainer(spacing: spacing) { content.environment(\.panesTogether, true) }
        }
    }
}

/// A soft light, strongest in the middle, that goes out exactly at the edges of its own frame, whatever its proportions. A round
/// gradient in a frame narrower than itself ends in a straight line instead: the side of a box, where there should be only light.
struct SoftLight: View {
    /// From the middle outwards; the last one fades to nothing.
    let colors: [Color]
    /// How much of the way to the edge stays in the first colour (0…1).
    var core: CGFloat = 0

    var body: some View {
        Rectangle()
            .fill(EllipticalGradient(colors: colors + [(colors.last ?? .clear).opacity(0)], center: .center,
                                     startRadiusFraction: core / 2, endRadiusFraction: 0.5))
            .allowsHitTesting(false)
            // VoiceOver's frame hugs what shines, not the light around it.
            .accessibilityHidden(true)
    }
}

/// What a card is painted with, over its glass and under it, as strong as the settings and the page want it.
@MainActor
private struct CardPaint {
    let radius: CGFloat
    let dark: Bool
    /// Luz tenue: softer wash and rim, and only a hint of light under the card.
    let dim: Bool

    private var strength: Double { dim ? 0.55 : 1 }
    var shape: RoundedRectangle { RoundedRectangle(cornerRadius: radius, style: .continuous) }
    /// How much of the card's colour goes in its glass.
    var tint: Double { (dark ? 0.16 : 0.12) * strength }

    /// A wash of the card's own colours inside the glass, strongest in the top corner.
    func wash(_ first: Color, _ last: Color) -> some View {
        shape.fill(LinearGradient(colors: [first.opacity((dark ? 0.24 : 0.16) * strength), last.opacity((dark ? 0.08 : 0.05) * strength)],
                                  startPoint: .topLeading, endPoint: .bottomTrailing))
    }

    /// Neon rim: the two colours meet through a brighter, glassy highlight.
    func rim(_ first: Color, _ last: Color) -> some View {
        Rim([first.opacity(0.9 * strength), .white.opacity(dark ? 0.22 : 0.5), last.opacity(0.8 * strength)], in: .rounded(radius), lineWidth: 1.2)
    }

    /// A thin diagonal shine across the top corner, like light on glass.
    var shine: some View {
        shape.fill(LinearGradient(colors: [.white.opacity(dark ? 0.12 : 0.28), .clear], startPoint: .topLeading, endPoint: UnitPoint(x: 0.45, y: 0.35)))
            .allowsHitTesting(false)
    }

    /// Neon glow under the card: a radial gradient instead of a blurred shadow. Same look, but nothing is
    /// blurred while cards deal, flip or scroll, so everything stays at the display's full refresh rate.
    func light(_ first: Color, _ last: Color, glow: Double) -> some View {
        let glow = dim ? glow * 0.35 : glow
        return SoftLight(colors: [first.opacity(glow), last.opacity(glow * 0.35)])
    }

    /// More of the light comes out below than above, as if the card floated a little over it.
    static let spread = EdgeInsets(top: -14, leading: -24, bottom: -50, trailing: -24)
}

/// Card surface with a neon gradient rim.
struct NeonCard: ViewModifier {
    let colors: [Color]
    var radius: CGFloat = Metrics.radius
    var padding: CGFloat = 20
    /// Strength of the coloured light under the card (0 = none). Small cards that sit side by side use little or
    /// none, so their glows never pile up into a muddy patch.
    var glow: Double = 0.26
    /// It lies on other cards. Glass turns them into a soft light; painted (Efectos ligeros), it covers them up, or their
    /// outlines would show through it like creases.
    var solid = false

    @Environment(\.colorScheme) private var scheme
    @Environment(\.lightEffects) private var lightEffects
    @Environment(\.dimLights) private var dimLights

    func body(content: Content) -> some View {
        let paint = CardPaint(radius: radius, dark: scheme == .dark, dim: dimLights)
        let first = colors.first ?? Neon.violet, last = colors.last ?? Neon.violet
        content
            .padding(padding)
            .background { paint.wash(first, last) }
            .overlay { paint.rim(first, last) }
            .overlay { paint.shine }
            .glassKeyLight(in: paint.shape)
            // Real Liquid Glass, tinted with the card's colour: it refracts the night lights behind it. After the rim and the
            // shine, so they are part of what it carries: in a `GlassGroup`, whatever is laid over a pane later on is drawn under it.
            .modifier(GlassPane(tint: first.opacity(paint.tint), shape: paint.shape, solid: solid))
            .background {
                if glow > 0 && !lightEffects {
                    paint.light(first, last, glow: glow).padding(CardPaint.spread)
                }
            }
    }
}

/// The same card for something that changes from one set of colours to another: the tiles over the home, Normal and Hot, or an option when it
/// is chosen. Both are painted, one over another, and changing only fades them: colours that turn little by little into others would
/// paint the whole card again on every frame.
struct TwoToneCard: ViewModifier {
    let colors: [Color]
    /// The other ones, from the moment they may be needed.
    let otherColors: [Color]?
    let showsOther: Bool
    var radius: CGFloat = Metrics.radius
    var padding: CGFloat = 20
    var glow: Double = 0.26

    @Environment(\.colorScheme) private var scheme
    @Environment(\.lightEffects) private var lightEffects
    @Environment(\.dimLights) private var dimLights

    func body(content: Content) -> some View {
        let paint = CardPaint(radius: radius, dark: scheme == .dark, dim: dimLights)
        content
            .padding(padding)
            .background {
                // What would be the tint of the glass is painted with the rest, even before there are other colours. Glass changes its tint
                // in a flash, and with it the container draws all of its panes again.
                coats { first, last in paint.wash(first, last).background { paint.shape.fill(first.opacity(paint.tint)) } }
            }
            .overlay { coats { first, last in paint.rim(first, last) } }
            .overlay { paint.shine }
            .glassKeyLight(in: paint.shape)
            .modifier(GlassPane(tint: nil, shape: paint.shape, bare: true))
            .background {
                if glow > 0 && !lightEffects {
                    coats { first, last in paint.light(first, last, glow: glow) }.padding(CardPaint.spread)
                }
            }
    }

    /// A layer of the card in its colours and in the other ones, over the first.
    private func coats<Coat: View>(@ViewBuilder _ coat: (_ first: Color, _ last: Color) -> Coat) -> some View {
        ZStack {
            coat(colors.first ?? Neon.violet, colors.last ?? Neon.violet)
                .opacity(showsOther ? 0 : 1)
            if let otherColors {
                coat(otherColors.first ?? Neon.violet, otherColors.last ?? Neon.violet)
                    .opacity(showsOther ? 1 : 0)
            }
        }
    }
}

extension View {
    /// A screen that opens from something on a pane (a row of Ajustes) lies on no pane itself, but it would hear so from the row.
    func offPane() -> some View { environment(\.onPane, false) }

    /// Liquid Glass behind the view, tinted or clear; painted with Efectos ligeros.
    func glassPane(_ tint: Color? = nil, in shape: some Shape, solid: Bool = false) -> some View {
        modifier(GlassPane(tint: tint, shape: shape, solid: solid))
    }

    func neonCard(_ colors: [Color], radius: CGFloat = Metrics.radius, padding: CGFloat = 20, glow: Double = 0.26,
                  solid: Bool = false) -> some View {
        modifier(NeonCard(colors: colors, radius: radius, padding: padding, glow: glow, solid: solid))
    }

    /// Neon gradient text. In light mode the colours are deepened so lime or cyan stay readable on a pale card. The small letters on a card
    /// have some more light at night, or violet and crimson could hardly be read.
    func gradientText(_ colors: [Color], small: Bool = false) -> some View {
        modifier(GradientText(colors: colors, small: small))
    }

    /// Fades and lifts the view in when it first appears; pass increasing `order`s for a cascade.
    func appearAnimation(order: Int = 0) -> some View {
        modifier(AppearAnimation(delay: Double(order) * 0.06))
    }

    /// A countdown number (3, 2, 1…) that gives a little beat on every new value.
    func countdownBeat<Value: Equatable & Sendable>(_ value: Value) -> some View {
        modifier(CountdownBeat(value: value))
    }
}

/// The beat of a countdown: the number swells and settles back, a transform only. Off with calm motion, and in
/// UI tests so screenshots never catch it mid-beat.
private struct CountdownBeat<Value: Equatable & Sendable>: ViewModifier {
    let value: Value
    @Environment(\.calmMotion) private var calmMotion
    @State private var beats = 0.0

    func body(content: Content) -> some View {
        content
            .modifier(BeatEffect(beats: beats).ignoredByLayout())
            .onChange(of: value) {
                guard !calmMotion, !LaunchOptions.holdsStill else { return }
                withAnimation(.linear(duration: BeatEffect.length)) { beats += 1 }
            }
    }
}

/// `beats` goes from n to n + 1 in each beat, at a steady pace.
struct BeatEffect: GeometryEffect {
    var beats: Double
    /// How long one lasts, in seconds.
    nonisolated static let length = 0.35

    nonisolated var animatableData: Double {
        get { beats }
        set { beats = newValue }
    }

    /// Up at once, back a little too far, and home.
    nonisolated static func scale(at beat: Double) -> Double {
        func between(_ from: Double, _ to: Double, _ t: Double) -> Double { from + (to - from) * t * t * (3 - 2 * t) }
        switch beat - beat.rounded(.down) {
        case let t where t < 0.26: return 1 + 0.22 * (1 - pow(1 - t / 0.26, 2))
        case let t where t < 0.66: return between(1.22, 0.96, (t - 0.26) / 0.4)
        case let t: return between(0.96, 1, (t - 0.66) / 0.34)
        }
    }

    nonisolated func effectValue(size: CGSize) -> ProjectionTransform {
        let scale = CGFloat(Self.scale(at: beats))
        return ProjectionTransform(CGAffineTransform(a: scale, b: 0, c: 0, d: scale, tx: size.width * (1 - scale) / 2, ty: size.height * (1 - scale) / 2))
    }
}

private struct GradientText: ViewModifier {
    let colors: [Color]
    let small: Bool
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let shown = scheme == .light ? colors.map(\.byDay) : small ? colors.map(\.byNight) : colors
        content.iconInk(LinearGradient(colors: shown, startPoint: .leading, endPoint: .trailing))
    }
}

private struct AppearAnimation: ViewModifier {
    let delay: Double
    @Environment(\.calmMotion) private var reduceMotion
    @Environment(\.pageTurn) private var page
    @State private var shown = false

    func body(content: Content) -> some View {
        // On a page made beforehand everything is in its place from the start: the page itself is what comes in.
        let waiting = page?.waiting == true
        let here = shown || waiting
        let settled = here || reduceMotion
        content
            .opacity(here ? 1 : 0)
            // Rises a little and grows into place, like a pane of glass set down: a transform only.
            .posed(y: settled ? 0 : 16, scale: settled ? 1 : 0.96)
            .onAppear {
                guard !shown else { return }
                // No cascade under UI tests: screenshots must never catch a card half-way in.
                if LaunchOptions.holdsStill || reduceMotion || waiting {
                    shown = true
                } else {
                    withAnimation(.spring(duration: 0.55, bounce: 0.2).delay(delay)) { shown = true }
                }
            }
    }
}

/// Sinks a little when pressed and springs back with a small bounce when let go.
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        PressScale(label: configuration.label, isPressed: configuration.isPressed)
    }
}

/// The bounce of a pressed button, scoped to the scale alone: whatever the tap changes inside the button (a chip
/// that lights up, a tile that unlocks) keeps its own animation instead of inheriting the springy release.
private struct PressScale<Label: View>: View {
    let label: Label
    let isPressed: Bool
    @Environment(\.motionSpeed) private var speed

    var body: some View {
        let animation = isPressed ? Animation.snappy(duration: 0.14) : .spring(duration: 0.4, bounce: 0.45)
        label.animation(speed.adjust(animation)) { $0.posed(scale: isPressed ? 0.95 : 1) }
    }
}

/// For buttons whose glass is drawn by a `GlassGroup` (game tiles, name chips, the duels). The container moves
/// each pane along with its button but never resizes it: shrunk like `PressableStyle`, the button would leave the edge of
/// its own glass sticking out behind it. These sink a little and light up from inside instead (`glassKeyLight`), like a key
/// of glass.
struct GlassKeyStyle: ButtonStyle {
    /// How far it sinks.
    static let depth: CGFloat = 3

    /// A key whose glass lies under it, in a layer of its own, stays where it is: what gives way is what it says (`givesWayToTheFinger`).
    var sinks = true

    func makeBody(configuration: Configuration) -> some View {
        GlassKey(label: configuration.label, isPressed: configuration.isPressed, sinks: sinks)
    }
}

private struct GlassKey<Label: View>: View {
    let label: Label
    let isPressed: Bool
    let sinks: Bool
    @State private var press = GlassKeyPress()
    @Environment(\.motionSpeed) private var speed

    var body: some View {
        // Down at once; back up with a little bounce.
        let animation = isPressed ? Animation.snappy(duration: 0.12) : .spring(duration: 0.42, bounce: 0.45)
        label
            .asMeasured()
            .environment(\.glassKey, press)
            .onChange(of: isPressed) { press.isDown = isPressed }
            .animation(speed.adjust(animation)) { $0.offset(y: isPressed && sinks ? GlassKeyStyle.depth : 0) }
    }
}

extension View {
    /// The light a `GlassKeyStyle` turns on inside the pane while a finger is on it. It goes right before `glassPane`: laid
    /// over the glass by the button, the container would draw it under the pane. Anywhere else than on a key it does nothing.
    func glassKeyLight(in shape: some Shape) -> some View {
        overlay { KeyLight(shape: shape) }
    }

    /// What is written on a key whose glass can't sink (`GlassKeyStyle.sinks`): it goes in a little under the finger, and comes back out with a bounce.
    func givesWayToTheFinger() -> some View { modifier(KeyFace()) }
}

private struct KeyFace: ViewModifier {
    @Environment(\.glassKey) private var key
    @Environment(\.motionSpeed) private var speed

    func body(content: Content) -> some View {
        let pressed = key?.isDown == true
        content.animation(speed.adjust(pressed ? .snappy(duration: 0.12) : .spring(duration: 0.42, bounce: 0.45))) {
            $0.posed(scale: pressed ? 0.92 : 1)
        }
    }
}

private struct KeyLight<S: Shape>: View {
    let shape: S
    @Environment(\.glassKey) private var key
    @Environment(\.motionSpeed) private var speed

    var body: some View {
        if let key {
            let pressed = key.isDown
            // There is one in every tile of the home and in every name: it only exists while a finger needs it.
            ZStack {
                if pressed {
                    // White light on the night, a soft shade on the light page.
                    shape.fill(Color.primary.opacity(0.13)).transition(.opacity)
                }
            }
            .animation(speed.adjust(pressed ? .snappy(duration: 0.12) : .easeOut(duration: 0.3)), value: pressed)
            .allowsHitTesting(false)
        }
    }
}

/// Feedback generators are created once and kept prepared, so every vibration fires with no latency.
@MainActor
enum Haptics {
    /// Read once and kept in step by Ajustes → Vibraciones: the bomb and the roulette ask on every tick.
    static var enabled = UserDefaults.standard.object(forKey: "haptics") as? Bool ?? true

    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let medium = UIImpactFeedbackGenerator(style: .medium)
    private static let heavy = UIImpactFeedbackGenerator(style: .heavy)
    private static let rigid = UIImpactFeedbackGenerator(style: .rigid)
    private static let selection = UISelectionFeedbackGenerator()
    private static let notification = UINotificationFeedbackGenerator()

    static func tap(_ style: UIImpactFeedbackGenerator.FeedbackStyle = .light) {
        guard enabled else { return }
        let generator: UIImpactFeedbackGenerator = switch style {
        case .heavy: heavy
        case .medium: medium
        case .rigid: rigid
        default: light
        }
        generator.impactOccurred()
        generator.prepare()
    }

    /// Short crisp tick (roulette segments, bomb fuse).
    static func tick(intensity: CGFloat = 0.6) {
        guard enabled else { return }
        rigid.impactOccurred(intensity: intensity)
        rigid.prepare()
    }

    static func select() {
        guard enabled else { return }
        selection.selectionChanged()
        selection.prepare()
    }

    static func success() {
        guard enabled else { return }
        notification.notificationOccurred(.success)
        notification.prepare()
    }

    static func warning() {
        guard enabled else { return }
        notification.notificationOccurred(.warning)
        notification.prepare()
    }

    static func boom() {
        guard enabled else { return }
        notification.notificationOccurred(.error)
        heavy.impactOccurred(intensity: 1)
        heavy.prepare()
    }

    /// Call when a screen with frequent feedback appears. Waking the motor up takes the main thread a moment, so it waits
    /// for the screen to be in place: while a game grows out of its tile, every frame counts.
    static func prepare() {
        guard enabled else { return }
        Task {
            try? await Task.sleep(for: .milliseconds(600))
            // All of them: each one is made the first time it is needed, and that must not be the tap that opens a game.
            for impact in [light, medium, heavy, rigid] { impact.prepare() }
            selection.prepare()
            notification.prepare()
        }
    }
}

// MARK: - Motion

/// Something seen a little further off, or bigger, or smaller: on its way in or out, under a finger, inside a lens. All in one, and
/// only its drawing (`ignoredByLayout()`, see `PageShift`).
struct PoseEffect: GeometryEffect {
    var x: CGFloat
    var y: CGFloat
    /// How many times its own size, across and down.
    var stretch: CGSize

    init(x: CGFloat = 0, y: CGFloat = 0, stretch: CGSize = CGSize(width: 1, height: 1)) {
        self.x = x
        self.y = y
        self.stretch = stretch
    }

    init(x: CGFloat = 0, y: CGFloat = 0, scale: CGFloat) {
        self.init(x: x, y: y, stretch: CGSize(width: scale, height: scale))
    }

    nonisolated var animatableData: AnimatablePair<AnimatablePair<CGFloat, CGFloat>, AnimatablePair<CGFloat, CGFloat>> {
        get { AnimatablePair(AnimatablePair(x, y), AnimatablePair(stretch.width, stretch.height)) }
        set {
            x = newValue.first.first
            y = newValue.first.second
            stretch = CGSize(width: newValue.second.first, height: newValue.second.second)
        }
    }

    nonisolated func effectValue(size: CGSize) -> ProjectionTransform {
        // It grows and shrinks around its centre.
        ProjectionTransform(CGAffineTransform(a: stretch.width, b: 0, c: 0, d: stretch.height,
                                              tx: x + size.width * (1 - stretch.width) / 2, ty: y + size.height * (1 - stretch.height) / 2))
    }
}

extension View {
    /// Somewhere else and bigger or smaller, only in its drawing. For what moves: whatever is on it does not have to be told on every frame, and
    /// its words keep the room they asked for (`asMeasured`).
    func posed(x: CGFloat = 0, y: CGFloat = 0, scale: CGFloat = 1) -> some View {
        asMeasured().modifier(PoseEffect(x: x, y: y, scale: scale).ignoredByLayout())
    }

    func posed(stretch: CGSize) -> some View {
        modifier(PoseEffect(stretch: stretch).ignoredByLayout())
    }
}

/// One face of a card turned over around the vertical axis. Two of them turn together, half a turn apart, and each is
/// seen only while it faces the table: the old card goes edge-on and the new one comes round, like a real card.
struct FlipEffect: GeometryEffect {
    var angle: Double
    /// From here on, in degrees, it faces away.
    nonisolated static let edge = 89.5

    nonisolated var animatableData: Double {
        get { angle }
        set { angle = newValue }
    }

    nonisolated func effectValue(size: CGSize) -> ProjectionTransform {
        guard angle != 0 else { return ProjectionTransform() }
        // Facing away there is nothing of it to see: it waits far from the screen. Not edge-on, where it would be just as thin: a
        // turn of exactly 90° cannot be undone, and SwiftUI draws whatever has one flat and whole, as if it had none.
        guard abs(angle) < Self.edge else { return ProjectionTransform(CGAffineTransform(translationX: 100_000, y: 0)) }
        var card = CATransform3DIdentity
        card.m34 = -0.5 / max(size.width, size.height, 1)
        card = CATransform3DRotate(card, CGFloat(angle * .pi / 180), 0, 1, 0)
        card = CATransform3DTranslate(card, -size.width / 2, -size.height / 2, 0)
        return ProjectionTransform(card)
            .concatenating(ProjectionTransform(CGAffineTransform(translationX: size.width / 2, y: size.height / 2)))
    }
}

/// Horizontal shake for impacts (bomb explosion). `shakes` animates from n to n+1.
struct ShakeEffect: GeometryEffect {
    var shakes: CGFloat
    var amplitude: CGFloat = 12

    nonisolated var animatableData: CGFloat {
        get { shakes }
        set { shakes = newValue }
    }

    nonisolated func effectValue(size: CGSize) -> ProjectionTransform {
        let progress = shakes - shakes.rounded(.down)
        let damping = 1 - progress
        let x = sin(progress * .pi * 8) * amplitude * damping
        return ProjectionTransform(CGAffineTransform(translationX: x, y: 0))
    }
}

/// Moves a whole page sideways: so many points, or so many times its own width.
///
/// Always with `ignoredByLayout()`: only the drawing moves. With `offset` or `move(edge:)` everything on the page is told on
/// every frame that it is somewhere else (each pane of glass, each tile that watches whether it can be seen, each geometry
/// reader), and the main thread works out the whole page again, over and over, to find it exactly as it was.
struct PageShift: GeometryEffect {
    var points: CGFloat = 0
    var widths: CGFloat = 0

    nonisolated var animatableData: AnimatablePair<CGFloat, CGFloat> {
        get { AnimatablePair(points, widths) }
        set {
            points = newValue.first
            widths = newValue.second
        }
    }

    nonisolated func effectValue(size: CGSize) -> ProjectionTransform {
        ProjectionTransform(CGAffineTransform(translationX: points + size.width * widths, y: 0))
    }

    /// Where a section of the home waits while the other one shows, in the order of the picker: Normal on the left, Hot on the
    /// right. Off screen on the widest iPhone.
    nonisolated static func offScreen(_ mode: PartyMode) -> CGFloat { mode == .hot ? 460 : -460 }
}

extension Animation {
    /// One page for the next: quick to start, settling softly, with no bounce, like a page turned by hand.
    static let page = Animation.spring(duration: 0.48, bounce: 0)

    /// The lens of a picker on its way to another option. It lands with a little life, but it hardly goes past its place: at
    /// either end of the track there is only a finger's breadth before the edge of the screen.
    static let lens = Animation.spring(duration: 0.42, bounce: 0.22)
}
