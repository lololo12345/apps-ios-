import SwiftUI
import UIKit

/// Frame shared by every game: glowing background, glass top bar (close, title, how to play)
/// and a bottom area for the controls.
struct GameScaffold<Content: View, Controls: View>: View {
    let game: GameKind
    let mode: PartyMode
    /// A round is at stake. iOS closes a screen that has grown out of a tile with a swipe down or a pinch, and the phone goes
    /// from hand to hand: meanwhile only ✕ closes the game, and the edges of the screen ask twice.
    var locked = false
    @ViewBuilder let content: Content
    @ViewBuilder let controls: Controls

    @Environment(\.dismiss) private var dismiss
    @Environment(\.calmMotion) private var calmMotion
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(PartySession.self) private var session
    @State private var showRules = false

    var body: some View {
        let colors = game.gradient(for: mode)
        ZStack {
            NightBackground(colors: colors)
            // Everything in a game is centred, and so is a sentence that only takes two lines with big text. What reads from the left
            // (a list of rules, something being written) says so.
            VStack(spacing: 0) {
                // One container: the three pieces of glass are drawn in a single pass. Its spacing is smaller than
                // the gap between them, so they never melt into each other.
                GlassGroup(spacing: 6) {
                    HStack(spacing: 12) {
                        Button {
                            dismiss()
                        } label: {
                            Image(systemName: "xmark").font(.headline).frame(width: 24, height: 24)
                        }
                        .buttonStyle(.glass)
                        .buttonBorderShape(.circle)
                        .accessibilityLabel("Salir del juego")
                        .accessibilityIdentifier("game.close")

                        Spacer()
                        HStack(spacing: 8) {
                            GameBarIcon(game: game)
                            Text(game.barTitle)
                                .lineLimit(1)
                                // The longest one with the flame of Hot, in the biggest of the usual sizes: any less and it was cut.
                                .minimumScaleFactor(0.6)
                            if mode == .hot {
                                // It burns when the game opens and rests longer than elsewhere: it's there all night.
                                LivingFlame(ink: Neon.crimson, rest: 8)
                            }
                        }
                        .font(.headline)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 9)
                        // Glass tinted with the game's own colour.
                        .glassPane((colors.first ?? Neon.violet).opacity(0.18), in: .capsule)
                        // VoiceOver reads the full name, even where the bar shows a shorter one.
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(mode == .hot ? "\(game.title), modo Hot" : game.title)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("game.title")
                        Spacer()

                        Button {
                            showRules = true
                        } label: {
                            Image(systemName: "questionmark").font(.headline).frame(width: 24, height: 24)
                                .iconMotion(.pop, trigger: showRules)
                        }
                        .buttonStyle(.glass)
                        .buttonBorderShape(.circle)
                        .accessibilityLabel("Cómo se juega")
                    }
                }
                // It stops growing at the biggest of the usual sizes, like the iPhone's own bars: from there on the name of the game was
                // cut («Más pr…»), and it is the card that has to be big.
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                .padding(.horizontal, Metrics.gutter)
                .padding(.top, 8)

                content
                    .modifier(FitsBetween(tight: session.shortWindow || typeSize >= .xxLarge))
                    .padding(.horizontal, Metrics.gutter)

                controls
                    .padding(.horizontal, Metrics.gutter)
                    .padding(.bottom, 12)
                    .transition(.controls(calm: calmMotion))
            }
            .multilineTextAlignment(.center)
        }
        // Close and help buttons take the game's own colour instead of the app's violet.
        .tint((colors.first ?? Neon.violet).ink)
        .sheet(isPresented: $showRules) {
            RulesSheet(game: game, colors: colors, lexicon: session.lexicon, roundSeconds: session.roundLength.rawValue)
                .presentationDetents([.medium, .large])
        }
        .interactiveDismissDisabled(locked)
        .defersSystemGestures(on: locked ? .all : [])
        // Ajustes → Pantalla siempre encendida: the phone never locks in the middle of a round. Told to the system once the
        // game is in place: nothing else runs while it grows out of its tile.
        .task {
            guard session.keepAwake else { return }
            try? await Task.sleep(for: .milliseconds(600))
            if !Task.isCancelled { UIApplication.shared.isIdleTimerDisabled = true }
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
    }
}

/// The space between the title and the buttons of a game. What goes in it never pushes them away: the title would end up behind the
/// clock and the buttons off the screen. Where it could happen to need more than there is (`tight`: a small iPhone, or big text), it is
/// drawn as much smaller as it takes.
private struct FitsBetween: ViewModifier {
    let tight: Bool

    func body(content: Content) -> some View {
        Group {
            if tight {
                content.asMeasured().visualEffect { content, proxy in
                    // It lies in the middle: as much as it sticks out above, it does below.
                    let place = proxy.frame(in: .named(playSpace))
                    return content.scaleEffect(min(1, 1 + 2 * place.minY / max(1, place.height)))
                }
            } else {
                content
            }
        }
        .frame(maxWidth: .infinity, minHeight: 0, maxHeight: .infinity)
        .coordinateSpace(.named(playSpace))
    }
}

