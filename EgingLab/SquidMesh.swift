import Foundation
import simd

// Squid and cuttlefish geometry, built from outlines measured on photos.
// Ported from the CC0 "squid kit" (art-source/squid-kit/squid-kit.js: formOf, buildMantle,
// headGeometry, buildFins, buildArms, Tube). No rendering code in here.
//
// Axes, in meters at real size: +z toward the arms, the mantle runs to -z, +y is the back, x is sideways.

/// Outline data from Assets/squid_<id>.json.
struct SquidShape: Decodable {
    struct PhotoFrame: Decodable {
        let x0: Double, yc: Double, k: Double, w: Double, h: Double   // pixel = origin + meters * k
    }
    struct Mantle: Decodable { let len: Double; let w: [Double]; let top: [Double]; let bot: [Double] }
    struct Head: Decodable { let len: Double; let w: [Double]; let top: [Double]; let bot: [Double] }
    struct Fin: Decodable { let s0: Double; let s1: Double; let w: [Double] }
    struct Arms: Decodable { let len: Double; let bundle: Double }
    struct Eye: Decodable { let x: Double; let y: Double; let z: Double; let r: Double }
    struct ArmTracks: Decodable {
        struct Track: Decodable { let y: [Double]; let hw: Double }
        let x: [Double]
        let tracks: [Track]
    }

    let dorsal: PhotoFrame
    let side: PhotoFrame
    let mantle: Mantle
    let head: Head
    let fin: Fin
    let arms: Arms
    let eye: Eye
    let armTracks: ArmTracks

    static func load(from url: URL) throws -> SquidShape {
        try JSONDecoder().decode(SquidShape.self, from: Data(contentsOf: url))
    }
}

/// How the squid is posed at one instant. Zero is the measured rest shape.
struct SquidPose {
    var time = 0.0
    var breath = 0.0        // mantle squeeze, about -0.05...0.05
    var finPhase = 0.0      // radians
    var finAmp = 0.0        // wave angle of the fin edge, radians
    var armWave = 0.15
    var armSpread = 0.12
    var armCurl = -0.15
}

struct SquidMeshPart {
    enum Skin { case body, fin, arm, eye }
    let skin: Skin
    let geometry: MeshGeometry
}

struct SquidMesh {
    /// What the photos do not say, from the kit's own table of kinds.
    struct Build {
        var armRatio = [0.72, 0.86, 1.0, 0.94]      // arm pair lengths, relative
        var armRadius = 0.17                        // of the bundle's width
        var armLength = 1.05
        var finWaves = 1.1
        var height = 1.0                            // flattened from the photographed outline
    }

    let shape: SquidShape
    var build = Build()

    // Grid resolution (the kit's "full" detail).
    private let mantleRows = 46, around = 36, headRows = 22
    private let finRows = 34, finCols = 7
    private let armPoints = 20, tubeSides = 8

    /// Body atlas layout written by tools/bake_squid.py: mantle then head along u.
    private let mantleUSpan = 1024.0 / 1280.0

    /// Overall length from arm tips to the tail, for framing.
    var totalLength: Double { shape.mantle.len + shape.head.len * 0.8 + shape.arms.len * build.armLength }
    /// z of the middle of the squid.
    var centerZ: Double { (shape.head.len * 0.8 + shape.arms.len * build.armLength - shape.mantle.len) / 2 }

    func parts(_ pose: SquidPose) -> [SquidMeshPart] {
        let fins = shape.fin.w.contains { $0 > 0 } ? [fin(side: 1, pose), fin(side: -1, pose)] : []     // an octopus has none
        return [mantle(pose), head(), eye(side: 1), eye(side: -1)] + fins + arms(pose)
    }

    // MARK: Outline lookups

    private func sample(_ values: [Double], _ t: Double) -> Double {
        let x = min(1, max(0, t)) * Double(values.count - 1)
        let i = min(values.count - 2, Int(x))
        return values[i] + (values[i + 1] - values[i]) * (x - Double(i))
    }

    private func smooth(_ a: Double, _ b: Double, _ x: Double) -> Double {
        let t = min(1, max(0, (x - a) / (b - a)))
        return t * t * (3 - 2 * t)
    }

    private func headAt(_ values: [Double], _ h: Double) -> Double { sample(values, (h + 0.15) / 1.15) }
    private func headHalfWidth(_ h: Double) -> Double { headAt(shape.head.w, h) }
    private func headTop(_ h: Double) -> Double { headAt(shape.head.top, h) * build.height }
    private func headBottom(_ h: Double) -> Double { headAt(shape.head.bot, h) * build.height }

