import SceneKit
import SwiftUI
import UIKit

// MARK: - The world on screen

struct WorldView: UIViewRepresentable {
    let world: World3D

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView(frame: .zero, options: nil)
        view.scene = world.scene
        view.pointOfView = world.cameraNode
        view.backgroundColor = .black
        let lite = LaunchOptions.isUITesting
        view.preferredFramesPerSecond = lite ? 30 : 120
        view.rendersContinuously = true
        view.antialiasingMode = lite ? .none : .multisampling4X
        view.isPlaying = true
        view.isJitteringEnabled = false
        view.overlaySKScene = world.overlay
        world.overlay.scaleMode = .resizeFill
        world.view = view
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        if view.scene !== world.scene {
            view.scene = world.scene
            view.pointOfView = world.cameraNode
            view.overlaySKScene = world.overlay
            world.view = view
        }
    }
}

// MARK: - Character preview

/// A small stage with the hero turning slowly, for the title and the character creator.
@MainActor
final class PreviewStage: NSObject {
    let scene = SCNScene()
    let camera = SCNNode()
    private var rig: HumanRig?
    private var look: HeroLook?
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private var angle: Float = 0.5

    override init() {
        super.init()
        scene.background.contents = UIColor.clear
        scene.lightingEnvironment.contents = Look.sky(night: false)
        scene.lightingEnvironment.intensity = 1.2
        let ground = SCNNode(geometry: SCNCylinder(radius: 0.55, height: 0.04))
        ground.geometry?.materials = [Look.material(0x5E9A3C, roughness: 0.95)]
        ground.position = SCNVector3(0, -0.02, 0)
        scene.rootNode.addChildNode(ground)
        let rim = SCNNode(geometry: SCNCylinder(radius: 0.58, height: 0.03))
        rim.geometry?.materials = [Look.material(Look.Hex.stoneDark, roughness: 0.9)]
        rim.position = SCNVector3(0, -0.035, 0)
        scene.rootNode.addChildNode(rim)
        let sun = SCNNode()
        let light = SCNLight()
        light.type = .directional
        light.intensity = 1100
        light.castsShadow = true
        light.shadowSampleCount = 8
        light.shadowRadius = 3
        light.shadowColor = UIColor(white: 0, alpha: 0.45)
        sun.light = light
        sun.eulerAngles = SCNVector3(-1.0, -0.6, 0)
        scene.rootNode.addChildNode(sun)
        let fill = SCNNode()
        fill.light = SCNLight()
        fill.light?.type = .ambient
        fill.light?.intensity = 320
        scene.rootNode.addChildNode(fill)
        let cam = SCNCamera()
        cam.fieldOfView = 24
        cam.projectionDirection = .vertical
        cam.wantsHDR = !LaunchOptions.isUITesting
        camera.camera = cam
        camera.position = SCNVector3(0, 0.62, 3.1)
        camera.eulerAngles = SCNVector3(-0.05, 0, 0)
        scene.rootNode.addChildNode(camera)
    }

    func show(_ look: HeroLook) {
        guard look != self.look else { return }
        self.look = look
        rig?.node.removeFromParentNode()
        let rig = HumanRig(look: look, role: .hero)
        rig.setTool(.axe)
        rig.heading = angle
        rig.node.eulerAngles.y = angle
        scene.rootNode.addChildNode(rig.node)
        self.rig = rig
    }

