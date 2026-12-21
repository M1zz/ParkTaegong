import RealityKit
import UIKit
import simd

/// What there is to see across the water: a fishing village round its harbor, or the other boats out at sea.
/// The angler looks along +x through a narrow window, so the village stands to the right and the open sea is left to the sun.
@MainActor
final class Waterfront {
    let root = Entity()
    private var windows: [(entity: ModelEntity, dusk: Float, night: Float)] = []
    private var bulbs: [ModelEntity] = []
    private var halos: [ModelEntity] = []
    private var afloat: [(entity: Entity, phase: Float, size: Float)] = []
    private var shadows: [ModelEntity] = []         // dark things mirrored in the water
    private var glints: [ModelEntity] = []          // lamps mirrored in it: two sheets that take turns, so the light shivers
    private var dice = Dice(state: 20261220)
    private var mirroredLamps: [(at: SIMD3<Float>, size: Float)] = []
    private var mirroredShapes: [(x: Float, z: ClosedRange<Float>, height: Float)] = []

    /// `lit`: out with a lamp boat, the others of the fleet are strung along the dark around it.
    init(_ place: Place, lit: Bool = false, concrete: any RealityKit.Material) {
        switch place {
        case .harbor: buildVillage(concrete)
        case .boat: buildFleet()
        case .offshore: if lit { buildFleet() }
        case .breakwater, .rocks: break
        }
        buildReflections(over: place.isAfloat ? 0.16 : 0.07)       // clear of the swell
    }

    // MARK: Boats

    /// `turned` is the way the bow points, from +z round toward +x.
    private func addBoat(_ kind: Vessel.Kind, _ length: Float, at: SIMD3<Float>, turned: Float, name: String, _ color: UIColor, lampSize: Float = 1) {
        let made = Vessel.make(kind, length: length, name: name, paint: color, dice: &dice)
        let boat = Entity()
        var hull = Paint.material(made.picture, roughness: 0.45)
        hull.faceCulling = .none        // over the near rail the far side shows from within
        for (stuff, part) in made.kit.build({ $0 == .hull ? hull : Self.material($0) }) {
            boat.addChild(part)
            if stuff == .cabin { windows.append((part, 0.8, 1.3)) }
        }
        boat.position = at
        boat.orientation = simd_quatf(angle: turned, axis: [0, 1, 0])
        root.addChild(boat)
        afloat.append((boat, dice.roll() * 6, length))
        let across = length * 0.42 * max(0.3, abs(cos(turned)))
        mirroredShapes.append((at.x, (at.z - across)...(at.z + across), length * 0.16))
        addLamps(made.lamps, on: boat, size: (kind == .squidder ? 0.016 : 0.009) * length * lampSize)
        let turn = simd_quatf(angle: turned, axis: [0, 1, 0])
        if kind == .squidder {
            // So many lamps in a row run together on the water.
            for i in stride(from: 1, to: made.lamps.count, by: 3) { mirroredLamps.append((at + turn.act(made.lamps[i]), length * 0.07)) }
        } else if let first = made.lamps.first {
            mirroredLamps.append((at + turn.act(first), length * 0.06))
        }
    }

    /// Bulbs as one shape, and as another the glow in the air around them, facing the angler.
    private func addLamps(_ places: [SIMD3<Float>], on parent: Entity, size: Float, halo: Float = 9) {
        guard !places.isEmpty else { return }
        let bulb = Self.ball(radius: size)
        let globes = ModelEntity(.merged(places.map { bulb.placed(at: $0, scale: [1, 1.5, 1]) }), material: SimpleMaterial())
        let across = parent.orientation.inverse.act([0, 0, 1]) * size * halo, up = SIMD3<Float>(0, size * halo, 0)
        let toward = parent.orientation.inverse.act([-1, 0, 0])
        let glows = ModelEntity(.merged(places.map { p in
            let c = p + toward * size * 2
            return .quad(c - across - up, c + across - up, c + across + up, c - across + up, facing: toward)
        }), material: Self.halo)
        parent.addChild(globes)
        parent.addChild(glows)
        bulbs.append(globes)
        halos.append(glows)
    }

    private func buildFleet() {
        addBoat(.squidder, 24, at: [92, 0, -12], turned: 2.2, name: "물비늘호", UIColor(red: 0.1, green: 0.27, blue: 0.45, alpha: 1))
        addBoat(.squidder, 24, at: [210, 0, 26], turned: 0.5, name: "밤여울호", UIColor(red: 0.5, green: 0.14, blue: 0.12, alpha: 1), lampSize: 1.2)
        addBoat(.squidder, 22, at: [300, 0, 60], turned: -0.6, name: "달그락호", UIColor(white: 0.85, alpha: 1), lampSize: 1.5)
        addBoat(.squidder, 24, at: [460, 0, 12], turned: 1.9, name: "곧은결호", UIColor(white: 0.85, alpha: 1), lampSize: 1.9)
        buildLampString()
    }

