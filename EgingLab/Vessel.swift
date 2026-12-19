import RealityKit
import UIKit
import simd

/// Parts of one thing gathered by what they are made of, so that a boat or a whole village is drawn in a few strokes.
@MainActor
struct Kit {
    enum Stuff: CaseIterable { case hull, cabin, walls, roofs, white, steel, black, orange, planks, rope, leaves, crates }

    private var parts: [Stuff: [MeshGeometry]] = [:]

    mutating func add(_ mesh: MeshGeometry, _ stuff: Stuff) { parts[stuff, default: []].append(mesh) }

    mutating func rod(_ points: [SIMD3<Float>], _ radius: Float, _ stuff: Stuff, sides: Int = 6) {
        add(.tube(points.map { SIMD3<Double>($0) }, sides: sides, radius: { _ in Double(radius) }), stuff)
    }

    /// One entity for each stuff, with the paint it is given.
    func build(_ paint: (Stuff) -> any RealityKit.Material) -> [Stuff: ModelEntity] {
        parts.reduce(into: [:]) { $0[$1.key] = ModelEntity(.merged($1.value), material: paint($1.key)) }
    }
}

extension MeshGeometry {
    /// Four corners, counted from the lower left as seen from outside, under one rectangle of a texture.
    static func quad(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>, facing: SIMD3<Float>,
                     uv: (low: SIMD2<Float>, high: SIMD2<Float>) = ([0, 0], [1, 1])) -> MeshGeometry {
        let positions = [a, d, b, c]
        let uvs = [uv.low, SIMD2(uv.low.x, uv.high.y), SIMD2(uv.high.x, uv.low.y), uv.high]
        let quad = MeshGeometry.grid(rows: 2, cols: 2, positions, uvs, closedAround: false)
        return simd_dot(quad.normals[0] + quad.normals[3], facing) > 0 ? quad
            : .grid(rows: 2, cols: 2, positions, uvs, closedAround: false, flip: true)
    }

    /// A box standing on `at`. `front` (±x) and `side` (±z) are the rectangles of the texture on its walls.
    static func box(_ size: SIMD3<Float>, at: SIMD3<Float>, front: (low: SIMD2<Float>, high: SIMD2<Float>) = ([0, 0], [1, 1]),
                    side: (low: SIMD2<Float>, high: SIMD2<Float>)? = nil, rake: Float = 0) -> MeshGeometry {
        let x = size.x / 2, y = size.y, z = size.z / 2, lean = SIMD3<Float>(0, 0, -rake)     // the +z wall leans back by `rake`
        func p(_ i: Float, _ j: Float, _ k: Float) -> SIMD3<Float> { at + SIMD3(i * x, j * y, k * z) + (j > 0 && k > 0 ? lean : .zero) }
        let ends = side ?? front
        return .merged([
            .quad(p(1, 0, 1), p(1, 0, -1), p(1, 1, -1), p(1, 1, 1), facing: [1, 0, 0], uv: front),
            .quad(p(-1, 0, -1), p(-1, 0, 1), p(-1, 1, 1), p(-1, 1, -1), facing: [-1, 0, 0], uv: front),
            .quad(p(-1, 0, 1), p(1, 0, 1), p(1, 1, 1), p(-1, 1, 1), facing: [0, 0, 1], uv: ends),
            .quad(p(1, 0, -1), p(-1, 0, -1), p(-1, 1, -1), p(1, 1, -1), facing: [0, 0, -1], uv: ends),
            .quad(p(-1, 1, 1), p(1, 1, 1), p(1, 1, -1), p(-1, 1, -1), facing: [0, 1, 0], uv: (front.low, front.low + [0.002, 0.002]))
        ])
    }

    static func ring(at: SIMD3<Float>, radius: Float, thick: Float, axis: SIMD3<Float>) -> MeshGeometry {
        let turn = simd_quatf(from: [0, 0, 1], to: axis)
        return .tube((0...14).map { i in
            let a = Float(i) / 14 * 2 * .pi
            return SIMD3<Double>(at + turn.act([cos(a) * radius, sin(a) * radius, 0]))
        }, sides: 6, radius: { _ in Double(thick) })
    }