    func start() {
        guard link == nil else { return }
        let ticker = PreviewTicker()
        ticker.stage = self
        let link = CADisplayLink(target: ticker, selector: #selector(PreviewTicker.tick(_:)))
        link.add(to: .main, forMode: .common)
        self.link = link
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    func tick(_ link: CADisplayLink) {
        let dt = last == 0 ? 1.0 / 60 : min(link.timestamp - last, 0.05)
        last = link.timestamp
        angle += Float(dt) * 0.45
        rig?.heading = angle
        rig?.update(dt: dt, speed: 0)
    }
}

@MainActor
private final class PreviewTicker: NSObject {
    weak var stage: PreviewStage?
    @objc func tick(_ link: CADisplayLink) {
        stage?.tick(link)
    }
}

struct HeroPreview: UIViewRepresentable {
    let look: HeroLook

    func makeCoordinator() -> PreviewStage { PreviewStage() }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView(frame: .zero, options: nil)
        view.scene = context.coordinator.scene
        view.pointOfView = context.coordinator.camera
        view.backgroundColor = .clear
        view.isOpaque = false
        view.antialiasingMode = LaunchOptions.isUITesting ? .none : .multisampling4X
        view.preferredFramesPerSecond = LaunchOptions.isUITesting ? 20 : 60
        view.rendersContinuously = true
        view.isPlaying = true
        context.coordinator.show(look)
        context.coordinator.start()
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        context.coordinator.show(look)
    }

    static func dismantleUIView(_ view: SCNView, coordinator: PreviewStage) {
        coordinator.stop()
    }
}

// MARK: - Character creator

struct CharacterCreator: View {
    let game: GameModel
    let done: () -> Void
    @State private var look: HeroLook

    init(game: GameModel, done: @escaping () -> Void) {
        self.game = game
        self.done = done
        _look = State(initialValue: game.state.hero ?? HeroLook(body: 0, skin: 1, hair: 0, hairColor: 1, outfit: 0))
    }

    private var styles: [String] { look.body == 0 ? ["Corto", "Con barba", "Rizado"] : ["Melena", "Moño", "Trenza"] }

    var body: some View {
        HStack(spacing: 22) {
            ZStack {
                Circle()
                    .fill(RadialGradient(colors: [Palette.accent.opacity(0.35), .clear], center: .center, startRadius: 10, endRadius: 170))
                HeroPreview(look: look)
                    .accessibilityHidden(true)
            }
            .frame(width: 250)
            VStack(alignment: .leading, spacing: 11) {
                Text("Tu personaje")
                    .font(.system(.title, design: .rounded, weight: .black))
                Picker("Cuerpo", selection: $look.body) {
                    Text("Hombre").tag(0)
                    Text("Mujer").tag(1)
                }
                .pickerStyle(.segmented)
                .accessibilityIdentifier("creator.body")
                row("Piel") {
                    ForEach(0..<Look.skins.count, id: \.self) { i in
                        swatch(Look.skins[i], selected: look.skin == i, id: "creator.skin.\(i)") { look.skin = i }
                    }
                }
                row("Peinado") {
                    ForEach(0..<HeroLook.hairStyles, id: \.self) { i in
                        Button(styles[i]) { withAnimation(.snappy) { look.hair = i } }
                            .font(.caption.weight(.bold))
                            .buttonStyle(.glass)
                            .tint(look.hair == i ? Palette.accent : nil)
                            .overlay(Capsule().strokeBorder(look.hair == i ? Palette.accent : .clear, lineWidth: 2))
                            .accessibilityIdentifier("creator.hair.\(i)")
                    }
                }
                row("Pelo") {
                    ForEach(0..<Look.hairColors.count, id: \.self) { i in
                        swatch(Look.hairColors[i], selected: look.hairColor == i, id: "creator.hairColor.\(i)") { look.hairColor = i }
                    }
                }
                row("Ropa") {
                    ForEach(0..<Look.outfits.count, id: \.self) { i in
                        swatch(Look.outfits[i].tunic, selected: look.outfit == i, id: "creator.outfit.\(i)") { look.outfit = i }
                            .accessibilityLabel(Look.outfitNames[i])
                    }
                }
                PrimaryButton(title: "Empezar la aventura", systemImage: "figure.walk") {
                    game.setHero(look)
                    done()
                }
                .frame(maxWidth: 300)
                .accessibilityIdentifier("creator.start")
            }
            .frame(maxWidth: 430, alignment: .leading)
            .padding(18)
            .heroCard(tint: Palette.accent)
        }
        .padding(.horizontal, 24)
        .padding(.vertical, 12)
        .sensoryFeedback(.selection, trigger: look)
    }