    /// The lamps strung over the side of the angler's own boat: glass as big as a head, in shades that throw the light down.
    private func buildLampString() {
        var kit = Kit()
        func wire(_ z: Float) -> Float { 4.28 + 0.012 * z * z }
        kit.rod((0...32).map { i in let z = Float(i) / 2 - 8; return [3.2, wire(z), z] }, 0.016, .black)
        kit.rod((0...32).map { i in let z = Float(i) / 2 - 8; return [3.2, wire(z) + 0.05 + 0.02 * sin(z * 2), z] }, 0.008, .rope)
        var places: [SIMD3<Float>] = []
        for i in -5...5 {
            let z = Float(i) * 0.82 + 0.36, y = wire(z)
            kit.rod([[3.2, y, z], [3.2, y - 0.07, z]], 0.018, .steel)
            kit.add(.tube([[3.2, Double(y) - 0.06, Double(z)], [3.2, Double(y) - 0.13, Double(z)]], sides: 14, radius: { _ in 0.042 }), .white)
            kit.add(.tube([[3.2, Double(y) - 0.13, Double(z)], [3.2, Double(y) - 0.16, Double(z)], [3.2, Double(y) - 0.2, Double(z)]], sides: 18,
                          radius: { [0.05, 0.1, 0.135][$0] }), .steel)
            places.append([3.2, y - 0.25, z])
        }
        for (_, part) in kit.build(Self.material) { root.addChild(part) }
        // Clear glass, and in it the arc that burns.
        var glass = GameAssets.material(tint: UIColor(red: 0.85, green: 0.93, blue: 1, alpha: 1), roughness: 0.04)
        glass.blending = .transparent(opacity: 0.28)
        glass.writesDepth = false
        let shell = Self.ball(radius: 0.075)
        let shells = ModelEntity(.merged(places.map { shell.placed(at: $0, scale: [1, 1.55, 1]) }), material: glass)
        root.addChild(shells)
        addLamps(places, on: root, size: 0.03, halo: 13)
    }

    // MARK: The village

