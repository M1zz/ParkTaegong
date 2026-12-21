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

    /// Cloth-covered body.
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

    /// The holes drilled through the lead, where weight is added or taken away to tune how it falls.
    var sinkerHoles: MeshGeometry {
        let sinker = shape.sinker, halfWidth = min(0.0035, bodyRadius * 0.35)
        return .merged([0.38, 0.54, 0.7].flatMap { t -> [MeshGeometry] in
            let top = sample(sinker.top, t) + 0.002, bottom = -sample(sinker.bot, t)
            let z = (0.5 - (sinker.u0 + (sinker.u1 - sinker.u0) * t)) * shape.len, bore = 0.13 * (top - bottom)
            return [-1.0, 1.0].map { .blob(at: SIMD3($0 * halfWidth * 0.9, (top + bottom) / 2, z), radii: SIMD3(halfWidth * 0.3, bore, bore), rows: 6, cols: 10) }
        })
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

    /// Glass eyes standing out from the cheeks.
    var eyes: (iris: MeshGeometry, pupil: MeshGeometry) {
        let len = shape.len, u = 0.139, y = 0.009 * len
        let cheek = sample(shape.body.w, u) * (1 - pow(y / sample(shape.body.top, u), 2)).squareRoot()
        let pair = [-1.0, 1.0].map { MeshGeometry.eye(at: SIMD3($0 * cheek * 0.74, y, (0.5 - u) * len), radius: 0.037 * len, bulge: $0 * 0.042 * len) }
        return (.merged(pair.map(\.iris)), .merged(pair.map(\.pupil)))
    }

    /// A feather tied on behind each eye, standing out and back like a fin.
    var fins: MeshGeometry {
        let len = shape.len, u = 0.231, y = -0.04 * len
        let flank = sample(shape.body.w, u) * (1 - pow(y / sample(shape.body.bot, u), 2)).squareRoot()
        var meshes: [MeshGeometry] = []
        for out in [-1.0, 1.0] {
            let root = SIMD3(out * flank * 0.9, y, (0.5 - u) * len)
            let along = simd_normalize(SIMD3(out * 0.5, -0.14, -1)), wide = simd_normalize(SIMD3(out * 0.3, 1, 0.1))
            let flat = simd_normalize(simd_cross(along, wide))
            // The quill down its middle, the thin vane on it, and barbs that have come apart from it all along both edges.
            meshes.append(.tube((0...8).map { root + along * (0.26 * len * Double($0) / 8) }, sides: 5) { 0.0035 * len * (1 - 0.1 * Double($0)) })
            meshes.append(.tube((0...16).map { root + along * (0.25 * len * Double($0) / 16) }, sides: 10, radius: {
                0.042 * len * pow(max(0.004, sin(.pi * pow(Double($0) / 16, 0.62))), 0.9)
            }, flatten: 0.025, toward: flat))
            for k in 0..<30 {
                let s = 0.12 + 0.028 * Double(k), edge = k % 2 == 0 ? 1.0 : -1.0, stray = Double((k * 7) % 5) / 5
                let start = root + along * (0.25 * len * s) + wide * (edge * 0.012 * len)
                let tip = start + (along * (0.7 + 0.3 * stray) + wide * edge * (0.85 - 0.5 * s) + flat * out * (0.25 * stray - 0.05)) * (0.075 * len)
                meshes.append(.tube([start, (start + tip) / 2 + along * 0.004 * len, tip], sides: 3) { 0.0022 * len * (1 - 0.45 * Double($0)) })
            }
            meshes.append(.blob(at: root, radii: SIMD3(repeating: 0.012 * len), rows: 6, cols: 8))
        }
        return .merged(meshes)
    }

    /// Soft legs under the belly, for the lures that wear them.
    var legs: MeshGeometry {
        let len = shape.len
        var meshes: [MeshGeometry] = []
        for (n, u) in [0.34, 0.41, 0.48, 0.55, 0.62].enumerated() {
            for out in [-1.0, 1.0] {
                let base = SIMD3(out * 0.35 * sample(shape.body.w, u), -0.9 * sample(shape.body.bot, u), (0.5 - u) * len)
                let reach = len * (0.17 - 0.012 * Double(n))
                meshes.append(.tube((0...10).map { k in
                    let t = Double(k) / 10
                    return base + SIMD3(out * 0.45 * t, -sin(t * 1.9) * 0.62, -0.75 * t * t) * reach
                }, sides: 6) { len * 0.0085 * (1 - 0.075 * Double($0)) })
            }
        }
        return .merged(meshes)
    }

    /// The wire loop at the nose that the line ties to.
    var towEye: MeshGeometry { .ring(0.02 * shape.len, at: lineEye - SIMD3(0, 0, 0.012 * shape.len)) }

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
                // Wrapped round like the cloth itself: nose to tail, and from the keel up one side, over the back and down the other.
                uvs.append(SIMD2(Float(u), Float(1 - Double(j) / Double(cols))))
            }
        }
        return .grid(rows: rows + 1, cols: cols + 1, positions, uvs, closedAround: true)
    }
}
