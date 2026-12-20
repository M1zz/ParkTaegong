import RealityKit
import UIKit

/// The lures that are not egis, as solids: a worm on a jig head, a metal jig, a minnow, and a tairaba in its skirt.
/// Nose toward +z, back toward +y, and as long as they really are.
@MainActor
enum LureModel {
    struct Made { let root: Entity; let eye: SIMD3<Float> }

    private static let steel = GameAssets.material(tint: UIColor(white: 0.82, alpha: 1), roughness: 0.2, metallic: 0.95)
    private static let lead = GameAssets.material(tint: UIColor(white: 0.52, alpha: 1), roughness: 0.45, metallic: 0.6)

    static func make(_ egi: Egi, glow: Double) -> Made {
        let long = egi.size * 0.03, root = Entity()
        let skin = skin(egi, glow: glow)
        switch egi.kind {
        case .worm, .egi:
            // Ribbed and soft, thinner toward a tail that curls over.
            let head = 0.1 * long
            root.addChild(ball(head, at: [0, 0, 0.5 * long - head], lead))
            let path = (0...44).map { i -> SIMD3<Double> in
                let u = Double(i) / 44, end = max(0, u - 0.72) / 0.28
                return SIMD3(0.05 * long * sin(end * 5), 0.16 * long * end * end, (0.42 - 0.92 * u + 0.1 * end * end) * long)
            }
            root.addChild(ModelEntity(.tube(path, sides: 16, radius: { i in
                let u = Double(i) / 44
                let body = u < 0.72 ? 0.075 - 0.035 * u / 0.72 : 0.04 + 0.03 * sin((u - 0.72) / 0.28 * .pi)
                return long * body * (u > 0.97 ? 0.3 : 1) * (1 + (u < 0.7 ? 0.1 * sin(u * 110) : 0))
            }, flatten: 0.85, toward: SIMD3(1, 0, 0), uv: around), material: skin))
            root.addChild(hook(from: [0, 0.4 * head, 0.42 * long], to: [0, 0.16 * long, -0.02 * long], bend: 0.14 * long))
            return Made(root: root, eye: [0, Float(head), Float(0.5 * long - head)])
        case .jig:
            let path = (0...24).map { SIMD3(0, 0.02 * long * sin(Double($0) / 24 * 5), (0.5 - Double($0) / 24) * long) }
            root.addChild(ModelEntity(.tube(path, sides: 20, radius: { i in
                let u = Double(i) / 24
                return long * 0.12 * pow(max(0.0001, sin(.pi * pow(u, 0.8))), 0.55)
            }, flatten: 0.4, toward: SIMD3(1, 0, 0), uv: around), material: skin))
            for end in [0.5, -0.5] { root.addChild(ring(0.03 * long, at: [0, 0, (end * 1.05) * long])) }
            root.addChild(hook(from: [0, 0, 0.54 * long], to: [0, -0.13 * long, 0.2 * long], bend: -0.1 * long))
            return Made(root: root, eye: [0, 0, Float(0.56 * long)])
        case .minnow:
            let path = (0...30).map { SIMD3(0, 0, (0.5 - Double($0) / 30) * long) }
            root.addChild(ModelEntity(.tube(path, sides: 20, radius: { i in
                let u = Double(i) / 30
                return long * (0.004 + 0.094 * pow(max(0, sin(.pi * pow(u, 0.62))), 0.8))
            }, flatten: 0.62, toward: SIMD3(1, 0, 0), uv: around), material: skin))
            // The lip that makes it swim, and two trebles.
            var clear = GameAssets.material(tint: UIColor(red: 0.85, green: 0.95, blue: 1, alpha: 1), roughness: 0.05, wet: true)
            clear.blending = .transparent(opacity: 0.45)
            let lip = ModelEntity(mesh: .generateBox(size: [Float(0.11 * long), Float(0.008 * long), Float(0.13 * long)], cornerRadius: Float(0.004 * long)), materials: [clear])
            lip.position = [0, Float(-0.075 * long), Float(0.49 * long)]
            lip.orientation = simd_quatf(angle: 0.75, axis: [1, 0, 0])
            root.addChild(lip)
            for at in [0.08, -0.44] {
                for turn in 0..<3 {
                    let claw = hook(from: .zero, to: [0, -0.05 * long, -0.07 * long], bend: -0.055 * long)
                    claw.position = [0, Float((at > 0 ? -0.09 : -0.03) * long), Float(at * long)]
                    claw.orientation = simd_quatf(angle: Float(turn) * 2.09, axis: simd_normalize([0, -0.6, -0.8]))
                    root.addChild(claw)
                }
            }
            return Made(root: root, eye: [0, 0, Float(0.5 * long)])
        case .tairaba:
            let head = 0.013 * pow(egi.weight / 60, 1.0 / 3), z = 0.5 * long - head
            let path = (0...18).map { SIMD3(0, 0, z + head * cos(Double($0) / 18 * .pi)) }
            root.addChild(ModelEntity(.tube(path, sides: 24, radius: { head * sin(Double($0) / 18 * .pi) }, toward: SIMD3(1, 0, 0), uv: around), material: skin))
            var rubber = GameAssets.material(tint: egi.belly.ui, roughness: 0.35, wet: true)
            rubber.emissiveColor = .init(color: egi.belly.ui)
            rubber.emissiveIntensity = Float(0.3 * glow)
            var strands: [MeshGeometry] = []
            for i in 0..<22 {
                let angle = Double(i) * 2.4, out = 0.25 + 0.75 * Double((i * 7) % 10) / 10, reach = long * (0.45 + 0.35 * Double((i * 3) % 7) / 7)
                strands.append(.tube((0...8).map { k in
                    let u = Double(k) / 8, r = head * (0.3 + 1.1 * out * u) + 0.06 * long * u * sin(u * 6 + angle)
                    return SIMD3(cos(angle) * r, sin(angle) * r, z - head * 0.6 - reach * u)
                }, sides: 4) { i < 4 ? 0.0012 * (1.6 - Double($0) / 8) : 0.0005 })
            }
            root.addChild(ModelEntity(.merged(strands), material: rubber))
            for side in [-1.0, 1.0] { root.addChild(hook(from: [0, 0, z - head], to: [0.2 * head * side, -0.4 * head, z - 0.45 * long], bend: 0.09 * long * side)) }
            return Made(root: root, eye: [0, 0, Float(0.5 * long)])
        }
    }