    private func buildVillage(_ concrete: any RealityKit.Material) {
        func block(_ low: SIMD3<Float>, _ high: SIMD3<Float>) {
            let size = high - low
            root.addChild(ModelEntity(.merged([
                Scenery.panel(origin: low, u: [0, 0, size.z], v: [0, size.y, 0], facing: [-1, 0, 0], tile: 3),
                Scenery.panel(origin: [low.x, high.y, low.z], u: [size.x, 0, 0], v: [0, 0, size.z], facing: [0, 1, 0], tile: 3),
                Scenery.panel(origin: low, u: [size.x, 0, 0], v: [0, size.y, 0], facing: [0, 0, -1], tile: 3),
                Scenery.panel(origin: [low.x, low.y, high.z], u: [size.x, 0, 0], v: [0, size.y, 0], facing: [0, 0, 1], tile: 3)
            ]), material: concrete))
        }
        // The quay along the right, and from the left the breakwater that shuts out the sea, leaving a way in between.
        block([60, -2, 2], [96, 1.9, 130])
        block([104, -2, -130], [110, 2.9, -7])
        mirroredShapes.append((60, 2...60, 2))
        mirroredShapes.append((104, -60 ... -7, 2.6))

        var kit = Kit()
        let tetrapod = Scenery.tetrapod()
        var blocks: [MeshGeometry] = []
        for _ in 0..<70 {
            blocks.append(tetrapod.placed(at: [103.4 - dice.roll() * 3, dice.roll(0 ... 1) * 2.1, -8 - dice.roll() * 42], turned: dice.roll() * 6.28,
                                          scale: SIMD3(repeating: dice.roll(1.1...1.5))))
        }
        root.addChild(ModelEntity(.merged(blocks), material: concrete))

        // A red light on one hand and a white one on the other.
        addLighthouse(at: [107, 2.9, -9.5], high: 8.5, UIColor(red: 0.72, green: 0.1, blue: 0.08, alpha: 1))
        addLighthouse(at: [63, 1.9, 4], high: 4.2, UIColor(white: 0.93, alpha: 1))

        // The fish market: a long shed open to the quay, lit up inside.
        let shed: (Float, Float) = (72, 21)
        for i in 0..<3 {
            let z = shed.1 + 9 * Float(i)
            kit.add(.quad([shed.0, 1.9, z], [shed.0, 1.9, z + 9], [shed.0, 6.4, z + 9], [shed.0, 6.4, z], facing: [-1, 0, 0], uv: Self.cell(i == 1 ? 13 : 12)), .walls)
        }
        kit.add(.quad([shed.0 + 12, 1.9, shed.1], [shed.0, 1.9, shed.1], [shed.0, 6.4, shed.1], [shed.0 + 12, 6.4, shed.1], facing: [0, 0, -1], uv: Self.cell(14)), .walls)
        kit.add(.quad([shed.0 - 2.4, 6.1, shed.1 - 0.8], [shed.0 - 2.4, 6.1, shed.1 + 27.8], [shed.0 + 6, 8.3, shed.1 + 27.8], [shed.0 + 6, 8.3, shed.1 - 0.8],
                      facing: [-0.3, 1, 0], uv: Self.roof(0)), .roofs)
        for i in 0..<7 { kit.rod([[shed.0 - 2, 1.9, shed.1 + 4.5 * Float(i)], [shed.0 - 2, 6.2, shed.1 + 4.5 * Float(i)]], 0.1, .steel) }

        // Houses climb the hill behind it in steps.
        for (row, x) in [Float(88), 99, 110, 122, 134, 147].enumerated() {
            var z = Float(row == 0 ? 8 : 4 + row) + dice.roll() * 4
            while z < 74 {
                let wide = dice.roll(5.5...9), deep = dice.roll(5.5...7.5), high = dice.roll(2.9...3.4) * (dice.roll() < 0.35 ? 2 : 1)
                if row > 0 || z > 52 || z + wide < 20 {
                    addHouse(at: [x + dice.roll(-2...2), hill(x, z) - 0.4, z + wide / 2], size: [deep, high + 0.4, wide], turned: dice.roll(-0.16...0.16), into: &kit)
                }
                z += wide + dice.roll(0.6...2.5)
            }
        }
        // Trees on the ridge and between the houses.
        let crown = (0..<4).map { Scenery.rock(seed: $0 + 20, rings: 6) }
        for i in 0..<150 {
            let x = dice.roll(94...215), z = dice.roll(6...95)
            let up = hill(x, z), size = dice.roll(3.5...7)
            guard up > 4 else { continue }
            for k in 0..<3 {
                let part = size * dice.roll(0.5...0.8), off = SIMD3(dice.roll(-0.3...0.3), 0.2 + 0.22 * Float(k), dice.roll(-0.35...0.35)) * size
                kit.add(crown[(i + k) % 4].placed(at: [x, up, z] + off, turned: dice.roll() * 6, scale: SIMD3(repeating: part)), .leaves)
            }
        }
        // What lies about on a quay.
        for i in 0..<26 {
            let z = dice.roll(6...46), stack = Float(Int(dice.roll(0...3)))
            kit.add(MeshGeometry.box([0.9, 0.5, 1.2], at: .zero).placed(at: [dice.roll(61.5...67), 1.9 + stack * 0.5, z], turned: dice.roll(-0.3...0.3)), .crates)
            if i % 4 == 0 { kit.add(crown[i % 4].placed(at: [dice.roll(62...66), 2.1, z + 3], scale: [2.6, 1.3, 3.2]), i % 8 == 0 ? .leaves : .orange) }
        }
        for i in 0..<14 {
            let z = 4 + 4.5 * Float(i)
            kit.add(.ring(at: [59.85, 1, z], radius: 0.5, thick: 0.2, axis: [1, 0, 0]), .black)
            kit.rod([[60.6, 1.9, z + 2], [60.6, 2.4, z + 2]], 0.16, .black, sides: 8)
        }

        // Street lamps and the wires between them.
        var lights: [SIMD3<Float>] = []
        for i in 0..<5 {
            let z = 7 + 13 * Float(i)
            kit.rod([[68, 1.9, z], [68, 8.6, z], [67.6, 9.1, z], [66.2, 9.3, z]], 0.085, .steel)
            lights.append([66.2, 9.15, z])
            mirroredLamps.append(([60, 9.15, z], 1.3))
            if i > 0 { kit.rod((0...8).map { k in [68.2, 8.4 - 1.1 * Float(k * (8 - k)) / 16, z - 13 + 13 * Float(k) / 8] }, 0.025, .black, sides: 4) }
        }
        for i in 0..<6 {
            let z = 16 + 11 * Float(i), x: Float = i % 2 == 0 ? 105 : 128
            lights.append([x, hill(x, z) + 5.5, z])
            kit.rod([[x + 0.1, hill(x, z), z], [x + 0.1, hill(x, z) + 5.6, z]], 0.1, .steel, sides: 5)
        }
        addLamps(lights, on: root, size: 0.2)
        for z in [25, 34, 43] as [Float] { mirroredLamps.append(([60, 4.5, z], 4)) }        // the market's own light

        for (stuff, part) in kit.build(Self.material) {
            root.addChild(part)
            if stuff == .walls { windows.append((part, 0.9, 1.15)) }
        }
        buildHill()

        addBoat(.netter, 15, at: [52, 0, 8.5], turned: -2.35, name: "첫바다호", UIColor(red: 0.08, green: 0.33, blue: 0.5, alpha: 1))
        addBoat(.squidder, 18, at: [56, 0, 21], turned: -2.7, name: "조약돌호", UIColor(red: 0.07, green: 0.36, blue: 0.3, alpha: 1), lampSize: 0.6)
        addBoat(.netter, 13, at: [55, 0, 36], turned: -2.2, name: "먼바람호", UIColor(red: 0.55, green: 0.16, blue: 0.12, alpha: 1))
        addBoat(.netter, 14, at: [88, 0, -13], turned: 0.6, name: "귓속말호", UIColor(white: 0.88, alpha: 1))
        addBoat(.skiff, 5.2, at: [15.5, 0, -4.6], turned: 1.15, name: "", UIColor(red: 0.1, green: 0.42, blue: 0.52, alpha: 1))
    }

