import SwiftUI

/// Mando: media controls, a presenter remote (with notes and the next slide) and a drawing pad
/// that paints on the desktop whiteboard.
struct RemoteTab: View {
    enum Mode: String, CaseIterable, Identifiable {
        case media = "Multimedia", slides = "Presentar", draw = "Pizarra"
        var id: String { rawValue }
        var symbol: String {
            switch self {
            case .media: "play.circle.fill"
            case .slides: "play.rectangle.fill"
            case .draw: "pencil.tip.crop.circle"
            }
        }
    }

    @State private var mode: Mode = LaunchOptions.value(after: "-remote").flatMap(Mode.init(rawValue:)) ?? .media
    @State private var pulse = 0

    var body: some View {
        NavigationStack {
            VStack(spacing: 14) {
                Picker("Modo", selection: $mode) {
                    ForEach(Mode.allCases) { Label($0.rawValue, systemImage: $0.symbol).tag($0) }
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("remote.mode")
                Group {
                    switch mode {
                    case .media: MediaRemote(pulse: $pulse)
                    case .slides: SlidesRemote(pulse: $pulse)
                    case .draw: DrawPad()
                    }
                }
                .frame(maxHeight: .infinity, alignment: .top)
                .transition(.blurReplace)
            }
            .animation(.smooth, value: mode)
            .padding(.horizontal, Metrics.gutter)
            .background(AppBackground(glow: Palette.secondary).ignoresSafeArea())
            .navigationTitle("Mando")
            .navigationBarTitleDisplayMode(.inline)
            .sensoryFeedback(.impact(weight: .medium), trigger: pulse) { _, _ in Desk.shared.settings.clickHaptics }
        }
    }
}

private struct MediaRemote: View {
    @Binding var pulse: Int

    var body: some View {
        let s = Desk.shared.services
        VStack(spacing: 18) {
            VStack(spacing: 10) {
                ZStack {
                    RoundedRectangle(cornerRadius: 22).fill(AppID.music.gradient)
                    if let art = s.artwork {
                        Image(uiImage: art).resizable().scaledToFill()
                    } else {
                        Image(systemName: "music.note").font(.system(size: 54, weight: .semibold)).foregroundStyle(.white)
                    }
                }
                .frame(width: 170, height: 170)
                .clipShape(RoundedRectangle(cornerRadius: 22))
                .shadow(color: .black.opacity(0.25), radius: 14, y: 8)
                Text(s.nowPlayingTitle).font(.headline).lineLimit(1)
                Text(s.nowPlayingArtist).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            .frame(maxWidth: .infinity)
            .heroCard(tint: AppID.music.tint)

            GlassEffectContainer(spacing: 14) {
                HStack(spacing: 14) {
                    round("gobackward.10", "remote.back10") { s.seekVideo(by: -10) }
                    round("backward.fill", "remote.prev") { s.previousTrack() }
                    round(s.isPlaying ? "pause.fill" : "play.fill", "remote.play", big: true) { s.togglePlayback() }
                    round("forward.fill", "remote.next") { s.nextTrack() }
                    round("goforward.10", "remote.fwd10") { s.seekVideo(by: 10) }
                }
            }
            Text("Controla la música del iPhone o el vídeo abierto en el escritorio.")
                .font(.footnote).foregroundStyle(.secondary).multilineTextAlignment(.center)
        }
    }

    @ViewBuilder
    private func round(_ symbol: String, _ id: String, big: Bool = false, action: @escaping () -> Void) -> some View {
        let button = Button {
            pulse += 1
            action()
        } label: {
            Image(systemName: symbol)
                .font(big ? .title : .title3)
                .contentTransition(.symbolEffect(.replace))
                .frame(width: big ? 64 : 44, height: big ? 64 : 44)
        }
        .buttonBorderShape(.circle)
        .accessibilityIdentifier(id)
        if big { button.buttonStyle(.glassProminent) } else { button.buttonStyle(.glass) }
    }
}

private struct SlidesRemote: View {
    @Binding var pulse: Int