    func placed(at: SIMD3<Float>, turned: Float = 0, scale: SIMD3<Float> = [1, 1, 1]) -> MeshGeometry {
        var mesh = self
        let turn = simd_quatf(angle: turned, axis: [0, 1, 0])
        mesh.positions = positions.map { at + turn.act($0 * scale) }
        mesh.normals = normals.map { turn.act(simd_normalize($0 / scale)) }
        return mesh
    }
}

/// A fishing boat along z, its bow toward +z and the waterline at y = 0.
@MainActor
enum Vessel {
    enum Kind { case squidder, netter, skiff }

    /// Half the beam, the rail and the stem's rake at `t` from stern (0) to bow (1).
    private static func section(_ t: Float, _ length: Float) -> (half: Float, rail: Float) {
        let half = length * 0.135 * (t < 0.5 ? 0.86 + 0.28 * t : max(0.015, 1 - pow((t - 0.5) / 0.5, 2.6)))
        return (half, length * 0.095 * (1 + 0.95 * pow(t, 3) + 0.12 * pow(1 - t, 4)))
    }

    private static func hull(_ length: Float, into kit: inout Kit) {
        let rows = 26, cols = 19, draft = length * 0.04, top = section(1, length).rail
        func point(_ t: Float, _ s: Float, _ side: Float) -> SIMD3<Float> {
            let (half, rail) = section(t, length), y = rail - (rail + draft) * s
            // The sides flare out toward the rail, most of all at the bow, and turn in under the water.
            let flare = 1 - (0.1 + 0.5 * t * t * t) * s, bilge = s < 0.72 ? 1 : max(0, 1 - pow((s - 0.72) / 0.28, 2)).squareRoot()
            let rake = length * 0.075 * pow(t, 5) * (1 - s)
            return SIMD3(side * half * flare * bilge, y, (t - 0.5) * length * 0.95 + rake)
        }
        for side in [Float(1), -1] {
            var positions: [SIMD3<Float>] = [], uvs: [SIMD2<Float>] = []
            for i in 0..<rows {
                let t = Float(i) / Float(rows - 1)
                for j in 0..<cols {
                    let p = point(t, Float(j) / Float(cols - 1), side)
                    positions.append(p)
                    // Each side has its own half of the paint, so that lettering reads right on both.
                    uvs.append(SIMD2(side > 0 ? (1 - t) / 2 : 0.5 + t / 2, (p.y + draft) / (top + draft)))
                }
            }
            let plate = MeshGeometry.grid(rows: rows, cols: cols, positions, uvs, closedAround: false)
            kit.add(plate.normals[rows / 2 * cols + 2].x * side > 0 ? plate
                    : .grid(rows: rows, cols: cols, positions, uvs, closedAround: false, flip: true), .hull)
            kit.rod((0..<rows).map { point(Float($0) / Float(rows - 1), 0, side) }, length * 0.006, .white)
            kit.rod((0..<18).map { point(Float($0) / Float(rows - 1), 0.3, side) + SIMD3(side * length * 0.003, 0, 0) }, length * 0.004, .black)
        }
        for j in 0..<(cols - 1) {
            let s = Float(j) / Float(cols - 1), next = Float(j + 1) / Float(cols - 1)
            let a = point(0, next, -1), c = point(0, s, 1)
            kit.add(.quad(a, point(0, next, 1), c, point(0, s, -1), facing: [0, 0, -1],
                          uv: ([0.49, (a.y + draft) / (top + draft)], [0.495, (c.y + draft) / (top + draft)])), .hull)
        }
        for i in 0..<(rows - 1) {
            let t = Float(i) / Float(rows - 1), next = Float(i + 1) / Float(rows - 1)
            let drop = SIMD3<Float>(0, -length * 0.035, 0)
            kit.add(.quad(point(t, 0.1, 1) + drop, point(t, 0.1, -1) + drop, point(next, 0.1, -1) + drop, point(next, 0.1, 1) + drop,
                          facing: [0, 1, 0], uv: ([0, t * 4], [1, next * 4])), .planks)
        }
    }

