import SwiftUI

// MARK: - 2048

@Observable
@MainActor
final class Game2048Model {
    var game = Game2048()
    var bump = 0

    func move(_ d: Game2048.Direction) {
        withAnimation(.snappy(duration: 0.18)) {
            if game.move(d) { bump += 1 }
        }
        let desk = Desk.shared
        if game.score > desk.bestScores["2048", default: 0] { desk.bestScores["2048"] = game.score }
    }

    func restart() { withAnimation(.smooth) { game.restart() } }
}

struct Game2048Window: View {
    let window: DesktopWindow

    var body: some View {
        let desk = Desk.shared
        let m = desk.model(window.id) { Game2048Model() }
        VStack(spacing: 14) {
            HStack(spacing: 10) {
                Text("2048").font(.system(size: 34, weight: .black, design: .rounded)).foregroundStyle(Color(hex32: 0xF59E0B))
                Spacer()
                scoreBox("Puntos", m.game.score)
                scoreBox("Récord", max(m.game.score, desk.bestScores["2048", default: 0]))
            }
            HStack {
                Text("Usa las flechas del teclado o desliza en el trackpad").font(.system(size: 12)).foregroundStyle(.secondary)
                Spacer()
                DeskButton(id: "2048.undo", symbol: "arrow.uturn.backward", enabled: m.game.canUndo) { withAnimation(.snappy) { m.game.undo() } }
                DeskButton(id: "2048.new", symbol: "arrow.clockwise", title: "Nueva") { m.restart() }
            }
            GeometryReader { geo in
                let side = min(geo.size.width, geo.size.height)
                let n = Game2048.size
                let gap: CGFloat = 10
                let cell = (side - gap * CGFloat(n + 1)) / CGFloat(n)
                ZStack {
                    RoundedRectangle(cornerRadius: 14).fill(Color(hex32: 0x3F3A36))
                    VStack(spacing: gap) {
                        ForEach(0..<n, id: \.self) { r in
                            HStack(spacing: gap) {
                                ForEach(0..<n, id: \.self) { c in
                                    tile(m.game.tiles[r * n + c], size: cell)
                                }
                            }
                        }
                    }
                    if m.game.isOver || m.game.won {
                        RoundedRectangle(cornerRadius: 14).fill(.black.opacity(0.45))
                        VStack(spacing: 10) {
                            Text(m.game.won ? "¡2048!" : "Fin de la partida").font(.system(size: 28, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                            DeskButton(id: "2048.again", symbol: "arrow.clockwise", title: "Otra vez", tint: Color(hex32: 0xF59E0B), prominent: true) { m.restart() }
                        }
                        .transition(.scale.combined(with: .opacity))
                    }
                }
                .frame(width: side, height: side)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .hit("2048.board", scroll: { delta in
                    swipe(delta, m)
                })
            }
        }
        .padding(16)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("game2048")
    }

    @State private var accumulated = CGSize.zero
    @State private var lastSwipe = Date.distantPast

    private func swipe(_ delta: CGSize, _ m: Game2048Model) {
        accumulated.width += delta.width
        accumulated.height += delta.height
        guard Date().timeIntervalSince(lastSwipe) > 0.25, max(abs(accumulated.width), abs(accumulated.height)) > 60 else { return }
        let d: Game2048.Direction = abs(accumulated.width) > abs(accumulated.height)
            ? (accumulated.width > 0 ? .right : .left)
            : (accumulated.height > 0 ? .down : .up)
        accumulated = .zero
        lastSwipe = Date()
        m.move(d)
    }

    private func scoreBox(_ title: String, _ value: Int) -> some View {
        VStack(spacing: 0) {
            Text(title.uppercased()).font(.system(size: 9, weight: .bold)).foregroundStyle(.white.opacity(0.7))
            Text("\(value)").font(.system(size: 18, weight: .heavy, design: .rounded)).foregroundStyle(.white)
                .contentTransition(.numericText(value: Double(value)))
        }
        .padding(.horizontal, 14).padding(.vertical, 6)
        .background(RoundedRectangle(cornerRadius: 10).fill(Color(hex32: 0x57534E)))
    }

    private func tile(_ v: Int, size: CGFloat) -> some View {
        let colors: [Int: UInt32] = [2: 0xEEE4DA, 4: 0xEDE0C8, 8: 0xF2B179, 16: 0xF59563, 32: 0xF67C5F, 64: 0xF65E3B,
                                     128: 0xEDCF72, 256: 0xEDCC61, 512: 0xEDC850, 1024: 0xEDC53F, 2048: 0xEDC22E]
        return ZStack {
            RoundedRectangle(cornerRadius: 8).fill(v == 0 ? Color.white.opacity(0.08) : Color(hex32: colors[v] ?? 0x3C3A32))
            if v > 0 {
                Text("\(v)")
                    .font(.system(size: size * (v >= 1000 ? 0.28 : v >= 100 ? 0.34 : 0.42), weight: .heavy, design: .rounded))
                    .foregroundStyle(v <= 4 ? Color(hex32: 0x776E65) : .white)
                    .transition(.scale(scale: 0.6).combined(with: .opacity))
            }
        }
        .frame(width: size, height: size)
        .id("\(v)")
    }
}

// MARK: - Minesweeper

@Observable
@MainActor
final class MinesweeperModel {
    var game = Minesweeper()
    var difficulty = Minesweeper.Difficulty.easy
    var flagMode = false

    func restart() { withAnimation(.smooth) { game = Minesweeper(difficulty: difficulty) } }
}

struct MinesweeperWindow: View {
    let window: DesktopWindow

    var body: some View {
        let desk = Desk.shared
        let m = desk.model(window.id) { MinesweeperModel() }
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                DeskSegmented(id: "mines.level", options: Minesweeper.Difficulty.allCases.map { ($0, $0.title) }, selection: m.difficulty) {
                    m.difficulty = $0
                    m.restart()
                }
                .fixedSize()
                Spacer(minLength: 4)
                Label("\(m.game.flagsLeft)", systemImage: "flag.fill").foregroundStyle(.red)
                TimelineView(.periodic(from: .now, by: 1)) { ctx in
                    Label("\(m.game.seconds(at: ctx.date))", systemImage: "timer").monospacedDigit()
                }
                DeskButton(id: "mines.flag", symbol: m.flagMode ? "flag.fill" : "flag", tint: .red, prominent: m.flagMode) { m.flagMode.toggle() }
                DeskButton(id: "mines.new", symbol: face(m.game.state)) { m.restart() }
            }
            .font(.system(size: 13, weight: .semibold))
            GeometryReader { geo in
                let cell = min((geo.size.width - 4) / CGFloat(m.game.columns), (geo.size.height - 4) / CGFloat(m.game.rows))
                VStack(spacing: 2) {
                    ForEach(0..<m.game.rows, id: \.self) { r in
                        HStack(spacing: 2) {
                            ForEach(0..<m.game.columns, id: \.self) { c in
                                cellView(m, r, c, size: cell - 2)
                            }
                        }
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            if m.game.state == .won || m.game.state == .lost {
                Text(m.game.state == .won ? "¡Has despejado el campo en \(m.game.seconds()) s!" : "¡Boom! Prueba otra vez.")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(m.game.state == .won ? .green : .red)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else {
                Text("Clic para descubrir · clic derecho para poner bandera").font(.system(size: 11)).foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("minesweeper")
    }

    private func face(_ s: Minesweeper.State) -> String {
        switch s {
        case .won: "face.smiling.inverse"
        case .lost: "xmark.octagon"
        default: "face.smiling"
        }
    }

    private func cellView(_ m: MinesweeperModel, _ r: Int, _ c: Int, size: CGFloat) -> some View {
        let cell = m.game.cell(r, c)
        let numberColors: [Color] = [.clear, .blue, .green, .red, .purple, .orange, .teal, .pink, .gray]
        let over = m.game.state == .won || m.game.state == .lost
        return ZStack {
            RoundedRectangle(cornerRadius: 4)
                .fill(cell.revealed ? (cell.mine ? Color.red.opacity(0.8) : Color.primary.opacity(0.06)) : Color(hex32: 0x64748B).opacity(0.55))
            if cell.revealed {
                if cell.mine {
                    Image(systemName: "burst.fill").foregroundStyle(.white)
                } else if cell.adjacent > 0 {
                    Text("\(cell.adjacent)").font(.system(size: size * 0.55, weight: .heavy, design: .rounded)).foregroundStyle(numberColors[cell.adjacent])
                }
            } else if cell.flagged {
                Image(systemName: "flag.fill").foregroundStyle(.red).transition(.scale)
            } else if over && cell.mine {
                Image(systemName: "burst").foregroundStyle(.white.opacity(0.7))
            }
        }
        .font(.system(size: size * 0.45))
        .frame(width: size, height: size)
        .contentShape(Rectangle())
        .hit("mines.\(r).\(c)", click: { _ in
            withAnimation(.snappy(duration: 0.2)) {
                if m.flagMode { m.game.toggleFlag(r, c) } else { m.game.reveal(r, c) }
            }
            if m.game.state == .won {
                let key = "minas.\(m.difficulty.rawValue)"
                let s = m.game.seconds()
                if s < Desk.shared.bestScores[key, default: .max] { Desk.shared.bestScores[key] = s }
            }
        }, rightClick: {
            withAnimation(.snappy(duration: 0.2)) { m.game.toggleFlag(r, c) }
            return []
        }, hover: true)
        .accessibilityElement()
        .accessibilityIdentifier("mines.\(r).\(c)")
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Solitaire

@Observable
@MainActor
final class SolitaireModel {
    var game = Solitaire()
    var selected: (pile: Solitaire.Pile, index: Int)?
    var history: [Solitaire] = []

    func tap(_ pile: Solitaire.Pile, _ index: Int?) {
        if pile == .stock {
            record { game.draw() }
            selected = nil
            return
        }
        if let sel = selected {
            if sel.pile == pile && (index == nil || index == sel.index) { selected = nil; return }
            var copy = game
            if copy.move(from: sel.pile, index: sel.index, to: pile) {
                history.append(game)
                withAnimation(.snappy(duration: 0.25)) { game = copy }
                selected = nil
                return
            }
        }
        if let index, game.cards(in: pile).indices.contains(index), game.cards(in: pile)[index].faceUp,
           pile != .stock, !(pile == .waste && index != game.cards(in: pile).count - 1) {
            selected = (pile, index)
        } else {
            selected = nil
        }
    }

    func auto(_ pile: Solitaire.Pile, _ index: Int) {
        selected = nil
        record { _ = game.autoMove(from: pile, index: index) }
    }

    func record(_ change: () -> Void) {
        let before = game
        withAnimation(.snappy(duration: 0.25)) { change() }
        if game.moves != before.moves || game.cards(in: .stock).count != before.cards(in: .stock).count { history.append(before) }
    }

    func undo() {
        guard let last = history.popLast() else { return }
        withAnimation(.snappy) { game = last }
        selected = nil
    }

    func restart() {
        withAnimation(.smooth) { game = Solitaire() }
        history = []
        selected = nil
    }
}

struct SolitaireWindow: View {
    let window: DesktopWindow

    var body: some View {
        let desk = Desk.shared
        let m = desk.model(window.id) { SolitaireModel() }
        GeometryReader { geo in
            let cw = min((geo.size.width - 32 - 6 * 10) / 7, 92)
            let ch = cw * 1.4
            VStack(alignment: .leading, spacing: 16) {
                HStack(alignment: .top, spacing: 10) {
                    pileSlot(m, .stock, cw, ch) {
                        if m.game.cards(in: .stock).isEmpty {
                            Image(systemName: "arrow.counterclockwise").font(.system(size: cw * 0.3)).foregroundStyle(.white.opacity(0.6))
                        } else {
                            CardView(card: m.game.cards(in: .stock).last!, width: cw)
                        }
                    }
                    ZStack {
                        RoundedRectangle(cornerRadius: cw * 0.1).strokeBorder(.white.opacity(0.2), lineWidth: 1.5)
                        let waste = m.game.cards(in: .waste)
                        ForEach(Array(waste.suffix(3).enumerated()), id: \.element.id) { i, card in
                            let index = waste.count - min(3, waste.count) + i
                            CardView(card: card, width: cw, selected: isSelected(m, .waste, index))
                                .offset(x: CGFloat(i) * cw * 0.22)
                                .hit("sol.waste.\(index)", click: { _ in m.tap(.waste, index) }, doubleClick: { _ in m.auto(.waste, index) }, hover: true)
                        }
                    }
                    .frame(width: cw * 1.45, height: ch, alignment: .leading)
                    Spacer(minLength: 0)
                    ForEach(0..<4, id: \.self) { f in
                        pileSlot(m, .foundation(f), cw, ch) {
                            if let top = m.game.cards(in: .foundation(f)).last {
                                CardView(card: top, width: cw)
                            } else {
                                Text(PlayingCard.Suit(rawValue: f)?.symbol ?? "").font(.system(size: cw * 0.4)).foregroundStyle(.white.opacity(0.25))
                            }
                        }
                    }
                }
                HStack(alignment: .top, spacing: 10) {
                    ForEach(0..<7, id: \.self) { t in
                        let cards = m.game.cards(in: .tableau(t))
                        ZStack(alignment: .top) {
                            RoundedRectangle(cornerRadius: cw * 0.1).strokeBorder(.white.opacity(0.2), lineWidth: 1.5).frame(width: cw, height: ch)
                                .contentShape(Rectangle())
                                .hit("sol.col.\(t)", click: { _ in m.tap(.tableau(t), nil) })
                            ForEach(Array(cards.enumerated()), id: \.element.id) { i, card in
                                CardView(card: card, width: cw, selected: isSelected(m, .tableau(t), i))
                                    .offset(y: offset(cards, upTo: i, ch: ch))
                                    .hit("sol.t.\(t).\(i)", click: { _ in m.tap(.tableau(t), i) }, doubleClick: { _ in m.auto(.tableau(t), i) }, hover: true)
                            }
                        }
                        .frame(width: cw, alignment: .top)
                    }
                }
                Spacer(minLength: 0)
                HStack {
                    Text("Movimientos: \(m.game.moves)").monospacedDigit().contentTransition(.numericText())
                    Spacer()
                    if m.game.isWon {
                        Text("¡Ganaste!").font(.system(size: 15, weight: .heavy)).foregroundStyle(.yellow)
                    }
                    DeskButton(id: "sol.undo", symbol: "arrow.uturn.backward", enabled: !m.history.isEmpty) { m.undo() }
                    DeskButton(id: "sol.finish", symbol: "wand.and.stars", title: "Terminar") { m.record { m.game.finish() } }
                    DeskButton(id: "sol.new", symbol: "arrow.clockwise", title: "Nueva") { m.restart() }
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.white)
            }
            .padding(16)
        }
        .background(
            RadialGradient(colors: [Color(hex32: 0x1F7A4A), Color(hex32: 0x0B3D24)], center: .center, startRadius: 40, endRadius: 700)
        )
        .environment(\.colorScheme, .dark)
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("solitaire")
    }

    private func isSelected(_ m: SolitaireModel, _ pile: Solitaire.Pile, _ index: Int) -> Bool {
        guard let s = m.selected, s.pile == pile else { return false }
        return pile == .waste ? index == s.index : index >= s.index
    }

    private func offset(_ cards: [PlayingCard], upTo i: Int, ch: CGFloat) -> CGFloat {
        cards.prefix(i).reduce(0) { $0 + ($1.faceUp ? ch * 0.26 : ch * 0.12) }
    }

    private func pileSlot(_ m: SolitaireModel, _ pile: Solitaire.Pile, _ cw: CGFloat, _ ch: CGFloat, @ViewBuilder content: () -> some View) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: cw * 0.1).strokeBorder(.white.opacity(0.2), lineWidth: 1.5)
            content()
        }
        .frame(width: cw, height: ch)
        .contentShape(Rectangle())
        .hit("sol.pile.\(pileName(pile))", click: { _ in
            let count = m.game.cards(in: pile).count
            m.tap(pile, pile == .stock ? nil : (count > 0 ? count - 1 : nil))
        }, hover: true)
    }

    private func pileName(_ p: Solitaire.Pile) -> String {
        switch p {
        case .stock: "stock"
        case .waste: "waste"
        case .foundation(let i): "f\(i)"
        case .tableau(let i): "t\(i)"
        }
    }
}

struct CardView: View {
    let card: PlayingCard
    let width: CGFloat
    var selected = false

    var body: some View {
        let h = width * 1.4
        ZStack {
            if card.faceUp {
                RoundedRectangle(cornerRadius: width * 0.1).fill(.white)
                VStack(alignment: .leading, spacing: 0) {
                    Text(card.rankText).font(.system(size: width * 0.24, weight: .bold, design: .rounded))
                    Text(card.suit.symbol).font(.system(size: width * 0.2))
                    Spacer(minLength: 0)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .padding(width * 0.07)
                Text(card.suit.symbol).font(.system(size: width * 0.48)).offset(y: width * 0.12)
            } else {
                RoundedRectangle(cornerRadius: width * 0.1)
                    .fill(LinearGradient(colors: [Color(hex32: 0x2563EB), Color(hex32: 0x7C3AED)], startPoint: .topLeading, endPoint: .bottomTrailing))
                RoundedRectangle(cornerRadius: width * 0.07).strokeBorder(.white.opacity(0.45), lineWidth: 1.5).padding(width * 0.07)
                Image(systemName: "sparkles").font(.system(size: width * 0.28)).foregroundStyle(.white.opacity(0.7))
            }
        }
        .foregroundStyle(card.suit.isRed ? Color(hex32: 0xDC2626) : Color(hex32: 0x111827))
        .frame(width: width, height: h)
        .overlay(RoundedRectangle(cornerRadius: width * 0.1).strokeBorder(selected ? Color.yellow : .black.opacity(0.15), lineWidth: selected ? 3 : 0.5))
        .shadow(color: .black.opacity(0.25), radius: 2, y: 1)
        .offset(y: selected ? -4 : 0)
    }
}
