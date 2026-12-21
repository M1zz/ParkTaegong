import Foundation
import simd

/// One piece of a lure, and what it is made of.
struct LurePart {
    enum Finish: Hashable { case skin, iris, pupil, steel, lead, clear, rubber, feather }
    let geometry: MeshGeometry
    let finish: Finish
}

/// A lure as solids, at its real size: nose toward +z, back toward +y. No rendering code in here.
struct LureMesh {
    var parts: [LurePart] = []
    /// Where the line ties on.
    var lineEye = SIMD3<Double>(0, 0, 0)

    private mutating func add(_ finish: LurePart.Finish, _ geometry: MeshGeometry...) {
        parts += geometry.map { LurePart(geometry: $0, finish: finish) }
    }

    private mutating func addEyes(_ center: SIMD3<Double>, radius: Double, bulge: Double) {
        for out in [-1.0, 1.0] {
            let eye = MeshGeometry.eye(at: SIMD3(center.x * out, center.y, center.z), radius: radius, bulge: bulge * out)
            add(.iris, eye.iris)
            add(.pupil, eye.pupil)
        }
    }

    /// `outline` is the measured egi; without it an egi cannot be built and comes out as a worm.
    init(_ egi: Egi, outline: EgiShape?) {
        let long = egi.size * 0.03
        switch egi.kind {
        case .egi:
            if let outline { egiParts(egi, EgiMesh(shape: outline)) } else { worm(egi, long) }
        case .worm: worm(egi, long)
        case .jig: jig(long)
        case .minnow: minnow(long)
        case .tairaba: tairaba(egi, long)
        }
    }

    // MARK: - Egi

    private mutating func egiParts(_ egi: Egi, _ mesh: EgiMesh) {
        let scale = egi.size / 3.5
        add(.skin, mesh.body.scaled(scale))
        add(.lead, mesh.sinker.scaled(scale))
        add(.steel, mesh.hooks.scaled(scale), mesh.towEye.scaled(scale))
        add(.feather, mesh.fins.scaled(scale))
        let eyes = mesh.eyes
        add(.iris, eyes.iris.scaled(scale))
        add(.pupil, eyes.pupil.scaled(scale), mesh.sinkerHoles.scaled(scale))      // the holes are as black as the pupils
        if egi.legs { add(.rubber, mesh.legs.scaled(scale)) }
        lineEye = mesh.lineEye * scale
    }

    // MARK: - Worm on a jig head

    private mutating func worm(_ egi: Egi, _ long: Double) {
        let head = 0.1 * long, neck = 0.5 * long - head
        add(.lead, .blob(at: SIMD3(0, 0, neck), radii: SIMD3(0.88, 0.95, 1.12) * head))
        addEyes(SIMD3(0.6 * head, 0.12 * head, neck + 0.3 * head), radius: 0.4 * head, bulge: 0.4 * head)
        add(.steel, .ring(0.32 * head, at: SIMD3(0, 1.15 * head, neck)),
            .hook(from: SIMD3(0, 0, neck), to: SIMD3(0, 0, -0.02 * long), gape: SIMD3(0, 0.15 * long, 0)))
        lineEye = SIMD3(0, 1.45 * head, neck)

        // Small ones end in a straight pin, big ones in a paddle, the rest in a tail that curls.
        let pin = egi.size <= 2, paddle = egi.size >= 3.5
        let front = 0.42 * long, back = pin || paddle ? -0.5 * long : -0.22 * long
        let count = 150, ribs = pin ? 13.0 : 10.0
        let path = (0...count).map { i -> SIMD3<Double> in
            let u = Double(i) / Double(count)
            return SIMD3(0, pin ? -0.03 * long * u * u : 0, front + (back - front) * u)
        }
        add(.skin, .tube(path, sides: 18, radius: { i in
            let u = Double(i) / Double(count)
            // Rings cut into the front of it, each with a crisp edge.
            let ring = u < 0.62 ? 1 + 0.16 * pow(abs(sin(u / 0.62 * ribs * .pi)), 0.5) - 0.1 : 1
            let girth: Double
            if pin { girth = 0.072 - 0.064 * pow(u, 0.8) }
            else if paddle { girth = u < 0.7 ? 0.085 - 0.02 * u : max(0.022, 0.071 - 0.16 * (u - 0.7)) }
            else { girth = 0.075 - 0.03 * u }
            return long * girth * ring * (i == 0 || (pin && i == count) ? 0.3 : 1)
        }, flatten: 0.9, toward: SIMD3(1, 0, 0), uv: Self.around))
        if paddle {
            // A boot standing across the water, to thump as it is pulled.
            add(.skin, .blob(at: SIMD3(0, -0.035 * long, back - 0.004 * long), radii: SIMD3(0.062, 0.08, 0.016) * long))
        } else if !pin {
            // A thin sickle in the plane the lure swims in.
            let start = SIMD3(0, 0, back + 0.01 * long)
            let curl = (0...60).map { i -> SIMD3<Double> in
                let e = Double(i) / 60, angle = e * 1.55 * .pi, radius = 0.1 * long * (1 - 0.3 * e)
                return start + SIMD3(0, -radius * (1 - cos(angle)), -radius * sin(angle))
            }
            add(.skin, .tube(curl, sides: 12, radius: { i in
                let e = Double(i) / 60
                return long * (0.045 * (1 - e) + 0.05 * sin(.pi * pow(e, 0.7))) * (i == 60 ? 0.05 : 1)
            }, flatten: 0.16, toward: SIMD3(1, 0, 0), uv: Self.around))
        }
    }

