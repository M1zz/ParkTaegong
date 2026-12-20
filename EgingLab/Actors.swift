import RealityKit
import UIKit

// RealityKit entities for the photo-based squid and the painted lure, shared by the play scene and the landing card.

enum GameAssets {
    /// Files from the project's Assets folder, which is copied into the app bundle as a folder.
    static func url(_ file: String) -> URL? {
        Bundle.main.url(forResource: file, withExtension: nil, subdirectory: "Assets")
    }

    @MainActor private static var textures: [String: TextureResource] = [:]

    @MainActor static func texture(_ file: String) -> TextureResource? {
        if let cached = textures[file] { return cached }
        guard let url = url(file), let texture = try? TextureResource.load(contentsOf: url) else { return nil }
        textures[file] = texture
        return texture
    }

    @MainActor static func material(texture file: String? = nil, tint: UIColor = .white, roughness: Float,
                                    metallic: Float = 0, wet: Bool = false, translucent: Bool = false) -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        if let file, let texture = texture(file) {
            material.baseColor = .init(tint: tint, texture: .init(texture))
        } else {
            material.baseColor = .init(tint: tint)
        }
        material.roughness = .init(floatLiteral: roughness)
        material.metallic = .init(floatLiteral: metallic)
        if wet {
            material.clearcoat = .init(floatLiteral: 1)
            material.clearcoatRoughness = .init(floatLiteral: 0.12)
        }
        if translucent {
            material.blending = .transparent(opacity: .init(floatLiteral: 1))
            material.faceCulling = .none
        }
        return material
    }
}

extension Individual {
    /// What its color is multiplied by: darker or paler than its kind, or gold.
    var cast: (red: Double, green: Double, blue: Double) {
        if traits.contains(.golden) { return (1, 0.76, 0.26) }
        let light = 0.86 - 0.28 * max(0, shade) + 0.14 * max(0, -shade)
        return (light, light, light)
    }
}

extension MeshResource.Contents {
    init(_ geometry: MeshGeometry) {
        var part = MeshResource.Part(id: "part", materialIndex: 0)
        part.positions = MeshBuffers.Positions(geometry.positions)
        part.normals = MeshBuffers.Normals(geometry.normals)
        part.textureCoordinates = MeshBuffers.TextureCoordinates(geometry.uvs)
        part.triangleIndices = MeshBuffer(geometry.indices)
        self.init()
        models = [MeshResource.Model(id: "model", parts: [part])]
        instances = [MeshResource.Instance(id: "instance", model: "model")]
    }
}

extension ModelEntity {
    convenience init(_ geometry: MeshGeometry, material: any Material) {
        self.init()
        if let mesh = try? MeshResource.generate(from: MeshResource.Contents(geometry)) {
            model = ModelComponent(mesh: mesh, materials: [material])
        }
    }
}

/// Something alive to be drawn: at the end of the line, in the hand, or on a card. Its head is toward +z and its back toward +y.
@MainActor
protocol SeaActor: AnyObject {
    var root: Entity { get }
    /// From its middle to its origin along z, from the origin to where it is hooked, and from the origin to its tail. In its own space.
    var centerZ: Double { get }
    var grip: Double { get }
    var tail: Double { get }
    func update(pose: SquidPose, flush: Double)
}

@MainActor
func makeActor(_ species: Species, weightKg: Double) -> (any SeaActor)? {
    let actor: (any SeaActor)? = species.isFish ? FishActor(species, weightKg: weightKg) : SquidActor(species, weightKg: weightKg)
    // As thick and as long as it is: the weight stays the same.
    let girth = Float(Individual(species, weightKg: weightKg).girth)
    actor?.root.scale *= SIMD3(pow(girth, 1 / 3), pow(girth, 1 / 3), pow(girth, -2 / 3))
    return actor
}

/// A live squid. Its vertices are rebuilt from a pose every frame; there are no bones.
/// Local axes: +z toward the arms, +y is the back.
@MainActor
final class SquidActor: SeaActor {
    let root = Entity()
    let mesh: SquidMesh
    var centerZ: Double { mesh.centerZ }
    var grip: Double { mesh.shape.head.len * 0.8 + mesh.shape.arms.len * 0.35 }
    var tail: Double { mesh.shape.mantle.len }
    private var parts: [ModelEntity] = []
    private var materials: [SquidMeshPart.Skin: PhysicallyBasedMaterial]

    /// What each weighs at the size its model is made, like the bigfin's 1 kg at a 30 cm mantle.
    private static func weight(_ species: Species) -> Double {
        switch species {
        case .bigfin: 1
        case .cuttlefish: 0.5
        case .octopus: 1.4
        case .swordtip: 0.45
        case .flying: 0.35
        case .webfoot: 0.2
        default: 1
        }
    }