    /// Angle around the body; starts at the belly midline so the texture seam hides underneath.
    private func phi(_ j: Int) -> Double { -Double.pi / 2 + Double(j) / Double(around) * 2 * Double.pi }

    /// A point on the mantle surface. `s` runs 0 (opening) to 1 (tail); slightly negative is the collar.
    private func mantlePoint(_ s: Double, _ phi: Double, breath: Double) -> SIMD3<Double> {
        let sc = min(1, max(0, s))
        let sn = sin(phi)
        let squeeze = 1 + breath * (1 - 0.45 * smooth(0.6, 1, s))
        var a = sample(shape.mantle.w, sc) * squeeze
        var b = (sn >= 0 ? sample(shape.mantle.top, sc) : sample(shape.mantle.bot, sc)) * build.height * squeeze
        if s < 0 {
            let t = -s / 0.035
            a += (headHalfWidth(0) * 0.97 - a) * t
            b += ((sn >= 0 ? headTop(0) : headBottom(0)) * 0.97 - b) * t
        }
        return SIMD3(a * cos(phi), b * sn, -s * shape.mantle.len)
    }

    // MARK: Parts

    private func mantle(_ pose: SquidPose) -> SquidMeshPart {
        var positions: [SIMD3<Float>] = []
        var uvs: [SIMD2<Float>] = []
        for i in 0..<mantleRows {
            let t = Double(i) / Double(mantleRows - 1)
            let s = -0.035 + 1.035 * (1 - pow(1 - t, 1.35))
            for j in 0...around {
                positions.append(SIMD3<Float>(mantlePoint(s, phi(j), breath: pose.breath)))
                uvs.append(SIMD2(Float(t * mantleUSpan), Float(1 - Double(j) / Double(around))))
            }
        }
        return grid(.body, rows: mantleRows, cols: around + 1, positions, uvs, closedAround: true)
    }

    private func head() -> SquidMeshPart {
        var positions: [SIMD3<Float>] = []
        var uvs: [SIMD2<Float>] = []
        for i in 0...headRows {
            let t = Double(i) / Double(headRows)
            let h = -0.15 + 1.15 * t
            let close = i == headRows ? 0.05 : 1.0
            for j in 0...around {
                let angle = phi(j), sn = sin(angle)
                let y = (sn >= 0 ? headTop(h) : headBottom(h)) * close * sn
                positions.append(SIMD3(Float(headHalfWidth(h) * close * cos(angle)), Float(y),
                                       Float(h * shape.head.len)))
                uvs.append(SIMD2(Float(mantleUSpan + t * (1 - mantleUSpan)), Float(1 - Double(j) / Double(around))))
            }
        }
        return grid(.body, rows: headRows + 1, cols: around + 1, positions, uvs, closedAround: true, flip: true)
    }

    /// A ribbon along the side of the mantle. A wave travels from front to back along its edge.
    private func fin(side: Double, _ pose: SquidPose) -> SquidMeshPart {
        var positions: [SIMD3<Float>] = []
        var uvs: [SIMD2<Float>] = []
        let attach = side > 0 ? 0.0 : Double.pi
        let frame = shape.dorsal
        for i in 0..<finRows {
            let u = Double(i) / Double(finRows - 1)
            let s = shape.fin.s0 + (shape.fin.s1 - shape.fin.s0) * u
            let width = sample(shape.fin.w, u)
            let envelope = pow(sin(Double.pi * u), 0.5)
            let wave = pose.finAmp * envelope * sin(pose.finPhase - 2 * Double.pi * build.finWaves * u)

            // Outward direction follows the mantle outline; the rest shape (no breath, no wave) sets the UVs.
            func ribbon(breath: Double, wave: Double) -> [SIMD3<Double>] {
                let root = mantlePoint(s, attach, breath: breath)
                let ahead = mantlePoint(min(1.02, s + 0.01), attach, breath: breath)
                var outward = SIMD3(-(ahead.z - root.z), 0, ahead.x - root.x) * side
                if outward.x * side < 0 { outward = -outward }
                outward = simd_length_squared(outward) < 1e-12 ? SIMD3(side, 0, 0) : simd_normalize(outward)
                var point = root
                var points = [root]
                for j in 1..<finCols {
                    let v = Double(j) / Double(finCols - 1)
                    let angle = wave * (0.7 + 0.6 * v)
                    var direction = outward * cos(angle)
                    direction.y += sin(angle)
                    point += direction * (width / Double(finCols - 1))
                    points.append(point)
                }
                return points
            }

            positions += ribbon(breath: pose.breath, wave: wave).map { SIMD3<Float>($0) }
            uvs += ribbon(breath: 0, wave: 0).map { p in
                SIMD2(Float((frame.x0 - p.z * frame.k) / frame.w), Float(1 - (frame.yc + p.x * frame.k) / frame.h))
            }
        }
        return grid(.fin, rows: finRows, cols: finCols, positions, uvs, closedAround: false)
    }