private let playSpace = "game.play"

/// The game's icon in the bar, which follows the game: it makes its gesture when the game opens and when something
/// happens (the turn passes, someone drinks or scores), and only if nothing has happened for a good while does it move
/// by itself, now and then, as a reminder. A view of its own: the turn and the tally redraw this icon, not the game.
private struct GameBarIcon: View {
    let game: GameKind
    @Environment(PartySession.self) private var session
    @Environment(\.motionSpeed) private var speed
    @State private var plays = 0
    @State private var dozing = false

    private struct Beat: Equatable {
        let turn: Int
        let sips: Int
    }

    var body: some View {
        let beat = Beat(turn: session.turn.current, sips: session.ledger.total)
        LivingIcon(symbol: game.symbol, gesture: game.iconMotion, plays: plays)
            .onChange(of: beat) { plays += 1 }
            // Says hello once the tile has finished growing into the game.
            .task { if (try? await Task.sleep(for: .seconds(0.75 / speed.symbolSpeed))) != nil { plays += 1 } }
            .modifier(IdleClock(gesture: game.iconMotion, rest: 9, active: dozing, plays: $plays))
            // Every beat wakes it up; after 20 quiet seconds it starts dozing off.
            .task(id: beat) {
                dozing = false
                guard (try? await Task.sleep(for: .seconds(20))) != nil else { return }
                dozing = true
            }
    }
}

struct RulesSheet: View {
    let game: GameKind
    let colors: [Color]
    let lexicon: Lexicon
    var roundSeconds = 60

