import Foundation
import Observation
import SwiftUI

enum AgeStatus: String, Codable, Sendable {
    case adult
    case minor
}

/// Why Ahorro automático has put the lights out.
enum Saving: Sendable {
    case battery
    case heat

    /// Shown under Efectos ligeros, in Ajustes.
    var note: String {
        switch self {
        case .battery: "Sin brillos ahora por el modo de bajo consumo"
        case .heat: "Sin brillos ahora: el iPhone está caliente"
        }
    }
}

enum LaunchOptions {
    /// Read once: the launch arguments never change, and this is checked from many view bodies.
    static let isUITesting = ProcessInfo.processInfo.arguments.contains("-uiTesting")
    /// UI tests keep everything that moves by itself still (icons, delays, endless lights), so no screenshot catches it
    /// half-way. The one that is filmed (`-film`) moves like the real app, with the tests' players and settings.
    static let holdsStill = isUITesting && !ProcessInfo.processInfo.arguments.contains("-film")
    /// UI tests leave confetti out of their screenshots, except one run that checks how it looks.
    static let showsConfetti = ProcessInfo.processInfo.arguments.contains("-showConfetti")
    /// UI tests: every lens track shows its lens lifted (the clear bubble of a drag), to check how it looks.
    static let liftsLenses = ProcessInfo.processInfo.arguments.contains("-liftLens")
    /// UI tests: only the longest cards come out, to check that they fit wherever they go.
    static let longCards = ProcessInfo.processInfo.arguments.contains("-longCards")
    /// UI tests: only the cards that say this come out (`-cardsWith "(o bebe"`).
    static let cardsWith = value(after: "-cardsWith")
    /// The app is only the host of the unit tests: it leaves the App Store to them (their own local store).
    static let isUnitTesting = ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil

    /// `-flag value` pairs passed by the UI tests, e.g. `-appearance light`.
    static func value(after flag: String) -> String? {
        let arguments = ProcessInfo.processInfo.arguments
        guard let index = arguments.firstIndex(of: flag), arguments.indices.contains(index + 1) else { return nil }
        return arguments[index + 1]
    }
}

/// State of the night: players, the sip tally and settings.
/// Players, tally and settings persist so a game survives the app being closed between rounds.
@MainActor
@Observable
final class PartySession: SaidTwice {
    private enum Key {
        static let players = "players"
        static let ledger = "ledger"
        static let age = "ageStatus"
        static let sober = "soberMode"
        static let intensity = "intensity"
        static let setup = "setupDone"
        static let turn = "turn"
        static let appearance = "appearance"
        static let penalty = "penaltyLevel"
        static let round = "roundLength"
        static let fuse = "fuseLength"
        static let hidden = "hiddenGames"
        static let order = "gameOrder"
        static let randomTurns = "randomTurns"
        static let keepAwake = "keepAwake"
        static let largeCards = "largeCards"
        static let rememberHot = "rememberHot"
        static let hotAccepted = "hotAccepted"
        static let lightEffects = "lightEffects"
        static let dimLights = "dimLights"
        static let motion = "motionSpeed"
        static let autoSaver = "autoSaver"
        static let fullScreen = "fullScreenGames"
        static let tutorial = "tutorialSeen"
    }

    /// There is little height to play in (see `Metrics.shortWindow`): the games may have to draw themselves a little smaller.
    var shortWindow = false { didSet { said(\.shortWindow) } }

    @ObservationIgnored private let defaults: UserDefaults
    /// Players and the scoreboard are encoded and stored on a background queue, in order: giving sips never waits
    /// for the disk.
    private nonisolated static let writer = DispatchQueue(label: "ronda.session", qos: .utility)

