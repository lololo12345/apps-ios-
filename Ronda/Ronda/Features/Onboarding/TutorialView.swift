import SwiftUI

/// «Cómo se juega»: five pages that slide sideways, like the iPhone's own welcome screens. Shown once, between the
/// age question and the player list, and again whenever someone opens it from Ajustes → Ayuda.
///
/// Smooth by construction: the pages are a paging scroll view (the system moves them, at the display's full rate),
/// their depth effect is a scroll transition (offset and scale only, nothing laid out again), and everything around them (the
/// lights behind, the dots, the button) goes from the colours of one page to those of the next with the finger, painted one over
/// another so that only opacities change. The little scene on each page only plays while that page is on screen, and every page is
/// ready before anybody gets to it.
struct TutorialView: View {
    /// «Saltar» the first time; «Cerrar» from Ajustes.
    var skipTitle = "Saltar"
    /// «¡A jugar!» on the last page, and the skip button.
    let finish: @MainActor () -> Void

    @Environment(PartySession.self) private var session
    @State private var place = TutorialPlace()
    /// The page the scroll view is on, or is going to.
    @State private var page: Int? = 0
    /// Pages already made: the first one comes in alone, and the rest follow as soon as it has settled, one at a time.
    @State private var made = 1

    var body: some View {
        let lexicon = session.lexicon
        let canUseHot = session.canUseHot
        let playing = place.rest
        ZStack {
            TutorialLights(place: place, made: made)

            VStack(spacing: 0) {
                TutorialSkip(place: place, title: skipTitle, action: finish)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .padding(.horizontal, Metrics.gutter)
                    .frame(height: 48)

                ScrollView(.horizontal) {
                    HStack(spacing: 0) {
                        ForEach(TutorialStep.allCases) { item in
                            // A page still to be made keeps its place: the dots can go anywhere from the start.
                            ZStack {
                                if item.rawValue < made {
                                    TutorialPage(step: item, active: item.rawValue == playing, lexicon: lexicon, canUseHot: canUseHot)
                                }
                            }
                            .containerRelativeFrame(.horizontal)
                            .id(item.rawValue)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.paging)
                .scrollPosition(id: $page)
                .scrollIndicators(.hidden)
                .onScrollGeometryChange(for: CGFloat.self) { geometry in
                    geometry.contentOffset.x / max(geometry.containerSize.width, 1)
                } action: { _, way in
                    place.moved(to: way)
                }
                // Someone in a hurry: the page the finger is heading for is made now.
                .onScrollPhaseChange { _, phase in
                    if phase != .idle { make(place.page + 1) }
                }

                VStack(spacing: 18) {
                    PageDots(place: place) { go(to: $0) }
                    TutorialButton(place: place, next: { go(to: place.page + 1) }, finish: finish)
                }
                .padding(.horizontal, Metrics.gutter)
                .padding(.bottom, 12)
            }
        }
        .task {
            let all = TutorialStep.allCases.count
            guard made < all, (try? await Task.sleep(for: .milliseconds(600))) != nil else { return }
            while made < all, !Task.isCancelled {
                made += 1
                try? await Task.sleep(for: .milliseconds(40))
            }
        }
    }

    private func go(to index: Int) {
        guard TutorialStep.allCases.indices.contains(index) else { return }
        make(index)
        withAnimation(.smooth(duration: 0.45)) { page = index }
    }

    /// The pages up to this one, if any is still to be made.
    private func make(_ index: Int) {
        let wanted = min(index + 1, TutorialStep.allCases.count)
        if made < wanted { made = wanted }
    }
}

/// Where the pages are, moved by the finger or by «Siguiente». Only what goes from the colours of one page to those of the next
/// follows it all the way; the rest of the screen finds out when another page takes over, or when one comes to rest.
@MainActor @Observable
final class TutorialPlace: SaidTwice {
    /// 0 on the first page, 1 on the second one, and everything in between on the way from one to the other.
    private(set) var way: CGFloat = 0 { didSet { said(\.way) } }
    /// The page that takes up most of the screen.
    private(set) var page = 0 { didSet { said(\.page) } }
    /// The last one that came to rest.
    private(set) var rest = 0 { didSet { said(\.rest) } }
    /// How dark the words on the button are: 1 on the light neons, 0 (white) on the deep ones. They change in the middle of the
    /// way, together with the colour under them.
    private(set) var ink: CGFloat { didSet { said(\.ink) } }
    /// How much of the last page is in: «Saltar» goes away with it.
    private(set) var end: CGFloat = 0 { didSet { said(\.end) } }

    private static let last = TutorialStep.allCases.count - 1
    /// The pages whose colour asks for dark words on it.
    private static let bright = TutorialStep.allCases.map(\.colors[0].isBright)

    init() { ink = Self.ink(at: 0) }

    var isLast: Bool { page == Self.last }

    func moved(to way: CGFloat) {
        let way = min(max(way, 0), CGFloat(Self.last))
        guard way != self.way else { return }
        self.way = way
        let ink = Self.ink(at: way), end = share(of: Self.last)
        if ink != self.ink { self.ink = ink }
        if end != self.end { self.end = end }
        let nearest = Int(way.rounded())
        if nearest != page {
            page = nearest
            Haptics.select()
        }
        // A point short of it is close enough: its scene can start.
        if nearest != rest, abs(way - CGFloat(nearest)) < 0.003 { rest = nearest }
    }

    /// How much of a page's colours lies over those of the page before: none until the pages set off for it, all of it once there.
    func share(of index: Int) -> CGFloat {
        min(max(way - CGFloat(index - 1), 0), 1)
    }

    private static func ink(at way: CGFloat) -> CGFloat {
        let from = min(Int(way), last), to = min(from + 1, last)
        guard bright[from] != bright[to] else { return bright[from] ? 1 : 0 }
        let part = min(max((way - CGFloat(from) - 0.3) / 0.4, 0), 1)
        return bright[to] ? part : 1 - part
    }
}

/// The lights of every page, one over another: each one covers the ones before it as its page comes in.
private struct TutorialLights: View {
    let place: TutorialPlace
    /// The pages that have been made: the nights of the rest can wait too.
    let made: Int

    var body: some View {
        ZStack {
            ForEach(TutorialStep.allCases.prefix(made)) { step in
                NightBackground(colors: step.colors)
                    // Under a night that covers it whole there is nothing of it to draw.
                    .opacity(place.share(of: step.rawValue + 1) < 1 ? place.share(of: step.rawValue) : 0)
            }
        }
    }
}

/// «Saltar», which goes away as the last page comes in: there is nothing left to skip.
private struct TutorialSkip: View {
    let place: TutorialPlace
    let title: String
    let action: @MainActor () -> Void

    var body: some View {
        let gone = place.end
        Button(title, action: action)
            .font(.subheadline.weight(.semibold))
            .buttonStyle(.glass)
            .preparesNextPage()
            .scaleEffect(1 - gone * 0.4)
            .opacity(1 - gone)
            .disabled(gone > 0.5)
            .accessibilityIdentifier("tutorial.skip")
    }
}

/// «Siguiente» and, on the last page, «¡A jugar!»: as big as any other big button, but its colour goes along with the pages. Each
/// page's lies over the one before it, and the words are there in dark and in white.
private struct TutorialButton: View {
    let place: TutorialPlace
    let next: @MainActor () -> Void
    let finish: @MainActor () -> Void
    @State private var taps = 0

    var body: some View {
        let last = place.isLast
        let title = last ? "¡A jugar!" : "Siguiente"
        Button {
            guard BigButtonGate.open(cooldown: 0.35) else { return }
            taps += 1
            if last {
                Haptics.success()
                finish()
            } else {
                next()
            }
        } label: {
            TutorialButtonWords(place: place, title: title, symbol: last ? "party.popper.fill" : "arrow.right", taps: taps)
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background { TutorialTint(place: place) }
                .glassKeyLight(in: .capsule)
                .glassPane(in: .capsule)
                .contentShape(.capsule)
        }
        .buttonStyle(GlassKeyStyle())
        .preparesNextPage(when: last)
        .accessibilityLabel(title)
        .accessibilityIdentifier(last ? "tutorial.start" : "tutorial.next")
    }
}

private struct TutorialButtonWords: View {
    let place: TutorialPlace
    let title: String
    let symbol: String
    let taps: Int

    var body: some View {
        let ink = place.ink
        ZStack {
            BigButtonLabel(title: title, symbol: symbol, taps: taps, ink: .white)
                .opacity(1 - ink)
            BigButtonLabel(title: title, symbol: symbol, taps: taps, ink: Neon.ink)
                .opacity(ink)
        }
    }
}

private struct TutorialTint: View {
    let place: TutorialPlace

    var body: some View {
        ZStack {
            ForEach(TutorialStep.allCases) { step in
                Capsule()
                    .fill(step.colors[0])
                    .opacity(place.share(of: step.rawValue + 1) < 1 ? place.share(of: step.rawValue) : 0)
            }
            Rim([.white.opacity(0.4), .white.opacity(0.06)], in: .capsule, from: .top, to: .bottom)
        }
    }
}

/// The five pages, in order.
enum TutorialStep: Int, CaseIterable, Identifiable {
    case welcome
    case players
    case modes
    case play
    case rules

    var id: Int { rawValue }

    /// The lights behind the page; the first one also tints the button and the dots.
    var colors: [Color] {
        switch self {
        case .welcome: [Neon.magenta, Neon.cyan]
        case .players: [Neon.cyan, Neon.violet]
        case .modes: [Neon.violet, Neon.crimson]
        case .play: [Neon.amber, Neon.magenta]
        case .rules: [Neon.lime, Neon.violet]
        }
    }

    var title: String {
        switch self {
        case .welcome: "Esto es Ronda"
        case .players: "Apuntaos en orden"
        case .modes: "Dos formas de jugar"
        case .play: "Sale una carta y se cumple"
        case .rules: "Tú pones las reglas"
        }
    }

    func message(sober: Bool, canUseHot: Bool) -> String {
        switch self {
        case .welcome:
            canUseHot
                ? "\(GameKind.allCases.count) juegos y más de \(Self.cards) cartas para la previa: preguntas, retos, risas y algún secreto que otro."
                : "\(GameKind.games(for: .normal).count) juegos y miles de cartas para pasarlo bien en grupo: preguntas, risas y algún secreto que otro."
        case .players:
            "Escribid los nombres en el orden en que estáis sentados. Ronda decide a quién le toca y sabe a quién tienes a cada lado."
        case .modes:
            canUseHot
                ? "Normal, en Suave o Fiesta, vale para cualquier grupo. Hot es más picante y solo para mayores de edad, con un aviso antes. Y Mezcla junta los dos."
                : "Normal vale para cualquier grupo: las cartas son suaves y no hay alcohol. Hot es solo para adultos, así que aquí se juega en Normal."
        case .play:
            sober
                ? "Haz lo que dice o suma puntos. Marcad quién suma y Ronda lleva el marcador. ¿Dudas con un juego? Su «?» te cuenta las reglas."
                : "Haz lo que dice o bebe. Marcad quién ha bebido y Ronda lleva el marcador. ¿Dudas con un juego? Su «?» te cuenta las reglas."
        case .rules:
            canUseHot
                ? "En Ajustes eliges el modo sin alcohol, lo fuertes que son los castigos y puedes escribir tus propias cartas. Y nadie está obligado a nada."
                : "En Ajustes eliges lo fuertes que son los castigos y puedes escribir tus propias cartas. Y nadie está obligado a nada."
        }
    }

    /// «10.000»: the cards in the app, rounded down to the thousand.
    private static let cards = (CardBank.cardCount / 1000 * 1000).formatted(.number.locale(Locale(identifier: "es_ES")))
}

/// One page: its scene on top, scaled down to fit small screens and big text, and its words under it.
private struct TutorialPage: View {
    let step: TutorialStep
    let active: Bool
    let lexicon: Lexicon
    let canUseHot: Bool

    @Environment(\.calmMotion) private var calmMotion

    /// The size every scene is drawn at; smaller screens shrink it as a whole. As tall as the ring of games, with its light.
    private static let stage = CGSize(width: 320, height: 324)

    var body: some View {
        let calm = calmMotion
        VStack(spacing: 22) {
            GeometryReader { proxy in
                let scale = min(1, proxy.size.width / Self.stage.width, proxy.size.height / Self.stage.height)
                scene
                    // It is a picture, with places made for these letters: bigger ones are cut in it («Nor…»), and it has less room to be drawn in.
                    .dynamicTypeSize(...DynamicTypeSize.large)
                    .frame(width: Self.stage.width, height: Self.stage.height)
                    .scaleEffect(scale)
                    .frame(width: proxy.size.width, height: proxy.size.height)
            }
            // Depth while sliding: the scene travels a little faster than the page and shrinks away. Transforms only:
            // never tilted (Liquid Glass does not render well at an angle) and never faded (fading glass would draw
            // the whole scene off screen again on every frame of the swipe, like the tiles on the home screen).
            .scrollTransition(axis: .horizontal) { content, phase in
                content
                    .offset(x: calm ? 0 : phase.value * 90)
                    .scaleEffect(1 - abs(phase.value) * 0.12)
            }
            .accessibilityHidden(true)
            // The icons of a page nobody can see keep still.
            .keptStill(!active)

            VStack(spacing: 10) {
                Text(step.title)
                    .font(.system(.title, design: .rounded, weight: .heavy))
                    .accessibilityAddTraits(.isHeader)
                Text(step.message(sober: lexicon.soberMode, canUseHot: canUseHot))
                    .font(.callout)
                    .foregroundStyle(.quiet)
            }
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .dynamicTypeSize(...DynamicTypeSize.accessibility2)
            .scrollTransition(axis: .horizontal) { content, phase in
                content
                    .offset(x: calm ? 0 : phase.value * 36)
                    .opacity(1 - abs(phase.value) * 0.9)
            }
        }
        .padding(.horizontal, 24)
        .padding(.top, 4)
        .padding(.bottom, 20)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("tutorial.page.\(step.rawValue)")
    }

    @ViewBuilder private var scene: some View {
        switch step {
        case .welcome: WelcomeScene(active: active)
        case .players: TableScene(active: active)
        case .modes: ModesScene(active: active, canUseHot: canUseHot)
        case .play: CardScene(active: active, lexicon: lexicon)
        case .rules: RulesScene(active: active, sober: lexicon.soberMode)
        }
    }
}

/// Scenes only move outside UI tests (a screenshot must never catch them half-way) and without calm motion.
private func scenesMove(_ calm: Bool) -> Bool { !calm && !LaunchOptions.holdsStill }

// MARK: - Scenes

/// Page 1: the games orbit the name, slowly, each icon staying upright.
private struct WelcomeScene: View {
    let active: Bool
    @Environment(\.calmMotion) private var calmMotion
    @Environment(\.motionSpeed) private var speed
    @State private var turning = false

    private static let games = Array(GameKind.games(for: .normal).prefix(8))
    private static let radius: CGFloat = 136

    var body: some View {
        let turn: Double = turning ? 360 : 0
        // The endless animation only ever touches the rotations (scoped `animation`), never the layout around them.
        let orbit = turning ? speed.adjust(.linear(duration: 60).repeatForever(autoreverses: false)) : nil
        ZStack {
            SoftLight(colors: [Neon.magenta.opacity(0.42), Neon.violet.opacity(0.14)])
                .frame(width: 310, height: 230)
            Circle()
                .strokeBorder(Color.primary.opacity(0.14), style: StrokeStyle(lineWidth: 1, dash: [3, 7]))
                .frame(width: Self.radius * 2, height: Self.radius * 2)
            // One rotation for the ring; each icon turns back by as much, so it orbits without tumbling.
            ZStack {
                ForEach(Array(Self.games.enumerated()), id: \.offset) { index, game in
                    let angle = Double(index) / Double(Self.games.count) * 360
                    // Each game makes its own gesture as it goes round, like on the home screen.
                    NeonBadge(symbol: game.symbol, colors: game.gradient(for: .normal), size: 44,
                              motion: game.iconMotion, idleRest: game.idleRest, startDelay: 0.6 + Double(index) * 0.3)
                        .animation(orbit) { $0.rotationEffect(.degrees(-angle - turn)) }
                        .offset(y: -Self.radius)
                        .rotationEffect(.degrees(angle))
                }
            }
            .animation(orbit) { $0.rotationEffect(.degrees(turn)) }
            Text("Ronda")
                .font(.system(size: 50, weight: .black, design: .rounded))
                .gradientText([Neon.magenta, Neon.violet, Neon.cyan])
        }
        // Starts the first time its page is on screen (not while it waits, preloaded, next door); once going, it
        // keeps going, so swiping away never makes the ring jump back.
        .onAppear { if active { turning = scenesMove(calmMotion) } }
        .onChange(of: active) { if active && !turning { turning = scenesMove(calmMotion) } }
    }
}

/// Page 2: four friends round a table; the turn goes round clockwise, the order they sat in.
private struct TableScene: View {
    let active: Bool
    @Environment(\.calmMotion) private var calmMotion
    @State private var turn = 0

    private static let names = ["Ana", "Leo", "Sara", "Dani"]
    private static let colors: [[Color]] = [[Neon.cyan, Neon.violet], [Neon.magenta, Neon.rose],
                                            [Neon.lime, Neon.cyan], [Neon.amber, Neon.orange]]
    /// Top, right, bottom, left: clockwise.
    private static let seats = [CGSize(width: 0, height: -114), CGSize(width: 124, height: 0),
                                CGSize(width: 0, height: 114), CGSize(width: -124, height: 0)]

    var body: some View {
        ZStack {
            Ellipse()
                .strokeBorder(Color.primary.opacity(0.14), style: StrokeStyle(lineWidth: 1.5, dash: [4, 7]))
                .frame(width: 248, height: 228)
            Circle()
                .fill(RadialGradient(colors: [Neon.violet.opacity(0.3), Neon.cyan.opacity(0.06)], center: .center,
                                     startRadius: 8, endRadius: 76))
                .glassPane(Neon.violet.opacity(0.12), in: .circle)
                .overlay {
                    Circle().strokeBorder(LinearGradient(colors: [Neon.cyan.opacity(0.7), .white.opacity(0.2), Neon.violet.opacity(0.6)],
                                                         startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
                }
                .frame(width: 128, height: 128)
            VStack(spacing: 0) {
                Text("Le toca a")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.quiet)
                Text(Self.names[turn])
                    .font(.system(.title2, design: .rounded, weight: .heavy))
                    .gradientText(Self.colors[turn])
                    .id(turn)
                    .transition(Passage(arrival: .init(pose: PoseEffect(y: 30)), departure: .init(pose: PoseEffect(y: -30))))
            }
            .frame(width: 108, height: 56)
            .clipped()
            ForEach(Self.names.indices, id: \.self) { index in
                seat(index)
                    .offset(Self.seats[index])
            }
        }
        .task(id: active) {
            guard active, scenesMove(calmMotion) else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1.5))
                guard !Task.isCancelled else { return }
                withAnimation(.bouncy(duration: 0.5, extraBounce: 0.1)) { turn = (turn + 1) % Self.names.count }
            }
        }
    }