    var body: some View {
        // Scrolls when the rules are long (El Impostor) or the text is big, instead of being cut at half height.
        ScrollView {
            content
                .padding(24)
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDragIndicator(.visible)
        .presentationBackground(Neon.surface)
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label(game.title, systemImage: game.symbol)
                .font(.title2.weight(.bold))
                .gradientText(colors)
            Text(rules)
                .font(.body)
                .foregroundStyle(.quiet)
                .fixedSize(horizontal: false, vertical: true)
            if lexicon.soberMode {
                note("star.fill", "Modo sin alcohol: cada sorbo es un punto en el marcador.")
            }
            note("hand.raised.fill", "Siempre puedes pasar: nadie está obligado a nada.")
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The rules with this group's rounds (Ajustes → Rondas): their seconds and, in En la frente, the words it takes.
    private var rules: String {
        let text = lexicon.adapt(game.howToPlay).replacingOccurrences(of: "60 segundos", with: "\(roundSeconds) segundos")
        guard game == .forehead else { return text }
        let marks = Forehead.marks(seconds: roundSeconds)
        return text.replacingOccurrences(of: "con 6 aciertos", with: "con \(marks.star) aciertos")
            .replacingOccurrences(of: "con menos de 3,", with: "con menos de \(marks.safe),")
    }

    /// Icons in a fixed column, so both notes start at the same place.
    private func note(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Image(systemName: symbol)
                .frame(width: 20)
                .accessibilityHidden(true)
            Text(text)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(.footnote.weight(.semibold))
        .foregroundStyle(.quiet)
    }
}

/// Big prompt card in the middle of the screen.
struct PromptCardView: View {
    let text: String
    let colors: [Color]
    var eyebrow: String?
    /// The game's symbol, drawn big and faint in the corner of the card.
    var symbol: String?

    @Environment(\.largeCards) private var largeCards

    var body: some View {
        VStack(spacing: 16) {
            if let eyebrow {
                Eyebrow(eyebrow, colors: colors)
            }
            WholeWords(text)
                .font(.system(largeCards ? .largeTitle : .title, design: .rounded, weight: .bold))
                .lineSpacing(3)
                .multilineTextAlignment(.center)
                .minimumScaleFactor(0.5)
                .foregroundStyle(.primary.opacity(0.95))
        }
        // Fixed band of heights: short and long cards keep the same footprint, so nothing jumps.
        .frame(maxWidth: .infinity, minHeight: 220, maxHeight: 340)
        .background(alignment: .bottomTrailing) {
            if let symbol {
                CornerSymbol(symbol: symbol, colors: colors, size: 120, strength: 0.09, angle: -12, lean: CGSize(width: 14, height: 16))
            }
        }
        .neonCard(colors, padding: 26, solid: true)
        .overlay { LivingRim(colors: colors) }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("prompt.card")
    }
}

/// The small heading over a card («LE TOCA A ANA»), in the colours of the game or in grey. With a long name it takes two lines.
struct Eyebrow: View {
    let text: String
    var colors: [Color]?
    var alignment: TextAlignment = .center

    init(_ text: String, colors: [Color]? = nil, alignment: TextAlignment = .center) {
        self.text = text
        self.colors = colors
        self.alignment = alignment
    }

    var body: some View {
        let line = Text(text.uppercased())
            .font(.footnote.weight(.heavy))
            .tracking(1.2)
            .multilineTextAlignment(alignment)
        Group {
            if let colors {
                line.gradientText(colors, small: true)
            } else {
                line.foregroundStyle(.quiet)
            }
        }
        // Where the card stays and only its words change («Solo Ana» → «Pista de Ana»).
        .phrase(text)
    }
}

/// The symbol of the game, big and faint, leaning out of the bottom corner of a card or a tile.
struct CornerSymbol: View {
    let symbol: String
    let colors: [Color]
    let size: CGFloat
    let strength: Double
    let angle: Double
    let lean: CGSize

    var body: some View {
        // A badge (the warning sign of the eye of Paranoia) is drawn outside the symbol's own frame: that one stays further
        // in, or it would cross the rim of the card.
        let across = symbol.contains("badge") ? -size * 0.08 : lean.width
        Image(systemName: symbol)
            .font(.system(size: size, weight: .black))
            .gradientText(colors)
            .opacity(strength)
            .rotationEffect(.degrees(angle))
            .offset(x: across, y: lean.height)
            .accessibilityHidden(true)
    }
}

/// The rest of the deck peeking out under the current card. It stays put while cards are dealt on top of it.
struct DeckStack: View {
    let colors: [Color]

    var body: some View {
        ZStack {
            deckCard(rotation: 4, y: 14, opacity: 0.35)
            deckCard(rotation: -3, y: 8, opacity: 0.55)
        }
        .frame(maxWidth: .infinity, minHeight: 220, maxHeight: 340)
        .padding(26)
        .accessibilityHidden(true)
    }

    private func deckCard(rotation: Double, y: CGFloat, opacity: Double) -> some View {
        RoundedRectangle(cornerRadius: Metrics.radius, style: .continuous)
            .fill(Neon.surfaceRaised.opacity(0.9))
            .overlay {
                Rim(colors.map { $0.opacity(0.5) }, in: .rounded(Metrics.radius))
            }
            .rotationEffect(.degrees(rotation))
            .offset(y: y)
            .scaleEffect(0.96)
            .opacity(opacity)
            .allowsHitTesting(false)
    }
}

/// "Bebe 2 sorbos" pill.
struct SipBadge: View {
    let count: Int
    let lexicon: Lexicon
    var prefix: String?

    /// It changes while it is on the screen (the pot of Mayor o menor): the number rolls up like a counter.
    var rolls = false

    var body: some View {
        let text = (prefix.map { $0 + " " } ?? "") + lexicon.sips(count)
        Label {
            if rolls {
                Rolling(text, value: Double(count))
            } else {
                Text(text)
            }
        } icon: {
            // The glass tips (the star of the points twinkles) when the stake changes: the pot of Mayor o menor grows
            // with every hit.
            Image(systemName: lexicon.drinkSymbol)
                .iconMotion(.fitting(lexicon.drinkSymbol), trigger: count)
                .accessibilityHidden(true)
        }
        .font(.subheadline.weight(.bold))
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .glassPane(Neon.amber.opacity(0.25), in: .capsule)
    }
}

/// Multi-select player chips ("¿Quién ha bebido?").
struct PlayerPicker: View {
    let players: [Player]
    @Binding var selection: Set<UUID>
    var single = false
    var accent: Color = Neon.violet

    /// The width of a letter of the chips' font; grows with the iPhone's text size.
    @ScaledMetric(relativeTo: .subheadline) private var letter: CGFloat = 8.3
    @Environment(\.dynamicTypeSize) private var typeSize

    /// Chips as wide as the longest name needs (allowing it to shrink a little): three in a row for short names,
    /// fewer when a name is long or the text is big, so no name is ever cut.
    private var narrowest: CGFloat {
        let longest = CGFloat(players.map(\.name.count).max() ?? 0)
        return min(320, max(92, longest * letter * 0.72 + 20))
    }

    var body: some View {
        // Big groups, or the biggest text sizes, scroll inside a fixed area instead of leaving no room for the card.
        if players.count > (typeSize.isAccessibilitySize ? 3 : 8) {
            ScrollView {
                grid.padding(.vertical, 2)
            }
            .frame(maxHeight: 150)
            .scrollIndicators(.visible)
        } else {
            grid
        }
    }

    private var grid: some View {
        EvenGrid(columns: .atLeast(narrowest), spacing: 8) {
            ForEach(players) { player in chip(player) }
        }
        // Their glass lies under all of them, in a layer of its own that never changes. With each name inside its pane, marking one kept the main
        // thread busy on every frame, and with it the card that is dealt just as the names are unmarked (see `GlassPane`).
        .background { panes }
    }

    /// One container for all of them: their glass is drawn in a single pass instead of one per player. Its spacing is smaller than the gap
    /// between chips, so they never melt into each other.
    private var panes: some View {
        GlassGroup(spacing: 4) {
            EvenGrid(columns: .atLeast(narrowest), spacing: 8) {
                ForEach(players) { player in
                    name(of: player).hidden().glassPane(accent.opacity(0.08), in: .capsule)
                }
            }
        }
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func chip(_ player: Player) -> some View {
        let isOn = selection.contains(player.id)
        // Like the big buttons: dark text on a light neon (cyan, lime, amber), white on the deep ones.
        let ink = accent.isBright ? Neon.ink : Color.white
        return Button {
            if single {
                selection = isOn ? [] : [player.id]
            } else if isOn {
                selection.remove(player.id)
            } else {
                selection.insert(player.id)
            }
            Haptics.select()
        } label: {
            // Picked, the game's colour fills the chip and the name turns to its own ink, both painted over the glass and
            // both at once. Glass that changes its tint does it in a flash, and it is not only its own: the others in the
            // container could flash with it.
            ZStack {
                name(of: player)
                    .foregroundStyle(Color.primary)
                    .opacity(isOn ? 0 : 1)
                if isOn {
                    name(of: player)
                        .foregroundStyle(ink)
                        .transition(.opacity)
                }
            }
            .givesWayToTheFinger()
            .background {
                if isOn {
                    Capsule()
                        .fill(accent)
                        .overlay { Capsule().strokeBorder(.white.opacity(0.35), lineWidth: 1) }
                        .transition(.opacity)
                }
            }
            .overlay {
                Capsule()
                    .strokeBorder(Neon.hairline, lineWidth: 0.8)
                    .opacity(isOn ? 0 : 1)
            }
            .glassKeyLight(in: Capsule())
            .motion(.snappy(duration: 0.22), value: isOn)
            // The whole chip, not only the letters.
            .contentShape(.capsule)
        }
        .buttonStyle(GlassKeyStyle(sinks: false))
        .accessibilityLabel(player.name)
        .accessibilityAddTraits(isOn ? .isSelected : [])
        .accessibilityIdentifier("pick.\(player.name)")
    }

    private func name(of player: Player) -> some View {
        Text(player.name)
            .font(.subheadline.weight(.semibold))
            .lineLimit(1)
            .minimumScaleFactor(0.7)
            .padding(.horizontal, 10)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
    }
}

/// «¿Quién ha bebido?»: the name chips and the button under them. The picked names live in here, so tapping a name
/// redraws these controls only, never the card and the rest of the game above them.
struct PickAndContinue: View {
    let players: [Player]
    var accent: Color = Neon.violet
    /// The button's title for the current pick, e.g. «Empate: siguiente» while nobody is picked.
    var title: (Set<UUID>) -> String = { _ in "Siguiente" }
    var requiresPick = false
    var identifier: String
    let onContinue: (Set<UUID>) -> Void

    @State private var selection: Set<UUID> = []

    var body: some View {
        PlayerPicker(players: players, selection: $selection, accent: accent)
        BigButton(title: title(selection), symbol: "arrow.right", tint: accent, waits: requiresPick, identifier: identifier) {
            let picked = selection
            selection = []
            onContinue(picked)
        }
        .disabled(requiresPick && selection.isEmpty)
    }
}

/// Names to pick and the buttons that act on the pick («¿Quién la tenía?», «¿De quién es?»). The pick lives in here:
/// tapping a name redraws these controls only, never the card and the rest of the game above them. It starts empty
/// every time the controls come on screen.
struct PlayerPick<Actions: View>: View {
    let players: [Player]
    var single = false
    var accent: Color = Neon.violet
    @ViewBuilder let actions: (_ pick: Binding<Set<UUID>>) -> Actions

    @State private var selection: Set<UUID> = []

    var body: some View {
        PlayerPicker(players: players, selection: $selection, single: single, accent: accent)
        actions($selection)
    }
}

/// Main call-to-action button.
struct BigButton: View {
    let title: String
    var symbol: String?
    var tint: Color = Neon.violet
    var prominent = true
    /// There is something it may have to wait for: a name to be picked, the wheel to stop (see `WaitingButtonFace`).
    var waits = false
    var identifier: String?
    /// Taps closer together than this are ignored, so a double tap never skips a card or a turn.
    var cooldown: Double = 0.35
    let action: () -> Void
    @State private var taps = 0
    /// It has had to wait at least once: from then on it also carries its label as it looks while it waits.
    @State private var waited = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        Group {
            if waits && prominent {
                Button(action: tap) {
                    WaitingButtonFace(title: title, symbol: symbol, tint: tint, taps: taps)
                }
                .buttonStyle(GlassKeyStyle())
            } else {
                system
            }
        }
        .accessibilityLabel(title)
        .accessibilityIdentifier(identifier ?? title)
    }

    private func tap() {
        guard BigButtonGate.open(cooldown: cooldown) else { return }
        taps += 1
        action()
    }

    /// The system's own glass button.
    private var system: some View {
        Button(action: tap) {
            // The label is there in each of its colours, one over another, and all that changes is which one shows: a colour that
            // turns into another is drawn again on every frame, and from one of ours to the system's the icon goes missing for one.
            ZStack {
                BigButtonLabel(title: title, symbol: symbol, taps: taps, ink: textColor)
                    .opacity(isEnabled ? 1 : 0)
                if waited || !isEnabled {
                    // Dim, the glass loses its colour: the dark text of the light neons would be lost on the night, and the white
                    // of the others on the light page.
                    BigButtonLabel(title: title, symbol: symbol, taps: taps, ink: Color.primary)
                        .opacity(isEnabled ? 0 : 1)
                        .transition(.opacity)
                        .accessibilityHidden(true)
                }
            }
        }
        .modifier(BigButtonStyle(prominent: prominent))
        .tint(tint)
        // Dim while it can't be used.
        .motion(.smooth(duration: 0.22), value: isEnabled)
        .onChange(of: isEnabled, initial: true) { if !isEnabled { waited = true } }
    }

    private var textColor: Color {
        guard prominent else { return tint.ink }
        // Dark text on light neon (lime, cyan, amber): white on them is tiring to read.
        return tint.isBright ? Neon.ink : .white
    }
}

/// A big button that has to wait: a pane of dim glass that lights up in its colour the moment it can be used. The colour is painted
/// over the glass, and comes up with the words in their own ink. The system's button takes on its colour at once, but holds on to the
/// words it had for another third of a second: white on lime, nobody could read them.
private struct WaitingButtonFace: View {
    let title: String
    let symbol: String?
    let tint: Color
    let taps: Int
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        ZStack {
            BigButtonLabel(title: title, symbol: symbol, taps: taps, ink: tint.isBright ? Neon.ink : Color.white)
                .opacity(isEnabled ? 1 : 0)
            // Dim by its colour, not by its opacity: while a game was opening, iOS left that out, and the words went from white to grey in
            // one go at the end.
            BigButtonLabel(title: title, symbol: symbol, taps: taps, ink: Neon.mark.opacity(0.7))
                .opacity(isEnabled ? 0 : 1)
                .accessibilityHidden(true)
        }
        // As tall as the system's.
        .padding(.horizontal, 12)
        .padding(.vertical, 7)
        .background {
            ZStack {
                Capsule().fill(Color.primary.opacity(0.1))
                Capsule().fill(tint).opacity(isEnabled ? 1 : 0)
            }
        }
        .overlay { Rim([.white.opacity(0.4), .white.opacity(0.06)], in: .capsule, from: .top, to: .bottom) }
        .motion(.smooth(duration: 0.22), value: isEnabled)
        .glassKeyLight(in: .capsule)
        .glassPane(in: .capsule)
        .contentShape(.capsule)
    }
}

/// The round «+» at the end of a field. The field is a pane of glass already, so this is only painted (see `GlassPane`). While there is
/// nothing to add it is a faint disc; then its colour comes up. The + turns once for each thing it adds.
struct AddButton: View {
    let tint: Color
    /// How many it has added.
    let added: Int
    let action: () -> Void
    @Environment(\.isEnabled) private var isEnabled