    /// Along the body, and round it: the sides at 0 and half, the belly at a quarter, the back at three.
    private static func around(_ u: Double, _ angle: Double) -> SIMD2<Float> { SIMD2(Float(u), Float(1 - angle / (2 * .pi))) }

    private static func ball(_ radius: Double, at: SIMD3<Double>, _ material: any RealityKit.Material) -> ModelEntity {
        let ball = ModelEntity(mesh: .generateSphere(radius: Float(radius)), materials: [material])
        ball.position = SIMD3<Float>(at)
        return ball
    }

    private static func ring(_ radius: Double, at: SIMD3<Double>) -> ModelEntity {
        ModelEntity(.tube((0...14).map { k in
            let angle = Double(k) / 14 * 2 * .pi
            return at + SIMD3(0, sin(angle), cos(angle)) * radius
        }, sides: 5) { _ in radius * 0.16 }, material: steel)
    }

    /// A shank, a bend and a point coming back.
    private static func hook(from a: SIMD3<Double>, to b: SIMD3<Double>, bend: Double) -> ModelEntity {
        let size = abs(bend), way = simd_normalize(b - a), side = abs(way.x) > 0.02 ? SIMD3(bend > 0 ? 1.0 : -1, 0, 0) : SIMD3(0, bend > 0 ? 1.0 : -1, 0)
        let points = [a, b] + (1...8).map { k -> SIMD3<Double> in
            let angle = Double(k) / 8 * .pi
            return b + side * (size * 0.5 * (1 - cos(angle))) + way * (size * 0.5 * sin(angle))
        }
        let last = points[points.count - 1]
        return ModelEntity(.tube(points + [last - way * size * 0.5], sides: 6) { $0 == points.count ? size * 0.005 : size * 0.06 }, material: steel)
    }

    private static var painted: [String: TextureResource] = [:]

    /// Back, sides and belly from the lure's two colors, with its markings and its eyes.
    private static func skin(_ egi: Egi, glow: Double) -> PhysicallyBasedMaterial {
        let shiny = egi.kind == .jig || egi.kind == .minnow
        var material = GameAssets.material(roughness: shiny ? 0.18 : 0.35, metallic: egi.kind == .jig ? 0.65 : 0, wet: true)
        if painted[egi.id] == nil, let image = paint(egi) {
            painted[egi.id] = try? TextureResource(image: image, options: .init(semantic: .color))
        }
        if let texture = painted[egi.id] { material.baseColor = .init(texture: .init(texture)) }
        material.emissiveColor = .init(color: egi.body.ui)
        material.emissiveIntensity = Float(glow)
        return material
    }

    private static func paint(_ egi: Egi) -> CGImage? {
        let w = 512.0, h = 256.0, body = egi.body.ui, belly = egi.belly.ui, dark = body.mixed(with: .black, 0.5)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: format).image { context in
            let cg = context.cgContext
            // Top to bottom: a side, the belly, the other side, the back, and the first side again.
            let stops: [(CGFloat, UIColor)] = [(0, body), (0.12, belly), (0.38, belly), (0.5, body), (0.64, dark), (0.86, dark), (1, body)]
            if let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: stops.map(\.1.cgColor) as CFArray, locations: stops.map(\.0)) {
                cg.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: h), options: [])
            }
            switch egi.pattern {
            case .bands, .bars:
                dark.withAlphaComponent(0.7).setFill()
                for i in 0..<8 { cg.fill(CGRect(x: 70 + Double(i) * 54, y: 0, width: 20, height: h)) }
            case .waves, .scales, .dots, .shine:
                for i in 0..<240 {
                    let x = Double((i * 73) % 512), y = Double((i * 151) % 256)
                    UIColor.white.withAlphaComponent(egi.pattern == .shine ? 0.28 : 0.12).setFill()
                    cg.fillEllipse(in: CGRect(x: x, y: y, width: 9, height: 5))
                }
            case .head:
                UIColor(red: 0.85, green: 0.12, blue: 0.12, alpha: 1).setFill()
                cg.fill(CGRect(x: 0, y: 0, width: 120, height: h))
            case .plain: break
            }
            guard egi.kind != .worm else { return }
            let x = egi.kind == .tairaba ? 190.0 : 58.0, r = egi.kind == .tairaba ? 26.0 : 13.0
            for y in [h * 0.53, h * 0.97] {
                for (size, color) in [(1.0, UIColor.white), (0.78, UIColor(red: 0.95, green: 0.78, blue: 0.2, alpha: 1)), (0.45, .black)] {
                    color.setFill()
                    cg.fillEllipse(in: CGRect(x: x - r * 1.3 * size, y: y - r * size, width: 2.6 * r * size, height: 2 * r * size))
                }
            }
        }.cgImage
    }
}