    private func seat(_ index: Int) -> some View {
        let up = index == turn
        let colors = Self.colors[index]
        return VStack(spacing: 4) {
            Text(String(Self.names[index].prefix(1)))
                .font(.system(.title3, design: .rounded, weight: .heavy))
                .foregroundStyle((colors.first ?? Neon.violet).isBright ? Neon.ink : Color.white)
                .frame(width: 50, height: 50)
                .background(Circle().fill(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)))
                .overlay(Circle().strokeBorder(.white.opacity(0.4), lineWidth: 1))
                .background {
                    Circle()
                        .strokeBorder(colors.first ?? Neon.violet, lineWidth: 2.5)
                        .padding(-6)
                        .opacity(up ? 1 : 0)
                }
                // The seats waiting their turn fade, but not the glass badge on them: faded glass would be drawn off
                // screen again on every frame while the turn goes round.
                .opacity(up ? 1 : 0.75)
                .overlay(alignment: .topTrailing) {
                    Text("\(index + 1)")
                        .font(.caption2.weight(.heavy))
                        .frame(width: 18, height: 18)
                        .glassPane(in: .circle)
                        .offset(x: 6, y: -6)
                }
            Text(Self.names[index])
                .font(.caption.weight(.bold))
                .opacity(up ? 1 : 0.5)
        }
        .posed(scale: up ? 1.1 : 0.92)
    }
}

