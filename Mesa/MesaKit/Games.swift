import Foundation

// MARK: - Buscaminas

struct Minesweeper: Codable, Sendable {
    enum Difficulty: String, Codable, CaseIterable, Sendable {
        case easy, medium, hard

        var title: String {
            switch self {
            case .easy: "Fácil"
            case .medium: "Medio"
            case .hard: "Difícil"
            }
        }

        var size: (rows: Int, columns: Int, mines: Int) {
            switch self {
            case .easy: (9, 9, 10)
            case .medium: (12, 12, 24)
            case .hard: (14, 14, 40)
            }
        }
    }

    struct Cell: Codable, Hashable, Sendable {
        var mine = false
        var revealed = false
        var flagged = false
        var adjacent = 0
    }

    enum State: String, Codable, Sendable { case ready, playing, won, lost }

    let rows: Int
    let columns: Int
    let mineCount: Int
    private(set) var cells: [Cell]
    private(set) var state: State = .ready
    private(set) var startedAt: Date?
    private(set) var finishedAt: Date?
    private var seed: UInt64

    init(difficulty: Difficulty = .easy, seed: UInt64 = UInt64(Date().timeIntervalSince1970)) {
        let s = difficulty.size
        rows = s.rows
        columns = s.columns
        mineCount = s.mines
        cells = Array(repeating: Cell(), count: s.rows * s.columns)
        self.seed = seed
    }

    func cell(_ r: Int, _ c: Int) -> Cell { cells[r * columns + c] }

    var flagsLeft: Int { mineCount - cells.filter(\.flagged).count }

    func seconds(at now: Date = .now) -> Int {
        guard let s = startedAt else { return 0 }
        return Int((finishedAt ?? now).timeIntervalSince(s))
    }

    func neighbours(_ r: Int, _ c: Int) -> [(Int, Int)] {
        var out: [(Int, Int)] = []
        for dr in -1...1 {
            for dc in -1...1 where !(dr == 0 && dc == 0) {
                let nr = r + dr, nc = c + dc
                if nr >= 0, nr < rows, nc >= 0, nc < columns { out.append((nr, nc)) }
            }
        }
        return out
    }

    /// Mines are placed on the first click, never on or next to it, so the first click always opens space.
    private mutating func layMines(avoiding r: Int, _ c: Int) {
        var rng = SplitMix(seed: seed)
        let safe = Set([r * columns + c] + neighbours(r, c).map { $0.0 * columns + $0.1 })
        var spots = (0..<(rows * columns)).filter { !safe.contains($0) }
        spots.shuffle(using: &rng)
        for i in spots.prefix(mineCount) { cells[i].mine = true }
        for rr in 0..<rows {
            for cc in 0..<columns {
                cells[rr * columns + cc].adjacent = neighbours(rr, cc).filter { cells[$0.0 * columns + $0.1].mine }.count
            }
        }
    }

    mutating func reveal(_ r: Int, _ c: Int, now: Date = .now) {
        guard state == .ready || state == .playing else { return }
        if state == .ready {
            layMines(avoiding: r, c)
            state = .playing
            startedAt = now
        }
        let i = r * columns + c
        guard !cells[i].flagged else { return }
        if cells[i].revealed {
            chord(r, c, now: now)
            return
        }
        if cells[i].mine {
            cells[i].revealed = true
            state = .lost
            finishedAt = now
            for j in cells.indices where cells[j].mine { cells[j].revealed = true }
            return
        }
        flood(r, c)
        checkWin(now: now)
    }

    /// Clicking an open number whose flags are all placed opens the rest of its neighbours.
    private mutating func chord(_ r: Int, _ c: Int, now: Date) {
        let here = cell(r, c)
        let around = neighbours(r, c)
        guard here.adjacent > 0, around.filter({ cell($0.0, $0.1).flagged }).count == here.adjacent else { return }
        for (nr, nc) in around where !cell(nr, nc).revealed && !cell(nr, nc).flagged {
            reveal(nr, nc, now: now)
            if state == .lost { return }
        }
    }

    private mutating func flood(_ r: Int, _ c: Int) {
        var stack = [(r, c)]
        while let (cr, cc) = stack.popLast() {
            let i = cr * columns + cc
            guard !cells[i].revealed, !cells[i].flagged, !cells[i].mine else { continue }
            cells[i].revealed = true
            if cells[i].adjacent == 0 { stack.append(contentsOf: neighbours(cr, cc)) }
        }
    }

