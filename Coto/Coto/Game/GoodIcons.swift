import Metal
import SceneKit
import SpriteKit
import SwiftUI
import UIKit

/// Icons of the goods, photographed from their own 3D models (the same meat, steak, pelt… the hunter carries),
/// so the panels and the customers' bubbles show exactly what is in the game.
@MainActor
enum GoodIcons {
    private static var cache: [Good: UIImage] = [:]
    private static var textures: [Good: SKTexture] = [:]

    static func image(_ g: Good) -> UIImage {
        if let i = cache[g] { return i }
        let image = render(g) ?? fallback(g)
        cache[g] = image
        return image
    }

    static func texture(_ g: Good) -> SKTexture {
        if let t = textures[g] { return t }
        let t = SKTexture(image: image(g))
        textures[g] = t
        return t
    }

    private static func render(_ g: Good) -> UIImage? {
        guard let device = MTLCreateSystemDefaultDevice() else { return nil }
        let scene = SCNScene()
        let item = Props.good(g)
        let holder = SCNNode()
        holder.addChildNode(item)
        // Centre and frame it.
        let (lo, hi) = item.boundingBox
        let size = max(hi.x - lo.x, hi.z - lo.z, hi.y - lo.y, 0.05)
        item.position = SCNVector3(-(lo.x + hi.x) / 2, -(lo.y + hi.y) / 2, -(lo.z + hi.z) / 2)
        holder.eulerAngles = SCNVector3(0.62, 0.5, 0)
        scene.rootNode.addChildNode(holder)
        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.usesOrthographicProjection = true
        camera.camera?.orthographicScale = Double(size) * 0.5
        camera.position = SCNVector3(0, 0, 2)
        scene.rootNode.addChildNode(camera)
        let key = SCNNode()
        key.light = SCNLight()
        key.light?.type = .directional
        key.light?.intensity = 2200
        key.eulerAngles = SCNVector3(-0.7, -0.4, 0)
        scene.rootNode.addChildNode(key)
        let fill = SCNNode()
        fill.light = SCNLight()
        fill.light?.type = .ambient
        fill.light?.intensity = 1100
        scene.rootNode.addChildNode(fill)
        scene.lightingEnvironment.contents = Look.sky(night: false)
        scene.lightingEnvironment.intensity = 1.6
        let rim = SCNNode()
        rim.light = SCNLight()
        rim.light?.type = .directional
        rim.light?.intensity = 900
        rim.eulerAngles = SCNVector3(0.3, 2.6, 0)
        scene.rootNode.addChildNode(rim)
        scene.background.contents = UIColor.clear
        let renderer = SCNRenderer(device: device, options: nil)
        renderer.scene = scene
        renderer.pointOfView = camera
        renderer.autoenablesDefaultLighting = false
        let image = renderer.snapshot(atTime: 0, with: CGSize(width: 96, height: 96), antialiasingMode: .multisampling4X)
        guard let cg = image.cgImage else { return nil }
        return UIImage(cgImage: cg, scale: 3, orientation: .up)
    }

    private static func fallback(_ g: Good) -> UIImage {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 3
        return UIGraphicsImageRenderer(size: CGSize(width: 32, height: 32), format: format).image { _ in
            (g.emoji as NSString).draw(at: CGPoint(x: 2, y: 2), withAttributes: [.font: UIFont.systemFont(ofSize: 24)])
        }
    }
}

/// A good's 3D icon at text size.
struct GoodIcon: View {
    let good: Good
    var size: CGFloat = 22

    var body: some View {
        Image(uiImage: GoodIcons.image(good))
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .accessibilityLabel(good.name)
    }
}