    // MARK: - Metal jig

    private mutating func jig(_ long: Double) {
        // A slab with an edge along the back, the belly and each face, heaviest behind the middle.
        func swell(_ u: Double) -> Double { pow(max(0, sin(.pi * pow(u, 1.3))), 0.7) }
        let hull = Hull(length: long, top: { 0.08 * long * swell($0) }, bottom: { 0.115 * long * swell($0) },
                        halfWidth: { 0.046 * long * pow(swell($0), 0.8) }, pinch: 1.5)
        add(.skin, hull.mesh(rows: 44, cols: 32))
        addEyes(hull.cheek(0.14, y: 0.006 * long), radius: 0.028 * long, bulge: 0.016 * long)
        add(.steel, .ring(0.028 * long, at: SIMD3(0, 0, 0.52 * long)), .ring(0.022 * long, at: SIMD3(0, 0, -0.515 * long)),
            // One hook on a short cord from the nose, and three at the tail.
            .hook(from: SIMD3(0, -0.02 * long, 0.5 * long), to: SIMD3(0.075 * long, -0.06 * long, 0.27 * long), gape: SIMD3(0, -0.1 * long, 0)),
            .treble(from: SIMD3(0, 0, -0.535 * long), to: SIMD3(0, 0, -0.66 * long), gape: 0.055 * long))
        lineEye = SIMD3(0, 0, 0.55 * long)
    }

    // MARK: - Minnow

    private mutating func minnow(_ long: Double) {
        func swell(_ u: Double) -> Double { pow(max(0, sin(.pi * pow(u, 0.6))), 0.75) }
        // Flat-sided, deeper in the belly than the back, drawn out to a thin tail.
        let hull = Hull(length: long, top: { long * (0.006 + 0.064 * swell($0)) }, bottom: { long * (0.006 + 0.088 * swell($0)) },
                        halfWidth: { long * (0.004 + 0.05 * swell($0)) }, pinch: 0.82)
        add(.skin, hull.mesh(rows: 48, cols: 32))
        addEyes(hull.cheek(0.085, y: 0.012 * long), radius: 0.03 * long, bulge: 0.018 * long)
        // The lip that makes it dive and swim: a clear blade under the chin.
        let chin = SIMD3(0, -0.045 * long, 0.455 * long), reach = simd_normalize(SIMD3(0, -0.62, 0.78))
        let lip = (0...12).map { chin + reach * (0.15 * long * Double($0) / 12) }
        add(.clear, .tube(lip, sides: 14, radius: { 0.062 * long * pow(sin(.pi * (0.12 + 0.7 * Double($0) / 12)), 0.6) * ($0 == 12 ? 0.6 : 1) },
                          flatten: 0.09, toward: SIMD3(0, 0.78, 0.62)))
        var steel = [MeshGeometry.ring(0.02 * long, at: SIMD3(0, 0, 0.515 * long))]
        for u in [0.34, 0.66] {
            let hang = SIMD3(0, -hull.bottom(u) - 0.016 * long, hull.z(u))
            steel += [.ring(0.02 * long, at: hang),
                      .treble(from: hang - SIMD3(0, 0.015 * long, 0), to: hang - SIMD3(0, 0.07 * long, 0.02 * long), gape: 0.04 * long)]
        }
        steel += [.ring(0.018 * long, at: SIMD3(0, 0, -0.512 * long)),
                  .treble(from: SIMD3(0, 0, -0.525 * long), to: SIMD3(0, 0, -0.6 * long), gape: 0.04 * long)]
        add(.steel, .merged(steel))
        lineEye = SIMD3(0, 0, 0.54 * long)
    }