/// Page 3: Normal and Hot, two cards side by side, one a little higher, that float gently. Upright: Liquid Glass
/// does not render well turned at an angle.
private struct ModesScene: View {
    let active: Bool
    let canUseHot: Bool
    @Environment(\.calmMotion) private var calmMotion
    @Environment(\.motionSpeed) private var speed
    @State private var floating = false

    var body: some View {
        // Scoped to the bobbing alone, like the orbit on the first page.
        let float = floating ? speed.adjust(.easeInOut(duration: 2.6).repeatForever(autoreverses: true)) : nil
        HStack(spacing: 14) {
            modeCard(title: "Normal", symbol: "party.popper.fill", colors: [Neon.violet, Neon.cyan], chips: canUseHot ? ["Suave", "Fiesta"] : ["Sin alcohol"])
                .offset(y: -18)
                .animation(float) { $0.posed(y: floating ? -6 : 6) }
            modeCard(title: "Hot", symbol: canUseHot ? "flame.fill" : "lock.fill", colors: [Neon.crimson, Neon.rose],
                     chips: ["Solo adultos"])
                .offset(y: 18)
                .animation(float) { $0.posed(y: floating ? 6 : -6) }
        }
        // Like the orbit: it starts when its page shows up, never while preloaded off screen.
        .onAppear { if active { floating = scenesMove(calmMotion) } }
        .onChange(of: active) { if active && !floating { floating = scenesMove(calmMotion) } }
    }

