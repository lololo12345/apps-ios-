import Charts
import SwiftUI

// MARK: - Terminal

@Observable
@MainActor
final class TerminalModel {
    var session = TerminalSession()
}

private struct TerminalLines: View, Equatable {
    let lines: [String]

    var body: some View {
        ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
            Text(line.isEmpty ? " " : line)
                .foregroundStyle(line.hasPrefix("mesa@") ? Color(hex32: 0x7DD3FC) : Color(hex32: 0xE5E7EB))
        }
    }
}

struct TerminalWindow: View {
    let window: DesktopWindow

    var body: some View {
        let desk = Desk.shared
        let m = desk.terminalModel(for: window.id)
        let focused = desk.focus == .terminal(window.id)
        ScrollViewReader { proxy in
            DeskScroll(id: "terminal.scroll") {
                VStack(alignment: .leading, spacing: 1) {
                    // Typing only changes the prompt row: the history (up to 400 lines) is skipped by SwiftUI.
                    TerminalLines(lines: m.session.lines).equatable()
                    HStack(spacing: 0) {
                        Text(m.session.prompt + " ").foregroundStyle(Color(hex32: 0x86EFAC))
                        Text(m.session.input).foregroundStyle(.white)
                        if focused {
                            Rectangle().fill(Color(hex32: 0x86EFAC)).frame(width: 8, height: 15)
                        }
                    }
                    .id("prompt")
                }
                .font(.system(size: 13, design: .monospaced))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
            }
            .onChange(of: m.session.lines.count) { _, _ in proxy.scrollTo("prompt", anchor: .bottom) }
        }
        .background(Color.black.opacity(0.88))
        .contentShape(Rectangle())
        .hit("terminal.text", click: { _ in desk.focus = .terminal(window.id) }, hover: true)
        .environment(\.colorScheme, .dark)
        .onAppear { desk.focus = .terminal(window.id) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("terminal")
    }
}

// MARK: - Whiteboard

struct WhiteboardWindow: View {
    @State private var color = 1
    @State private var width: Double = 4
    @State private var current: [DPoint] = []
    @Environment(\.hitPrefix) private var prefix

    var body: some View {
        let desk = Desk.shared
        VStack(spacing: 0) {
            HStack(spacing: 6) {
                ForEach(Array(Stroke.palette.enumerated()), id: \.offset) { i, hex in
                    Circle().fill(Color(hex32: hex)).frame(width: 20, height: 20)
                        .overlay(Circle().strokeBorder(.white, lineWidth: color == i ? 2.5 : 0))
                        .scaleEffect(color == i ? 1.15 : 1)
                        .hit("wb.color.\(i)", click: { _ in color = i }, hover: true)
                }
                Divider().frame(height: 18)
                ForEach([2.0, 4, 8, 14], id: \.self) { w in
                    Circle().fill(Color.primary).frame(width: w + 4, height: w + 4)
                        .frame(width: 24, height: 24)
                        .background(Circle().fill(Color.primary.opacity(width == w ? 0.15 : 0)))
                        .hit("wb.width.\(Int(w))", click: { _ in width = w }, hover: true)
                }
                Spacer()
                DeskButton(id: "wb.undo", symbol: "arrow.uturn.backward", enabled: !desk.strokes.isEmpty) { _ = desk.strokes.popLast() }
                DeskButton(id: "wb.clear", symbol: "trash", title: "Borrar", enabled: !desk.strokes.isEmpty) { withAnimation(.smooth) { desk.strokes = [] } }
            }
            .padding(10)
            GeometryReader { geo in
                ZStack {
                    Color(hex32: 0x0F172A)
                    // Finished strokes and the one being drawn are separate layers: while drawing, only the
                    // short live stroke is redrawn, not the whole board.
                    Canvas { ctx, size in
                        for s in desk.strokes { Self.draw(s, in: &ctx, size: size) }
                    }
                    Canvas { ctx, size in
                        if !current.isEmpty { Self.draw(Stroke(points: current, color: color, width: width), in: &ctx, size: size) }
                    }
                    if desk.strokes.isEmpty && current.isEmpty {
                        Text("Dibuja aquí con el puntero, o en la pestaña Mando → Pizarra del iPhone con el dedo")
                            .font(.system(size: 14)).foregroundStyle(.white.opacity(0.45)).multilineTextAlignment(.center).padding(30)
                    }
                }
                .contentShape(Rectangle())
                .hit("wb.canvas", drag: { phase in
                    // This window's own canvas (with two boards open, each draws on its own).
                    guard let f = desk.hits.frame(prefix + "wb.canvas") else { return }
                    func norm(_ p: CGPoint) -> DPoint { DPoint(x: (p.x - f.minX) / max(1, f.width), y: (p.y - f.minY) / max(1, f.height)) }
                    switch phase {
                    case .began(let p): current = [norm(p)]
                    case .changed(let p, _): current.append(norm(p))
                    case .ended:
                        if current.count > 1 { desk.strokes.append(Stroke(points: StrokeSimplifier.simplify(current), color: color, width: width)) }
                        current = []
                    }
                })
                .frame(width: geo.size.width, height: geo.size.height)
            }
        }
    }

