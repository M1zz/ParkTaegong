import Foundation
import simd

// Squid lure (egi) geometry, built from outlines measured on photos.
// Ported from the CC0 "squid kit" (art-source/squid-kit/squid-kit.js: EgiModel). No rendering code in here.
//
// Axes, in meters at real size for a 3.5 lure: +z is the nose, the hooks trail to -z, +y is the back.

/// Outline data from Assets/egi.json.
struct EgiShape: Decodable {
    struct PhotoFrame: Decodable {
        let x0: Double, yc: Double, k: Double, w: Double, h: Double   // pixel = origin + meters * k
    }
    struct Body: Decodable { let top: [Double]; let bot: [Double]; let w: [Double] }
    struct Sinker: Decodable { let u0: Double; let u1: Double; let top: [Double]; let bot: [Double] }
    struct Kanna: Decodable { let y: Double }

    let len: Double
    let side: PhotoFrame
    let body: Body
    let sinker: Sinker
    let kanna: Kanna

    static func load(from url: URL) throws -> EgiShape {
        try JSONDecoder().decode(EgiShape.self, from: Data(contentsOf: url))
    }
}

struct EgiMesh {
    let shape: EgiShape

    /// Cloth-covered body. Its UVs project the side photo, which also carries the eye and feather.
    var body: MeshGeometry {
        loft(rows: 48, cols: 24, from: 0.5, to: -0.5) { u in
            (top: sample(shape.body.top, u), bottom: sample(shape.body.bot, u), halfWidth: sample(shape.body.w, u), y: 0)
        }
    }

    /// Lead keel under the nose.
    var sinker: MeshGeometry {
        let sinker = shape.sinker
        let halfWidth = min(0.0035, bodyRadius * 0.35)
        return loft(rows: 24, cols: 12, from: 0.5 - sinker.u0, to: 0.5 - sinker.u1) { t in
            let top = sample(sinker.top, t) + 0.002
            let bottom = -sample(sinker.bot, t)
            let end = pow(sin(Double.pi * t), 0.35)
            let half = max(0.0004, (top - bottom) / 2) * end
            return (top: half, bottom: half, halfWidth: halfWidth * max(0.3, end), y: (top + bottom) / 2)
        }
    }

    /// Two crowns of barbless needles behind the tail (the kanna). Dimensions in mm, from the kit.
    var hooks: MeshGeometry {
        let mm = 0.001 * shape.len / 0.105
        let tail = -shape.len / 2
        let y = shape.kanna.y
        var meshes = [MeshGeometry.tube([SIMD3(0, y, tail), SIMD3(0, y, tail - 20.2 * mm)], sides: 6) { _ in 1.5 * mm }]
        let tiers: [(front: Double, back: Double, tip: Double, twist: Double)] = [
            (-1.5, -10.4, -0.7, 0), (-12.6, -20, -11, Double.pi / 12)
        ]
        for tier in tiers {
            // Radius from the shaft and distance forward of the crown's back end.
            let path: [(Double, Double)] = [
                (2.2, tier.front - tier.back), (2.2, 2), (2.35, 0.7), (2.9, -0.15), (4, -0.45), (5.3, -0.05),
                (7, 1.6), (8.7, 4.4), (9.9, 7.2), (10.5, tier.tip - tier.back)
            ]
            for needle in 0..<12 {
                let angle = tier.twist + Double(needle) / 12 * 2 * Double.pi
                let points = path.map { radius, forward in
                    SIMD3(cos(angle) * radius * mm, y + sin(angle) * radius * mm, tail + (tier.back + forward) * mm)
                }
                meshes.append(.tube(points, sides: 4) { i in (i == points.count - 1 ? 0.05 : 0.3) * mm })
            }
        }
        return .merged(meshes)
    }

    /// Where the line ties on, at the nose.
    var lineEye: SIMD3<Double> {
        SIMD3(0, -sample(shape.sinker.bot, 0.05) * 0.6, (0.5 - shape.sinker.u0) * shape.len + 0.0015)
    }

    private var bodyRadius: Double {
        zip(shape.body.w, zip(shape.body.top, shape.body.bot)).map { max($0, ($1.0 + $1.1) / 2) }.max() ?? 0.011
    }

    private func sample(_ values: [Double], _ t: Double) -> Double {
        let x = min(1, max(0, t)) * Double(values.count - 1)
        let i = min(values.count - 2, Int(x))
        return values[i] + (values[i + 1] - values[i]) * (x - Double(i))
    }

    /// Stacked elliptical rings along z, from `from * len` to `to * len`.
    private func loft(rows: Int, cols: Int, from: Double, to: Double,
                      section: (Double) -> (top: Double, bottom: Double, halfWidth: Double, y: Double)) -> MeshGeometry {
        let frame = shape.side
        var positions: [SIMD3<Float>] = []
        var uvs: [SIMD2<Float>] = []
        for i in 0...rows {
            let u = Double(i) / Double(rows)
            let z = (from + (to - from) * u) * shape.len
            let ring = section(u)
            for j in 0...cols {
                let angle = -Double.pi / 2 + Double(j) / Double(cols) * 2 * Double.pi
                let y = ring.y + (sin(angle) >= 0 ? ring.top : ring.bottom) * sin(angle)
                positions.append(SIMD3(Float(ring.halfWidth * cos(angle)), Float(y), Float(z)))
                uvs.append(SIMD2(Float((frame.x0 + (shape.len / 2 - z) * frame.k) / frame.w),
                                 Float(1 - (frame.yc - y * frame.k) / frame.h)))
            }
        }
        return .grid(rows: rows + 1, cols: cols + 1, positions, uvs, closedAround: true)
    }
}