    var players: [Player] {
        didSet {
            said(\.players)
            persistPlayers()
            // The turn stays with the same person when someone is added, removed or moved. If that person leaves,
            // it passes to whoever sat next (now in their seat).
            let holder = oldValue.indices.contains(turn.current) ? oldValue[turn.current].id : nil
            let seat = players.firstIndex { $0.id == holder } ?? turn.current
            guard seat != turn.current || players.count != turn.count else { return }
            turn = TurnOrder(count: players.count, start: seat)
            if !LaunchOptions.isUITesting { defaults.set(turn.current, forKey: Key.turn) }
        }
    }
    private(set) var ledger: SipLedger { didSet { persist(ledger, key: Key.ledger); said(\.ledger) } }
    var ageStatus: AgeStatus? { didSet { save(ageStatus?.rawValue, Key.age); said(\.ageStatus) } }
    var soberPreference: Bool { didSet { save(soberPreference, Key.sober); said(\.soberPreference) } }
    var intensity: Intensity { didSet { save(intensity.rawValue, Key.intensity); said(\.intensity) } }
    /// Automático / Claro / Oscuro (Ajustes → Apariencia). Dark by default.
    var appearance: Appearance { didSet { save(appearance.rawValue, Key.appearance); said(\.appearance) } }
    /// Set when the group finishes the first-run player list.
    var setupDone: Bool { didSet { save(setupDone, Key.setup); said(\.setupDone) } }
    /// «Cómo se juega» has been shown (or skipped) once: it only opens by itself on the first launch.
    var tutorialSeen: Bool { didSet { save(tutorialSeen, Key.tutorial); said(\.tutorialSeen) } }

    // MARK: Ajustes
    /// Suave / Normal / A tope: scales every penalty in the app.
    var penaltyLevel: PenaltyLevel { didSet { save(penaltyLevel.rawValue, Key.penalty); said(\.penaltyLevel) } }
    /// Seconds of a round of Mímica and En la frente.
    var roundLength: RoundLength { didSet { save(roundLength.rawValue, Key.round); said(\.roundLength) } }
    var fuseLength: FuseLength { didSet { save(fuseLength.rawValue, Key.fuse); said(\.fuseLength) } }
    /// Games the group has hidden from the home screen.
    var hiddenGames: Set<GameKind> { didSet { save(hiddenGames.map(\.rawValue).sorted(), Key.hidden); said(\.hiddenGames) } }
    /// The order of the games on the home screen, as the group left it (empty: the app's own order). Saved in the
    /// background: a tile dragged across the grid moves it several times.
    var gameOrder: [GameKind] { didSet { persistOrder(); said(\.gameOrder) } }
    var randomTurns: Bool { didSet { save(randomTurns, Key.randomTurns); said(\.randomTurns) } }
    /// The screen never dims while a game is open.
    var keepAwake: Bool { didSet { save(keepAwake, Key.keepAwake); said(\.keepAwake) } }
    var largeCards: Bool { didSet { save(largeCards, Key.largeCards); said(\.largeCards) } }
    /// Ask for the Hot consent only the first time (off: every launch).
    var rememberHot: Bool { didSet { save(rememberHot, Key.rememberHot); said(\.rememberHot) } }
    /// No glows, nothing that moves by itself, and painted cards instead of glass: lighter for older iPhones and the battery.
    var lightEffects: Bool { didSet { save(lightEffects, Key.lightEffects); said(\.lightEffects) } }
    /// The coloured lights behind and under everything glow much less: for a dark room.
    var dimLights: Bool { didSet { save(dimLights, Key.dimLights); said(\.dimLights) } }
    /// Normales / Rápidas / Sin.
    var motionSpeed: MotionSpeed { didSet { save(motionSpeed.rawValue, Key.motion); said(\.motionSpeed) } }
    /// No glows and nothing that moves by itself while the iPhone is in Low Power Mode or too hot. The glass and the transitions stay.
    var autoSaver: Bool { didSet { save(autoSaver, Key.autoSaver); said(\.autoSaver) } }
    /// Games hide the status bar (time, battery) and dim the home indicator.
    var fullScreenGames: Bool { didSet { save(fullScreenGames, Key.fullScreen); said(\.fullScreenGames) } }
    /// The iPhone's Low Power Mode, kept up to date while the app runs.
    private(set) var lowPower: Bool { didSet { said(\.lowPower) } }
    /// So hot that iOS is slowing the iPhone down, which can happen on a long night with the screen always on: without the glows
    /// it cools off, and what is left still moves smoothly.
    private(set) var overheated: Bool { didSet { said(\.overheated) } }
    @ObservationIgnored private var powerObservers: [any NSObjectProtocol] = []

    var mode: PartyMode = .normal { didSet { said(\.mode) } }
    /// Group consent for the Hot section: asked every launch, or once if «rememberHot» is on.
    var hotUnlocked = false {
        didSet {
            save(hotUnlocked, Key.hotAccepted)
            said(\.hotUnlocked)
            // Without it there is nothing to mix.
            if !hotUnlocked, intensity == .mix { intensity = .party }
        }
    }
    private(set) var turn: TurnOrder { didSet { said(\.turn) } }