    // Where each wall is in the picture of a cabin.
    private static let bridgeSide: (low: SIMD2<Float>, high: SIMD2<Float>) = ([0.002, 0.502], [0.498, 0.998])
    private static let bridgeFront: (low: SIMD2<Float>, high: SIMD2<Float>) = ([0.502, 0.502], [0.998, 0.998])
    private static let houseSide: (low: SIMD2<Float>, high: SIMD2<Float>) = ([0.002, 0.002], [0.998, 0.498])

    /// The boat, and where its lamps hang.
    static func make(_ kind: Kind, length l: Float, name: String, paint color: UIColor, dice: inout Dice) -> (kit: Kit, picture: UIImage, lamps: [SIMD3<Float>]) {
        var kit = Kit(), lamps: [SIMD3<Float>] = []
        hull(l, into: &kit)
        let deck = l * 0.062
        switch kind {
        case .skiff:
            for z in [-0.2, 0.08] as [Float] { kit.add(.box([l * 0.24, l * 0.02, l * 0.06], at: [0, l * 0.075, z * l]), .planks) }
            // An outboard on the stern.
            kit.add(.box([l * 0.055, l * 0.09, l * 0.07], at: [0, l * 0.12, -l * 0.5]), .black)
            kit.add(.box([l * 0.056, l * 0.012, l * 0.071], at: [0, l * 0.15, -l * 0.5]), .white)
            kit.add(.box([l * 0.02, l * 0.2, l * 0.03], at: [0, -l * 0.06, -l * 0.5]), .black)
            kit.rod([[0, l * 0.17, -l * 0.47], [0, l * 0.18, -l * 0.36]], l * 0.006, .black)
            for i in 0..<3 { kit.add(Scenery.rock(seed: i).placed(at: [l * (Float(i) * 0.05 - 0.05), l * 0.075, l * 0.22], scale: [0.11 * l, 0.06 * l, 0.11 * l]), .leaves) }
            kit.add(.ring(at: [0, l * 0.1, l * 0.02], radius: l * 0.045, thick: l * 0.01, axis: [0, 1, 0.1]), .rope)
            for (x, z) in [(-0.06, -0.08), (0.05, -0.05)] as [(Float, Float)] {
                kit.add(Scenery.rock(seed: 9).placed(at: [x * l, l * 0.09, z * l], scale: SIMD3(repeating: l * 0.055)), .orange)
            }
        case .netter, .squidder:
            // The long low house with the bridge on top of it, its windows raked back.
            let aft = -l * 0.14
            kit.add(.box([l * 0.16, l * 0.075, l * 0.34], at: [0, deck, aft], front: houseSide, side: bridgeSide), .cabin)
            kit.add(.box([l * 0.19, l * 0.008, l * 0.37], at: [0, deck + l * 0.075, aft]), .white)
            let floor = deck + l * 0.083, bridge = aft + l * 0.06
            kit.add(.box([l * 0.14, l * 0.095, l * 0.17], at: [0, floor, bridge], front: bridgeSide, side: bridgeFront, rake: -l * 0.012), .cabin)
            kit.add(.box([l * 0.175, l * 0.009, l * 0.215], at: [0, floor + l * 0.095, bridge + l * 0.008]), .white)
            let roof = floor + l * 0.104
            // The radar, the mast and its stays, whips of antenna, a funnel and a raft in its drum.
            kit.rod([[0, roof, bridge], [0, roof + l * 0.05, bridge]], l * 0.008, .white)
            kit.add(.box([l * 0.02, l * 0.012, l * 0.085], at: [0, roof + l * 0.05, bridge]).placed(at: .zero, turned: 0), .white)
            let mast = bridge - l * 0.07
            kit.rod([[-l * 0.05, roof, mast], [0, roof + l * 0.17, mast], [l * 0.05, roof, mast]], l * 0.005, .steel)
            kit.rod([[0, roof + l * 0.16, mast], [0, roof + l * 0.27, mast]], l * 0.0035, .steel)
            kit.rod([[-l * 0.04, roof + l * 0.17, mast], [l * 0.04, roof + l * 0.17, mast]], l * 0.0035, .steel)
            for x in [-0.06, 0.065] as [Float] { kit.rod([[x * l, roof, bridge - l * 0.04], [x * l * 1.1, roof + l * 0.22, bridge - l * 0.05]], l * 0.0015, .white, sides: 4) }
            kit.rod([[l * 0.04, deck + l * 0.08, aft - l * 0.12], [l * 0.04, deck + l * 0.17, aft - l * 0.13]], l * 0.016, .black, sides: 10)
            kit.rod([[-l * 0.05, floor + l * 0.015, aft - l * 0.14], [-l * 0.05, floor + l * 0.015, aft - l * 0.08]], l * 0.018, .white, sides: 10)
            for side in [Float(1), -1] { kit.add(.ring(at: [side * l * 0.0725, floor + l * 0.035, bridge - l * 0.04], radius: l * 0.016, thick: l * 0.005, axis: [1, 0, 0]), .orange) }
            // The foremast and the derrick, with the stays that hold it all up.
            let fore = l * 0.3, high = l * 0.3
            kit.rod([[0, deck, fore], [0, high, fore]], l * 0.006, .steel)
            for (a, b) in [([0, high, fore], [0, l * 0.17, l * 0.51]), ([0, high, fore], [0, roof + l * 0.17, mast]),
                           ([0, roof + l * 0.17, mast], [0, l * 0.1, -l * 0.46])] as [(SIMD3<Float>, SIMD3<Float>)] { kit.rod([a, b], l * 0.0012, .black, sides: 4) }
            // A rail around the bow.
            for side in [Float(1), -1] {
                let posts = (0...5).map { i -> SIMD3<Float> in
                    let t = 0.72 + 0.054 * Float(i), (half, rail) = section(t, l)
                    return [side * half * 0.95, rail, (t - 0.5) * l * 0.95 + l * 0.075 * pow(t, 5)]
                }
                let up = SIMD3<Float>(0, l * 0.045, 0)
                kit.rod(posts.map { $0 + up }, l * 0.0025, .steel, sides: 5)
                kit.rod(posts.map { $0 + up / 2 }, l * 0.0015, .steel, sides: 4)
                for post in posts { kit.rod([post, post + up], l * 0.002, .steel, sides: 4) }
                // Old tires over the side.
                for t in [0.2, 0.36, 0.52, 0.66] as [Float] {
                    let (half, rail) = section(t, l)
                    kit.add(.ring(at: [side * (half + l * 0.004), rail * 0.62, (t - 0.5) * l * 0.95], radius: l * 0.02, thick: l * 0.008, axis: [1, 0, 0]), .black)
                }
            }
            for i in 0..<7 {
                let spot = SIMD3(l * (dice.roll() - 0.5) * 0.13, deck + l * 0.028 * Float(i % 2), l * (0.08 + 0.15 * dice.roll()))
                kit.add(MeshGeometry.box([l * 0.04, l * 0.027, l * 0.055], at: .zero).placed(at: spot, turned: dice.roll() * 0.6), .crates)
            }
            if kind == .netter {
                for i in 0..<4 { kit.add(Scenery.rock(seed: i + 3).placed(at: [l * (dice.roll() - 0.5) * 0.1, deck, -l * (0.36 + 0.07 * dice.roll())], scale: [0.14 * l, 0.1 * l, 0.14 * l]), .leaves) }
                kit.rod([[0, l * 0.12, fore], [0, l * 0.27, l * 0.12]], l * 0.0045, .steel)
                lamps = [[0, roof + l * 0.19, mast], [0, high * 0.97, fore - l * 0.01]]
            } else {
                // Two rows of lamps over the deck, and along the rails the drums that wind the jigs.
                for side in [Float(1), -1] {
                    let x = side * l * 0.085
                    for z in [-0.4, 0.3] as [Float] { kit.rod([[x, deck, z * l], [x, l * 0.275, z * l], [-x, l * 0.275, z * l]], l * 0.004, .steel) }
                    kit.rod([[x, l * 0.272, -0.4 * l], [x, l * 0.272, 0.3 * l]], l * 0.003, .steel)
                    for i in 0..<12 {
                        let z = l * (-0.38 + 0.66 * Float(i) / 11)
                        lamps.append([x, l * 0.252, z])
                        kit.rod([[x, l * 0.262, z], [x, l * 0.272, z]], l * 0.005, .black)
                    }
                    for i in 0..<6 {
                        let t = 0.24 + 0.1 * Float(i), (half, rail) = section(t, l), z = (t - 0.5) * l * 0.95
                        kit.rod([[side * half, rail + l * 0.02, z - l * 0.02], [side * half, rail + l * 0.02, z + l * 0.02]], l * 0.015, .white, sides: 8)
                        kit.rod([[side * half, rail, z], [side * (half + l * 0.05), rail + l * 0.025, z]], l * 0.002, .steel, sides: 4)
                    }
                }
            }
        }
        return (kit, Paint.hull(color, name: name, dice: &dice), lamps)
    }
}