    private func modeCard(title: String, symbol: String, colors: [Color], chips: [String]) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            NeonBadge(symbol: symbol, colors: colors, size: 46)
            Spacer(minLength: 0)
            Text(title)
                .font(.system(.title2, design: .rounded, weight: .heavy))
            HStack(spacing: 6) {
                ForEach(chips, id: \.self) { chip in
                    Text(chip)
                        .font(.caption2.weight(.bold))
                        .lineLimit(1)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .glassPane((colors.first ?? Neon.violet).opacity(0.4), in: .capsule)
                        .overlay { Capsule().strokeBorder(.white.opacity(0.22), lineWidth: 0.8) }
                }
            }
        }
        .frame(width: 118, height: 150, alignment: .topLeading)
        .neonCard(colors, radius: 26, padding: 16, glow: 0.2)
    }
}

/// Page 4: a card, what it costs, and the players being marked one after another.
private struct CardScene: View {
    let active: Bool
    let lexicon: Lexicon
    @Environment(\.calmMotion) private var calmMotion
    @State private var marked = 1

    private static let names = ["Ana", "Leo", "Sara"]
    private static let tints = [Neon.cyan, Neon.magenta, Neon.lime]

    var body: some View {
        VStack(spacing: 16) {
            VStack(spacing: 8) {
                Text("YO NUNCA")
                    .font(.caption2.weight(.heavy))
                    .tracking(1.4)
                    .gradientText([Neon.cyan, Neon.violet], small: true)
                Text("Yo nunca he cantado en la ducha.")
                    .font(.system(.title3, design: .rounded, weight: .bold))
                    .multilineTextAlignment(.center)
            }
            .frame(width: 240, height: 96)
            .neonCard([Neon.cyan, Neon.violet], radius: 26, padding: 18, glow: 0.22)
            SipBadge(count: 1, lexicon: lexicon, prefix: lexicon.soberMode ? "Quien sí, suma" : "Quien sí, bebe")
                .padding(.bottom, 6)
            HStack(spacing: 10) {
                ForEach(Self.names.indices, id: \.self) { index in
                    chip(index)
                }
            }
        }
        .task(id: active) {
            guard active, scenesMove(calmMotion) else { return }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1.6))
                guard !Task.isCancelled else { return }
                withAnimation(.bouncy(duration: 0.45)) { marked = (marked + 1) % Self.names.count }
            }
        }
    }

    private func chip(_ index: Int) -> some View {
        let on = index == marked
        let tint = Self.tints[index]
        let name = Text(Self.names[index]).font(.subheadline.weight(.semibold))
        // The name in both of its colours, one over the other: all that changes is which one shows.
        return ZStack {
            name.foregroundStyle(Color.primary).opacity(on ? 0 : 1)
            name.foregroundStyle(tint.isBright ? Neon.ink : Color.white).opacity(on ? 1 : 0)
        }
            .padding(.horizontal, 16)
            .padding(.vertical, 9)
            .background(Capsule().fill(tint).opacity(on ? 1 : 0))
            .glassPane(in: .capsule)
            // «+1» pops out of the chip's corner, like a badge on an app icon.
            .overlay(alignment: .topTrailing) {
                if on {
                    Text("+1")
                        .font(.system(.caption, design: .rounded, weight: .heavy))
                        .foregroundStyle(Neon.ink)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(Capsule().fill(Neon.amber))
                        .asMeasured()
                        .offset(x: 10, y: -10)
                        .transition(.pose(scale: 0.3, fades: true))
                }
            }
            .posed(scale: on ? 1.06 : 1)
    }
}