    private static let size: CGFloat = 36
    /// A finger may miss it by this much.
    private static let margin: CGFloat = 5

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle().fill(Neon.hairline)
                plus(Neon.quiet).opacity(isEnabled ? 0 : 0.6)
                Circle().fill(tint).opacity(isEnabled ? 1 : 0)
                plus(tint.isBright ? Neon.ink : Color.white).opacity(isEnabled ? 1 : 0)
            }
            .frame(width: Self.size, height: Self.size)
            .motion(.smooth(duration: 0.22), value: isEnabled)
            .glassKeyLight(in: .circle)
            .padding(Self.margin)
            .contentShape(.circle)
        }
        .buttonStyle(GlassKeyStyle())
        .padding(-Self.margin)
    }

    private func plus(_ ink: Color) -> some View {
        LivingIcon(symbol: "plus", ink: ink, gesture: .turn, plays: added)
    }
}

/// The words of a big button and its icon.
struct BigButtonLabel: View {
    let title: String
    let symbol: String?
    /// Each tap plays the icon's own gesture: the arrow pushes forward, the check stamps, the hand waves.
    let taps: Int
    let ink: Color

    var body: some View {
        ZStack {
            // The room of a whole line: as tall as its neighbour, even if it is the only one whose words had to shrink.
            Text(verbatim: "0").hidden()
            label
        }
        .font(.headline)
        .frame(maxWidth: .infinity)
        .padding(.vertical, 8)
    }