/// The same throw of chance every time, so that a place looks as it did yesterday.
struct Dice: RandomNumberGenerator {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
    mutating func roll(_ range: ClosedRange<Float> = 0...1) -> Float { Float.random(in: range, using: &self) }
}

/// Pictures painted in code for the sides of boats and houses: weathered, and never quite one color.
@MainActor
enum Paint {
    static func image(_ width: CGFloat, _ height: CGFloat, opaque: Bool = true, _ draw: (CGContext) -> Void) -> UIImage {
        let format = UIGraphicsImageRendererFormat(for: .init(displayScale: 1))
        format.opaque = opaque
        return UIGraphicsImageRenderer(size: CGSize(width: width, height: height), format: format).image { draw($0.cgContext) }
    }

    static func texture(_ image: UIImage) -> TextureResource? {
        image.cgImage.flatMap { try? TextureResource(image: $0, options: .init(semantic: .color)) }
    }

    static func material(_ image: UIImage, roughness: Float, glow: UIImage? = nil) -> PhysicallyBasedMaterial {
        var material = PhysicallyBasedMaterial()
        if let texture = texture(image) { material.baseColor = .init(tint: .white, texture: .init(texture)) }
        if let glow, let texture = texture(glow) { material.emissiveColor = .init(texture: .init(texture)) }
        material.emissiveIntensity = 0
        material.roughness = .init(floatLiteral: roughness)
        material.metallic = .init(floatLiteral: 0)
        return material
    }