    private func row<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        HStack(spacing: 10) {
            Text(title)
                .font(.subheadline.weight(.bold))
                .frame(width: 66, alignment: .leading)
            HStack(spacing: 8) { content() }
        }
    }

    private func swatch(_ hex: UInt32, selected: Bool, id: String, _ pick: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.snappy) { pick() }
        } label: {
            Circle()
                .fill(Color(uiColor: UIColor(hex: hex)).gradient)
                .frame(width: 30, height: 30)
                .overlay(Circle().strokeBorder(.white.opacity(selected ? 1 : 0.35), lineWidth: selected ? 3 : 1))
                .shadow(color: .black.opacity(0.25), radius: 3, y: 2)
                .scaleEffect(selected ? 1.12 : 1)
        }
        .buttonStyle(PressableStyle())
        .accessibilityIdentifier(id)
    }
}

// MARK: - Fishing

/// Tap "¡Tira!" while the fish swims inside the green zone. A better rod widens the zone.
struct FishingGame: View {
    let game: GameModel
    @State private var start = Date.now
    @State private var zone = Double.random(in: 0.3...0.7)
    @State private var seed = Double.random(in: 0...6)
    @State private var result: String?

    private var window: Double { Stats.fishingWindow(rod: game.state.level(.rod)) }

    private func fish(at date: Date) -> Double {
        let t = date.timeIntervalSince(start)
        let speed = 1.3 + t * 0.12
        return 0.5 + 0.44 * sin(t * speed + seed) * cos(t * 0.37 + seed * 0.5)
    }

    var body: some View {
        ZStack {
            Color.black.opacity(0.35).ignoresSafeArea()
            VStack(spacing: 16) {
                HStack(spacing: 12) {
                    IconBadge(systemImage: "figure.fishing", tint: Palette.sky, size: 44)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Pescar").font(.system(.title3, design: .rounded, weight: .black))
                        Text("Pulsa «¡Tira!» cuando el pez esté en la zona verde.").font(.subheadline).foregroundStyle(.secondary)
                    }
                    Spacer()
                }
                TimelineView(.animation) { context in
                    let position = fish(at: context.date)
                    GeometryReader { proxy in
                        let w = proxy.size.width
                        ZStack(alignment: .leading) {
                            Capsule().fill(LinearGradient(colors: [Color(hex: 0x2B7395), Color(hex: 0x1C4E6B)], startPoint: .top, endPoint: .bottom))
                            Capsule()
                                .fill(Palette.accent.opacity(0.75))
                                .frame(width: w * window)
                                .offset(x: w * (zone - window / 2))
                            Text("🐟")
                                .font(.system(size: 30))
                                .scaleEffect(x: cos(context.date.timeIntervalSince(start) * 1.5) > 0 ? 1 : -1)
                                .offset(x: w * position - 16)
                        }
                    }
                    .frame(height: 46)
                }
                .accessibilityHidden(true)
                if let result {
                    Text(result).font(.headline).transition(.scale.combined(with: .opacity))
                }
                HStack(spacing: 12) {
                    Button("Soltar") { game.fished(0) }
                        .buttonStyle(.glass)
                        .accessibilityIdentifier("fishing.cancel")
                    PrimaryButton(title: "¡Tira!", systemImage: "arrow.up.circle.fill") { pull() }
                        .frame(maxWidth: 240)
                        .accessibilityIdentifier("fishing.pull")
                }
            }
            .padding(22)
            .frame(maxWidth: 560)
            .heroCard(tint: Palette.sky)
            .padding(24)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("fishing")
    }

    private func pull() {
        let position = LaunchOptions.arguments.contains("-revealAnswers") ? zone : fish(at: .now)
        if Fishing.caught(position: position, zone: zone, rod: game.state.level(.rod)) {
            game.fished(Fishing.haul(roll: Double.random(in: 0...1)))
        } else {
            game.fished(0)
        }
    }
}
