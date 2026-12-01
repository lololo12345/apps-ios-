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
        view.preferredFramesPerSecond = LaunchOptions.isUITesting ? 30 : 120
        view.rendersContinuously = true
        view.isPlaying = true
        view.isJitteringEnabled = false
        view.overlaySKScene = world.overlay
        world.overlay.scaleMode = .resizeFill
        world.view = view
        world.applyQuality()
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

/// A small stage with the hunter turning slowly (and the dog at their feet), for the creator.
@MainActor
final class PreviewStage: NSObject {
    let scene = SCNScene()
    let camera = SCNNode()
    private var rig: HumanRig?
    private var dog: BeastRig?
    private var look: HeroLook?
    private var link: CADisplayLink?
    private var last: CFTimeInterval = 0
    private var angle: Float = 0.4
    private var clock = 0.0

    override init() {
        super.init()
        scene.background.contents = UIColor.clear
        scene.lightingEnvironment.contents = Look.sky(night: false)
        scene.lightingEnvironment.intensity = 1.2
        let ground = SCNNode(geometry: SCNCylinder(radius: 0.62, height: 0.04))
        ground.geometry?.materials = [Look.material(0x5E9A3C, roughness: 0.95)]
        ground.position = SCNVector3(0, -0.02, 0)
        scene.rootNode.addChildNode(ground)
        let rim = SCNNode(geometry: SCNCylinder(radius: 0.65, height: 0.03))
        rim.geometry?.materials = [Look.material(Look.Hex.woodDark, roughness: 0.9)]
        rim.position = SCNVector3(0, -0.035, 0)
        scene.rootNode.addChildNode(rim)
        for k in 0..<5 {
            let t = Props.tuft(k, forest: false)
            let a = Float(k) * 1.3 + 0.4
            t.position = SCNVector3(cos(a) * 0.45, 0, sin(a) * 0.45)
            scene.rootNode.addChildNode(t)
        }
        let sun = SCNNode()
        let light = SCNLight()
        light.type = .directional
        light.intensity = 1100
        light.castsShadow = true
        light.shadowSampleCount = LaunchOptions.isUITesting ? 1 : 8
        light.shadowRadius = 3
        light.shadowColor = UIColor(white: 0, alpha: 0.45)
        sun.light = light
        sun.eulerAngles = SCNVector3(-1.0, -0.6, 0)
        scene.rootNode.addChildNode(sun)
        let fill = SCNNode()
        fill.light = SCNLight()
        fill.light?.type = .ambient
        fill.light?.intensity = 340
        scene.rootNode.addChildNode(fill)
        let cam = SCNCamera()
        cam.fieldOfView = 22
        cam.projectionDirection = .vertical
        cam.wantsHDR = !LaunchOptions.isUITesting
        camera.camera = cam
        camera.position = SCNVector3(0, 0.62, 3.0)
        camera.eulerAngles = SCNVector3(-0.06, 0, 0)
        scene.rootNode.addChildNode(camera)
        let d = BeastRig(spec: BeastSpec.dog)
        d.node.position = SCNVector3(0.42, 0, 0.25)
        d.heading = 0.6
        d.node.eulerAngles.y = 0.6
        scene.rootNode.addChildNode(d.node)
        dog = d
    }

    func show(_ look: HeroLook) {
        guard look != self.look else { return }
        self.look = look
        rig?.node.removeFromParentNode()
        let rig = HumanRig(look: look, role: .hunter, seed: 1)
        rig.hold(.weapon(.rifle))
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
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)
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
        clock += dt
        angle = 0.35 + Float(sin(clock * 0.5)) * 0.6
        rig?.heading = angle
        rig?.update(dt: dt, speed: 0)
        dog?.update(dt: dt, speed: 0)
    }
}