    private var eyeRadius: Double { shape.eye.r * 1.12 }

    private func eye(side: Double) -> SquidMeshPart {
        let radius = eyeRadius
        let center = SIMD3(side * (shape.eye.x - radius * 0.62), shape.eye.y * build.height, shape.eye.z)
        let rings = 14, segments = 20
        let frame = shape.side
        var positions: [SIMD3<Float>] = []
        var uvs: [SIMD2<Float>] = []
        for i in 0...rings {
            // Poles on the sideways axis, so the photo's pupil lands on the outer pole.
            let polar = Double(i) / Double(rings) * Double.pi
            for j in 0...segments {
                let turn = Double(j) / Double(segments) * 2 * Double.pi
                let local = SIMD3(side * cos(polar), sin(polar) * cos(turn), sin(polar) * sin(turn)) * radius
                let p = center + local
                positions.append(SIMD3<Float>(p))
                uvs.append(SIMD2(Float((frame.x0 - p.z * frame.k) / frame.w),
                                 Float(1 - (frame.yc - p.y / build.height * frame.k) / frame.h)))
            }
        }
        return grid(.eye, rows: rings + 1, cols: segments + 1, positions, uvs, closedAround: true, flip: side > 0)
    }

    /// Eight arms as tapered tubes leaving the front of the head.
    private func arms(_ pose: SquidPose) -> [SquidMeshPart] {
        let headJoint = 0.8
        let baseZ = shape.head.len * headJoint
        let rx = headHalfWidth(headJoint)
        let ry = (headTop(headJoint) + headBottom(headJoint)) * 0.5
        let buried = shape.head.len * 0.2
        let armRadius = shape.arms.bundle * build.armRadius
        let pitch = 0.12, gather = 0.2, tipCurl = 0.25, pinch = 0.6 * (1 - 0.7 * pose.armSpread / 1.1)
        let pinchDirection = rotated(SIMD3(0, 0, 1), around: SIMD3(1, 0, 0), by: pitch)
        let frame = shape.dorsal

        var result: [SquidMeshPart] = []
        for pair in 0..<4 {
            for side in [1.0, -1.0] {
                let psi = Double.pi / 2 - side * (Double.pi / 8 + Double(pair) * Double.pi / 4)
                let radial = SIMD3(cos(psi), sin(psi), 0)
                let edge = 1 / ((radial.x / rx) * (radial.x / rx) + (radial.y / ry) * (radial.y / ry)).squareRoot()
                let baseRadius = edge * 0.33
                let length = build.armRatio[pair] * shape.arms.len * build.armLength
                let total = length + buried
                let step = total / Double(armPoints - 1)
                let seed = sin(Double(pair * 2 + (side > 0 ? 0 : 1)) * 12.9898) * 43758.5453
                let phase = (seed - seed.rounded(.down)) * 6.28
                let idle = 0.12 * sin(pose.time * 0.7 + phase) + 0.08 * sin(pose.time * 1.9 + phase * 2)
                let spread = min(1.3, max(-0.5, pose.armSpread * (1 - gather) - 0.06 * gather + idle * 0.3))
                let curl = pose.armCurl * (1 - gather * 0.8) + idle

                var tangent = rotated(SIMD3(0, 0, 1), around: SIMD3(1, 0, 0), by: pitch)
                var outward = simd_normalize(radial - tangent * simd_dot(radial, tangent))
                var binormal = simd_cross(tangent, outward)
                var points = [radial * (edge - baseRadius * 0.95) + SIMD3(0, 0, baseZ)]
                let open0 = buried / total, open1 = (buried + length * 0.25) / total
                var opened = 0.0
                for i in 1..<armPoints {
                    let along = Double(i) / Double(armPoints - 1)
                    let sig = max(0, (along * total - buried) / length)
                    let open = smooth(open0, open1, along)
                    let bend = spread * (open - opened) + (curl + tipCurl * 2.2 * smooth(0.55, 1, sig)) * (step / length)
                    opened = open
                    let sway = pose.armWave * 2.2 * sin(2 * Double.pi * (sig * 0.9 - pose.time * 0.55) + phase)
                        * sig * (step / length)
                    turn(&tangent, &outward, bend)
                    turn(&tangent, &binormal, sway)
                    outward = simd_normalize(outward - tangent * simd_dot(outward, tangent))
                    binormal = simd_cross(tangent, outward)
                    points.append(points[i - 1] + tangent * step)
                }
                // At rest the arms gather into a pointed bundle.
                let tip = SIMD3(0, 0, baseZ) + pinchDirection * (total * 0.95) + radial * (armRadius * 0.55)
                for i in 1..<armPoints {
                    let along = Double(i) / Double(armPoints - 1)
                    let line = simd_mix(points[0], tip, SIMD3(repeating: along))
                        + radial * (sin(Double.pi * min(1, along * 1.1)) * edge * 0.28)
                    points[i] = simd_mix(points[i], line, SIMD3(repeating: pinch * smooth(0, 0.3, along)))
                }

                let thickness = armRadius * (pair == 3 ? 1.1 : pair == 0 ? 0.85 : 1)
                let radius: (Int) -> Double = { i in
                    if i == armPoints - 1 { return 0 }
                    let sig = max(0, (Double(i) / Double(armPoints - 1) * total - buried) / length)
                    return (baseRadius + (thickness - baseRadius) * smooth(0, 0.3, sig)) * (1 - 0.82 * pow(sig, 0.9))
                }

                // Each arm reads its own strip of the dorsal photo.
                let onSide = shape.armTracks.tracks
                    .filter { ($0.y[0] - frame.yc) * side > 0 }
                    .sorted { abs($0.y[0] - frame.yc) < abs($1.y[0] - frame.yc) }
                let track = onSide.isEmpty ? nil : onSide[min(pair, onSide.count - 1)]
                let uv: (Double, Double) -> SIMD2<Float> = { sig, angle in
                    guard let track else { return .zero }
                    let px = sample(shape.armTracks.x, sig)
                    let py = sample(track.y, sig) + sin(angle) * track.hw * 0.75 * (1 - 0.5 * sig)
                    return SIMD2(Float(px / frame.w), Float(1 - py / frame.h))
                }
                result.append(tube(points, radius: radius, flatten: 0.85, toward: -radial, uv: uv))
            }
        }
        return result
    }