    init(defaults: UserDefaults = .standard, uiTesting: Bool = LaunchOptions.isUITesting) {
        self.defaults = defaults
        // Resolve everything into locals first: stored properties cannot be read before all are set.
        let initialPlayers: [Player]
        if uiTesting {
            let fresh = ProcessInfo.processInfo.arguments.contains("-freshInstall")
            // `-longNames`: eight players with names as long as they can be, to check nothing gets cut.
            // `-twoPlayers`: only two, so the games that need three show as unavailable.
            let arguments = ProcessInfo.processInfo.arguments
            let names = arguments.contains("-longNames")
                ? ["Maximiliano José", "Guadalupe Sofía", "Bartolomé Ruiz", "Esperanza Luz", "Cristóbal", "Inmaculada", "Leo", "Ana"]
                : arguments.contains("-twoPlayers") ? ["Ana", "Leo"] : ["Ana", "Leo", "Sara", "Dani"]
            initialPlayers = fresh ? [] : names.map { Player(name: $0) }
            ledger = SipLedger()
            ageStatus = fresh ? nil : .adult
            soberPreference = false
            intensity = .party
            setupDone = !fresh
            tutorialSeen = !fresh
            appearance = LaunchOptions.value(after: "-appearance").flatMap(Appearance.init(rawValue:)) ?? .standard
            penaltyLevel = .normal
            // `-round 30`: half as long, for the tests that play one to the end.
            roundLength = LaunchOptions.value(after: "-round").flatMap { Int($0) }.flatMap(RoundLength.init(rawValue:)) ?? .normal
            fuseLength = .normal
            hiddenGames = []
            gameOrder = []
            randomTurns = false
            keepAwake = true
            largeCards = false
            rememberHot = false
            lightEffects = false
            dimLights = false
            motionSpeed = .normal
            autoSaver = true
            fullScreenGames = false
            // `-lowPower` stands in for the iPhone's Low Power Mode, which a simulator cannot switch on.
            lowPower = ProcessInfo.processInfo.arguments.contains("-lowPower")
            overheated = false
        } else {
            // Anything still being written lands first.
            Self.writer.sync {}
            initialPlayers = Self.decode([Player].self, from: defaults, key: Key.players) ?? []
            ledger = Self.decode(SipLedger.self, from: defaults, key: Key.ledger) ?? SipLedger()
            ageStatus = defaults.string(forKey: Key.age).flatMap(AgeStatus.init(rawValue:))
            soberPreference = defaults.bool(forKey: Key.sober)
            intensity = defaults.string(forKey: Key.intensity).flatMap(Intensity.init(rawValue:)) ?? .party
            setupDone = defaults.bool(forKey: Key.setup)
            // Groups that already played before the welcome pages existed go straight on, as always.
            tutorialSeen = defaults.bool(forKey: Key.tutorial) || defaults.bool(forKey: Key.setup)
            appearance = defaults.string(forKey: Key.appearance).flatMap(Appearance.init(rawValue:)) ?? .standard
            penaltyLevel = defaults.string(forKey: Key.penalty).flatMap(PenaltyLevel.init(rawValue:)) ?? .normal
            roundLength = RoundLength(rawValue: defaults.integer(forKey: Key.round)) ?? .normal
            fuseLength = defaults.string(forKey: Key.fuse).flatMap(FuseLength.init(rawValue:)) ?? .normal
            hiddenGames = Set((defaults.stringArray(forKey: Key.hidden) ?? []).compactMap(GameKind.init(rawValue:)))
            gameOrder = (defaults.stringArray(forKey: Key.order) ?? []).compactMap(GameKind.init(rawValue:))
            randomTurns = defaults.bool(forKey: Key.randomTurns)
            keepAwake = defaults.object(forKey: Key.keepAwake) as? Bool ?? true
            largeCards = defaults.bool(forKey: Key.largeCards)
            rememberHot = defaults.bool(forKey: Key.rememberHot)
            lightEffects = defaults.bool(forKey: Key.lightEffects)
            dimLights = defaults.bool(forKey: Key.dimLights)
            motionSpeed = defaults.string(forKey: Key.motion).flatMap(MotionSpeed.init(rawValue:)) ?? .normal
            autoSaver = defaults.object(forKey: Key.autoSaver) as? Bool ?? true
            fullScreenGames = defaults.bool(forKey: Key.fullScreen)
            lowPower = ProcessInfo.processInfo.isLowPowerModeEnabled
            // iOS only tells about its heat whoever has asked for it once.
            overheated = Self.isHot(ProcessInfo.processInfo.thermalState)
        }
        players = initialPlayers
        turn = TurnOrder(count: initialPlayers.count, start: uiTesting ? 0 : defaults.integer(forKey: Key.turn))
        // Stored-property observers do not run in init: the remembered consent is read here.
        hotUnlocked = !uiTesting && rememberHot && defaults.bool(forKey: Key.hotAccepted)
        if intensity == .mix, !hotUnlocked { intensity = .party }
        if !uiTesting {
            // Posted when Low Power Mode changes, or the heat of the iPhone; delivered on the main queue.
            let center = NotificationCenter.default
            powerObservers = [
                center.addObserver(forName: .NSProcessInfoPowerStateDidChange, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated {
                        self?.powerStateChanged(lowPower: ProcessInfo.processInfo.isLowPowerModeEnabled)
                    }
                },
                center.addObserver(forName: ProcessInfo.thermalStateDidChangeNotification, object: nil, queue: .main) { [weak self] _ in
                    MainActor.assumeIsolated {
                        self?.heatChanged(ProcessInfo.processInfo.thermalState)
                    }
                },
            ]
        }
    }