    private static func draw(_ s: Stroke, in ctx: inout GraphicsContext, size: CGSize) {
        guard let first = s.points.first else { return }
        var path = Path()
        path.move(to: CGPoint(x: first.x * size.width, y: first.y * size.height))
        for p in s.points.dropFirst() { path.addLine(to: CGPoint(x: p.x * size.width, y: p.y * size.height)) }
        ctx.stroke(path, with: .color(Color(hex32: Stroke.palette[s.color % Stroke.palette.count])), style: StrokeStyle(lineWidth: s.width, lineCap: .round, lineJoin: .round))
    }
}

// MARK: - Presentations

struct SlidesWindow: View {
    let window: DesktopWindow

    var body: some View {
        let desk = Desk.shared
        let deck = desk.deck
        HStack(spacing: 0) {
            DeskScroll(id: "slides.list") {
                VStack(spacing: 8) {
                    ForEach(Array(deck.slides.enumerated()), id: \.element.id) { i, slide in
                        HStack(alignment: .top, spacing: 6) {
                            Text("\(i + 1)").font(.system(size: 11, weight: .bold)).foregroundStyle(.secondary).frame(width: 14)
                            SlideView(slide: slide, scale: 0.18)
                                .frame(width: 128, height: 72)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(i == deck.current ? Color.accentColor : .white.opacity(0.15), lineWidth: i == deck.current ? 2.5 : 1))
                        }
                        .contentShape(Rectangle())
                        .hit("slide.thumb.\(i)", click: { _ in withAnimation(.smooth) { desk.deck.current = i } }, hover: true)
                    }
                    DeskButton(id: "slides.add", symbol: "plus", title: "Diapositiva") { withAnimation(.snappy) { desk.deck.addSlide() } }
                }
                .padding(10)
            }
            .frame(width: 170)
            .background(Color.primary.opacity(0.04))
            VStack(spacing: 10) {
                HStack {
                    DeskButton(id: "slides.prev", symbol: "chevron.left", enabled: deck.current > 0) { withAnimation(.smooth) { desk.deck.previous() } }
                    DeskButton(id: "slides.next", symbol: "chevron.right", enabled: deck.current < deck.slides.count - 1) { withAnimation(.smooth) { desk.deck.next() } }
                    Spacer()
                    DeskButton(id: "slides.delete", symbol: "trash", enabled: deck.slides.count > 1) { withAnimation(.snappy) { desk.deck.removeCurrent() } }
                    DeskButton(id: "slides.present", symbol: "play.fill", title: "Presentar", tint: AppID.slides.tint, prominent: true) {
                        withAnimation(.spring(duration: 0.45)) { desk.wm.toggleFullScreen(window.id) }
                    }
                }
                if let slide = deck.currentSlide {
                    GeometryReader { geo in
                        let w = min(geo.size.width, geo.size.height * 16 / 9)
                        SlideView(slide: slide, scale: w / 960)
                            .frame(width: w, height: w * 9 / 16)
                            .clipShape(RoundedRectangle(cornerRadius: window.fullScreen ? 0 : 10))
                            .shadow(color: .black.opacity(0.3), radius: 12, y: 6)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .id(slide.id)
                            .transition(.push(from: .trailing))
                    }
                    if !window.fullScreen {
                        VStack(alignment: .leading, spacing: 6) {
                            DeskField(id: "slides.title", text: slide.title, placeholder: "Título", target: .slideTitle, font: .system(size: 14, weight: .semibold))
                            DeskField(id: "slides.bullets", text: slide.bullets.joined(separator: "\n"), placeholder: "Puntos (uno por línea)", target: .slideBullets, font: .system(size: 13), multiline: true)
                        }
                        .padding(10)
                        .background(RoundedRectangle(cornerRadius: 10).fill(Color.primary.opacity(0.05)))
                    }
                }
            }
            .padding(12)
        }
    }
}