    /// Dirt: blotches, and streaks that the rain has drawn down from them.
    static func weather(_ context: CGContext, _ area: CGRect, _ amount: Int, rust: Bool, dice: inout Dice) {
        context.saveGState()
        context.clip(to: area)
        for i in 0..<amount {
            let x = area.minX + CGFloat(dice.roll()) * area.width, y = area.minY + CGFloat(dice.roll()) * area.height
            let long = CGFloat(dice.roll(0.04...0.35)) * area.height, wide = CGFloat(dice.roll(0.6...3.5))
            let color = rust && i % 3 == 0 ? UIColor(red: 0.45, green: 0.22, blue: 0.1, alpha: 1) : UIColor(white: 0.16, alpha: 1)
            color.withAlphaComponent(CGFloat(dice.roll(0.03...0.16))).setFill()
            context.fill(CGRect(x: x, y: y, width: wide, height: long))
            context.fillEllipse(in: CGRect(x: x - wide * 2, y: y - wide, width: wide * 5, height: wide * 3))
        }
        context.restoreGState()
    }

    /// Both sides of a hull: its color, a white line above the water, red below it, its name on the bow.
    static func hull(_ color: UIColor, name: String, dice: inout Dice) -> UIImage {
        image(2048, 256) { context in
            color.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 2048, height: 256))
            UIColor(white: 0.93, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 0, width: 2048, height: 110))       // the bow rises out of the color in white
            color.setFill()
            for side in [CGFloat(0), 1024] {
                let path = UIBezierPath(), bow = side == 0 ? CGFloat(0) : 2048, way: CGFloat = side == 0 ? 1 : -1
                path.move(to: CGPoint(x: bow, y: 88))
                path.addQuadCurve(to: CGPoint(x: bow + way * 1024, y: 128), controlPoint: CGPoint(x: bow + way * 420, y: 124))
                path.addLine(to: CGPoint(x: bow + way * 1024, y: 256))
                path.addLine(to: CGPoint(x: bow, y: 256))
                path.close()
                path.fill()
            }
            UIColor(white: 0.9, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 192, width: 2048, height: 5))
            UIColor(red: 0.42, green: 0.11, blue: 0.09, alpha: 1).setFill()
            context.fill(CGRect(x: 0, y: 197, width: 2048, height: 59))
            UIColor(red: 0.12, green: 0.17, blue: 0.1, alpha: 0.55).setFill()
            context.fill(CGRect(x: 0, y: 199, width: 2048, height: 12))      // weed along the waterline
            let letters = NSAttributedString(string: name, attributes: [.font: UIFont.systemFont(ofSize: 34, weight: .black),
                                                                        .foregroundColor: UIColor(white: 0.12, alpha: 1), .kern: 5])
            UIGraphicsPushContext(context)
            let box = letters.size()
            letters.draw(at: CGPoint(x: 70, y: 36))
            letters.draw(at: CGPoint(x: 2048 - 70 - box.width, y: 36))
            UIGraphicsPopContext()
            weather(context, CGRect(x: 0, y: 8, width: 2048, height: 190), 260, rust: true, dice: &dice)
        }
    }

    /// The walls of the house and the bridge, and the same with only what is lit from inside.
    static let cabin: (day: UIImage, glow: UIImage) = {
        @MainActor func paint(lit: Bool) -> UIImage {
            image(1024, 1024) { context in
                (lit ? UIColor.black : UIColor(white: 0.9, alpha: 1)).setFill()
                context.fill(CGRect(x: 0, y: 0, width: 1024, height: 1024))
                func window(_ frame: CGRect, round: CGFloat = 8) {
                    if lit {
                        UIColor(red: 1, green: 0.78, blue: 0.45, alpha: 1).setFill()
                        UIBezierPath(roundedRect: frame, cornerRadius: round).fill()
                        return
                    }
                    UIColor(white: 0.3, alpha: 1).setFill()
                    UIBezierPath(roundedRect: frame.insetBy(dx: -6, dy: -6), cornerRadius: round + 4).fill()
                    context.saveGState()
                    UIBezierPath(roundedRect: frame, cornerRadius: round).addClip()
                    UIColor(red: 0.07, green: 0.11, blue: 0.14, alpha: 1).setFill()
                    context.fill(frame)
                    // A slant of sky in the glass.
                    UIColor(red: 0.55, green: 0.68, blue: 0.76, alpha: 0.5).setFill()
                    let slant = UIBezierPath()
                    slant.move(to: CGPoint(x: frame.minX, y: frame.minY))
                    slant.addLine(to: CGPoint(x: frame.minX + frame.width * 0.75, y: frame.minY))
                    slant.addLine(to: CGPoint(x: frame.minX + frame.width * 0.2, y: frame.maxY))
                    slant.addLine(to: CGPoint(x: frame.minX, y: frame.maxY))
                    slant.fill()
                    context.restoreGState()
                }
                UIGraphicsPushContext(context)
                // The bridge from the side, then from ahead; the house below.
                for x in [40, 190] as [CGFloat] { window(CGRect(x: x, y: 80, width: 125, height: 170)) }
                window(CGRect(x: 390, y: 90, width: 80, height: 150))
                for x in [545, 665, 785, 905] as [CGFloat] { window(CGRect(x: x, y: 80, width: 88, height: 180)) }
                for x in [90, 260, 620, 790] as [CGFloat] { window(CGRect(x: x, y: 650, width: 90, height: 90), round: 45) }
                if !lit {
                    UIColor(white: 0.55, alpha: 1).setStroke()
                    let door = UIBezierPath(roundedRect: CGRect(x: 370, y: 60, width: 120, height: 430), cornerRadius: 16)
                    door.lineWidth = 5
                    door.stroke()
                    let lower = UIBezierPath(roundedRect: CGRect(x: 430, y: 590, width: 120, height: 410), cornerRadius: 16)
                    lower.lineWidth = 6
                    lower.stroke()
                    UIColor(red: 0.14, green: 0.4, blue: 0.5, alpha: 1).setFill()
                    context.fill(CGRect(x: 0, y: 420, width: 1024, height: 22))
                    var dice = Dice(state: 5)
                    for y in [0, 512] as [CGFloat] { weather(context, CGRect(x: 0, y: y, width: 1024, height: 512), 150, rust: true, dice: &dice) }
                }
                UIGraphicsPopContext()
            }
        }
        return (paint(lit: false), paint(lit: true))
    }()
}
