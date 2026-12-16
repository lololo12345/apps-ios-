import Foundation
import Observation

enum AgeStatus: String, Codable, Sendable {
    case adult
    case minor
}

enum LaunchOptions {
    /// Read once: the launch arguments never change, and this is checked from many view bodies.
    static let isUITesting = ProcessInfo.processInfo.arguments.contains("-uiTesting")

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
final class PartySession {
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
        static let randomTurns = "randomTurns"
        static let keepAwake = "keepAwake"
        static let largeCards = "largeCards"
        static let rememberHot = "rememberHot"
        static let hotAccepted = "hotAccepted"
        static let lightEffects = "lightEffects"
    }

    @ObservationIgnored private let defaults: UserDefaults
    /// Players and the scoreboard are encoded and stored on a background queue, in order: giving sips never waits
    /// for the disk.
    private nonisolated static let writer = DispatchQueue(label: "ronda.session", qos: .utility)

    var players: [Player] {
        didSet {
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
    private(set) var ledger: SipLedger { didSet { persist(ledger, key: Key.ledger) } }
    var ageStatus: AgeStatus? { didSet { save(ageStatus?.rawValue, Key.age) } }
    var soberPreference: Bool { didSet { save(soberPreference, Key.sober) } }
    var intensity: Intensity { didSet { save(intensity.rawValue, Key.intensity) } }
    /// Automático / Claro / Oscuro (Ajustes → Apariencia). Dark by default.
    var appearance: Appearance { didSet { save(appearance.rawValue, Key.appearance) } }
    /// Set when the group finishes the first-run player list.
    var setupDone: Bool { didSet { save(setupDone, Key.setup) } }

    // MARK: Ajustes
    /// Suave / Normal / A tope: scales every penalty in the app.
    var penaltyLevel: PenaltyLevel { didSet { save(penaltyLevel.rawValue, Key.penalty) } }
    /// Seconds of a round of Mímica and En la frente.
    var roundLength: RoundLength { didSet { save(roundLength.rawValue, Key.round) } }
    var fuseLength: FuseLength { didSet { save(fuseLength.rawValue, Key.fuse) } }
    /// Games the group has hidden from the home screen.
    var hiddenGames: Set<GameKind> { didSet { save(hiddenGames.map(\.rawValue).sorted(), Key.hidden) } }
    var randomTurns: Bool { didSet { save(randomTurns, Key.randomTurns) } }
    /// The screen never dims while a game is open.
    var keepAwake: Bool { didSet { save(keepAwake, Key.keepAwake) } }
    var largeCards: Bool { didSet { save(largeCards, Key.largeCards) } }
    /// Ask for the Hot consent only the first time (off: every launch).
    var rememberHot: Bool { didSet { save(rememberHot, Key.rememberHot) } }
    /// No moving lights, glows or cascades: lighter for older iPhones and the battery.
    var lightEffects: Bool { didSet { save(lightEffects, Key.lightEffects) } }

    var mode: PartyMode = .normal
    /// Group consent for the Hot section: asked every launch, or once if «rememberHot» is on.
    var hotUnlocked = false { didSet { save(hotUnlocked, Key.hotAccepted) } }
    private(set) var turn: TurnOrder


    init(defaults: UserDefaults = .standard, uiTesting: Bool = LaunchOptions.isUITesting) {
        self.defaults = defaults
        // Resolve everything into locals first: stored properties cannot be read before all are set.
        let initialPlayers: [Player]
        if uiTesting {
            let fresh = ProcessInfo.processInfo.arguments.contains("-freshInstall")
            initialPlayers = fresh ? [] : ["Ana", "Leo", "Sara", "Dani"].map { Player(name: $0) }
            ledger = SipLedger()
            ageStatus = fresh ? nil : .adult
            soberPreference = false
            intensity = .party
            setupDone = !fresh
            appearance = LaunchOptions.value(after: "-appearance").flatMap(Appearance.init(rawValue:)) ?? .standard
            penaltyLevel = .normal
            roundLength = .normal
            fuseLength = .normal
            hiddenGames = []
            randomTurns = false
            keepAwake = true
            largeCards = false
            rememberHot = false
            lightEffects = false
        } else {
            // Anything still being written lands first.
            Self.writer.sync {}
            initialPlayers = Self.decode([Player].self, from: defaults, key: Key.players) ?? []
            ledger = Self.decode(SipLedger.self, from: defaults, key: Key.ledger) ?? SipLedger()
            ageStatus = defaults.string(forKey: Key.age).flatMap(AgeStatus.init(rawValue:))
            soberPreference = defaults.bool(forKey: Key.sober)
            intensity = defaults.string(forKey: Key.intensity).flatMap(Intensity.init(rawValue:)) ?? .party
            setupDone = defaults.bool(forKey: Key.setup)
            appearance = defaults.string(forKey: Key.appearance).flatMap(Appearance.init(rawValue:)) ?? .standard
            penaltyLevel = defaults.string(forKey: Key.penalty).flatMap(PenaltyLevel.init(rawValue:)) ?? .normal
            roundLength = RoundLength(rawValue: defaults.integer(forKey: Key.round)) ?? .normal
            fuseLength = defaults.string(forKey: Key.fuse).flatMap(FuseLength.init(rawValue:)) ?? .normal
            hiddenGames = Set((defaults.stringArray(forKey: Key.hidden) ?? []).compactMap(GameKind.init(rawValue:)))
            randomTurns = defaults.bool(forKey: Key.randomTurns)
            keepAwake = defaults.object(forKey: Key.keepAwake) as? Bool ?? true
            largeCards = defaults.bool(forKey: Key.largeCards)
            rememberHot = defaults.bool(forKey: Key.rememberHot)
            lightEffects = defaults.bool(forKey: Key.lightEffects)
        }
        players = initialPlayers
        turn = TurnOrder(count: initialPlayers.count, start: uiTesting ? 0 : defaults.integer(forKey: Key.turn))
        // Stored-property observers do not run in init: the remembered consent is read here.
        hotUnlocked = !uiTesting && rememberHot && defaults.bool(forKey: Key.hotAccepted)
    }

    // MARK: Derived

    /// Minors can use the app only in alcohol-free mode and never see the Hot section.
    var soberMode: Bool { soberPreference || ageStatus == .minor }
    var canUseHot: Bool { ageStatus == .adult }
    var lexicon: Lexicon { Lexicon(soberMode: soberMode, level: penaltyLevel) }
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

    // MARK: Persistence

    /// UI tests play on a clean slate in memory: they never touch what is stored on the phone.
    private func save(_ value: Any?, _ key: String) {
        guard !LaunchOptions.isUITesting else { return }
        if let value { defaults.set(value, forKey: key) } else { defaults.removeObject(forKey: key) }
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