/// A slide drawn at 960×540, scaled.
struct SlideView: View {
    let slide: Slide
    let scale: CGFloat

    private static let themes: [[Color]] = [
        [Color(hex32: 0x1E3A8A), Color(hex32: 0x7C3AED)],
        [Color(hex32: 0x0F766E), Color(hex32: 0x0EA5E9)],
        [Color(hex32: 0x9A3412), Color(hex32: 0xDB2777)],
        [Color(hex32: 0x111827), Color(hex32: 0x374151)],
    ]

    var body: some View {
        let colors = Self.themes[slide.theme % Self.themes.count]
        ZStack(alignment: .topLeading) {
            LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
            RadialGradient(colors: [.white.opacity(0.18), .clear], center: .topTrailing, startRadius: 0, endRadius: 500)
            VStack(alignment: .leading, spacing: 26) {
                Text(slide.title).font(.system(size: 58, weight: .heavy, design: .rounded))
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(Array(slide.bullets.enumerated()), id: \.offset) { _, b in
                        if !b.isEmpty {
                            HStack(alignment: .firstTextBaseline, spacing: 14) {
                                Circle().fill(.white.opacity(0.8)).frame(width: 12, height: 12)
                                Text(b).font(.system(size: 32, weight: .medium))
                            }
                        }
                    }
                }
            }
            .foregroundStyle(.white)
            .padding(60)
        }
        .frame(width: 960, height: 540)
        .scaleEffect(scale, anchor: .topLeading)
        .frame(width: 960 * scale, height: 540 * scale, alignment: .topLeading)
    }
}

// MARK: - System monitor

@Observable
@MainActor
final class MonitorSamples {
    var fps: [Double] = []
    var memory: [Double] = []
    var battery: [Double] = []
}

struct MonitorWindow: View {
    @State private var samples = MonitorSamples()

    var body: some View {
        let desk = Desk.shared
        let s = desk.services
        DeskScroll(id: "monitor.scroll") {
            VStack(spacing: 12) {
                HStack(spacing: 12) {
                    gauge("Batería", s.batteryText, Double(s.batteryLevel), s.batterySymbol, s.batteryLevel < 0.2 ? .red : .green)
                    gauge("Temperatura", s.thermalText, thermalLevel(s.thermal), "thermometer.medium", thermalLevel(s.thermal) > 0.5 ? .orange : .teal)
                    gauge("Red", s.online ? "En línea" : "Sin red", s.online ? 1 : 0, s.online ? "wifi" : "wifi.slash", .blue)
                }
                chart("Fotogramas por segundo", samples.fps, unit: "fps", tint: .green, maxY: 130)
                chart("Memoria disponible para Mesa", samples.memory, unit: "MB", tint: .purple, maxY: (samples.memory.max() ?? 1000) * 1.2)
                Grid(alignment: .leading, horizontalSpacing: 18, verticalSpacing: 6) {
                    GridRow { Text("Pantalla externa").foregroundStyle(.secondary); Text(desk.externalConnected ? desk.externalName : "No conectada") }
                    GridRow { Text("Resolución del escritorio").foregroundStyle(.secondary); Text("\(Int(desk.size.width)) × \(Int(desk.size.height)) pt") }
                    GridRow { Text("Ventanas abiertas").foregroundStyle(.secondary); Text("\(desk.windows.windowCount)") }
                    GridRow { Text("Memoria física").foregroundStyle(.secondary); Text(ByteFormat.string(Int64(ProcessInfo.processInfo.physicalMemory))) }
                    GridRow { Text("Núcleos").foregroundStyle(.secondary); Text("\(ProcessInfo.processInfo.activeProcessorCount)") }
                    GridRow { Text("Encendido desde hace").foregroundStyle(.secondary); Text(uptime) }
                }
                .font(.system(size: 12))
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(12)
                .background(RoundedRectangle(cornerRadius: 12).fill(Color.primary.opacity(0.05)))
            }
            .padding(14)
        }
        .task {
            while !Task.isCancelled {
                samples.fps.append(FrameCounter.shared.fps)
                samples.memory.append(Double(DeskServices.availableMemory()) / 1_000_000)
                samples.battery.append(Double(s.batteryLevel))
                if samples.fps.count > 60 { samples.fps.removeFirst() }
                if samples.memory.count > 60 { samples.memory.removeFirst() }
                if samples.battery.count > 60 { samples.battery.removeFirst() }
                try? await Task.sleep(for: .seconds(1))
            }
        }
        .onAppear { FrameCounter.shared.start() }
        .onDisappear { FrameCounter.shared.stop() }
    }

