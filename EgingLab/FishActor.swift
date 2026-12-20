import Foundation
import RealityKit
import UIKit

/// The outline of a fish as `tools/make_fish.py` drew it. Lengths are shares of its length from nose to the root of the tail.
struct FishShape: Decodable {
    struct Frame: Decodable { let x0: Double; let yc: Double; let k: Double; let w: Double; let h: Double }
    struct Pectoral: Decodable { let x: Double; let y: Double; let left: Double; let right: Double; let up: Double; let down: Double }
    let length: Double      // meters
    let weight: Double      // kg at that length
    let flat: Bool          // lies on its side, like a flounder
    let top: [Double], bottom: [Double], width: [Double]
    let frame: Frame
    let tail: Double
    let pectoral: Pectoral

    static func load(_ id: String) -> FishShape? {
        guard let url = GameAssets.url("fish_\(id).json"), let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(FishShape.self, from: data)
    }
}

/// A fish as solids: a body of rings, its fins and tail on one thin sheet down the middle, and a fin on each side.
/// Nose toward +z, back toward +y, and all of it bends from side to side as it swims.
struct FishMesh {
    let shape: FishShape
    private static let rings = 36, around = 20

    /// How far it is bent sideways at a share of its length behind the nose.
    private func sway(_ s: Double, _ pose: SquidPose) -> Double {
        (0.012 + 0.1 * pow(max(0, s), 2)) * pose.finAmp * 2 * sin(pose.finPhase - 4.2 * s)
    }

    /// Where its middle is: a little behind the head, like the opening of a squid's mantle.
    static let origin = 0.3

    private func point(_ x: Double, _ s: Double, _ y: Double, _ pose: SquidPose) -> SIMD3<Float> {
        SIMD3(SIMD3(x + sway(s, pose), y, Self.origin - s) * shape.length)
    }

    private func uv(_ s: Double, _ y: Double) -> SIMD2<Float> {
        let f = shape.frame
        return SIMD2(Float((f.x0 + s * f.k) / f.w), Float(1 - (f.yc - y * f.k) / f.h))
    }

    private func at(_ values: [Double], _ t: Double) -> Double {
        let x = min(1, max(0, t)) * Double(values.count - 1), i = min(values.count - 2, Int(x))
        return values[i] + (values[i + 1] - values[i]) * (x - Double(i))
    }

    /// One side of the body: the left (+x) is the one a flounder wears upward.
    func side(_ left: Bool, _ pose: SquidPose) -> MeshGeometry {
        var positions: [SIMD3<Float>] = [], uvs: [SIMD2<Float>] = []
        for i in 0...Self.rings {
            // Closer together at the head, where it is roundest.
            let s = pow(Double(i) / Double(Self.rings), 1.25)
            let top = at(shape.top, s), bottom = at(shape.bottom, s), wide = at(shape.width, s) * (1 + pose.breath * exp(-pow((s - 0.2) / 0.1, 2)))
            for j in 0...Self.around / 2 {
                let angle = (Double(j) / Double(Self.around / 2) - 0.5) * .pi * (left ? 1 : -1) + (left ? 0 : .pi)
                let y = sin(angle) * (sin(angle) > 0 ? top : bottom)
                positions.append(point(cos(angle) * wide, s, y, pose))
                uvs.append(uv(s, y * 0.985))
            }
        }
        return .grid(rows: Self.rings + 1, cols: Self.around / 2 + 1, positions, uvs, closedAround: false, flip: !left)
    }

    /// The fins along its back and belly, and the tail.
    func sheet(_ pose: SquidPose) -> MeshGeometry {
        var positions: [SIMD3<Float>] = [], uvs: [SIMD2<Float>] = []
        let f = shape.frame, tall = f.h / 2 / f.k * 0.96, rows = 30
        for i in 0...rows {
            let s = 0.05 + (1.0 + shape.tail - 0.05) * Double(i) / Double(rows)
            for j in 0...6 {
                let y = (Double(j) / 3 - 1) * tall
                positions.append(point(0, s, y, pose))
                uvs.append(uv(s, y))
            }
        }
        return .grid(rows: rows + 1, cols: 7, positions, uvs, closedAround: false)
    }