    // MARK: Builders

    private func tube(_ points: [SIMD3<Double>], radius: (Int) -> Double, flatten: Double,
                      toward: SIMD3<Double>, uv: (Double, Double) -> SIMD2<Float>) -> SquidMeshPart {
        SquidMeshPart(skin: .arm, geometry: .tube(points, sides: tubeSides, radius: radius, flatten: flatten,
                                                  toward: toward, uv: uv))
    }

    private func grid(_ skin: SquidMeshPart.Skin, rows: Int, cols: Int, _ positions: [SIMD3<Float>],
                      _ uvs: [SIMD2<Float>], closedAround: Bool, flip: Bool = false) -> SquidMeshPart {
        SquidMeshPart(skin: skin, geometry: .grid(rows: rows, cols: cols, positions, uvs,
                                                  closedAround: closedAround, flip: flip))
    }

    private func rotated(_ v: SIMD3<Double>, around axis: SIMD3<Double>, by angle: Double) -> SIMD3<Double> {
        simd_act(simd_quatd(angle: angle, axis: axis), v)
    }

    /// Rotates `tangent` toward `side` by `angle`, keeping the pair perpendicular.
    private func turn(_ tangent: inout SIMD3<Double>, _ side: inout SIMD3<Double>, _ angle: Double) {
        guard angle != 0 else { return }
        let c = cos(angle), s = sin(angle)
        let newTangent = tangent * c + side * s
        side = side * c - tangent * s
        tangent = newTangent
    }
}

extension Species {
    var build: SquidMesh.Build {
        switch self {
        case .bigfin: .init()
        case .cuttlefish: .init(armRatio: [0.9, 0.88, 0.94, 1], armRadius: 0.2, armLength: 1.12, finWaves: 2.6, height: 0.8)
        case .octopus: .init(armRatio: [0.95, 1, 1, 0.92], armRadius: 0.3)
        case .swordtip: .init(armRadius: 0.15)
        case .flying: .init(armRadius: 0.18)
        case .webfoot: .init(armRatio: [0.95, 1, 1, 0.92], armRadius: 0.28)
        default: .init()        // fish are made by FishMesh
        }
    }
}