    private func addLighthouse(at: SIMD3<Float>, high: Float, _ color: UIColor) {
        let paint = GameAssets.material(tint: color, roughness: 0.5), h = Double(high)
        let white = Self.material(.white), steel = Self.material(.steel)
        let tower = Entity()
        tower.addChild(ModelEntity(.tube([[0, 0, 0], [0, 0.06 * h, 0], [0, 0.061 * h, 0], [0, 0.8 * h, 0]], sides: 20,
                                         radius: { [0.2, 0.2, 0.135, 0.095][$0] * h }), material: paint))
        tower.addChild(ModelEntity(.merged([.tube([[0, 0.8 * h, 0], [0, 0.83 * h, 0]], sides: 20, radius: { _ in 0.15 * h }),
                                            .ring(at: [0, high * 0.9, 0], radius: high * 0.145, thick: high * 0.006, axis: [0, 1, 0.001])]), material: white))
        var bars = Kit()
        for i in 0..<10 {
            let a = Float(i) / 10 * 2 * .pi, x = cos(a) * high * 0.145, z = sin(a) * high * 0.145
            bars.rod([[x, high * 0.83, z], [x, high * 0.9, z]], high * 0.005, .steel, sides: 4)
        }
        for (_, part) in bars.build({ _ in steel }) { tower.addChild(part) }
        tower.addChild(ModelEntity(.tube([[0, 0.96 * h, 0], [0, 1.04 * h, 0], [0, 1.1 * h, 0]], sides: 16, radius: { [0.09, 0.05, 0.004][$0] * h }), material: paint))
        tower.position = at
        root.addChild(tower)
        addLamps([[0, high * 0.895, 0]], on: tower, size: high * 0.05, halo: 8)
        mirroredLamps.append(([at.x - 4, at.y + high * 0.9, at.z], high * 0.14))
    }

    /// How high the land stands behind the quay: nothing on the left, where the sea is, and rising to the right.
    private func hill(_ x: Float, _ z: Float) -> Float {
        func rise(_ v: Float, _ a: Float, _ b: Float) -> Float { let t = max(0, min(1, (v - a) / (b - a))); return t * t * (3 - 2 * t) }
        let lumps = Noise.layered(SIMD3(x * 0.022, 0, z * 0.022), octaves: 4, seed: 12)
        return 1.8 + 46 * rise(x, 84, 190) * rise(z, -2, 62) * (0.55 + 0.9 * lumps)
    }

    private func buildHill() {
        let rows = 45, cols = 49
        var positions: [SIMD3<Float>] = [], uvs: [SIMD2<Float>] = []
        for i in 0..<rows {
            for j in 0..<cols {
                let x = 86 + 160 * Float(i) / Float(rows - 1), z = 2 + 130 * Float(j) / Float(cols - 1)
                positions.append([x, hill(x, z) - (j == 0 ? 4 : 0), z])
                uvs.append([x / 18, z / 18])
            }
        }
        let grass = SurfaceTexture.make(light: [0.4, 0.45, 0.24], dark: [0.16, 0.24, 0.12], cells: 16, relief: 2, seed: 8)
        root.addChild(ModelEntity(.grid(rows: rows, cols: cols, positions, uvs, closedAround: false, flip: true),
                                  material: grass?.material(roughness: 1) ?? SimpleMaterial()))
    }