    private var label: some View {
        Label {
            // One line always: a long name («Soy Maximiliano: ver el punto») shrinks a little instead of
            // making one button taller than its neighbour. With big letters on a small iPhone it takes a bit more than a little.
            Text(title)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                // «Elige a quien perdió» gives way to «Bebe 3 sorbos» as a name is picked.
                .phrase(title)
        } icon: {
            if let symbol {
                Group {
                    // «Encender la mecha», «Todos estamos de acuerdo»: the flame on the button is alight.
                    if IconGesture.isFlame(symbol) {
                        LivingFlame(symbol: symbol, ink: ink)
                    } else {
                        LivingIcon(symbol: symbol, ink: ink, gesture: .fitting(symbol), plays: taps)
                    }
                }
                // Some icons are taller than the line of text. They never make their button taller than the one before it: everything
                // above would give a little jump.
                .padding(.vertical, -6)
                // One icon gives way to another as the words do. Left to itself, the system turns the first one into the second, and
                // draws it again on every frame.
                .phrase(symbol)
            }
        }
        // The icon moves over for the new words.
        .motion(.smooth(duration: 0.28), value: title)
        .foregroundStyle(ink)
    }
}

/// Two big buttons side by side («Pasa» and «Ha contestado»): their glass is drawn in one pass. The spacing of the
/// container is well under the gap, so they never melt into each other.
struct ButtonRow<Content: View>: View {
    @ViewBuilder let content: Content
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        GlassGroup(spacing: 4) {
            if typeSize.isAccessibilitySize {
                SideBySideOrStacked(spacing: 10) { content }
            } else {
                HStack(spacing: 10) { content }
            }
        }
    }
}