    // MARK: Derived

    /// Minors can use the app only in alcohol-free mode and never see the Hot section.
    var soberMode: Bool { soberPreference || ageStatus == .minor }
    var canUseHot: Bool { ageStatus == .adult }
    var lexicon: Lexicon { Lexicon(soberMode: soberMode, level: penaltyLevel) }
    /// Which cards this group gets.
    var audience: Audience { !canUseHot ? .minors : soberMode ? .sober : .adults }
    /// Suave / Fiesta. Fiesta is nights out, drinks and flings: never for somebody who has said «soy menor», whatever was chosen before.
    /// Mezcla plays with the cards of Fiesta, plus those of Hot.
    var cardIntensity: Intensity { !canUseHot || intensity == .soft ? .soft : .party }
    /// The games of questions have cards of Hot among those of Fiesta. Everybody has to have said yes to that, as they do to go into Hot.
    var mixes: Bool { intensity == .mix && canUseHot && hotUnlocked }

    /// The deck of a game for this group, shuffled: first what has not come out yet. `own` are the cards the group has written.
    func deck(for game: GameKind, mode: PartyMode, own: [String] = []) -> CardDeck {
        var cards = PromptDecks.prompts(for: game, mode: mode, intensity: cardIntensity, audience: audience)
        if let words = LaunchOptions.cardsWith { cards.removeAll { !$0.contains(words) } }
        return CardDeck((LaunchOptions.longCards ? PromptDecks.longest(of: cards, byWord: [.forehead, .charades, .impostor].contains(game)) : cards) + own,
                        // In Hot the cards are the same whatever is chosen in Normal, and so is what has already come out.
                        key: DeckKey.of(game.rawValue, mode: mode.rawValue, intensity: (mode == .hot ? .party : cardIntensity).rawValue))
    }

    /// What a game of questions deals from: that deck or, in Mezcla, that one and the one of Hot. `own` are the cards the group has written for each section.
    func questions(for game: GameKind, mode: PartyMode, own: (PartyMode) -> [String] = { _ in [] }) -> GameDeck {
        var modes = [mode]
        if mode == .normal, mixes, game.mixes { modes = game.belongs(to: .normal) ? [.normal, .hot] : [.hot] }
        return GameDeck(modes.map { ($0, deck(for: game, mode: $0, own: own($0))) }, inOrder: LaunchOptions.isUITesting)
    }
    /// No glows, nothing that moves by itself: Efectos ligeros chosen in Ajustes, or Ahorro automático at work.
    var effectiveLightEffects: Bool { lightEffects || saving != nil }
    /// Why Ahorro automático has put the glows out right now, if it has.
    var saving: Saving? {
        guard autoSaver, !lightEffects else { return nil }
        return lowPower ? .battery : overheated ? .heat : nil
    }
    var currentPlayer: Player? { players.indices.contains(turn.current) ? players[turn.current] : nil }

    func player(leftOf player: Player) -> Player? {
        guard let index = players.firstIndex(of: player) else { return nil }
        return players[turn.left(of: index)]
    }