    /// A house facing the water, under a pitched roof or, as many are, a flat one with a water tank on it.
    private func addHouse(at: SIMD3<Float>, size: SIMD3<Float>, turned: Float, into kit: inout Kit) {
        let look = Int(dice.roll(0...11.99)), x = size.x / 2, z = size.z / 2, top = size.y
        func add(_ mesh: MeshGeometry, _ stuff: Kit.Stuff) { kit.add(mesh.placed(at: at, turned: turned), stuff) }
        // A second storey is the same wall over again.
        let floors = size.y > 5 ? 2 : 1, high = size.y / Float(floors)
        for floor in 0..<floors {
            add(.box([size.x, high, size.z], at: [0, high * Float(floor), 0], front: Self.cell(look), side: Self.cell(look < 4 ? 15 : look)), .walls)
        }
        if dice.roll() < 0.68 {
            let peak = top + dice.roll(1.1...1.7), over: Float = 0.45, color = Self.roof(Int(dice.roll(0...6.99)))
            for side in [Float(1), -1] {
                add(.quad([side * (x + over), top - 0.15, z + over], [side * (x + over), top - 0.15, -z - over], [0, peak, -z - over], [0, peak, z + over],
                          facing: [side, 1, 0], uv: color), .roofs)
                add(.quad([-x, top, side * z], [x, top, side * z], [0, peak - 0.1, side * z], [0, peak - 0.1, side * z], facing: [0, 0, side], uv: Self.cell(15)), .walls)
            }
        } else {
            for side in [Float(1), -1] {
                add(.box([0.2, 0.55, size.z + 0.3], at: [side * x, top, 0], front: Self.cell(15)), .walls)
                add(.box([size.x + 0.3, 0.55, 0.2], at: [0, top, side * z], front: Self.cell(15)), .walls)
            }
            let spot = SIMD3<Float>(x * 0.3, top, z * dice.roll(-0.5...0.5))
            add(.tube([SIMD3<Double>(spot), SIMD3<Double>(spot + [0, 1.5, 0]), SIMD3<Double>(spot + [0, 1.75, 0])], sides: 12, radius: { [0.7, 0.7, 0.2][$0] }),
                dice.roll() < 0.5 ? .crates : .orange)
        }
    }

    // MARK: In the water

    /// The sea mirrors the sky but not what stands on it. These lie on the water and reach toward the angler,
    /// as far as a true reflection would, broken up by the ripples.
    private func buildReflections(over crest: Float) {
        let eye: Float = 2.6
        func sheet(_ x: Float, _ z: ClosedRange<Float>, _ height: Float, _ y: Float) -> MeshGeometry {
            let near = max(3, x * eye / (eye + height)), narrow = (near + 1.2) / (x + 1.2)       // toward the eye, so it looks straight up and down
            return .quad([near, y, z.upperBound * narrow], [near, y, z.lowerBound * narrow], [x, y, z.lowerBound], [x, y, z.upperBound], facing: [0, 1, 0])
        }
        if !mirroredShapes.isEmpty {
            let dark = ModelEntity(.merged(mirroredShapes.map { sheet($0.x, $0.z, $0.height, crest) }), material: UnlitMaterial())
            shadows.append(dark)
            root.addChild(dark)
        }
        guard !mirroredLamps.isEmpty else { return }
        for i in 0..<2 {
            let light = ModelEntity(.merged(mirroredLamps.map { lamp in
                sheet(lamp.at.x, (lamp.at.z - lamp.size)...(lamp.at.z + lamp.size), lamp.at.y * 1.3, crest + 0.02 + 0.02 * Float(i))
            }), material: UnlitMaterial())
            glints.append(light)
            root.addChild(light)
        }
    }

    // MARK: Hour and swell

    func light(_ light: Light) {
        let lit = light != .day
        for (window, dusk, night) in windows {
            guard var material = window.model?.materials.first as? PhysicallyBasedMaterial else { continue }
            material.emissiveIntensity = light == .day ? 0 : light == .dusk ? dusk : night
            window.model?.materials = [material]
        }
        let burning = UnlitMaterial(color: UIColor(red: 1, green: 0.99, blue: 0.93, alpha: 1), applyPostProcessToneMap: false)
        for bulb in bulbs {
            bulb.model?.materials = [lit ? burning as any RealityKit.Material : GameAssets.material(tint: UIColor(white: 0.85, alpha: 1), roughness: 0.1)]
        }
        for halo in halos { halo.isEnabled = lit }
        for glint in glints { glint.isEnabled = lit }
        let (shade, strength): (UIColor, Float) = switch light {
        case .day: (UIColor(red: 0.1, green: 0.2, blue: 0.24, alpha: 1), 1)
        case .dusk: (UIColor(red: 0.13, green: 0.07, blue: 0.09, alpha: 1), 1)
        case .night: (UIColor(red: 0.01, green: 0.015, blue: 0.03, alpha: 1), 0.6)
        }
        for shadow in shadows { shadow.model?.materials = [Self.broken(0, shade, strength)] }
        glow = light == .night ? 0.85 : 0.5
    }
    private var glow: Float = 0