/// With very large letters: side by side while the words of all the buttons fit without shrinking too much; if not, one over another, and the
/// one that goes on with the game on top, as wherever there are two buttons.
private struct SideBySideOrStacked: Layout {
    let spacing: CGFloat

    /// Words this much smaller than asked for are still bigger than anybody else's.
    private static let least: CGFloat = 0.7

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let gaps = spacing * CGFloat(max(0, subviews.count - 1))
        let width = proposal.width ?? subviews.reduce(gaps) { $0 + $1.sizeThatFits(.unspecified).width }
        let piles = piles(subviews, in: width)
        let each = ProposedViewSize(width: piles ? width : share(of: width, among: subviews.count), height: nil)
        let heights = subviews.map { $0.sizeThatFits(each).height }
        return CGSize(width: width, height: piles ? heights.reduce(gaps, +) : heights.max() ?? 0)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        if piles(subviews, in: bounds.width) {
            let each = ProposedViewSize(width: bounds.width, height: nil)
            var top = bounds.minY
            for button in subviews.reversed() {
                button.place(at: CGPoint(x: bounds.minX, y: top), anchor: .topLeading, proposal: each)
                top += button.sizeThatFits(each).height + spacing
            }
        } else {
            let share = share(of: bounds.width, among: subviews.count)
            for (index, button) in subviews.enumerated() {
                button.place(at: CGPoint(x: bounds.minX + CGFloat(index) * (share + spacing), y: bounds.midY), anchor: .leading,
                             proposal: ProposedViewSize(width: share, height: nil))
            }
        }
    }

    private func share(of width: CGFloat, among count: Int) -> CGFloat {
        max(0, (width - spacing * CGFloat(max(0, count - 1))) / CGFloat(max(1, count)))
    }

    private func piles(_ subviews: Subviews, in width: CGFloat) -> Bool {
        let share = share(of: width, among: subviews.count)
        return subviews.contains { $0.sizeThatFits(.unspecified).width * Self.least > share }
    }
}

/// One clock for every big button. A tap often swaps the button for another one in the same place («¡Aquí!» →
/// «Siguiente»): with a clock per button, the second tap of a double tap would land on the new one and skip the
/// result. Two buttons pressed at once («No la sabe» and «¡La ha dicho!») also count only once.
///
/// Not the clock of the iPhone, that anybody can set: put back an hour with the app open, no button would have listened for an hour.
@MainActor
enum BigButtonGate {
    private static var lastTap: ContinuousClock.Instant?

    static func open(cooldown: Double, now: ContinuousClock.Instant = .now) -> Bool {
        if let lastTap, now - lastTap < .seconds(cooldown) { return false }
        lastTap = now
        return true
    }
}

private struct BigButtonStyle: ViewModifier {
    let prominent: Bool

    func body(content: Content) -> some View {
        if prominent {
            content.buttonStyle(.glassProminent)
        } else {
            content.buttonStyle(.glass)
        }
    }
}

/// A bar that fills up to a part of its width. The whole bar slides in from the left behind a rounded window: a transform, without a
/// layout pass per frame, and its end is always round. Stretched instead, its round ends would be squashed into square ones.
struct FillBar<Fill: ShapeStyle>: View {
    /// How much of it is full (0…1); the change is animated from outside.
    let fraction: Double
    let fill: Fill
    var height: CGFloat = 6

    var body: some View {
        Capsule()
            .fill(fill)
            .modifier(SlideIn(fraction: fraction))
            .clipShape(.capsule)
            .background(Color.primary.opacity(0.08), in: .capsule)
            .frame(height: height)
    }
}

/// Moves a view to the left by the part of its own width that must not be seen yet.
private struct SlideIn: GeometryEffect {
    var fraction: Double