    /// Length grows with the cube root of weight.
    static func scale(_ species: Species, forWeight kg: Double) -> Float {
        Float(min(1.35, max(0.55, pow(max(0.05, kg) / weight(species), 1.0 / 3.0))))
    }

    private let cast: (red: Double, green: Double, blue: Double)

    init?(_ species: Species, weightKg: Double) {
        let id = species.rawValue
        cast = Individual(species, weightKg: weightKg).cast
        guard let url = GameAssets.url("squid_\(id).json"), let shape = try? SquidShape.load(from: url) else { return nil }
        mesh = SquidMesh(shape: shape, build: species.build)
        materials = [
            .body: GameAssets.material(texture: "squid_\(id)_body.png", roughness: 0.3, wet: true),
            .arm: GameAssets.material(texture: "squid_\(id)_dorsal.jpg", roughness: 0.35, wet: true),
            .eye: GameAssets.material(texture: "squid_\(id)_side.jpg", roughness: 0.05, wet: true),
            .fin: GameAssets.material(texture: "squid_\(id)_fin.png", roughness: 0.4, wet: true, translucent: true)
        ]
        for part in mesh.parts(SquidPose()) {
            let entity = ModelEntity(part.geometry, material: materials[part.skin] ?? SimpleMaterial())
            parts.append(entity)
            root.addChild(entity)
        }
        root.scale = SIMD3(repeating: Self.scale(species, forWeight: weightKg))
    }

    /// `flush` runs from -1 (blanched) through 0 (calm) to 1 (dark red-brown).
    func update(pose: SquidPose, flush: Double) {
        let pale = max(0, -flush), dark = max(0, flush)
        let tint = UIColor(red: cast.red, green: cast.green * (0.9 + 0.1 * pale - 0.2 * dark), blue: cast.blue * (0.86 + 0.14 * pale - 0.26 * dark), alpha: 1)
        for skin in [SquidMeshPart.Skin.body, .arm] {
            materials[skin]?.baseColor.tint = tint
        }
        for (entity, part) in zip(parts, mesh.parts(pose)) {
            guard var model = entity.model else { continue }
            if part.skin != .eye {
                try? model.mesh.replace(with: MeshResource.Contents(part.geometry))
            }
            if let material = materials[part.skin] { model.materials = [material] }
            entity.model = model
        }
    }
}

/// The lure. Local axes: +z is the nose, +y is the back.
@MainActor
final class EgiActor {
    let root = Entity()
    /// Where the line ties on, in the lure's own space.
    private(set) var lineEye = SIMD3<Float>(0, 0, 0.05)
    private let egi = Entity()          // the egi itself, hidden while something else is tied on
    private var other: (id: String, root: Entity)?
    private var egiEye = SIMD3<Float>(0, 0, 0.05)
    private var cloth: ModelEntity?
    private var painted: (id: String, texture: TextureResource)?

    init() {
        root.addChild(egi)
        guard let url = GameAssets.url("egi.json"), let shape = try? EgiShape.load(from: url) else { return }
        let mesh = EgiMesh(shape: shape)
        egiEye = SIMD3<Float>(mesh.lineEye)
        lineEye = egiEye
        let cloth = ModelEntity(mesh.body, material: GameAssets.material(roughness: 0.75))
        self.cloth = cloth
        egi.addChild(cloth)
        egi.addChild(ModelEntity(mesh.sinker, material: GameAssets.material(tint: UIColor(white: 0.5, alpha: 1), roughness: 0.5, metallic: 0.6)))
        egi.addChild(ModelEntity(mesh.hooks, material: GameAssets.material(tint: UIColor(white: 0.82, alpha: 1), roughness: 0.2, metallic: 0.95)))
    }

    /// Colors and sizes the lure. `glow` (0...1) makes the cloth shine by itself, for luminous lures at night.
    func dress(as egi: Egi, glow: Double) {
        other?.root.removeFromParent()
        other = nil
        self.egi.isEnabled = egi.kind == .egi
        guard egi.kind == .egi else {
            let made = LureModel.make(egi, glow: glow)
            root.scale = .one
            root.addChild(made.root)
            other = (egi.id, made.root)
            lineEye = made.eye
            return
        }
        lineEye = egiEye
        root.scale = SIMD3(repeating: Float(egi.size / 3.5))
        if painted?.id != egi.id, let cloth = EgiPaint.cloth(egi), let texture = try? TextureResource(image: cloth, options: .init(semantic: .color)) {
            painted = (egi.id, texture)
        }
        var material = GameAssets.material(roughness: egi.pattern == .shine ? 0.35 : 0.7)
        if let painted { material.baseColor = .init(texture: .init(painted.texture)) }
        material.emissiveColor = .init(color: egi.body.ui)
        material.emissiveIntensity = Float(glow)
        cloth?.model?.materials = [material]
    }
}
