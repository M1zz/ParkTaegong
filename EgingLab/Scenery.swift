import Foundation
import simd

/// Shapes for the fishing spot: rocks, tetrapods, seaweed, far islands. Geometry only, no rendering code.
enum Scenery {
    /// A lumpy boulder about 1 m across; scale it to size.
    static func rock(seed: Int) -> MeshGeometry {
        let rings = 12, segments = 16
        var positions: [SIMD3<Float>] = []
        var uvs: [SIMD2<Float>] = []
        for i in 0...rings {
            let polar = Float(i) / Float(rings) * .pi
            for j in 0...segments {
                let turn = Float(j % segments) / Float(segments) * 2 * .pi
                let direction = SIMD3(sin(polar) * cos(turn), cos(polar), sin(polar) * sin(turn))
                let lumps = Noise.layered(direction * 1.6 + SIMD3(repeating: Float(seed) * 7.3), octaves: 3, seed: seed)
                positions.append(direction * (0.32 + 0.36 * lumps))
                uvs.append(SIMD2(Float(j) / Float(segments) * 2, Float(i) / Float(rings)))
            }
        }
        return outward(rows: rings + 1, cols: segments + 1, positions, uvs)
    }

    /// A concrete wave breaker: four tapered legs from one center, about 1.6 m across.
    static func tetrapod() -> MeshGeometry {
        let legs: [SIMD3<Double>] = [
            SIMD3(0, 1, 0), SIMD3(0.943, -0.333, 0), SIMD3(-0.471, -0.333, 0.816), SIMD3(-0.471, -0.333, -0.816)
        ]
        return .merged(legs.map { leg in
            let points = (0...4).map { leg * (Double($0) / 4 * 0.85) }
            return .tube(points, sides: 10, radius: { i in i == 4 ? 0.2 : 0.3 - 0.022 * Double(i) },
                         uv: { along, angle in SIMD2(Float(angle / Double.pi), Float(along)) })
        })
    }

    /// A tuft of seaweed blades rooted at the origin, up to about 1 m tall.
    static func seaweed(seed: Int) -> MeshGeometry {
        var state = UInt64(seed &* 7919 &+ 13)
        func random() -> Double {
            state = state &* 6364136223846793005 &+ 1442695040888963407
            return Double(state >> 40) / Double(1 << 24)
        }
        return .merged((0..<6).map { _ in
            let height = 0.3 + random() * 0.7
            let lean = SIMD3(random() - 0.5, 0, random() - 0.5) * 0.5
            let curl = random() * 6.28
            let points: [SIMD3<Double>] = (0...7).map { i in
                let t = Double(i) / 7
                return SIMD3(0, t * height, 0) + lean * (t * t * height)
                    + SIMD3(cos(curl + t * 3), 0, sin(curl + t * 3)) * (0.04 * t)
            }
            return .tube(points, sides: 4, radius: { i in 0.022 * (1 - 0.85 * Double(i) / 7) }, flatten: 0.2,
                         toward: SIMD3(cos(curl), 0, sin(curl)),
                         uv: { along, _ in SIMD2(0.5, Float(along)) })
        })
    }

    /// The outline of a far island as an upright sheet along z, `width` long, facing -x.
    static func island(seed: Int, width: Float, height: Float) -> MeshGeometry {
        let steps = 40
        var positions: [SIMD3<Float>] = []
        for i in 0...steps {
            let t = Float(i) / Float(steps)
            // Rises from the sea at both ends, with a ragged ridge between.
            let ridge = sin(.pi * t) * (0.45 + 0.55 * Noise.layered(SIMD3(t * 5, Float(seed), 0), octaves: 4, seed: seed))
            let z = (t - 0.5) * width
            positions.append(SIMD3(0, -1, z))
            positions.append(SIMD3(0, ridge * height, z))
        }
        // The fade from foot to ridge follows height above the sea, not the outline.
        let uvs = positions.map { SIMD2<Float>(0.5, max(0.01, min(0.99, $0.y / height))) }
        let sheet = MeshGeometry.grid(rows: steps + 1, cols: 2, positions, uvs, closedAround: false)
        return sheet.normals[0].x < 0 ? sheet : .grid(rows: steps + 1, cols: 2, positions, uvs, closedAround: false, flip: true)
    }

    /// A flat rectangle from `origin` along `u` and `v`, facing `facing`, with a texture tile every `tile` meters.
    static func panel(origin: SIMD3<Float>, u: SIMD3<Float>, v: SIMD3<Float>, facing: SIMD3<Float>, tile: Float) -> MeshGeometry {
        let positions = [origin, origin + v, origin + u, origin + u + v]
        let uvs = [SIMD2<Float>(0, 0), SIMD2(0, simd_length(v) / tile), SIMD2(simd_length(u) / tile, 0),
                   SIMD2(simd_length(u) / tile, simd_length(v) / tile)]
        let panel = MeshGeometry.grid(rows: 2, cols: 2, positions, uvs, closedAround: false)
        return simd_dot(panel.normals[0], facing) > 0 ? panel : .grid(rows: 2, cols: 2, positions, uvs, closedAround: false, flip: true)
    }

    /// A closed grid around a center point, wound so its normals point away from the center.
    private static func outward(rows: Int, cols: Int, _ positions: [SIMD3<Float>], _ uvs: [SIMD2<Float>]) -> MeshGeometry {
        let mesh = MeshGeometry.grid(rows: rows, cols: cols, positions, uvs, closedAround: true)
        let probe = (rows / 2) * cols
        return simd_dot(mesh.normals[probe], mesh.positions[probe]) > 0
            ? mesh : .grid(rows: rows, cols: cols, positions, uvs, closedAround: true, flip: true)
    }
}