    nonisolated var animatableData: Double {
        get { fraction }
        set { fraction = newValue }
    }

    nonisolated func effectValue(size: CGSize) -> ProjectionTransform {
        // A spring goes a little too far: past the end, a full bar would come away from the left.
        let shown = min(max(fraction, 0), 1)
        return ProjectionTransform(CGAffineTransform(translationX: (shown - 1) * size.width, y: 0))
    }
}

/// Spanish playing card face.
struct SpanishCardView: View {
    let card: SpanishCard
    var size: CGFloat = 170

    private var tint: Color {
        switch card.suit {
        case .oros: Neon.amber
        case .copas: Neon.crimson
        case .espadas: Neon.cyan
        case .bastos: Neon.lime
        }
    }

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.1, style: .continuous)
                .fill(Color(hex: 0xFBF7EE))
            RoundedRectangle(cornerRadius: size * 0.1, style: .continuous)
                .strokeBorder(tint, lineWidth: 4)
                .padding(6)
            VStack(spacing: 4) {
                Text(card.shortRank)
                    .font(.system(size: size * 0.42, weight: .black, design: .rounded))
                    .foregroundStyle(Color(hex: 0x1A1726))
                Text(card.suit.glyph)
                    .font(.system(size: size * 0.24))
                Text(card.rankName.uppercased())
                    .font(.system(size: size * 0.08, weight: .heavy, design: .rounded))
                    .tracking(1)
                    .foregroundStyle(Color(hex: 0x1A1726).opacity(0.6))
            }
        }
        .frame(width: size, height: size * 1.45)
        // Glow as a gradient, not a shadow: the card flips in 3D and a blurred shadow would be redrawn every frame.
        .background { CardLight(tint: tint, strength: 0.5, size: size) }
        .accessibilityElement()
        .accessibilityLabel(card.fullName)
    }
}

/// The back of the same deck: a club on a panel in the game's colours. It has the size and the outline of `SpanishCardView`,
/// which it turns into when the first card is drawn.
struct CardBackView: View {
    let colors: [Color]
    var size: CGFloat = 170

    var body: some View {
        let tint = colors.first ?? Neon.cyan
        let panel = RoundedRectangle(cornerRadius: size * 0.07, style: .continuous)
        ZStack {
            RoundedRectangle(cornerRadius: size * 0.1, style: .continuous)
                .fill(Color(hex: 0xFBF7EE))
            panel
                .fill(LinearGradient(colors: colors.map { $0.mix(with: Neon.ink, by: 0.55) }, startPoint: .topLeading, endPoint: .bottomTrailing))
                .overlay { CardLattice().stroke(.white.opacity(0.13), lineWidth: 1).clipShape(panel) }
                .overlay { panel.strokeBorder(tint.opacity(0.75), lineWidth: 1.5) }
                .padding(size * 0.06)
            Image(systemName: "suit.club.fill")
                .font(.system(size: size * 0.4))
                // Light in both modes, like the panel under it, which is always dark.
                .iconInk(LinearGradient(colors: colors.map { $0.mix(with: .white, by: 0.35) }, startPoint: .leading, endPoint: .trailing))
                // The club turns over now and then, like the cards about to come out.
                .idleIconMotion(.flip, rest: 2.6)
        }
        .frame(width: size, height: size * 1.45)
        .background { CardLight(tint: tint, strength: 0.4, size: size) }
        .accessibilityHidden(true)
    }
}

/// The light around a playing card, in the colour of its suit (or of the game, while it shows its back).
private struct CardLight: View {
    let tint: Color
    let strength: Double
    let size: CGFloat

    var body: some View {
        SoftLight(colors: [tint.opacity(strength), tint.opacity(strength * 0.3)], core: 0.2)
            .padding(.horizontal, -size * 0.4)
            .padding(.vertical, -size * 0.32)
            .offset(y: 8)
    }
}

/// The crossed lines printed on the back of a card.
private struct CardLattice: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let step: CGFloat = 13
        var x = -rect.height
        while x < rect.width {
            path.move(to: CGPoint(x: rect.minX + x, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.minX + x + rect.height, y: rect.maxY))
            path.move(to: CGPoint(x: rect.minX + x + rect.height, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.minX + x, y: rect.maxY))
            x += step
        }
        return path
    }
}

/// Glossy round badge with a symbol over a neon gradient (game tiles, stats).
/// Plain shapes, not glass: tiles that open a game with the zoom transition must not carry `glassEffect`.
struct NeonBadge: View {
    let symbol: String
    let colors: [Color]
    var size: CGFloat = 46
    /// The icon's own gesture, played by itself now and then (`idleRest` seconds apart). Without one it keeps still
    /// (flames always flicker).
    var motion: IconGesture?
    var idleRest: Double = 8
    /// How long it waits before its first gesture: neighbours wake up one after another, in a wave.
    var startDelay: Double = 0.6
    /// Plays `motion` each time the home screen's conductor says so, instead of on its own clock.
    var cue: IconConductor.Cue?
    @Environment(\.glassKey) private var key
    @Environment(\.motionSpeed) private var speed