    mutating func toggleFlag(_ r: Int, _ c: Int) {
        guard state == .playing || state == .ready else { return }
        let i = r * columns + c
        guard !cells[i].revealed else { return }
        cells[i].flagged.toggle()
    }

    private mutating func checkWin(now: Date) {
        if cells.allSatisfy({ $0.mine || $0.revealed }) {
            state = .won
            finishedAt = now
            for j in cells.indices where cells[j].mine { cells[j].flagged = true }
        }
    }
}

// MARK: - 2048

struct Game2048: Codable, Sendable {
    enum Direction: String, Codable, Sendable { case up, down, left, right }

    static let size = 4
    private(set) var tiles: [Int]          // 0 = empty, row-major
    private(set) var score = 0
    private(set) var best = 0
    private(set) var won = false
    private var rng: SplitMix
    private var undoState: [Int]?
    private var undoScore = 0

    init(seed: UInt64 = UInt64(Date().timeIntervalSince1970)) {
        tiles = Array(repeating: 0, count: Self.size * Self.size)
        rng = SplitMix(seed: seed)
        spawn()
        spawn()
    }

    var isOver: Bool {
        if tiles.contains(0) { return false }
        for r in 0..<Self.size {
            for c in 0..<Self.size {
                let v = tiles[r * Self.size + c]
                if c + 1 < Self.size, tiles[r * Self.size + c + 1] == v { return false }
                if r + 1 < Self.size, tiles[(r + 1) * Self.size + c] == v { return false }
            }
        }
        return true
    }

    var canUndo: Bool { undoState != nil }

    private mutating func spawn() {
        let empty = tiles.indices.filter { tiles[$0] == 0 }
        guard let i = empty.randomElement(using: &rng) else { return }
        tiles[i] = Int.random(in: 0..<10, using: &rng) == 0 ? 4 : 2
    }

    /// Slides and merges one line toward its start; returns the new line and points earned.
    static func slide(_ line: [Int]) -> ([Int], Int) {
        let values = line.filter { $0 != 0 }
        var out: [Int] = []
        var points = 0
        var i = 0
        while i < values.count {
            if i + 1 < values.count, values[i] == values[i + 1] {
                out.append(values[i] * 2)
                points += values[i] * 2
                i += 2
            } else {
                out.append(values[i])
                i += 1
            }
        }
        return (out + Array(repeating: 0, count: line.count - out.count), points)
    }

    /// Returns true when something moved.
    @discardableResult
    mutating func move(_ direction: Direction) -> Bool {
        let before = tiles
        var gained = 0
        let n = Self.size
        for k in 0..<n {
            let indices: [Int]
            switch direction {
            case .left: indices = (0..<n).map { k * n + $0 }
            case .right: indices = (0..<n).reversed().map { k * n + $0 }
            case .up: indices = (0..<n).map { $0 * n + k }
            case .down: indices = (0..<n).reversed().map { $0 * n + k }
            }
            let (line, points) = Self.slide(indices.map { tiles[$0] })
            for (i, v) in zip(indices, line) { tiles[i] = v }
            gained += points
        }
        guard tiles != before else { return false }
        undoState = before
        undoScore = score
        score += gained
        best = max(best, score)
        if tiles.contains(2048) { won = true }
        spawn()
        return true
    }

    mutating func undo() {
        guard let previous = undoState else { return }
        tiles = previous
        score = undoScore
        undoState = nil
    }

    mutating func restart() {
        let keepBest = best
        self = Game2048(seed: rng.next())
        best = keepBest
    }
}

// MARK: - Solitario (Klondike, robar de una en una)

struct PlayingCard: Codable, Hashable, Identifiable, Sendable {
    enum Suit: Int, Codable, CaseIterable, Sendable {
        case spades, hearts, diamonds, clubs

        var symbol: String { ["♠", "♥", "♦", "♣"][rawValue] }
        var isRed: Bool { self == .hearts || self == .diamonds }
    }

    let suit: Suit
    let rank: Int          // 1 = A … 13 = K
    var faceUp = false

    var id: Int { suit.rawValue * 13 + rank }

    var rankText: String {
        switch rank {
        case 1: "A"
        case 11: "J"
        case 12: "Q"
        case 13: "K"
        default: String(rank)
        }
    }
}

struct Solitaire: Codable, Sendable {
    enum Pile: Hashable, Codable, Sendable {
        case stock, waste, foundation(Int), tableau(Int)
    }

