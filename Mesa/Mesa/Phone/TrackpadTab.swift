import SwiftUI
import UIKit

/// Trackpad: one finger moves the pointer, taps click, two fingers scroll (tap = right click), hold and move
/// drags, three-finger swipes open Mission Control, switch desktops or show the desktop.
struct TrackpadTab: View {
    @State private var feedback = TrackpadFeedback()

    var body: some View {
        let desk = Desk.shared
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: desk.externalConnected ? "display" : "iphone")
                    .foregroundStyle(desk.externalConnected ? .green : .secondary)
                Text(desk.externalConnected ? desk.externalName : "Sin pantalla: abre la vista previa en Inicio")
                    .font(.footnote.weight(.semibold))
                    .lineLimit(1)
                Spacer()
                if let app = desk.frontApp {
                    Label(app.name, systemImage: app.symbol)
                        .font(.footnote.weight(.semibold))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .padding(.horizontal, 4)

            ZStack {
                RoundedRectangle(cornerRadius: 30, style: .continuous)
                    .fill(Color.primary.opacity(0.04))
                    .glassEffect(.regular.tint(Palette.accent.opacity(0.08)), in: .rect(cornerRadius: 30))
                VStack(spacing: 8) {
                    Image(systemName: feedback.symbol)
                        .font(.system(size: 34, weight: .semibold))
                        .contentTransition(.symbolEffect(.replace))
                        .symbolEffect(.bounce, value: feedback.count)
                    Text(feedback.label)
                        .font(.subheadline.weight(.semibold))
                        .contentTransition(.opacity)
                }
                .foregroundStyle(.secondary)
                .allowsHitTesting(false)
                TrackpadSurface(feedback: feedback)
                    .accessibilityIdentifier("trackpad.surface")
            }
            .frame(maxHeight: .infinity)

            GlassEffectContainer(spacing: 10) {
                HStack(spacing: 10) {
                    button("Clic", "cursorarrow.click", id: "trackpad.click") {
                        desk.input.down()
                        desk.input.up()
                    }
                    button("Clic derecho", "contextualmenu.and.cursorarrow", id: "trackpad.right") { desk.input.rightClick() }
                    button("Ventanas", "rectangle.3.group", id: "trackpad.mission") { desk.perform(.missionControl) }
                    button("Apps", "square.grid.3x3", id: "trackpad.launcher") { desk.perform(.launcher) }
                }
            }
        }
        .padding(.horizontal, Metrics.gutter)
        .padding(.bottom, 8)
        .background(AppBackground(glow: Palette.accent).ignoresSafeArea())
        .sensoryFeedback(.impact(weight: .light), trigger: feedback.count) { _, _ in desk.settings.clickHaptics }
    }

    private func button(_ title: String, _ symbol: String, id: String, action: @escaping () -> Void) -> some View {
        Button {
            feedback.show(symbol, title)
            action()
        } label: {
            VStack(spacing: 4) {
                Image(systemName: symbol).font(.title3)
                Text(title).font(.caption2.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, minHeight: 50)
        }
        .buttonStyle(.glass)
        .accessibilityIdentifier(id)
    }
}

/// What the trackpad just did (shown in its middle, and drives the haptic).
@Observable
@MainActor
final class TrackpadFeedback {
    var symbol = "hand.point.up.left"
    var label = "Desliza un dedo para mover el puntero"
    var count = 0

    func show(_ symbol: String, _ label: String) {
        withAnimation(.snappy) {
            self.symbol = symbol
            self.label = label
        }
        count += 1
    }
}

struct TrackpadSurface: UIViewRepresentable {
    let feedback: TrackpadFeedback

    func makeUIView(context: Context) -> TrackpadSurfaceView {
        let v = TrackpadSurfaceView()
        v.feedback = feedback
        return v
    }

    func updateUIView(_ uiView: TrackpadSurfaceView, context: Context) {
        uiView.feedback = feedback
    }
}

/// Raw multi-touch handling: precise, no gesture-recogniser delays.
final class TrackpadSurfaceView: UIView {
    var feedback: TrackpadFeedback?

    private var touchesDown: Set<UITouch> = []
    private var startTime = Date()
    private var maxFingers = 0
    private var total = DPoint(x: 0, y: 0)
    private var lastCentroid: CGPoint?
    private var lastFingerCount = 0
    private var lastTime = Date()
    private var holding = false
    private var holdTask: Task<Void, Never>?
    private var swipeFired = false
    private var lastTapEnd = Date.distantPast