    /// The fin behind the gills, held away from the body and paddling.
    func pectoral(_ left: Bool, _ pose: SquidPose) -> MeshGeometry {
        let p = shape.pectoral, long = p.left + p.right, out = left ? 1.0 : -1.0
        let root = at(shape.width, p.x) * 0.93, open = 0.35 + 0.3 * pose.finAmp * sin(pose.finPhase * 0.7 + (left ? 0 : 1))
        var positions: [SIMD3<Float>] = [], uvs: [SIMD2<Float>] = []
        for i in 0...4 {
            let u = Double(i) / 4, along = -p.left + long * u
            for j in 0...2 {
                let v = Double(j) / 2
                positions.append(point(out * (root + max(0, along) * open), p.x + along * (1 - 0.3 * open), p.y - p.down + (p.up + p.down) * v, pose))
                uvs.append(SIMD2(Float(u), Float(v)))
            }
        }
        return .grid(rows: 5, cols: 3, positions, uvs, closedAround: false)
    }
}

/// A live fish.
@MainActor
final class FishActor: SeaActor {
    let root = Entity()
    private let body = Entity()         // turned over for one that lies flat
    private let mesh: FishMesh
    private var parts: [ModelEntity] = []
    private var skin: PhysicallyBasedMaterial, fin: PhysicallyBasedMaterial, paddle: PhysicallyBasedMaterial, blind: PhysicallyBasedMaterial

    var centerZ: Double { (2 * FishMesh.origin - 1 - mesh.shape.tail) / 2 * mesh.shape.length }
    var grip: Double { (FishMesh.origin - 0.015) * mesh.shape.length }
    var tail: Double { (1 - FishMesh.origin + mesh.shape.tail * 0.4) * mesh.shape.length }

    init?(_ species: Species, weightKg: Double) {
        let id = species.rawValue
        guard let shape = FishShape.load(id) else { return nil }
        mesh = FishMesh(shape: shape)
        skin = GameAssets.material(texture: "fish_\(id).png", roughness: shape.flat ? 0.55 : 0.34, metallic: shape.flat ? 0 : 0.12, wet: true)
        fin = GameAssets.material(texture: "fish_\(id).png", roughness: 0.5, translucent: true)
        paddle = GameAssets.material(texture: "fish_\(id)_fin.png", roughness: 0.5, translucent: true)
        let cast = Individual(species, weightKg: weightKg).cast
        let tint = UIColor(red: cast.red, green: cast.green, blue: cast.blue, alpha: 1)
        skin.baseColor.tint = tint
        fin.baseColor.tint = tint
        paddle.baseColor.tint = tint
        blind = GameAssets.material(tint: UIColor(red: 0.93, green: 0.91, blue: 0.87, alpha: 1), roughness: 0.4, wet: true)
        // Cut out along the edge of the fins: the clear part around them would still shine.
        fin.opacityThreshold = 0.3
        paddle.opacityThreshold = 0.3
        root.addChild(body)
        for (geometry, material) in zip(geometries(SquidPose()), [skin, shape.flat ? blind : skin, fin, paddle, paddle]) {
            let part = ModelEntity(geometry, material: material)
            parts.append(part)
            body.addChild(part)
        }
        if shape.flat { turnSide() }
        root.scale = SIMD3(repeating: Float(min(1.7, max(0.5, pow(max(0.03, weightKg) / shape.weight, 1.0 / 3)))))
    }

    /// Hung up out of the water, it is its side that is seen.
    func turnSide() { body.orientation = simd_quatf(angle: .pi / 2, axis: [0, 0, 1]) }

    private func geometries(_ pose: SquidPose) -> [MeshGeometry] {
        let both = [mesh.side(true, pose), mesh.side(false, pose), mesh.sheet(pose), mesh.pectoral(true, pose)]
        return mesh.shape.flat ? both : both + [mesh.pectoral(false, pose)]
    }

    func update(pose: SquidPose, flush: Double) {
        for (part, geometry) in zip(parts, geometries(pose)) {
            try? part.model?.mesh.replace(with: MeshResource.Contents(geometry))
        }
    }
}