    var body: some View {
        // Under the finger it gives way; let go, it springs back.
        let pressed = key?.isDown == true
        let press = pressed ? Animation.snappy(duration: 0.12) : .spring(duration: 0.5, bounce: 0.55)
        BadgeIcon(symbol: symbol, size: size, motion: motion, idleRest: idleRest, startDelay: startDelay, cue: cue)
            .frame(width: size, height: size)
            .background { IconPlate(.badge, side: size, colors: colors) }
            .animation(speed.adjust(press)) { $0.posed(scale: pressed ? 0.86 : 1) }
            .accessibilityHidden(true)
    }
}

/// The symbol of a badge. A view of its own: a gesture redraws the symbol, never the lights of the badge around it.
private struct BadgeIcon: View {
    let symbol: String
    let size: CGFloat
    let motion: IconGesture?
    let idleRest: Double
    let startDelay: Double
    let cue: IconConductor.Cue?

    var body: some View {
        if let motion, let cue {
            // On its tile, inside the glass: the system moves it.
            living(motion, plays: cue.plays)
        } else if IconGesture.isFlame(symbol) {
            Burning { living(.flicker, plays: $0) }
        } else if let motion {
            icon.idleIconMotion(motion, rest: idleRest, delay: startDelay)
        } else {
            icon
        }
    }

    private func living(_ gesture: IconGesture, plays: Int) -> some View {
        LivingSymbol(symbol: symbol, size: size * 0.44, weight: .bold, ink: .white, shadow: true, gesture: gesture, plays: plays)
    }

    private var icon: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.44, weight: .bold))
            .iconInk(Color.white)
            // A dark copy one point lower instead of a shadow: same look, no blur pass while tiles scroll and scale.
            .background {
                Image(systemName: symbol)
                    .font(.system(size: size * 0.44, weight: .bold))
                    .iconInk(Color.black.opacity(0.2))
                    .offset(y: 1)
            }
    }
}

/// Number + label in a small neon tile ("4 · Jugadores"), or a name. The number rolls when it changes.
struct StatTile: View {
    let value: String
    let label: String
    let symbol: String
    let colors: [Color]
    /// Its colours in Hot, from the moment they may be needed (see `TwoToneCard`).
    var hotColors: [Color]?
    var hot = false
    /// A shorter value for when the whole one doesn't fit («Maximiliano» for «Maximiliano José»).
    var compactValue: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            line(Self.iconFont) {
                ZStack {
                    icon(colors).opacity(hot ? 0 : 1)
                    if let hotColors { icon(hotColors).opacity(hot ? 1 : 0) }
                }
                // Plays when its number changes: someone joins, drinks, or it's someone else's turn.
                .iconMotion(.fitting(symbol), trigger: value)
                .accessibilityHidden(true)
            }
            line(Self.valueFont) {
                if let number = Int(value) {
                    Rolling(number)
                } else {
                    // At its full size whenever it fits; only then the short one, and only a long name that has no short one shrinks.
                    ViewThatFits(in: .horizontal) {
                        name(value)
                        if let compactValue { name(compactValue) }
                        name(compactValue ?? value).minimumScaleFactor(0.5)
                    }
                    .phrase(value)
                }
            }
            .font(Self.valueFont)
            .monospacedDigit()
            Text(label)
                .font(.caption.weight(.semibold))
                .foregroundStyle(.quiet)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        // A third of the screen is all it has: with bigger letters than these, «Jugadores» would be cut.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
        .frame(maxWidth: .infinity, alignment: .leading)
        .modifier(TwoToneCard(colors: colors, otherColors: hotColors, showsOther: hot, radius: 18, padding: 12, glow: 0.10))
        .motion(.smooth(duration: 0.3), value: hot)
        .accessibilityElement(children: .combine)
        // VoiceOver goes round the tile, not round the light it gives off, which reaches over its neighbours.
        .contentShape(.accessibility, RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private static let iconFont = Font.subheadline.weight(.bold)
    private static let valueFont = Font.system(.title3, design: .rounded, weight: .heavy)

    /// A line as tall as its font, whatever goes in it: some symbols are taller than others and a long name has to shrink, but
    /// the three tiles are always the same height, with what they say on the same line.
    private func line<Line: View>(_ font: Font, @ViewBuilder _ content: () -> Line) -> some View {
        Text(verbatim: "0").font(font).hidden()
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: Alignment(horizontal: .leading, vertical: .firstTextBaseline)) { content() }
    }

    private func icon(_ colors: [Color]) -> some View {
        Image(systemName: symbol)
            .font(Self.iconFont)
            .gradientText(colors)
            // Sips turn into points: the star comes in over the drop.
            .id(symbol)
            .transition(.opacity)
    }

    private func name(_ text: String) -> some View {
        Text(text).lineLimit(1)
    }
}