    var body: some View {
        let desk = Desk.shared
        let deck = desk.deck
        let presenting = desk.wm.windows.contains { $0.app == .slides && $0.fullScreen }
        ScrollView {
            VStack(spacing: 14) {
                if let slide = deck.currentSlide {
                    VStack(alignment: .leading, spacing: 10) {
                        HStack {
                            Text("Diapositiva \(deck.current + 1) de \(deck.slides.count)")
                                .font(.caption.weight(.heavy)).textCase(.uppercase).foregroundStyle(AppID.slides.tint.ink)
                                .contentTransition(.numericText())
                            Spacer()
                            if presenting {
                                Label("En pantalla", systemImage: "dot.radiowaves.left.and.right")
                                    .font(.caption.weight(.bold))
                                    .padding(.horizontal, 10).padding(.vertical, 5)
                                    .glassEffect(.regular.tint(AppID.slides.tint.opacity(0.3)), in: .capsule)
                            }
                        }
                        GeometryReader { geo in
                            SlideView(slide: slide, scale: geo.size.width / 960)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                        .aspectRatio(16 / 9, contentMode: .fit)
                        .id(slide.id)
                        .transition(.push(from: .trailing))
                        if !slide.notes.isEmpty {
                            Label(slide.notes, systemImage: "text.bubble")
                                .font(.subheadline)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        if let next = deck.nextSlide {
                            HStack(spacing: 10) {
                                Text("Siguiente").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                                SlideView(slide: next, scale: 0.1).clipShape(RoundedRectangle(cornerRadius: 4))
                                Text(next.title).font(.footnote.weight(.semibold)).lineLimit(1)
                            }
                        }
                    }
                    .heroCard(tint: AppID.slides.tint)
                }
                HStack(spacing: 12) {
                    Button {
                        pulse += 1
                        withAnimation(.smooth) { desk.deck.previous() }
                    } label: {
                        Label("Anterior", systemImage: "chevron.left").frame(maxWidth: .infinity, minHeight: 60)
                    }
                    .buttonStyle(.glass)
                    .disabled(deck.current == 0)
                    .accessibilityIdentifier("remote.slidePrev")
                    Button {
                        pulse += 1
                        withAnimation(.smooth) { desk.deck.next() }
                    } label: {
                        Label("Siguiente", systemImage: "chevron.right").frame(maxWidth: .infinity, minHeight: 60)
                    }
                    .buttonStyle(.glassProminent)
                    .disabled(deck.current >= deck.slides.count - 1)
                    .accessibilityIdentifier("remote.slideNext")
                }
                .font(.headline)
                Button {
                    pulse += 1
                    togglePresenting(presenting)
                } label: {
                    Label(presenting ? "Terminar la presentación" : "Presentar en la pantalla", systemImage: presenting ? "stop.fill" : "play.fill")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
                .controlSize(.large)
                .accessibilityIdentifier("remote.present")
            }
            .padding(.bottom, 20)
        }
        .scrollIndicators(.hidden)
    }

    private func togglePresenting(_ presenting: Bool) {
        let desk = Desk.shared
        if let w = desk.wm.windows.first(where: { $0.app == .slides }) {
            desk.focusWindow(w.id)
            withAnimation(.spring(duration: 0.45)) { desk.wm.toggleFullScreen(w.id) }
        } else {
            let id = desk.open(.slides)
            withAnimation(.spring(duration: 0.45)) { desk.wm.toggleFullScreen(id) }
        }
    }
}

/// Draw with a finger; strokes appear on the desktop whiteboard at the same time.
private struct DrawPad: View {
    @State private var color = 0
    @State private var current: [DPoint] = []

    var body: some View {
        let desk = Desk.shared
        VStack(spacing: 12) {
            HStack(spacing: 8) {
                ForEach(Array(Stroke.palette.enumerated()), id: \.offset) { i, hex in
                    Button {
                        color = i
                    } label: {
                        Circle().fill(Color(hex32: hex)).frame(width: 26, height: 26)
                            .overlay(Circle().strokeBorder(Color.primary, lineWidth: color == i ? 2.5 : 0.5))
                            .scaleEffect(color == i ? 1.15 : 1)
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel("Color \(i + 1)")
                }
            }
            .animation(.snappy, value: color)
            GeometryReader { geo in
                ZStack {
                    RoundedRectangle(cornerRadius: 22).fill(Color(hex32: 0x0F172A))
                    Canvas { ctx, size in
                        for s in desk.strokes + (current.count > 1 ? [Stroke(points: current, color: color, width: 4)] : []) {
                            guard let first = s.points.first else { continue }
                            var path = Path()
                            path.move(to: CGPoint(x: first.x * size.width, y: first.y * size.height))
                            for p in s.points.dropFirst() { path.addLine(to: CGPoint(x: p.x * size.width, y: p.y * size.height)) }
                            ctx.stroke(path, with: .color(Color(hex32: Stroke.palette[s.color % Stroke.palette.count])),
                                       style: StrokeStyle(lineWidth: s.width * 0.6, lineCap: .round, lineJoin: .round))
                        }
                    }
                    if desk.strokes.isEmpty && current.isEmpty {
                        Text("Dibuja aquí: se ve en la Pizarra del escritorio")
                            .font(.subheadline).foregroundStyle(.white.opacity(0.5))
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 22))
                .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                    current.append(DPoint(x: v.location.x / geo.size.width, y: v.location.y / geo.size.height))
                }.onEnded { _ in
                    if current.count > 1 {
                        desk.strokes.append(Stroke(points: StrokeSimplifier.simplify(current), color: color, width: 5))
                        if !desk.wm.runningApps.contains(.whiteboard) { desk.open(.whiteboard) }
                    }
                    current = []
                })
            }
            .aspectRatio(16 / 10, contentMode: .fit)
            .accessibilityIdentifier("remote.drawpad")
            HStack(spacing: 12) {
                Button {
                    _ = desk.strokes.popLast()
                } label: {
                    Label("Deshacer", systemImage: "arrow.uturn.backward").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
                .disabled(desk.strokes.isEmpty)
                Button(role: .destructive) {
                    withAnimation(.smooth) { desk.strokes = [] }
                } label: {
                    Label("Borrar", systemImage: "trash").frame(maxWidth: .infinity)
                }
                .buttonStyle(.glass)
                .disabled(desk.strokes.isEmpty)
            }
            .controlSize(.large)
        }
    }
}