    /// Moored or under way, nothing afloat keeps still.
    func move(_ time: Double, swell: (Float, Float) -> Float) {
        for (boat, phase, size) in afloat {
            let t = Float(time) + phase, calm = 6 / size
            boat.position.y = swell(boat.position.x, boat.position.z) * 0.6 + 0.02 * sin(0.9 * t)
            let heading = boat.orientation
            // Its roll is laid over the way it points, which does not change.
            let bow = heading.act([0, 0, 1]), way = simd_normalize(SIMD3(bow.x, 0, bow.z))
            boat.orientation = simd_quatf(angle: 0.035 * calm * sin(0.8 * t), axis: way) * simd_quatf(angle: atan2(way.x, way.z), axis: [0, 1, 0])
        }
        for (i, sheet) in glints.enumerated() where sheet.isEnabled {
            let turn = 0.5 + 0.5 * sin(Float(time) * 2.1 + Float(i) * .pi)
            sheet.model?.materials = [Self.broken(1 + i, UIColor(red: 1, green: 0.87, blue: 0.62, alpha: 1), glow * (0.35 + 0.65 * turn))]
        }
    }

    // MARK: Paint

    /// Strokes lying across a reflection, close together at its head and scattered at its end.
    private static let strokes: [TextureResource?] = (0..<3).map { kind in
        var dice = Dice(state: UInt64(40 + kind))
        let picture = Paint.image(256, 512, opaque: false) { context in
            for _ in 0..<(kind == 0 ? 2200 : 1300) {
                let down = pow(dice.roll(), kind == 0 ? 1.3 : 1.1)        // 0 at the foot of the thing mirrored
                let wide = dice.roll(20...90) * (1 - 0.4 * down), thick = dice.roll(1...3.5) * (1 + 1.5 * down)
                let spread = (kind == 0 ? 108 : 44 + 46 * down) * (kind == 0 ? dice.roll(-1...1) : dice.roll() + dice.roll() - 1)
                let edge = (1 - pow(abs(spread) / 128, 4)) * min(1, 0.1 + down / 0.06)
                UIColor(white: 1, alpha: CGFloat((kind == 0 ? 0.8 : 0.5) * pow(1 - down, kind == 0 ? 0.7 : 1.3) * edge + 0.01)).setFill()
                context.fillEllipse(in: CGRect(x: CGFloat(128 + spread - min(wide, 2 * (126 - abs(spread))) / 2), y: CGFloat(down * 505),
                                               width: CGFloat(min(wide, 2 * (126 - abs(spread)))), height: CGFloat(thick)))
            }
        }
        return Paint.texture(picture)
    }

    private static func broken(_ kind: Int, _ color: UIColor, _ strength: Float) -> UnlitMaterial {
        var material = UnlitMaterial(applyPostProcessToneMap: false)
        if let texture = strokes[kind] { material.color = .init(tint: color, texture: .init(texture)) }
        material.blending = .transparent(opacity: .init(floatLiteral: strength))
        material.writesDepth = false
        return material
    }