    func player(rightOf player: Player) -> Player? {
        guard let index = players.firstIndex(of: player) else { return nil }
        return players[turn.right(of: index)]
    }

    // MARK: Players

    @discardableResult
    func addPlayer(named raw: String) -> Bool {
        guard players.count < PlayerRules.maxPlayers,
              let name = PlayerRules.sanitize(raw, existing: players) else { return false }
        players.append(Player(name: name))
        return true
    }

    func removePlayer(_ player: Player) {
        players.removeAll { $0.id == player.id }
    }

    func movePlayers(from source: IndexSet, to destination: Int) {
        players.move(fromOffsets: source, toOffset: destination)
    }

    // MARK: Games

    /// The games of a section, in the group's order.
    func games(for mode: PartyMode) -> [GameKind] {
        // Mezcla brings Retos along.
        GameOrder.complete(gameOrder).filter { $0.belongs(to: mode) || mode == .normal && mixes && $0.mixes }
    }

    /// Those that the home shows (Ajustes → Juegos visibles). If every game were hidden, it would show them all rather than nothing.
    func shownGames(for mode: PartyMode) -> [GameKind] {
        let all = games(for: mode)
        let shown = all.filter { !hiddenGames.contains($0) }
        return shown.isEmpty ? all : shown
    }

    /// A game dragged onto another one's place.
    func moveGame(_ kind: GameKind, to target: GameKind) {
        let moved = GameOrder.moving(kind, to: target, in: gameOrder)
        // Back to the app's own order: stored as such, so «Orden original» and Restablecer know it.
        let order = moved == GameKind.standardOrder ? [] : moved
        if order != gameOrder { gameOrder = order }
    }

    /// One place earlier (-1) or later (+1) among `shown`, the games as they are on screen (VoiceOver's way to move).
    func moveGame(_ kind: GameKind, by step: Int, among shown: [GameKind]) {
        guard let index = shown.firstIndex(of: kind), shown.indices.contains(index + step) else { return }
        moveGame(kind, to: shown[index + step])
    }

    /// Ajustes → Juegos visibles → Orden original.
    func resetGameOrder() {
        if !gameOrder.isEmpty { gameOrder = [] }
    }

    // MARK: Turns & sips

    func nextTurn() {
        if randomTurns {
            var generator = SystemRandomNumberGenerator()
            turn.advanceRandomly(using: &generator)
        } else {
            turn.advance()
        }
        if !LaunchOptions.isUITesting { defaults.set(turn.current, forKey: Key.turn) }
    }

    /// Undo a mistaken sip from the scoreboard.
    func undoSip(for player: Player) {
        ledger.remove(1, from: player.id)
    }

    func give(_ sips: Int, to ids: some Sequence<UUID>) {
        let ids = Array(ids)
        // Nobody picked: nothing changes, so nothing is saved and no screen redraws.
        guard sips > 0, !ids.isEmpty else { return }
        ledger.add(penaltyLevel.apply(sips), to: ids)
    }

    func give(_ sips: Int, to player: Player?) {
        guard sips > 0, let player else { return }
        ledger.add(penaltyLevel.apply(sips), to: player.id)
    }

    func everyone(_ sips: Int) {
        guard sips > 0 else { return }
        ledger.add(penaltyLevel.apply(sips), to: players.map(\.id))
    }

    /// Ajustes → Nueva noche: clean scoreboard, first player's turn and every deck from the start. Players stay.
    func newNight() {
        ledger.reset()
        turn = TurnOrder(count: players.count, start: 0)
        if !LaunchOptions.isUITesting { defaults.set(0, forKey: Key.turn) }
        DeckMemory.standard.forgetAll()
    }

    func resetLedger() {
        ledger.reset()
    }

    /// Low Power Mode switched on or off (Ahorro automático follows it).
    func powerStateChanged(lowPower on: Bool) {
        if lowPower != on { lowPower = on }
    }

    /// The iPhone gets hotter or cools down (Ahorro automático follows it too). It may happen in the middle of a round: the lights
    /// go out, and come back, little by little.
    func heatChanged(_ state: ProcessInfo.ThermalState) {
        let hot = Self.isHot(state)
        if overheated != hot { withAnimation(.smooth(duration: 1)) { overheated = hot } }
    }

    private static func isHot(_ state: ProcessInfo.ThermalState) -> Bool { state == .serious || state == .critical }