    private(set) var stock: [PlayingCard] = []
    private(set) var waste: [PlayingCard] = []
    private(set) var foundations: [[PlayingCard]] = Array(repeating: [], count: 4)
    private(set) var tableau: [[PlayingCard]] = Array(repeating: [], count: 7)
    private(set) var moves = 0

    init(seed: UInt64 = UInt64(Date().timeIntervalSince1970)) {
        var rng = SplitMix(seed: seed)
        var deck = PlayingCard.Suit.allCases.flatMap { s in (1...13).map { PlayingCard(suit: s, rank: $0) } }
        deck.shuffle(using: &rng)
        for column in 0..<7 {
            for row in 0...column {
                var card = deck.removeLast()
                card.faceUp = row == column
                tableau[column].append(card)
            }
        }
        stock = deck
    }

    var isWon: Bool { foundations.allSatisfy { $0.count == 13 } }

    /// Turns one card from the stock; when it is empty, the waste goes back face down.
    mutating func draw() {
        if stock.isEmpty {
            stock = waste.reversed().map { var c = $0; c.faceUp = false; return c }
            waste = []
        } else {
            var c = stock.removeLast()
            c.faceUp = true
            waste.append(c)
        }
        moves += 1
    }

    func cards(in pile: Pile) -> [PlayingCard] {
        switch pile {
        case .stock: stock
        case .waste: waste
        case .foundation(let i): foundations[i]
        case .tableau(let i): tableau[i]
        }
    }

    static func canStack(_ card: PlayingCard, onTableau top: PlayingCard?) -> Bool {
        guard let top else { return card.rank == 13 }
        return top.faceUp && top.suit.isRed != card.suit.isRed && top.rank == card.rank + 1
    }

    static func canStack(_ card: PlayingCard, onFoundation pile: [PlayingCard]) -> Bool {
        guard let top = pile.last else { return card.rank == 1 }
        return top.suit == card.suit && top.rank + 1 == card.rank
    }

    /// Moves the card at `index` of `from` (and everything above it, in the tableau) onto `to`.
    @discardableResult
    mutating func move(from: Pile, index: Int, to: Pile) -> Bool {
        let source = cards(in: from)
        guard source.indices.contains(index), source[index].faceUp, from != to else { return false }
        let moving = Array(source[index...])
        switch to {
        case .foundation(let f):
            guard moving.count == 1, Self.canStack(moving[0], onFoundation: foundations[f]) else { return false }
            foundations[f].append(moving[0])
        case .tableau(let t):
            guard Self.canStack(moving[0], onTableau: tableau[t].last) else { return false }
            tableau[t].append(contentsOf: moving)
        default:
            return false
        }
        remove(from: from, count: moving.count)
        moves += 1
        return true
    }

    private mutating func remove(from pile: Pile, count: Int) {
        switch pile {
        case .waste: waste.removeLast(count)
        case .foundation(let i): foundations[i].removeLast(count)
        case .tableau(let i):
            tableau[i].removeLast(count)
            if let last = tableau[i].indices.last { tableau[i][last].faceUp = true }
        case .stock: stock.removeLast(count)
        }
    }

    /// Double-click: send a card to its foundation if it fits, else to the first tableau column that takes it.
    @discardableResult
    mutating func autoMove(from pile: Pile, index: Int) -> Bool {
        let source = cards(in: pile)
        guard source.indices.contains(index) else { return false }
        if index == source.count - 1 {
            for f in 0..<4 where Self.canStack(source[index], onFoundation: foundations[f]) {
                return move(from: pile, index: index, to: .foundation(f))
            }
        }
        for t in 0..<7 where Pile.tableau(t) != pile && Self.canStack(source[index], onTableau: tableau[t].last) {
            return move(from: pile, index: index, to: .tableau(t))
        }
        return false
    }

    /// Sends every card that can go to the foundations (end of the game).
    mutating func finish() {
        var progress = true
        while progress {
            progress = false
            if let last = waste.indices.last, autoFoundation(.waste, last) { progress = true }
            for t in 0..<7 {
                if let last = tableau[t].indices.last, autoFoundation(.tableau(t), last) { progress = true }
            }
        }
    }

    private mutating func autoFoundation(_ pile: Pile, _ index: Int) -> Bool {
        let card = cards(in: pile)[index]
        for f in 0..<4 where Self.canStack(card, onFoundation: foundations[f]) {
            return move(from: pile, index: index, to: .foundation(f))
        }
        return false
    }
}