    // MARK: - Tairaba

    private mutating func tairaba(_ egi: Egi, _ long: Double) {
        let head = 0.013 * pow(egi.weight / 60, 1.0 / 3), z = 0.5 * long - head
        // A lead head a little flat in the cheeks, the line running through it.
        func swell(_ u: Double) -> Double { pow(max(0, sin(.pi * pow(u, 0.85))), 0.58) }
        let hull = Hull(length: 2 * head, middle: z, top: { head * swell($0) }, bottom: { 1.06 * head * swell($0) },
                        halfWidth: { 0.8 * head * swell($0) }, pinch: 0.92)
        add(.skin, hull.mesh(rows: 28, cols: 28))
        addEyes(hull.cheek(0.3, y: 0.2 * head), radius: 0.27 * head, bulge: 0.14 * head)

        var rubber: [MeshGeometry] = []
        // A skirt of fine strands, and in it two wide ties that wave.
        for i in 0..<26 {
            let angle = Double(i) * 2.4, out = 0.25 + 0.75 * Double((i * 7) % 10) / 10, reach = long * (0.4 + 0.3 * Double((i * 3) % 7) / 7)
            rubber.append(.tube((0...12).map { k in
                let u = Double(k) / 12, r = head * (0.3 + 1.1 * out * u) + 0.05 * long * u * sin(u * 6 + angle)
                return SIMD3(cos(angle) * r, sin(angle) * r, z - head * 0.7 - reach * u)
            }, sides: 5) { 0.0006 * (1.3 - Double($0) / 12) })
        }
        for side in [-1.0, 1.0] {
            let reach = long - 2 * head
            rubber.append(.tube((0...40).map { k in
                let u = Double(k) / 40
                return SIMD3(side * (0.25 * head + 0.1 * long * u * sin(u * 8 + side)), -0.2 * head - 0.07 * long * u * u, z - 0.8 * head - reach * u)
            }, sides: 10, radius: { 0.0042 * pow(max(0.02, sin(.pi * pow(Double($0) / 40, 0.45))), 0.8) }, flatten: 0.12, toward: SIMD3(0, 1, 0)))
        }
        add(.rubber, .merged(rubber))
        add(.steel, .merged([-1.0, 1.0].map { side in
            .hook(from: SIMD3(0, 0, z - head), to: SIMD3(0.25 * head * side, -0.5 * head, z - (side > 0 ? 0.42 : 0.56) * long), gape: SIMD3(0.07 * long * side, 0, 0))
        }))
        lineEye = SIMD3(0, 0, 0.5 * long)
    }

    /// Along the body, and round it: the sides at 0 and half, the belly at a quarter, the back at three.
    private static func around(_ u: Double, _ angle: Double) -> SIMD2<Float> { SIMD2(Float(u), Float(1 - angle / (2 * .pi))) }
}

/// A hard body given by how far it reaches up, down and sideways at each place from nose (0) to tail (1).
private struct Hull {
    let length: Double
    var middle = 0.0
    let top: (Double) -> Double, bottom: (Double) -> Double, halfWidth: (Double) -> Double
    /// 1 is an oval; less squares it up, more draws it to an edge.
    let pinch: Double

    func z(_ u: Double) -> Double { middle + (0.5 - u) * length }