    /// Ajustes → Restablecer ajustes: every choice in Ajustes back to how the app came. Players, the scoreboard, the age
    /// confirmation, the cards already played and the group's own cards stay.
    func resetSettings() {
        let fresh = PartySession.Defaults()
        if appearance != fresh.appearance { appearance = fresh.appearance }
        if soberPreference != fresh.soberPreference { soberPreference = fresh.soberPreference }
        if penaltyLevel != fresh.penaltyLevel { penaltyLevel = fresh.penaltyLevel }
        if roundLength != fresh.roundLength { roundLength = fresh.roundLength }
        if fuseLength != fresh.fuseLength { fuseLength = fresh.fuseLength }
        if hiddenGames != fresh.hiddenGames { hiddenGames = fresh.hiddenGames }
        if gameOrder != fresh.gameOrder { gameOrder = fresh.gameOrder }
        if randomTurns != fresh.randomTurns { randomTurns = fresh.randomTurns }
        if keepAwake != fresh.keepAwake { keepAwake = fresh.keepAwake }
        if largeCards != fresh.largeCards { largeCards = fresh.largeCards }
        if rememberHot != fresh.rememberHot { rememberHot = fresh.rememberHot }
        if lightEffects != fresh.lightEffects { lightEffects = fresh.lightEffects }
        if dimLights != fresh.dimLights { dimLights = fresh.dimLights }
        if motionSpeed != fresh.motionSpeed { motionSpeed = fresh.motionSpeed }
        if autoSaver != fresh.autoSaver { autoSaver = fresh.autoSaver }
        if fullScreenGames != fresh.fullScreenGames { fullScreenGames = fresh.fullScreenGames }
    }

    /// Ajustes are already as the app came: «Restablecer ajustes» has nothing to do.
    var hasDefaultSettings: Bool {
        let fresh = PartySession.Defaults()
        return appearance == fresh.appearance && soberPreference == fresh.soberPreference && penaltyLevel == fresh.penaltyLevel
            && roundLength == fresh.roundLength && fuseLength == fresh.fuseLength && hiddenGames == fresh.hiddenGames
            && GameOrder.isStandard(gameOrder)
            && randomTurns == fresh.randomTurns && keepAwake == fresh.keepAwake && largeCards == fresh.largeCards
            && rememberHot == fresh.rememberHot && lightEffects == fresh.lightEffects && dimLights == fresh.dimLights
            && motionSpeed == fresh.motionSpeed && autoSaver == fresh.autoSaver && fullScreenGames == fresh.fullScreenGames
    }

    /// How every setting comes on a fresh install.
    struct Defaults {
        var appearance = Appearance.standard
        var soberPreference = false
        var penaltyLevel = PenaltyLevel.normal
        var roundLength = RoundLength.normal
        var fuseLength = FuseLength.normal
        var hiddenGames: Set<GameKind> = []
        var gameOrder: [GameKind] = []
        var randomTurns = false
        var keepAwake = true
        var largeCards = false
        var rememberHot = false
        var lightEffects = false
        var dimLights = false
        var motionSpeed = MotionSpeed.normal
        var autoSaver = true
        var fullScreenGames = false
    }

    // MARK: Persistence

    /// UI tests play on a clean slate in memory: they never touch what is stored on the phone.
    private func save(_ value: Any?, _ key: String) {
        guard !LaunchOptions.isUITesting else { return }
        if let value { defaults.set(value, forKey: key) } else { defaults.removeObject(forKey: key) }
    }

    private func persistOrder() {
        guard !LaunchOptions.isUITesting else { return }
        let names = gameOrder.map(\.rawValue)
        let key = Key.order
        nonisolated(unsafe) let target = defaults
        Self.writer.async {
            if names.isEmpty { target.removeObject(forKey: key) } else { target.set(names, forKey: key) }
        }
    }

    private func persistPlayers() {
        persist(players, key: Key.players)
    }

    private func persist<Value: Encodable & Sendable>(_ value: Value, key: String) {
        guard !LaunchOptions.isUITesting else { return }
        nonisolated(unsafe) let target = defaults
        Self.writer.async {
            guard let data = try? JSONEncoder().encode(value) else { return }
            target.set(data, forKey: key)
        }
    }

    private static func decode<T: Decodable>(_ type: T.Type, from defaults: UserDefaults, key: String) -> T? {
        guard let data = defaults.data(forKey: key) else { return nil }
        return try? JSONDecoder().decode(type, from: data)
    }
}