    override init(frame: CGRect) {
        super.init(frame: frame)
        isMultipleTouchEnabled = true
        backgroundColor = .clear
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    private var desk: Desk { Desk.shared }

    private func centroid() -> CGPoint {
        let pts = touchesDown.map { $0.location(in: self) }
        guard !pts.isEmpty else { return .zero }
        return CGPoint(x: pts.map(\.x).reduce(0, +) / CGFloat(pts.count), y: pts.map(\.y).reduce(0, +) / CGFloat(pts.count))
    }

    override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
        let wasEmpty = touchesDown.isEmpty
        touchesDown.formUnion(touches)
        if wasEmpty {
            startTime = Date()
            maxFingers = 0
            total = DPoint(x: 0, y: 0)
            holding = false
            swipeFired = false
            desk.noteActivity()
        }
        maxFingers = max(maxFingers, touchesDown.count)
        lastCentroid = centroid()
        lastFingerCount = touchesDown.count
        lastTime = Date()

        holdTask?.cancel()
        if touchesDown.count == 1 {
            holdTask = Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(380))
                guard let self, !Task.isCancelled, self.touchesDown.count == 1, self.maxFingers == 1, self.total.length < 8 else { return }
                self.holding = true
                self.desk.input.down()
                self.feedback?.show("hand.draw", "Arrastrando: mueve el dedo y suelta")
            }
        }
    }

    override func touchesMoved(_ touches: Set<UITouch>, with event: UIEvent?) {
        let c = centroid()
        let now = Date()
        defer {
            lastCentroid = c
            lastFingerCount = touchesDown.count
            lastTime = now
        }
        guard let last = lastCentroid, lastFingerCount == touchesDown.count else { return }
        let d = DPoint(x: c.x - last.x, y: c.y - last.y)
        total = DPoint(x: total.x + d.x, y: total.y + d.y)
        let dt = now.timeIntervalSince(lastTime)
        let math = desk.trackpad

        switch touchesDown.count {
        case 1 where maxFingers == 1:
            let p = math.pointerDelta(d, dt: dt)
            desk.input.move(by: CGSize(width: p.x, height: p.y))
        case 2:
            holdTask?.cancel()
            let s = math.scrollDelta(d)
            let k = desk.settings.scrollSpeed
            desk.input.scroll(by: CGSize(width: s.x * k, height: s.y * k))
        case 3...:
            holdTask?.cancel()
            if !swipeFired {
                let kind = GestureKind.classify(fingers: 3, movement: total, duration: 0.5)
                if kind != .none {
                    swipeFired = true
                    fireSwipe(kind)
                }
            }
        default:
            break
        }
    }

    override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
        finish(touches)
    }

    override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
        finish(touches)
    }

    private func finish(_ touches: Set<UITouch>) {
        touchesDown.subtract(touches)
        lastCentroid = touchesDown.isEmpty ? nil : centroid()
        lastFingerCount = touchesDown.count
        guard touchesDown.isEmpty else { return }
        holdTask?.cancel()

        if holding {
            holding = false
            desk.input.up()
            feedback?.show("hand.point.up.left", "Soltado")
            return
        }
        guard !swipeFired else { return }
        let duration = Date().timeIntervalSince(startTime)
        let kind = GestureKind.classify(fingers: maxFingers, movement: total, duration: duration)
        switch kind {
        case .click, .doubleClick:
            guard desk.settings.tapToClick else { return }
            desk.input.down()
            desk.input.up()
            let double = Date().timeIntervalSince(lastTapEnd) < desk.settings.doubleClickSpeed
            lastTapEnd = Date()
            feedback?.show(double ? "cursorarrow.click.2" : "cursorarrow.click", double ? "Doble clic" : "Clic")
        case .rightClick:
            desk.input.rightClick()
            feedback?.show("contextualmenu.and.cursorarrow", "Clic derecho")
        default:
            break
        }
    }

    private func fireSwipe(_ kind: GestureKind) {
        switch kind {
        case .swipeUp:
            desk.perform(.missionControl)
            feedback?.show("rectangle.3.group", "Mission Control")
        case .swipeDown:
            desk.perform(.showDesktop)
            feedback?.show("menubar.dock.rectangle", "Mostrar escritorio")
        case .swipeLeft:
            desk.perform(.nextSpace)
            feedback?.show("arrow.right.square", "Escritorio siguiente")
        case .swipeRight:
            desk.perform(.previousSpace)
            feedback?.show("arrow.left.square", "Escritorio anterior")
        default:
            break
        }
    }
}