    private var uptime: String {
        let t = Int(ProcessInfo.processInfo.systemUptime)
        return t >= 86_400 ? "\(t / 86_400) d \(t % 86_400 / 3600) h" : "\(t / 3600) h \(t % 3600 / 60) min"
    }

    private func thermalLevel(_ t: ProcessInfo.ThermalState) -> Double {
        switch t {
        case .nominal: 0.2
        case .fair: 0.45
        case .serious: 0.75
        case .critical: 1
        @unknown default: 0.2
        }
    }

    private func gauge(_ title: String, _ value: String, _ level: Double, _ symbol: String, _ tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Label(title, systemImage: symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(tint)
            Text(value).font(.system(size: 20, weight: .bold, design: .rounded)).contentTransition(.numericText())
            Gauge(value: level) { EmptyView() }.gaugeStyle(.accessoryLinearCapacity).tint(tint)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 12).fill(tint.opacity(0.08)))
    }

    private func chart(_ title: String, _ data: [Double], unit: String, tint: Color, maxY: Double) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.system(size: 12, weight: .semibold))
                Spacer()
                Text(data.last.map { "\(Int($0)) \(unit)" } ?? "—").font(.system(size: 12, weight: .bold)).monospacedDigit()
            }
            Chart(Array(data.enumerated()), id: \.offset) { i, v in
                AreaMark(x: .value("t", i), y: .value(unit, v))
                    .foregroundStyle(LinearGradient(colors: [tint.opacity(0.45), tint.opacity(0.02)], startPoint: .top, endPoint: .bottom))
                    .interpolationMethod(.catmullRom)
                LineMark(x: .value("t", i), y: .value(unit, v))
                    .foregroundStyle(tint)
                    .interpolationMethod(.catmullRom)
            }
            .chartYScale(domain: 0...max(1, maxY))
            .chartXAxis(.hidden)
            .frame(height: 90)
        }
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 12).fill(Color.primary.opacity(0.05)))
    }
}

/// Measures real frames per second with a display link (only while the monitor is open).
@MainActor
final class FrameCounter: NSObject {
    static let shared = FrameCounter()
    private var link: CADisplayLink?
    private var frames = 0
    private var last = CACurrentMediaTime()
    private(set) var fps: Double = 0
    private var users = 0

    func start() {
        users += 1
        guard link == nil else { return }
        let l = CADisplayLink(target: self, selector: #selector(tick))
        l.preferredFrameRateRange = CAFrameRateRange(minimum: 60, maximum: 120, preferred: 120)
        l.add(to: .main, forMode: .common)
        link = l
    }

    func stop() {
        users = max(0, users - 1)
        guard users == 0 else { return }
        link?.invalidate()
        link = nil
    }

    @objc private func tick() {
        frames += 1
        let now = CACurrentMediaTime()
        if now - last >= 0.5 {
            fps = Double(frames) / (now - last)
            frames = 0
            last = now
        }
    }
}
