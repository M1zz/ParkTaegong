import RealityKit
import UIKit

/// Dresses a `LureMesh` for the scene: cloth or lacquer, glass eyes, steel, lead and rubber.
@MainActor
enum LureModel {
    struct Made { let root: Entity; let eye: SIMD3<Float> }

    private static let outline = GameAssets.url("egi.json").flatMap { try? EgiShape.load(from: $0) }
    private static var painted: [String: TextureResource] = [:]
    private static let weave = EgiPaint.relief.flatMap { try? TextureResource(image: $0, options: .init(semantic: .normal)) }

    static func make(_ egi: Egi, glow: Double) -> Made {
        let mesh = LureMesh(egi, outline: outline), root = Entity()
        var materials: [LurePart.Finish: any RealityKit.Material] = [:]
        for part in mesh.parts {
            let material = materials[part.finish] ?? material(part.finish, egi, glow: glow)
            materials[part.finish] = material
            root.addChild(ModelEntity(part.geometry, material: material))
        }
        return Made(root: root, eye: SIMD3<Float>(mesh.lineEye))
    }

    private static func material(_ finish: LurePart.Finish, _ egi: Egi, glow: Double) -> any RealityKit.Material {
        switch finish {
        case .skin:
            let cloth = egi.kind == .egi, shiny = egi.kind == .jig || egi.kind == .minnow
            var material = cloth ? GameAssets.material(roughness: egi.pattern == .shine ? 0.35 : 0.7)
                : GameAssets.material(roughness: shiny ? 0.18 : 0.35, metallic: egi.kind == .jig ? 0.65 : 0, wet: true)
            if painted[egi.id] == nil, let image = cloth ? EgiPaint.cloth(egi) : EgiPaint.lacquer(egi) {
                painted[egi.id] = try? TextureResource(image: image, options: .init(semantic: .color))
            }
            if let texture = painted[egi.id] { material.baseColor = .init(texture: .init(texture)) }
            if cloth, let weave { material.normal = .init(texture: .init(weave)) }
            material.emissiveColor = .init(color: egi.body.ui)
            material.emissiveIntensity = Float(glow)
            return material
        case .iris:
            // Gold foil under glass; the luminous lures have a green one.
            let tint = egi.glow > 0.8 ? UIColor(red: 0.7, green: 1, blue: 0.55, alpha: 1) : UIColor(red: 1, green: 0.78, blue: 0.22, alpha: 1)
            return GameAssets.material(tint: tint, roughness: 0.25, metallic: 0.5, wet: true)
        case .pupil: return GameAssets.material(tint: UIColor(white: 0.02, alpha: 1), roughness: 0.1, wet: true)
        case .steel: return GameAssets.material(tint: UIColor(white: 0.82, alpha: 1), roughness: 0.2, metallic: 0.95)
        case .lead: return GameAssets.material(tint: UIColor(white: 0.52, alpha: 1), roughness: 0.45, metallic: 0.6)
        case .clear:
            var material = GameAssets.material(tint: UIColor(red: 0.85, green: 0.95, blue: 1, alpha: 1), roughness: 0.05, wet: true)
            material.blending = .transparent(opacity: 0.45)
            return material
        case .rubber:
            var material = GameAssets.material(tint: egi.belly.ui, roughness: 0.35, wet: true)
            material.emissiveColor = .init(color: egi.belly.ui)
            material.emissiveIntensity = Float(0.3 * glow)
            return material
        case .feather: return GameAssets.material(tint: egi.belly.ui.mixed(with: egi.body.ui, 0.35), roughness: 0.9)
        }
    }
}