    /// The glow in the air around a lamp: white hot in the middle.
    private static let halo: UnlitMaterial = {
        let picture = Paint.image(128, 128, opaque: false) { context in
            let colors = [0.95, 0.5, 0.15, 0.04, 0].enumerated().map { UIColor(red: 1, green: 0.97 - 0.05 * CGFloat($0), blue: 0.9 - 0.12 * CGFloat($0), alpha: $1).cgColor }
            guard let glow = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 0.12, 0.3, 0.6, 1]) else { return }
            context.drawRadialGradient(glow, startCenter: CGPoint(x: 64, y: 64), startRadius: 0, endCenter: CGPoint(x: 64, y: 64), endRadius: 64, options: [])
        }
        var material = UnlitMaterial(applyPostProcessToneMap: false)
        if let texture = Paint.texture(picture) { material.color = .init(tint: .white, texture: .init(texture)) }
        material.blending = .transparent(opacity: 1.0)
        material.writesDepth = false        // lamps side by side shine through one another
        return material
    }()

    private static func ball(radius: Float) -> MeshGeometry {
        .tube((0...8).map { SIMD3(0, -cos(Double($0) / 8 * .pi) * Double(radius), 0) }, sides: 10, radius: { max(0.0001, sin(Double($0) / 8 * .pi) * Double(radius)) })
    }

    private static func material(_ stuff: Kit.Stuff) -> any RealityKit.Material {
        switch stuff {
        case .hull, .white: GameAssets.material(tint: UIColor(white: 0.9, alpha: 1), roughness: 0.4)
        case .cabin: Paint.material(Paint.cabin.day, roughness: 0.4, glow: Paint.cabin.glow)
        case .walls: Paint.material(walls.day, roughness: 0.85, glow: walls.glow)
        case .roofs: Paint.material(roofs, roughness: 0.6)
        case .steel: GameAssets.material(tint: UIColor(white: 0.55, alpha: 1), roughness: 0.4, metallic: 0.6)
        case .black: GameAssets.material(tint: UIColor(white: 0.05, alpha: 1), roughness: 0.8)
        case .orange: GameAssets.material(tint: UIColor(red: 0.85, green: 0.3, blue: 0.08, alpha: 1), roughness: 0.6)
        case .planks: SurfaceTexture.make(light: [0.52, 0.5, 0.44], dark: [0.3, 0.29, 0.26], cells: 8, ripples: 6, relief: 1, seed: 6)?
                .material(roughness: 0.8) ?? GameAssets.material(tint: .gray, roughness: 0.8)
        case .rope: GameAssets.material(tint: UIColor(red: 0.62, green: 0.55, blue: 0.4, alpha: 1), roughness: 0.95)
        case .leaves: SurfaceTexture.make(light: [0.42, 0.52, 0.24], dark: [0.1, 0.19, 0.08], cells: 32, relief: 1.2, seed: 7)?
                .material(roughness: 1) ?? GameAssets.material(tint: .darkGray, roughness: 1)
        case .crates: GameAssets.material(tint: UIColor(red: 0.12, green: 0.36, blue: 0.62, alpha: 1), roughness: 0.6)
        }
    }

    /// One of sixteen house fronts in the picture of walls, and one of eight colors in the picture of roofs.
    private static func cell(_ index: Int) -> (low: SIMD2<Float>, high: SIMD2<Float>) {
        let low = SIMD2(Float(index % 4), Float(3 - index / 4)) / 4
        return (low + 0.003, low + 0.247)
    }
    private static func roof(_ index: Int) -> (low: SIMD2<Float>, high: SIMD2<Float>) {
        ([Float(index) / 8 + 0.004, 0.01], [Float(index + 1) / 8 - 0.004, 0.99])
    }

    private static let roofs: UIImage = Paint.image(1024, 256) { context in
        let colors: [(CGFloat, CGFloat, CGFloat)] = [(0.16, 0.36, 0.52), (0.58, 0.24, 0.13), (0.14, 0.32, 0.5), (0.36, 0.37, 0.38), (0.63, 0.33, 0.16), (0.2, 0.4, 0.33),
                                                     (0.27, 0.28, 0.31), (0.5, 0.2, 0.16)]
        var dice = Dice(state: 9)
        for (i, color) in colors.enumerated() {
            let area = CGRect(x: 128 * i, y: 0, width: 128, height: 256)
            UIColor(red: color.0, green: color.1, blue: color.2, alpha: 1).setFill()
            context.fill(area)
            for x in stride(from: CGFloat(0), to: 128, by: 8) {
                UIColor(white: 0, alpha: 0.22).setFill()
                context.fill(CGRect(x: area.minX + x, y: 0, width: 3, height: 256))
                UIColor(white: 1, alpha: 0.12).setFill()
                context.fill(CGRect(x: area.minX + x + 4, y: 0, width: 2, height: 256))
            }
            for y in stride(from: CGFloat(30), to: 256, by: 52) {
                UIColor(white: 0, alpha: 0.2).setFill()
                context.fill(CGRect(x: area.minX, y: y, width: 128, height: 2))
            }
            Paint.weather(context, area, 40, rust: true, dice: &dice)
        }
    }

    /// House fronts 0-11, the open market 12-13, its end wall 14 and a bare wall 15; then only the windows with someone home.
    private static let walls: (day: UIImage, glow: UIImage) = {
        @MainActor func paint(lit: Bool) -> UIImage {
            var dice = Dice(state: 31)
            return Paint.image(1024, 1024) { context in
                context.scaleBy(x: 0.5, y: 0.5)
                UIGraphicsPushContext(context)
                let tones: [(CGFloat, CGFloat, CGFloat)] = [(0.86, 0.83, 0.75), (0.78, 0.84, 0.86), (0.9, 0.88, 0.84), (0.82, 0.74, 0.62), (0.7, 0.8, 0.74), (0.88, 0.78, 0.7)]
                for i in 0..<16 {
                    let area = CGRect(x: 512 * (i % 4), y: 512 * (i / 4), width: 512, height: 512)
                    func at(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat) -> CGRect { CGRect(x: area.minX + x, y: area.minY + y, width: w, height: h) }
                    let tone = i == 12 || i == 13 ? (0.2, 0.2, 0.19) : i == 14 ? (0.62, 0.66, 0.68) : tones[i % tones.count]
                    (lit ? .black : UIColor(red: tone.0, green: tone.1, blue: tone.2, alpha: 1)).setFill()
                    context.fill(area)
                    if i == 12 || i == 13 {
                        // Looking in under the roof: the back wall, strip lights, tables and tanks.
                        let colors = (lit ? [UIColor(red: 1, green: 0.82, blue: 0.52, alpha: 1), UIColor(red: 0.5, green: 0.34, blue: 0.17, alpha: 1)]
                                      : [UIColor(white: 0.1, alpha: 1), UIColor(white: 0.3, alpha: 1)]).map(\.cgColor)
                        if let shade = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 1]) {
                            context.saveGState()
                            context.clip(to: at(0, 90, 512, 422))
                            context.drawLinearGradient(shade, start: at(0, 90, 0, 0).origin, end: at(0, 512, 0, 0).origin, options: [])
                            context.restoreGState()
                        }
                        (lit ? UIColor(red: 1, green: 0.98, blue: 0.88, alpha: 1) : UIColor(white: 0.75, alpha: 1)).setFill()
                        for x in [40, 210, 380] as [CGFloat] { context.fill(at(x, 120, 95, 7)) }
                        for k in 0..<8 {
                            let tall = CGFloat(dice.roll(50...120)), x = CGFloat(k) * 64 + CGFloat(dice.roll(0...16))
                            (lit ? UIColor(red: 0.22, green: 0.16, blue: 0.1, alpha: 1) : k % 2 == 0 ? UIColor(red: 0.16, green: 0.36, blue: 0.5, alpha: 1) : UIColor(white: 0.5, alpha: 1)).setFill()
                            context.fill(at(x, 512 - tall, 46, tall))
                        }
                        // The board over the front.
                        (lit ? UIColor(red: 0.2, green: 0.3, blue: 0.36, alpha: 1) : UIColor(red: 0.11, green: 0.32, blue: 0.48, alpha: 1)).setFill()
                        context.fill(at(0, 0, 512, 90))
                        if i == 13 {
                            let sign = NSAttributedString(string: "어 판 장", attributes: [.font: UIFont.systemFont(ofSize: 68, weight: .heavy), .foregroundColor: UIColor.white])
                            sign.draw(at: at((512 - sign.size().width) / 2, 4, 0, 0).origin)
                        }
                        continue
                    }
                    guard i < 12 else {
                        if !lit { Paint.weather(context, area, 60, rust: i == 14, dice: &dice) }
                        continue
                    }
                    func window(_ frame: CGRect) {
                        if lit {
                            guard dice.roll() < 0.55 else { return }
                            UIColor(red: 1, green: 0.78, blue: 0.48, alpha: 1).setFill()
                            context.fill(frame)
                            UIColor(white: 0, alpha: 0.6).setFill()
                            context.fill(CGRect(x: frame.midX - 4, y: frame.minY, width: 8, height: frame.height))
                            return
                        }
                        UIColor(white: 0.94, alpha: 1).setFill()
                        context.fill(frame.insetBy(dx: -9, dy: -9))
                        UIColor(red: 0.16, green: 0.22, blue: 0.27, alpha: 1).setFill()
                        context.fill(frame)
                        UIColor(red: 0.5, green: 0.62, blue: 0.7, alpha: 0.55).setFill()
                        context.fill(CGRect(x: frame.minX, y: frame.minY, width: frame.width, height: frame.height * 0.4))
                        UIColor(white: 0.94, alpha: 1).setFill()
                        context.fill(CGRect(x: frame.midX - 4, y: frame.minY, width: 8, height: frame.height))
                        UIColor(white: 0, alpha: 0.25).setFill()
                        context.fill(CGRect(x: frame.minX - 9, y: frame.maxY + 9, width: frame.width + 18, height: 8))
                    }
                    switch i % 3 {
                    case 0:
                        window(at(50, 150, 130, 130)); window(at(332, 150, 130, 130))
                    case 1:
                        window(at(40, 130, 200, 160)); window(at(390, 160, 80, 100))
                    default:
                        window(at(60, 150, 100, 130)); window(at(206, 150, 100, 130)); window(at(352, 150, 100, 130))
                    }
                    if !lit {
                        // A door, a darker foot to the wall, an air conditioner.
                        (i % 2 == 0 ? UIColor(red: 0.28, green: 0.22, blue: 0.18, alpha: 1) : UIColor(red: 0.2, green: 0.34, blue: 0.42, alpha: 1)).setFill()
                        context.fill(at(i % 3 == 1 ? 272 : 214, 250, 84, 262))
                        UIColor(white: 0.2, alpha: 0.28).setFill()
                        context.fill(at(0, 430, 512, 82))
                        UIColor(white: 0.86, alpha: 1).setFill()
                        context.fill(at(420, 340, 66, 50))
                        Paint.weather(context, area, 46, rust: true, dice: &dice)
                    }
                }
                UIGraphicsPopContext()
            }
        }
        return (paint(lit: false), paint(lit: true))
    }()
}