/// Page 5: a little Ajustes. The alcohol-free switch turns on and the penalty lens moves along its options.
private struct RulesScene: View {
    let active: Bool
    let sober: Bool
    @Environment(\.calmMotion) private var calmMotion
    @State private var switchedOn = false
    @State private var level = 1

    private static let levels = ["Suave", "Normal", "A tope"]
    private static let segment: CGFloat = 84

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 24, style: .continuous)
        VStack(spacing: 0) {
            HStack {
                RowLabel(title: "Modo sin alcohol", symbol: "star.fill", colors: [Neon.amber, Neon.orange])
                Spacer(minLength: 8)
                Toggle("", isOn: .constant(sober || switchedOn))
                    .labelsHidden()
                    .tint(Neon.violet)
            }
            .padding(.vertical, 11)
            divider
            VStack(alignment: .leading, spacing: 10) {
                RowLabel(title: "Castigos", symbol: "flame.fill", colors: [Neon.orange, Neon.crimson])
                HStack(spacing: 0) {
                    ForEach(Self.levels.indices, id: \.self) { index in
                        let name = Text(Self.levels[index]).font(.subheadline.weight(.semibold))
                        ZStack {
                            name.foregroundStyle(.quiet).opacity(index == level ? 0 : 1)
                            name.foregroundStyle(Color.white).opacity(index == level ? 1 : 0)
                        }
                        .frame(width: Self.segment, height: 32)
                    }
                }
                .background(alignment: .leading) {
                    Capsule()
                        .fill(LinearGradient(colors: [Neon.orange, Neon.crimson], startPoint: .leading, endPoint: .trailing))
                        .frame(width: Self.segment, height: 32)
                        .offset(x: CGFloat(level) * Self.segment)
                }
                .padding(3)
                .glassPane(in: .capsule)
                .frame(maxWidth: .infinity)
            }
            .padding(.vertical, 11)
            divider
            HStack {
                RowLabel(title: "Mis cartas", symbol: "square.and.pencil", colors: [Neon.magenta, Neon.violet])
                Spacer(minLength: 8)
                Image(systemName: "chevron.right")
                    .font(.footnote.weight(.bold))
                    .foregroundStyle(.tertiary)
            }
            .padding(.vertical, 11)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 3)
        .frame(width: 300)
        .glassPane(Neon.lime.opacity(0.08), in: shape)
        .overlay {
            Rim([Neon.lime.opacity(0.5), .white.opacity(0.15), Neon.violet.opacity(0.4)], in: .rounded(24))
        }
        .allowsHitTesting(false)
        .task(id: active) {
            guard active, scenesMove(calmMotion) else { return }
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            withAnimation(.snappy) { switchedOn = true }
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1.5))
                guard !Task.isCancelled else { return }
                withAnimation(.bouncy(duration: 0.45, extraBounce: 0.1)) { level = (level + 1) % Self.levels.count }
            }
        }
    }

    private var divider: some View {
        Rectangle()
            .fill(Neon.hairline)
            .frame(height: 0.5)
            .padding(.leading, 44)
    }
}