    func mesh(rows: Int, cols: Int) -> MeshGeometry {
        var positions: [SIMD3<Float>] = [], uvs: [SIMD2<Float>] = []
        for i in 0...rows {
            let u = Double(i) / Double(rows)
            for j in 0...cols {
                // From one side down round the belly, as the paint is laid out.
                let angle = Double(j) / Double(cols) * 2 * .pi, across = cos(angle), up = -sin(angle)
                let x = halfWidth(u) * pow(abs(across), pinch) * (across < 0 ? -1 : 1)
                let y = (up > 0 ? top(u) : bottom(u)) * pow(abs(up), pinch) * (up < 0 ? -1 : 1)
                positions.append(SIMD3(Float(x), Float(y), Float(z(u))))
                uvs.append(SIMD2(Float(u), Float(1 - Double(j) / Double(cols))))
            }
        }
        return .grid(rows: rows + 1, cols: cols + 1, positions, uvs, closedAround: true, flip: true)
    }

    /// The point on the right side at this height, where an eye sits.
    func cheek(_ u: Double, y: Double) -> SIMD3<Double> {
        let up = pow(min(1, abs(y) / (y > 0 ? top(u) : bottom(u))), 1 / pinch)
        return SIMD3(halfWidth(u) * pow(sqrt(1 - up * up), pinch), y, z(u))
    }
}

extension MeshGeometry {
    func scaled(_ scale: Double) -> MeshGeometry {
        var copy = self
        copy.positions = positions.map { $0 * Float(scale) }
        return copy
    }

    /// An ellipsoid.
    static func blob(at center: SIMD3<Double>, radii: SIMD3<Double>, rows: Int = 12, cols: Int = 18) -> MeshGeometry {
        var positions: [SIMD3<Float>] = []
        for i in 0...rows {
            let down = Double(i) / Double(rows) * .pi
            for j in 0...cols {
                let round = Double(j) / Double(cols) * 2 * .pi
                positions.append(SIMD3<Float>(center + radii * SIMD3(sin(down) * cos(round), sin(down) * sin(round), cos(down))))
            }
        }
        return grid(rows: rows + 1, cols: cols + 1, positions, [SIMD2<Float>](repeating: .zero, count: positions.count), closedAround: true)
    }

    /// An eye that stands out from a cheek: a domed iris and, just proud of it, the pupil. `bulge` is signed, toward the side it looks.
    static func eye(at center: SIMD3<Double>, radius: Double, bulge: Double) -> (iris: MeshGeometry, pupil: MeshGeometry) {
        (blob(at: center, radii: SIMD3(abs(bulge), radius, radius)),
         // With a dark rim round the iris, as the socket it is set in.
         merged([blob(at: center + SIMD3(0.8 * bulge, 0, 0), radii: SIMD3(0.23 * abs(bulge), 0.56 * radius, 0.56 * radius)),
                 blob(at: center, radii: SIMD3(0.5 * abs(bulge), 1.14 * radius, 1.14 * radius))]))
    }

    /// A wire ring standing up along the lure.
    static func ring(_ radius: Double, at center: SIMD3<Double>) -> MeshGeometry {
        tube((0...16).map { k in
            let angle = Double(k) / 16 * 2 * .pi
            return center + SIMD3(0, sin(angle), cos(angle)) * radius
        }, sides: 6) { _ in radius * 0.16 }
    }

    /// A shank, a bend as wide as `gape` and toward it, and a point coming back.
    static func hook(from a: SIMD3<Double>, to b: SIMD3<Double>, gape: SIMD3<Double>) -> MeshGeometry {
        let size = simd_length(gape), way = simd_normalize(b - a)
        let side = simd_normalize(gape - way * simd_dot(gape, way))
        var points = [a, b] + (1...10).map { k -> SIMD3<Double> in
            let angle = Double(k) / 10 * .pi
            return b + side * (size * 0.5 * (1 - cos(angle))) + way * (size * 0.5 * sin(angle))
        }
        points.append(points[points.count - 1] - way * size * 0.55)
        let last = points.count - 1
        return tube(points, sides: 6) { $0 == last ? size * 0.004 : size * 0.055 }
    }

    /// Three hooks on one shank.
    static func treble(from a: SIMD3<Double>, to b: SIMD3<Double>, gape: Double) -> MeshGeometry {
        let way = simd_normalize(b - a)
        let first = simd_normalize(simd_cross(way, abs(way.x) < 0.9 ? SIMD3(1, 0, 0) : SIMD3(0, 1, 0))), second = simd_cross(way, first)
        return merged((0..<3).map { k in
            let angle = Double(k) * 2 * .pi / 3 + .pi / 2
            return hook(from: a, to: b, gape: (first * cos(angle) + second * sin(angle)) * gape)
        })
    }
}