@MainActor
private final class PreviewTicker: NSObject {
    weak var stage: PreviewStage?
    @objc func tick(_ link: CADisplayLink) { stage?.tick(link) }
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
        _look = State(initialValue: game.state.hero ?? HeroLook(body: 0, skin: 1, hair: 0, hairColor: 1, outfit: 0, hat: 1, beard: 1))
    }

    private var styles: [String] { look.body == 0 ? ["Corto", "Tupé", "Rapado"] : ["Melena", "Moño", "Coleta"] }

    var body: some View {
        VStack(spacing: 0) {
            ZStack(alignment: .bottom) {
                Circle()
                    .fill(RadialGradient(colors: [Palette.accent.opacity(0.4), .clear], center: .center, startRadius: 10, endRadius: 190))
                    .frame(height: 300)
                HeroPreview(look: look)
                    .frame(height: 320)
                    .accessibilityHidden(true)
                Text("Tu cazador")
                    .font(.system(.title2, design: .rounded, weight: .black))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.4), radius: 6, y: 2)
                    .padding(.bottom, 4)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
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
                    row("Pelo") {
                        ForEach(0..<Look.hairColors.count, id: \.self) { i in
                            swatch(Look.hairColors[i], selected: look.hairColor == i, id: "creator.hairColor.\(i)") { look.hairColor = i }
                        }
                    }
                    row("Peinado") { choices(styles, selected: look.hair, id: "creator.hair") { look.hair = $0 } }
                    row("Ropa") {
                        ForEach(0..<Look.outfits.count, id: \.self) { i in
                            swatch(Look.outfits[i].vest, selected: look.outfit == i, id: "creator.outfit.\(i)") { look.outfit = i }
                                .accessibilityLabel(HeroLook.outfitNames[i])
                        }
                    }
                    row("Sombrero") { choices(HeroLook.hatNames, selected: look.hat, id: "creator.hat") { look.hat = $0 } }
                    if look.body == 0 {
                        row("Barba") { choices(HeroLook.beardNames, selected: look.beard, id: "creator.beard") { look.beard = $0 } }
                    }
                }
                .padding(18)
                .heroCard(tint: Palette.accent)
                .padding(.horizontal, Metrics.gutter)
                .padding(.bottom, 8)
            }
            .scrollIndicators(.hidden)
            PrimaryButton(title: "¡A cazar!", systemImage: "scope") {
                if look.body == 1 { look.beard = 0 }
                game.setHero(look)
                done()
            }
            .padding(.horizontal, Metrics.gutter)
            .padding(.bottom, 12)
            .accessibilityIdentifier("creator.start")
        }
        .sensoryFeedback(.selection, trigger: look)
    }

    private func row<Content: View>(_ title: String, @ViewBuilder _ content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title)
                .font(.subheadline.weight(.bold))
                .foregroundStyle(.secondary)
            ScrollView(.horizontal) {
                HStack(spacing: 8) { content() }
                    .padding(.vertical, 3)
                    .padding(.horizontal, 2)
            }
            .scrollIndicators(.hidden)
        }
    }

    private func choices(_ names: [String], selected: Int, id: String, pick: @escaping (Int) -> Void) -> some View {
        ForEach(names.indices, id: \.self) { i in
            Button(names[i]) { withAnimation(.snappy) { pick(i) } }
                .font(.caption.weight(.bold))
                .buttonStyle(.glass)
                .tint(selected == i ? Palette.accent : nil)
                .overlay(Capsule().strokeBorder(selected == i ? Palette.accent : .clear, lineWidth: 2))
                .accessibilityIdentifier("\(id).\(i)")
        }
    }

    private func swatch(_ hex: UInt32, selected: Bool, id: String, _ pick: @escaping () -> Void) -> some View {
        Button {
            withAnimation(.snappy) { pick() }
        } label: {
            Circle()
                .fill(Color(uiColor: UIColor(hex: hex)).gradient)
                .frame(width: 32, height: 32)
                .overlay(Circle().strokeBorder(.white.opacity(selected ? 1 : 0.35), lineWidth: selected ? 3 : 1))
                .shadow(color: .black.opacity(0.25), radius: 3, y: 2)
                .scaleEffect(selected ? 1.12 : 1)
        }
        .buttonStyle(PressableStyle())
        .accessibilityIdentifier(id)
    }
}