/// Where you are: a capsule of glass with a dot per page. The bright one slides along with the finger, taking the colour of the next
/// page on the way, and the dot it finds there passes behind it. Offsets and opacities only: swapping a dot's fill for another kind of
/// fill makes a new layer, and until it is drawn there is no dot at all.
private struct PageDots: View {
    let place: TutorialPlace
    let select: (Int) -> Void

    var body: some View {
        Dots(place: place)
            .padding(.horizontal, 12)
            .padding(.vertical, 9)
            .glassPane(in: .capsule)
            .accessibilityElement()
            .accessibilityLabel("Página")
            .accessibilityValue("\(place.page + 1) de \(TutorialStep.allCases.count)")
            .accessibilityIdentifier("tutorial.dots")
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment: select(place.page + 1)
                case .decrement: select(place.page - 1)
                @unknown default: break
                }
            }
    }

    private struct Dots: View {
        let place: TutorialPlace

        private static let dot: CGFloat = 7
        private static let bright: CGFloat = 24
        private static let step: CGFloat = 14

        var body: some View {
            let steps = TutorialStep.allCases
            ZStack(alignment: .leading) {
                ForEach(steps) { step in
                    Circle()
                        .fill(Color.primary.opacity(0.22))
                        .frame(width: Self.dot, height: Self.dot)
                        .offset(x: CGFloat(step.rawValue) * Self.step + (1 - place.share(of: step.rawValue)) * (Self.bright - Self.dot))
                }
                ZStack {
                    // Each colour lies over the ones before it, so the bright dot is never see-through half-way.
                    ForEach(steps) { step in
                        Rectangle()
                            .fill(step.colors[0].gradient)
                            .opacity(place.share(of: step.rawValue))
                    }
                }
                .frame(width: Self.bright, height: Self.dot)
                .clipShape(.capsule)
                .offset(x: place.way * Self.step)
            }
            .frame(width: CGFloat(steps.count - 1) * Self.step + Self.bright, alignment: .leading)
        }
    }
}
