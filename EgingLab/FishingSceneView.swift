import Combine
import CoreImage
import RealityKit
import SwiftUI
import UIKit

/// The whole fishing spot in 3D. Before the cast you stand on a breakwater with the rod in hand and
/// watch the lure fly out. When it lands the camera goes under with it and follows it at real size,
/// seen from the side, so a squid closing in fills the view. In blind mode the camera stays above
/// the water, as in real fishing. It only reads the simulation; it never changes it.
///
/// World axes, in meters: x is distance from the angler, y is up (the surface is y = 0),
/// and the simulation's flat cross-section is the plane z = 0. Under water the camera sits on +z.
struct FishingSceneView: UIViewRepresentable {
    let sim: EgingSimulation
    let blind: Bool
    let handle: ReelHandle
    let dangle: Dangle
    var tilt = 0.0      // -1 looking down at the water ... 1 looking up to the horizon and sky
    var covered = false // a sheet lies over the scene: nothing in it needs to move
    var onTrophy: (UIImage) -> Void = { _ in }      // a photograph of the squid, once it is held up

    func makeCoordinator() -> FishingRenderer { FishingRenderer(sim: sim, handle: handle, dangle: dangle) }

    func makeUIView(context: Context) -> ARView {
        let view = ARView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
        context.coordinator.blind = blind
        context.coordinator.onTrophy = onTrophy
        context.coordinator.attach(to: view)
        return view
    }

    func updateUIView(_ uiView: ARView, context: Context) {
        context.coordinator.tilt = Float(tilt)
        context.coordinator.blind = blind
        context.coordinator.covered = covered
    }

    static func dismantleUIView(_ uiView: ARView, coordinator: FishingRenderer) {
        coordinator.detach()
    }
}

@MainActor
final class FishingRenderer {
    var blind = false
    var tilt: Float = 0
    var covered = false
    private var frame = 0
    private var underwater = false      // where the camera was in the last frame
    private var drawn: (rod: [SIMD3<Float>], line: [SIMD3<Float>]) = ([], [])
    var onTrophy: (UIImage) -> Void = { _ in }
    private var photographed = false
    private let sim: EgingSimulation
    private let handle: ReelHandle
    private let dangle: Dangle
    private let handReel = HandReel()
    private weak var view: ARView?
    private var updates: (any Cancellable)?
    private var time = 0.0

    private let anchor = AnchorEntity(world: .zero)
    private let camera = PerspectiveCamera()
    private let sun = DirectionalLight()
    private let fill = DirectionalLight()   // the rest of the sky, from behind the angler, so what faces them is never black
    private let egi = EgiActor()
    private var lineSegments: [ModelEntity] = []
    private var hazePlanes: [ModelEntity] = []
    private var snow: [(entity: ModelEntity, seed: SIMD3<Float>)] = []
    private var squids: [UUID: SquidState] = [:]
    private var seaweed: [(entity: ModelEntity, phase: Float)] = []
    private var islands: [ModelEntity] = []
    private var fogSheets: [ModelEntity] = []
    private var rings: [(entity: ModelEntity, seed: Float)] = []      // where drops hit the water
    private var ground = Entity()           // where the angler stands: it swings about them as they turn to throw another way
    private var floor = Entity()            // the sea floor under the line, which lies the same whichever way the line goes
    private let horizon = Entity()          // the far islands, which swing with the shore, as the sky does
    private var facing: Float = 0           // the way the angler faces, following the simulation's aim
    private var built: String?      // the place and the spot the ground was last made for
    private var waterfront: Waterfront?     // the village or the boats across the water
    private let lampLight = PointLight()
    // Foam where the tide gathers bait, and the squid after it: each line flat as it was made, and as it lies on the waves.
    private var foamLines: [(entity: ModelEntity, flat: MeshGeometry)] = []
    private var foamPlace = SIMD2<Float>.zero
    private var seaSurface: [SIMD3<Float>] = []     // the waves as they were last drawn
    private var bait: [(entity: ModelEntity, seed: Float)] = []
    private var bailSwing: Float = 0
    private let stars = Entity()

    // Above the water
    private let skyDome = ModelEntity()     // the whole sky, and the part the angler faces in finer detail
    private let skyView = ModelEntity()
    private var mirrored: [String: EnvironmentResource] = [:]
    private var sky: Float = 0              // how strong the light above the water is
    private var seaMaterial = PhysicallyBasedMaterial(), farSeaMaterial = PhysicallyBasedMaterial()
    private var shafts: [(entity: ModelEntity, phase: Float)] = []
    private let sea = ModelEntity()
    private let farSea = ModelEntity(mesh: .generatePlane(width: 3000, depth: 3000), materials: [SimpleMaterial()])
    private let rod = ModelEntity()
    private let rodBand = ModelEntity(), rodTipPaint = ModelEntity()     // its maker's band above the grip, and the paint on a tip made to be watched
    private var dressedRod: String?
    private var guides: [(entity: Entity, along: Float, size: Float)] = []
    private let rodLine = ModelEntity()     // from the reel through the guides to the tip
    private let splash = ModelEntity(mesh: .generateSphere(radius: 1), materials: [UnlitMaterial()])
    private var splashClock = 10.0
    private var splashSize: Float = 1
    private var splashHeight: Float = 0.5
    // The landing: the squid bursts out of the water and swings up to the angler.
    private var trophy: SquidState?
    private var lastHooked: UUID?
    private var landingClock = 0.0
    private var landingReal = 0.0       // the same moment in real seconds: the first instant of `landingClock` runs slow
    // The angler's hands: one takes the lure with the squid hanging from it, the other takes the squid.
    private let lureHand = Entity(), squidHand = Entity()
    private var held = SIMD3<Float>.zero    // where the squid is held up to be looked at
    private var breach = SIMD3<Float>.zero
    private var spray: [(entity: ModelEntity, velocity: SIMD3<Float>, size: Float)] = []
    private var ripples: [ModelEntity] = []     // rings running out from where the lure went in
    private var wasFlying = false
    private var rodAngle: Float = 0.45
    private var rodAside: Float = 0
    private var rodTip = SIMD3<Float>(0, 3, 0)
    private var gaze = SIMD3<Float>(20, 0.8, 0)
    /// 0 standing on the breakwater, 1 under water beside the lure.
    private var dive: Float = 0

    private var focus = SIMD3<Float>.zero
    private var cameraDistance: Float = 4
    private var cameraLean: Float = 0.2
    private var egiPitch: Float = 0
    private var lastEgiDepth = 0.0
    private var rodSwing: Float = 0                         // how fast the rod is turning, radians per second
    private var launch: (from: SIMD3<Float>, at: Float)?    // where and when this cast's lure left the rod
    private var lineSag: Float = 0
    private var look: Look?

    /// The angler's eye: standing on a breakwater whose top is 1 m above the water.
    private static let anglerEye = SIMD3<Float>(-1.2, 2.6, 0)
    private static let rodLength: Float = 2.6
    private static let snowBox = SIMD3<Float>(4.5, 3.2, 4)

    /// What the water and lure look like; materials are rebuilt only when this changes.
    private struct Look: Equatable {
        let place: Place
        let light: Light
        let water: Water
        let sky: Sea.Sky
        let egi: Egi
        let depthStep: Int
    }

    /// One squid on screen: where it is drawn and how it is posed, eased toward what the simulation says.
    private final class SquidState {
        let actor: any SeaActor
        let seed: Double
        var position = SIMD3<Float>.zero
        var forward = SIMD3<Float>(-1, 0, 0)
        var placed = false
        var finPhase = 0.0
        var breathPhase = 0.0
        var manner = Manner.idle
        var shaped = false      // whether it has been given a shape since it came into view

        init(actor: any SeaActor, seed: Double) {
            self.actor = actor
            self.seed = seed
        }
    }

    /// Pose values for one way of behaving. Eased between, so a squid never snaps from one to the next.
    private struct Manner {
        var finAmp, finSpeed, breathAmp, breathRate, armSpread, armCurl, armWave, flush: Double

        static let idle = Manner(finAmp: 0.3, finSpeed: 3, breathAmp: 0.012, breathRate: 2,
                                 armSpread: 0.12, armCurl: -0.15, armWave: 0.15, flush: 0)
        static let following = Manner(finAmp: 0.4, finSpeed: 5, breathAmp: 0.015, breathRate: 3,
                                      armSpread: 0.05, armCurl: -0.05, armWave: 0.08, flush: 0.5)
        static let holding = Manner(finAmp: 0.25, finSpeed: 4, breathAmp: 0.03, breathRate: 5,
                                    armSpread: 0.7, armCurl: -0.9, armWave: 0.05, flush: 0.9)
        static let spooked = Manner(finAmp: 0.05, finSpeed: 2, breathAmp: 0.05, breathRate: 8,
                                    armSpread: 0.02, armCurl: -0.1, armWave: 0.3, flush: -1)
        static let hooked = Manner(finAmp: 0.15, finSpeed: 6, breathAmp: 0.05, breathRate: 6,
                                   armSpread: 0.6, armCurl: -0.8, armWave: 0.1, flush: 0.2)

        mutating func ease(toward target: Manner, _ k: Double) {
            finAmp += (target.finAmp - finAmp) * k
            finSpeed += (target.finSpeed - finSpeed) * k
            breathAmp += (target.breathAmp - breathAmp) * k
            breathRate += (target.breathRate - breathRate) * k
            armSpread += (target.armSpread - armSpread) * k
            armCurl += (target.armCurl - armCurl) * k
            armWave += (target.armWave - armWave) * k
            flush += (target.flush - flush) * k
        }
    }

    init(sim: EgingSimulation, handle: ReelHandle, dangle: Dangle) {
        self.sim = sim
        self.handle = handle
        self.dangle = dangle
    }

    func attach(to view: ARView) {
        self.view = view
        // Effects that only a camera feed has use for, and that would be paid for in heat all the same.
        view.renderOptions.formUnion([.disableDepthOfField, .disableCameraGrain, .disablePersonOcclusion, .disableFaceMesh])
        spare()
        camera.camera.far = 3000
        anchor.addChild(camera)
        anchor.addChild(sun)
        anchor.addChild(fill)
        fill.look(at: .zero, from: [-1, 0.9, 0.5], relativeTo: nil)
        anchor.addChild(egi.root)
        buildSky()
        buildFoam()
        buildSurface()
        buildHaze()
        buildWeather()
        buildShafts()
        buildSnow()
        buildLine()
        view.scene.addAnchor(anchor)
        updates = view.scene.subscribe(to: SceneEvents.Update.self) { [weak self] event in
            self?.update(event.deltaTime)
        }
        update(0)
    }

    func detach() {
        updates?.cancel()
        updates = nil
    }

    /// Whether the phone is hot or saving its battery, and the picture should cost less.
    private var thrifty: Bool {
        ProcessInfo.processInfo.isLowPowerModeEnabled || ProcessInfo.processInfo.thermalState.rawValue >= ProcessInfo.ThermalState.serious.rawValue
    }

    /// Draws no more pixels than the eye can tell apart: two to a point, and fewer when the phone is hot or saving its battery.
    /// Three to a point is more than twice the work for the same picture.
    private func spare() {
        guard let view else { return }
        let scale = min(view.window?.screen.scale ?? UIScreen.main.scale, thrifty ? 1.5 : 2)
        if view.contentScaleFactor != scale { view.contentScaleFactor = scale }
        if thrifty { view.renderOptions.insert(.disableMotionBlur) } else { view.renderOptions.remove(.disableMotionBlur) }
    }

    // MARK: Above the water

    private func buildSky() {
        // Sky: a sphere seen from inside, painted by tools/make_sky.py. The middle of the picture is -z, with +x to its right.
        func shell(rows: Int, cols: Int, radius: Float, azimuth: ClosedRange<Float>, elevation: ClosedRange<Float>) -> MeshGeometry {
            var positions: [SIMD3<Float>] = [], uvs: [SIMD2<Float>] = []
            for i in 0..<rows {
                let v = Float(i) / Float(rows - 1), rise = elevation.lowerBound + v * (elevation.upperBound - elevation.lowerBound)
                for j in 0..<cols {
                    let u = Float(j) / Float(cols - 1), turn = azimuth.lowerBound + u * (azimuth.upperBound - azimuth.lowerBound)
                    positions.append(SIMD3(cos(rise) * cos(turn), sin(rise), cos(rise) * sin(turn)) * radius)
                    uvs.append(SIMD2(u, v))
                }
            }
            let shell = MeshGeometry.grid(rows: rows, cols: cols, positions, uvs, closedAround: false)
            let middle = rows / 2 * cols + cols / 2
            return simd_dot(shell.normals[middle], positions[middle]) < 0 ? shell
                : .grid(rows: rows, cols: cols, positions, uvs, closedAround: false, flip: true)
        }
        skyDome.model = ModelEntity(shell(rows: 17, cols: 33, radius: 1500, azimuth: -1.5 * .pi ... 0.5 * .pi,
                                          elevation: -.pi / 2 ... .pi / 2), material: UnlitMaterial()).model
        anchor.addChild(skyDome)
        skyView.model = ModelEntity(shell(rows: 21, cols: 31, radius: 1480, azimuth: -.pi / 4 ... .pi / 4,
                                          elevation: -.pi / 60 ... 57 * .pi / 180), material: UnlitMaterial()).model
        anchor.addChild(skyView)

        // Sea: a patch of moving waves in front of the angler, and flat water out to the horizon.
        farSea.position.y = -0.15
        anchor.addChild(farSea)
        sea.model = ModelEntity(waves(), material: SimpleMaterial()).model
        anchor.addChild(sea)

        // Far islands on the horizon, a low sun at dusk, stars at night.
        let places: [SIMD3<Float>] = [[1250, 0, -420], [1400, 0, 330], [1100, 0, 60]]
        for (index, place) in places.enumerated() {
            let size: Float = 260 + 140 * Float(index)
            let island = ModelEntity(Scenery.island(seed: index + 1, width: size, height: size * 0.11), material: UnlitMaterial())
            island.position = place
            islands.append(island)
            horizon.addChild(island)
        }
        anchor.addChild(horizon)
        let star = MeshResource.generateSphere(radius: 1)
        let starlight = UnlitMaterial(color: .white)
        for _ in 0..<160 {
            let turn = (random() - 0.5) * 1.8, lift = 0.1 + random() * 1.1     // only where the angler can look
            let entity = ModelEntity(mesh: star, materials: [starlight])
            entity.position = SIMD3(cos(lift) * cos(turn), sin(lift), cos(lift) * sin(turn)) * 1400
            entity.scale = SIMD3(repeating: 0.9 + pow(random(), 4) * 2.2)
            stars.addChild(entity)
        }
        anchor.addChild(stars)

        rod.model = ModelEntity(rodShape(load: 0).mesh, material: GameAssets.material(
            tint: UIColor(red: 0.08, green: 0.09, blue: 0.11, alpha: 1), roughness: 0.25, wet: true)).model
        anchor.addChild(rod)
        for part in [rodBand, rodTipPaint] {
            part.model = ModelEntity(rodShape(load: 0).mesh, material: GameAssets.material(roughness: 0.4)).model
            anchor.addChild(part)
        }
        anchor.addChild(handReel.root)
        for i in 0..<7 {
            // The biggest stands nearest the reel, gathering the loops that come off it.
            let along = 0.2 + 0.8 * pow(Float(i) / 6, 0.8), size = 0.0035 + 0.014 * pow(1 - along, 1.5)
            let guide = GearModel.guide(Double(size))
            guides.append((guide, along, size))
            anchor.addChild(guide)
        }
        rodLine.model = ModelEntity(MeshGeometry.tube([SIMD3(0, 0, 0), SIMD3(1, 0, 0)], sides: 4, radius: { _ in 0.0006 }),
                                    material: UnlitMaterial(color: UIColor(red: 0.75, green: 0.95, blue: 0.6, alpha: 1))).model
        anchor.addChild(rodLine)

        splash.isEnabled = false
        anchor.addChild(splash)
        let drop = MeshResource.generateSphere(radius: 0.011)
        var water = UnlitMaterial(color: .white)
        water.blending = .transparent(opacity: 0.8)
        for _ in 0..<110 {
            let entity = ModelEntity(mesh: drop, materials: [water])
            entity.isEnabled = false
            anchor.addChild(entity)
            spray.append((entity, .zero, 1))
        }
        let turn = (0...40).map { Float($0) / 40 * 2 * .pi }
        let ring = MeshGeometry.grid(rows: 2, cols: turn.count, [0.86, 1].flatMap { r in turn.map { SIMD3(r * cos($0), 0, r * sin($0)) } },
                                     [0, 1].flatMap { v in turn.map { SIMD2($0, v) } }, closedAround: false)
        var white = UnlitMaterial(color: .white)
        white.blending = .transparent(opacity: 0.7)
        white.faceCulling = .none
        for _ in 0..<3 {
            let ripple = ModelEntity(ring, material: white)
            ripple.isEnabled = false
            ripples.append(ripple)
            anchor.addChild(ripple)
        }
    }

    /// Where the angler stands, and the sea floor in front: all of it made again when they go somewhere else.
    private func settle(at place: Place) {
        let here = place.rawValue + (sim.sea.spot?.rawValue ?? "")
        guard built != here else { return }
        built = here
        ground.removeFromParent()
        ground = Entity()
        anchor.addChild(ground)
        floor.removeFromParent()
        floor = Entity()
        anchor.addChild(floor)
        seaweed = []
        sceneryState = 20261212
        look = nil
        switch place {
        case .breakwater: buildBreakwater()
        case .harbor: buildDeck(Self.concrete())
        case .rocks: buildRocks()
        case .boat, .offshore: buildBoat()
        }
        buildSeabed()
        let waterfront = Waterfront(place, lit: sim.sea.spot?.isLit ?? false, concrete: Self.concrete())
        ground.addChild(waterfront.root)
        self.waterfront = waterfront
    }

    private static func concrete(seed: Int = 3) -> any RealityKit.Material {
        SurfaceTexture.make(light: [0.6, 0.59, 0.56], dark: [0.46, 0.46, 0.45], cells: 16, relief: 0.7, seed: seed)?
            .material(roughness: 0.95) ?? SimpleMaterial()
    }

    /// A deck 1 m above the water and the wall under it.
    private func buildDeck(_ material: any RealityKit.Material, back: Float = 7) {
        ground.addChild(ModelEntity(Scenery.panel(origin: [-0.3 - back, 1, -60], u: [back, 0, 0], v: [0, 0, 120],
                                                  facing: [0, 1, 0], tile: 2), material: material))
        ground.addChild(ModelEntity(Scenery.panel(origin: [-0.3, -1.5, -60], u: [0, 2.5, 0], v: [0, 0, 120],
                                                  facing: [1, 0, 0], tile: 2), material: material))
    }

    /// A concrete deck and wall, with tetrapods piled against it at the waterline.
    private func buildBreakwater() {
        let concrete = Self.concrete()
        buildDeck(concrete)
        guard let tetrapod = try? MeshResource.generate(from: MeshResource.Contents(Scenery.tetrapod())) else { return }
        for _ in 0..<46 {
            let entity = ModelEntity(mesh: tetrapod, materials: [concrete])
            let out = random()
            let height: Float = 0.55 - out * 1.2 + random() * 0.3
            entity.position = SIMD3<Float>(0.2 + out * 2.2, height, (random() - 0.5) * 30)
            let axis = SIMD3<Float>(random() - 0.5, random() - 0.5, random() - 0.5)
            entity.orientation = simd_quatf(angle: random() * 6.28, axis: simd_normalize(axis))
            entity.scale = SIMD3(repeating: 0.85 + random() * 0.3)
            ground.addChild(entity)
        }
    }

    /// A shelf of dark rock at the waterline, broken and wet, with boulders running down into the sea.
    private func buildRocks() {
        let stone: any RealityKit.Material = SurfaceTexture.make(light: [0.34, 0.32, 0.29], dark: [0.13, 0.13, 0.13], cells: 12, relief: 1, seed: 11)?
            .material(roughness: 0.75) ?? GameAssets.material(tint: .darkGray, roughness: 0.75)
        buildDeck(stone)
        let shapes = (0..<5).compactMap { try? MeshResource.generate(from: MeshResource.Contents(Scenery.rock(seed: 40 + $0, rings: 16))) }
        guard !shapes.isEmpty else { return }
        for i in 0..<70 {
            let out: Float = random()
            let size: Float = 0.35 + 1.3 * random() * (1 - 0.4 * out)
            let boulder = ModelEntity(mesh: shapes[i % shapes.count], materials: [stone])
            let height: Float = 0.62 - out * 1.55 - size * 0.3, along: Float = (random() - 0.5) * 34
            boulder.position = [-0.9 + out * 5.5, height, along]
            // None stands where the line runs out.
            if abs(boulder.position.z) < 1.1, out > 0.1 { boulder.position.y = min(boulder.position.y, -0.55 - size) }
            let wide: Float = 0.9 + 0.7 * random(), tall: Float = 0.5 + 0.4 * random(), deep: Float = 0.9 + 0.6 * random()
            boulder.scale = SIMD3(wide, tall, deep) * size
            boulder.orientation = simd_quatf(angle: random() * 6.28, axis: [0, 1, 0])
            ground.addChild(boulder)
        }
        // A few stacks stand off the point.
        let stacks: [(SIMD3<Float>, SIMD3<Float>)] = [([40, -0.6, -10], [5, 4.2, 3.6]), ([33, -0.6, -6.2], [2, 1.3, 1.7]), ([46, -0.6, 11], [4, 2.6, 4.4]), ([24, -0.5, -22], [4, 4.5, 3.4]), ([19, -0.6, 25], [3, 2.2, 3.6])]
        for (at, size) in stacks {
            let stack = ModelEntity(mesh: shapes[Int(size.x) % shapes.count], materials: [stone])
            stack.position = at
            stack.scale = size
            ground.addChild(stack)
        }
    }

    /// Over the side of a boat at sea: the deck and the rail. At night its lamps bring the squid up.
    private func buildBoat() {
        let paint = GameAssets.material(tint: UIColor(white: 0.88, alpha: 1), roughness: 0.35)
        let steel = GameAssets.material(tint: UIColor(white: 0.7, alpha: 1), roughness: 0.25, metallic: 0.9)
        buildDeck(paint, back: 3)
        let side = ModelEntity(mesh: .generateBox(size: [0.12, 0.8, 24]), materials: [paint])
        side.position = [-0.35, 1.4, 0]
        ground.addChild(side)
        ground.addChild(ModelEntity(MeshGeometry.tube([SIMD3(-0.35, 1.9, -12), SIMD3(-0.35, 1.9, 12)], sides: 8, radius: { _ in 0.03 }), material: steel))
    }

    // MARK: Where the bait is

    private func buildFoam() {
        for (i, width) in [Float(1), 0.6, 0.45].enumerated() {
            let flat = Scenery.foamLine(seed: i + 1, width: width), line = ModelEntity(flat, material: UnlitMaterial())
            foamLines.append((line, flat))
            anchor.addChild(line)
        }
        anchor.addChild(lampLight)
        let silver = GameAssets.material(tint: UIColor(white: 0.85, alpha: 1), roughness: 0.15, metallic: 0.7)
        for i in 0..<9 {
            let fish = ModelEntity(mesh: .generateSphere(radius: 0.07), materials: [silver])
            fish.scale = [1.3, 0.4, 0.25]
            bait.append((fish, Float(i) * 0.618))
            anchor.addChild(fish)
        }
    }

    /// The line of foam lies over the school and drifts along with it, and small fish leap where they are being chased.
    private func updateFoam(under: Bool, dt: TimeInterval) {
        let shown = !under && sim.sea.school != nil
        for line in foamLines { line.entity.isEnabled = shown }
        let x = Float(sim.sea.school ?? 0)
        foamPlace.x = abs(foamPlace.x - x) > 12 ? x : foamPlace.x + (x - foamPlace.x) * Float(min(1, 0.3 * dt))
        foamPlace.y = 3 * sin(Float(time) * 0.05)
        if shown {
            for (line, flat) in foamLines {
                var laid = flat
                for i in laid.positions.indices {
                    let at = laid.positions[i] + SIMD3(foamPlace.x, 0, foamPlace.y)
                    laid.positions[i] = [at.x, seaHeight(at.x, at.z) + 0.03, at.z]
                }
                line.reshape(laid)
            }
        }
        for (fish, seed) in bait {
            let beat = Float(time) / 3.2 + seed, turn = beat.rounded(.down), t = (beat - turn) / 0.2     // in the air a fifth of the time
            fish.isEnabled = shown && t < 1
            guard fish.isEnabled else { continue }
            let chance = (turn * 0.754877 + seed * 5.3).truncatingRemainder(dividingBy: 1)
            let z = (chance - 0.5) * foamPlace.x * 0.5, way: Float = chance < 0.5 ? 1 : -1
            fish.position = [foamPlace.x + 2 * (seed.truncatingRemainder(dividingBy: 1) - 0.5), 1.5 * t * (1 - t) - 0.05, z + way * 0.7 * t]
            fish.orientation = simd_quatf(angle: way * .pi / 2, axis: [0, 1, 0]) * simd_quatf(angle: 0.9 * (1 - 2 * t), axis: [0, 0, 1])
        }
    }

    /// How high the sea stands at a point now. Inside the harbor it hardly stirs; out at sea it rolls.
    private func swell(_ x: Float, _ z: Float) -> Float {
        let t = Float(time), size = Float(0.25 + 1.4 * min(1.6, sim.sea.wave))       // as rough as it is today
        let at = onSea(x, z)
        return size * exp(-max(0, x) / 70)          // far off the swell is too small to see, and would only shimmer
            * (0.05 * sin(0.9 * at.x + 0.3 * at.y - 1.1 * t) + 0.035 * sin(0.5 * at.x - 0.8 * at.y + 0.8 * t) + 0.02 * sin(1.7 * at.x + 1.3 * at.y - 1.9 * t))
    }

    /// Where a point before the angler lies on the sea itself. The sea does not turn with them: as they face another
    /// way its waves and its glitter go round with the shore, or the eye would swim.
    private func onSea(_ x: Float, _ z: Float) -> SIMD2<Float> {
        let out = x - Self.anglerEye.x, c = cos(facing), s = sin(facing)
        return SIMD2(out * c - z * s + Self.anglerEye.x, out * s + z * c)
    }

    /// Rows run out to sea and columns along the shore, both widening with distance.
    private static let seaRows: [Float] = (0..<56).map { -0.4 + 0.35 * Float($0) + 0.0035 * Float($0 * $0 * $0) }
    private static let seaColumns: [Float] = (-22...22).map { Float($0) * (0.5 + 0.06 * abs(Float($0))) }

    private func waves() -> MeshGeometry {
        var positions: [SIMD3<Float>] = []
        positions.reserveCapacity(Self.seaRows.count * Self.seaColumns.count)
        for x in Self.seaRows {
            for column in Self.seaColumns {
                let z = column * (1 + max(0, x) / 30)
                positions.append(SIMD3(x, swell(x, z), z))
            }
        }
        seaSurface = positions
        return .grid(rows: Self.seaRows.count, cols: Self.seaColumns.count, positions,
                     positions.map { onSea($0.x, $0.z) / 2.6 }, closedAround: false, flip: true)
    }

    /// The height of the water as it is drawn, flat between the points of its mesh, for what floats on it.
    private func seaHeight(_ x: Float, _ z: Float) -> Float {
        let rows = Self.seaRows, columns = Self.seaColumns, across = z / (1 + max(0, x) / 30)
        guard !seaSurface.isEmpty, let i = rows.firstIndex(where: { $0 > x }), i > 0,
              let j = columns.firstIndex(where: { $0 > across }), j > 0 else { return 0 }
        let u = (x - rows[i - 1]) / (rows[i] - rows[i - 1]), v = (across - columns[j - 1]) / (columns[j] - columns[j - 1])
        func y(_ i: Int, _ j: Int) -> Float { seaSurface[i * columns.count + j].y }
        return (y(i - 1, j - 1) * (1 - v) + y(i - 1, j) * v) * (1 - u) + (y(i, j - 1) * (1 - v) + y(i, j) * v) * u
    }

    /// The rod from the hand to the tip. It lifts with `rodAngle` and its tip bends over under `load` (0...1).
    private func rodShape(load: Float) -> (mesh: MeshGeometry, points: [SIMD3<Float>]) {
        // A rod swung fast bends against the swing: its tip trails behind the hand.
        let trail = SIMD3<Float>(-sin(rodAngle), cos(rodAngle), 0) * max(-0.45, min(0.45, -0.045 * rodSwing))
        let direction = rodDirection, hand = self.hand
        let count = 14
        let points: [SIMD3<Double>] = (0..<count).map { i in
            let along = Float(i) / Float(count - 1)
            let bend = SIMD3<Float>(0.5, -0.85, 0) * (along * along * load * 0.5) + trail * (along * along)
            return SIMD3<Double>(hand + (direction * along + bend) * Self.rodLength)
        }
        let girth = GearModel.girth(of: sim.rod)
        let mesh = MeshGeometry.tube(points, sides: 10) { i in
            (0.011 - 0.0085 * Double(i) / Double(count - 1)) * girth
        }
        return (mesh, points.map { SIMD3<Float>($0) })
    }

    /// A length of the rod drawn over it, a little thicker: its paint or its band, bending with it.
    private func sleeve(_ points: [SIMD3<Float>], from: Float, to: Float, swell: Double) -> MeshGeometry {
        let girth = GearModel.girth(of: sim.rod), steps = 6
        let along = (0...steps).map { from + (to - from) * Float($0) / Float(steps) }
        let path = along.map { share -> SIMD3<Double> in
            let place = share * Float(points.count - 1), k = min(points.count - 2, Int(place))
            return SIMD3<Double>(simd_mix(points[k], points[k + 1], SIMD3(repeating: place - Float(k))))
        }
        return MeshGeometry.tube(path, sides: 10) { i in (0.011 - 0.0085 * Double(along[i])) * girth * swell }
    }

    /// The rod in the hand is the one that was chosen: its colour, or bare carbon on the best; its band; the paint on its tip; its thread.
    private func dressRod() {
        let made = sim.rod
        guard dressedRod != made.id else { return }
        dressedRod = made.id
        let bare = made.grade == 2
        rod.model?.materials = [GameAssets.material(tint: bare ? UIColor(white: 0.07, alpha: 1) : made.finish.ui, roughness: bare ? 0.35 : 0.22,
                                                    metallic: bare ? 0.3 : made.grade == 0 ? 0.1 : 0.55, wet: true)]
        rodBand.model?.materials = [GameAssets.material(tint: GearModel.second(of: made), roughness: 0.3, metallic: 0.5)]
        rodTipPaint.isEnabled = GearModel.tipPaint(of: made) != nil
        rodTipPaint.model?.materials = [GameAssets.material(tint: GearModel.tipPaint(of: made) ?? .white, roughness: 0.5)]
        for i in guides.indices {
            let parent = guides[i].entity.parent
            guides[i].entity.removeFromParent()
            guides[i].entity = GearModel.guide(Double(guides[i].size), on: made)
            parent?.addChild(guides[i].entity)
        }
        drawn.rod = []
    }

    /// The rod is held straight out in front, the reel in sight below the line of the eyes.
    /// With a squid on the way up it is moved over to the right, out of the way of looking at it, its tip still overhead.
    private var hand: SIMD3<Float> { Self.anglerEye + SIMD3(0.75, -0.3, 0.05 + 0.42 * rodAside) }
    private var rodDirection: SIMD3<Float> { simd_normalize(SIMD3(cos(rodAngle), sin(rodAngle), -0.02 - 0.16 * rodAside)) }

    /// The reel on its seat, the guides along the blank, and the line running through them.
    private func rigRod(_ points: [SIMD3<Float>]) {
        var reel = sim.reel
        reel.handle = sim.handle
        handReel.fit(reel)
        handReel.hold(at: hand, forward: rodDirection)
        handReel.turn(handle, bail: bailSwing)
        let under = handReel.under
        var line = [handReel.root.convert(position: [0.03, 0.01, 0.1], to: nil)]
        for guide in guides {
            let place = guide.along * Float(points.count - 1), k = min(points.count - 2, Int(place))
            let at = simd_mix(points[k], points[k + 1], SIMD3(repeating: place - Float(k)))
            let forward = simd_normalize(points[k + 1] - points[k])
            let down = simd_normalize(under - forward * simd_dot(under, forward))
            guide.entity.position = at
            guide.entity.orientation = simd_quatf(simd_float3x3(simd_cross(-down, forward), -down, forward))
            line.append(at + down * guide.size * 1.6)
        }
        // Rebuilt only when it has moved: a rod held still is most of the time.
        guard Self.moved(line, from: drawn.line) else { return }
        drawn.line = line
        let mesh = MeshGeometry.tube(line.map { SIMD3<Double>($0) }, sides: 4) { _ in 0.0006 }
        rodLine.reshape(mesh)
    }

    private func updateRod(dt: TimeInterval) {
        let angle: Float
        switch sim.phase {
        case .charging: angle = 0.45 + 1.85 * Float(sim.castPower)   // back over the shoulder
        case .flying: angle = 0.2
        // In the water the rod on screen follows the phone: raise it and the rod comes up.
        case .inWater: angle = 0.25 + 0.35 * Float(sim.rodRaise) + 0.4 * Float(sim.tipLoad)     // a jerk lifts it too
        case .bite, .fight: angle = 0.35 + 0.5 * Float(sim.rodRaise)
        case .landed: angle = 1.15                                  // lifted high, the squid swinging under the tip
        default: angle = 0.45
        }
        // The rod has weight: it gathers speed toward where the hand takes it and settles there without a jolt.
        // The forward whip of the cast is quicker than anything else it does.
        let stiffness: Float = sim.phase == .flying || sim.phase == .charging ? 420 : 160, step = Float(min(dt, 1.0 / 30))
        // A good blank comes to rest at once. A cheap one, soft and heavy, goes on nodding.
        let damping: Float = [0.3, 0.6, 1][sim.rod.grade]
        rodSwing += (stiffness * (angle - rodAngle) - 2 * damping * stiffness.squareRoot() * rodSwing) * step
        rodAngle += rodSwing * step
        rodAside += ((trophy == nil ? 0 : 1) - rodAside) * Float(min(1, 5 * dt))
        let loaded = sim.phase == .bite || sim.phase == .fight
        // While it drags the squid in, the blank bows to what it is dragging.
        var load = loaded ? Float(sim.tipLoad + 0.5 * min(1, sim.bend / 1.5) * Feel.press(1.75 * (sim.hooked?.weight ?? 0))) : 0
        if sim.phase == .fight, sim.reeling && sim.tautness > 0.5 || sim.rodLift > 0.12 {
            // Forced past the line's strength, the blank bows deeper and shivers.
            load += Float(sim.breakDanger) * (0.3 + 0.06 * Float(sin(time * 60)))
        }
        if trophy != nil, case .landed(let record) = sim.phase {
            // The rod bows to what hangs from it, until the hand takes the weight.
            let heft = Float(0.35 + 0.65 * Feel.press(1.75 * record.weightKg))
            let carried = Float(min(1, max(0, 1 - (landingReal - Feel.Landing.grab) / 0.45)))
            load = heft * carried * (0.4 + 0.55 * Float(exp(-1.5 * landingClock) * abs(cos(3 * landingClock))))
        }
        dressRod()
        let shape = rodShape(load: load)
        rodTip = shape.points.last ?? rodTip
        rigRod(shape.points)
        guard Self.moved(shape.points, from: drawn.rod) else { return }
        drawn.rod = shape.points
        rod.reshape(shape.mesh)
        rodBand.reshape(sleeve(shape.points, from: 0.075, to: 0.105, swell: 1.12))
        if rodTipPaint.isEnabled { rodTipPaint.reshape(sleeve(shape.points, from: sim.rod.make == .boat ? 0.7 : 0.8, to: 0.995, swell: 1.08)) }
    }

    private static func moved(_ points: [SIMD3<Float>], from last: [SIMD3<Float>]) -> Bool {
        points.count != last.count || zip(points, last).contains { simd_length_squared($0 - $1) > 1e-9 }
    }

    /// Where the lure goes in: a column of white water thrown up and falling back, a crown of drops round it,
    /// and rings running out over the sea. A heavy lure makes more of all three.
    private func updateSplash(dt: TimeInterval) {
        let flying = sim.phase == .flying
        if wasFlying && !flying {
            let place = SIMD3<Float>(Float(sim.egiX), 0, 0), force = Float(sim.egi.splash)
            // Far off it would be a speck: drawn larger with distance, as the eye makes much of the one thing moving out there.
            let reach = max(1, place.x / 9)
            splashClock = 0
            splashSize = 0.3 * force * reach.squareRoot()
            splashHeight = 2.2
            splash.position = place
            for i in 0..<34 {
                let around = Float(i) * 2.399, out = (0.5 + 0.9 * Float.random(in: 0...1)) * force * reach.squareRoot()
                spray[i].velocity = [out * cos(around) - 0.5, (2 + 2.6 * Float.random(in: 0...1)) * force.squareRoot() * reach.squareRoot(), out * sin(around)]
                spray[i].size = reach * Float.random(in: 0.6...1.3)
                spray[i].entity.position = place + SIMD3(0.05 * cos(around), 0.02, 0.05 * sin(around)) * reach
                spray[i].entity.isEnabled = true
            }
        }
        wasFlying = flying
        splashClock += dt
        let t = Float(splashClock / 0.55)
        splash.isEnabled = t < 1
        if t < 1 {
            // Up fast, and thinning as it falls back.
            let rise = sin(.pi * pow(t, 0.6))
            splash.scale = SIMD3(0.35 + 0.5 * t, 0.08 + splashHeight * rise, 0.35 + 0.5 * t) * splashSize
            var foam = UnlitMaterial(color: .white)
            foam.blending = .transparent(opacity: .init(floatLiteral: 0.9 * (1 - t * t)))
            splash.model?.materials = [foam]
        }
        for (n, ripple) in ripples.enumerated() {
            // One after another, each wider and fainter than the last.
            let age = Float(splashClock) - 0.22 * Float(n), life = age / 1.8
            ripple.isEnabled = age > 0 && life < 1 && splashHeight > 1      // the lure's splash, not a squid breaking out
            guard ripple.isEnabled else { continue }
            let wide = splashSize * (1.2 + 7 * life.squareRoot())
            ripple.position = [splash.position.x, seaHeight(splash.position.x, 0) + 0.015, 0]
            ripple.scale = SIMD3(repeating: wide)
            ripple.components.set(OpacityComponent(opacity: 0.8 * (1 - life) * (1 - life)))
        }
    }

    private func fly(spray step: Double) {
        for i in spray.indices where spray[i].entity.isEnabled {
            spray[i].velocity.y -= 9.8 * Float(step)
            spray[i].entity.position += spray[i].velocity * Float(step)
            // Drops stretch into streaks along the way they fly.
            let speed = simd_length(spray[i].velocity)
            spray[i].entity.orientation = simd_quatf(from: [0, 1, 0], to: spray[i].velocity / max(speed, 0.001))
            spray[i].entity.scale = SIMD3(1, 1 + 0.7 * speed / spray[i].size.squareRoot(), 1) * spray[i].size
            if spray[i].entity.position.y < 0 { spray[i].entity.isEnabled = false }
        }
    }

    /// The moment the whole game builds to. After minutes of looking at nothing but water, the surface
    /// erupts, time slows for a breath, and the squid comes up out of it to hang in front of you.
    /// Returns where the lure is while the squid hangs from it.
    private func updateLanding(dt: TimeInterval) -> SIMD3<Float>? {
        guard case .landed(let record) = sim.phase else {
            trophy?.actor.root.removeFromParent()
            trophy = nil
            landingClock = 0
            landingReal = 0
            photographed = false
            lureHand.isEnabled = false
            squidHand.isEnabled = false
            fly(spray: dt)
            return nil
        }
        if landingClock == 0 {
            // The squid just fought comes out of the water as itself; build one if it was never drawn.
            if let lastHooked, let fought = squids.removeValue(forKey: lastHooked) {
                trophy = fought
            } else if let actor = makeActor(record.species, weightKg: record.weightKg) {
                trophy = SquidState(actor: actor, seed: 0.3)
                anchor.addChild(actor.root)
            }
            (trophy?.actor as? FishActor)?.turnSide()
            buildHands()
            breach = [Float(sim.egiX), 0, 0]
            splashClock = 0
            splashSize = 1.5      // a low patch of foam spreading out; the spray does the rest
            splashHeight = 0.1
            splash.position = breach
            // A cuttlefish comes up spitting ink.
            var ink = UnlitMaterial(color: UIColor(red: 0.05, green: 0.03, blue: 0.04, alpha: 1))
            ink.blending = .transparent(opacity: 0.9)
            let clean = spray.first?.entity.model?.materials ?? []
            for i in spray.indices {
                spray[i].entity.model?.materials = i > 0 && i % 2 == 0 && record.species == .cuttlefish ? [ink] : clean
                let around = Float.random(in: 0..<(2 * .pi)), out = Float.random(in: 0.2...1.8)
                spray[i].velocity = [out * cos(around) - 0.6, Float.random(in: 2...7.5), out * sin(around)]
                spray[i].size = 1
                spray[i].entity.position = breach + SIMD3(0.2 * cos(around), 0, 0.2 * sin(around))
                spray[i].entity.isEnabled = true
            }
        }
        guard let trophy else { return nil }
        // The first instant runs slow: the water hangs in the air.
        let step = dt * (landingClock < 0.22 ? 0.3 : 1)
        landingClock += step
        landingReal += dt
        let t = landingClock
        if landingReal > Feel.Landing.held + 1.1, !photographed {
            photographed = true
            view?.snapshot(saveToHDR: false) { [onTrophy] photo in if let photo { onTrophy(photo) } }
        }

        fly(spray: step)

        // Up out of the water, then swinging under the rod tip like the weight it is. A heavy one swings slower.
        let scale = trophy.actor.root.scale.x
        let swing = Float(0.75 * exp(-1.1 * t) * cos(3 * t / Double(scale).squareRoot()))
        let hanging = rodTip + 1.45 * SIMD3(sin(swing), -cos(swing), 0)
        let rise = Float(min(1, t / 0.55))
        var lure = simd_mix(breach - SIMD3(0, 0.4, 0), hanging, SIMD3(repeating: rise * rise * (3 - 2 * rise)))

        // Then the hands, the way a squid is really landed. One comes down and takes the lure, the squid
        // still hanging from it, and holds it up close. The other takes the squid by the tip of its mantle
        // and lifts it off the hooks, so it ends up hanging head down from the fingers. The hands are the
        // size hands are, so there is no mistaking how big the squid is.
        func eased(from start: Double, over seconds: Double) -> Float {
            let u = Float(min(1, max(0, (landingReal - start) / seconds)))
            return u * u * (3 - 2 * u)
        }
        let taken = eased(from: Feel.Landing.grab, over: 0.6)          // drawn in, hanging from the lure hand
        let free = eased(from: Feel.Landing.unhook, over: 0.35)        // the lure out of its arms
        let turned = eased(from: Feel.Landing.unhook, over: 0.75)      // lifted by the tail, over and up
        let toArms = Float(trophy.actor.grip) * scale
        let body = Float(trophy.actor.tail) * scale, half = (toArms + body) / 2
        // Held out in front of the eyes; a big one a little farther off, so all of it is seen.
        held = Self.anglerEye + SIMD3(1.0 + 0.5 * max(0, scale - 1), -0.2, 0.02)
        let up = SIMD3<Float>(0, 1, 0)
        let hooked = simd_mix(lure, held + up * half, SIMD3(repeating: taken))
        // Out it comes: a twist, then the lure hand takes it up and away.
        let away = simd_mix(hooked, held + SIMD3(0, 0.75, -0.35), SIMD3(repeating: free))
        let worked = eased(from: Feel.Landing.unhook - 0.4, over: 0.4) * (1 - free)
        lure = away + SIMD3(0, 0.012, 0.01) * worked * sin(Float(landingReal) * 34)

        // Arms up on the lure, mantle hanging, thrashing and pumping water until it tires.
        let thrash = Float(exp(-0.5 * t) * sin(9 * t)) * 0.25 * (1 - 0.8 * taken)
        let pulled = simd_normalize(rodTip - hooked + SIMD3(thrash, 0, thrash * 0.6))
        let hung = simd_normalize(simd_mix(pulled, up + SIMD3(thrash, 0, thrash * 0.6), SIMD3(repeating: taken)))
        // Lifted by the tail it swings over sideways: its arms, let go, end up hanging down.
        let angle = Float.pi * turned
        trophy.forward = turned > 0 ? simd_normalize(SIMD3(hung.x * (1 - turned), cos(angle), -sin(angle))) : hung
        let tail = simd_mix(hooked - hung * (toArms + body), held + up * half, SIMD3(repeating: turned))
        trophy.position = tail + trophy.forward * body
        trophy.placed = true
        var manner = Manner.hooked
        manner.armSpread = 0.75 - 0.6 * Double(free)                  // nothing left to hold on to
        manner.armCurl = -0.8 + 0.7 * Double(free)
        manner.armWave = 0.1 + 0.3 * Double(free)
        manner.breathAmp = 0.03 + 0.05 * exp(-0.4 * t)
        manner.flush = 0.5 + 0.5 * sin(4 * t)       // angry: flashing dark
        trophy.manner.ease(toward: manner, min(1, 8 * dt))
        trophy.actor.root.isEnabled = true
        draw(trophy, up: [-1, 0, 0], dt: dt, always: true)   // its back to the angler

        // Each hand hangs from its own arm: one from over the left shoulder, one from the right.
        func place(_ hand: Entity, at point: SIMD3<Float>, from shoulder: SIMD3<Float>, reach: Float) {
            hand.isEnabled = reach > 0
            let y = simd_normalize(shoulder - point)
            let z = simd_normalize(SIMD3<Float>(-1, 0, 0) - y * y.x * -1)      // the back of the hand to the eye
            hand.orientation = simd_quatf(simd_float3x3(simd_cross(y, z), y, z))
            hand.position = point + y * 0.7 * (1 - reach)
        }
        place(lureHand, at: lure + SIMD3(0, 0.03, 0), from: Self.anglerEye + SIMD3(0.35, 0.9, -0.55),
              reach: eased(from: Feel.Landing.grab, over: 0.45))
        place(squidHand, at: tail, from: Self.anglerEye + SIMD3(0.35, 0.75, 0.75),
              reach: eased(from: Feel.Landing.unhook - 0.5, over: 0.4))
        return lure
    }

    /// Two hands, each pinching what it holds at its own origin: forefinger and middle finger down onto
    /// the thumb, the other two curled in behind, the forearm leading up and away (+y) into a jacket
    /// sleeve. z is the back of the hand. Measured from a real hand: 19 cm from wrist to fingertip.
    private func buildHands() {
        guard lureHand.children.isEmpty else { return }
        let skinTone = GameAssets.material(tint: UIColor(red: 0.84, green: 0.62, blue: 0.5, alpha: 1), roughness: 0.55)
        let nailTone = GameAssets.material(tint: UIColor(red: 0.93, green: 0.78, blue: 0.72, alpha: 1), roughness: 0.25)
        let sleeve = GameAssets.material(tint: UIColor(red: 0.1, green: 0.14, blue: 0.2, alpha: 1), roughness: 0.85)

        /// A finger through its joints, base first: thick at the knuckles, a rounded tip.
        func digit(_ joints: [SIMD3<Double>], thick: Double) -> MeshGeometry {
            let per = 6, count = (joints.count - 1) * per + 1
            let path = (0..<count).map { i -> SIMD3<Double> in
                let k = min(joints.count - 2, i / per), f = Double(i - k * per) / Double(per)
                // Eased through each joint so the finger bends, not kinks.
                let before = joints[max(0, k - 1)], after = joints[min(joints.count - 1, k + 2)]
                let a = joints[k], b = joints[k + 1]
                let f2 = f * f, f3 = f2 * f
                let p0 = (b - before) * 0.5 * (f3 - 2 * f2 + f), p1 = (after - a) * 0.5 * (f3 - f2)
                return a * (2 * f3 - 3 * f2 + 1) + b * (3 * f2 - 2 * f3) + p0 + p1
            }
            return MeshGeometry.tube(path, sides: 10, radius: { i in
                let u = Double(i) / Double(count - 1)
                let knuckle = 1 + 0.09 * pow(cos(Double.pi * Double(i) / Double(per)), 8)    // swollen at each joint
                let tip = i == count - 1 ? 0.08 : (i == count - 2 ? 0.72 : (i == count - 3 ? 0.94 : 1))
                return thick * (1 - 0.24 * u) * knuckle * tip
            }, toward: SIMD3(0, 0, 1))
        }
        func lump(_ at: SIMD3<Double>, _ size: SIMD3<Double>, _ material: any RealityKit.Material) -> ModelEntity {
            let entity = ModelEntity(mesh: .generateSphere(radius: 1), materials: [material])
            entity.position = SIMD3<Float>(at)
            entity.scale = SIMD3<Float>(size)
            return entity
        }

        for (hand, side) in [(lureHand, -1.0), (squidHand, 1.0)] {
            // The thumb is on `side`; the fingers run from the forefinger beside it out to the little one.
            func at(_ x: Double, _ y: Double, _ z: Double) -> SIMD3<Double> { SIMD3(side * x, y, z) }
            let fingers: [(joints: [SIMD3<Double>], thick: Double)] = [
                ([at(0.027, 0.088, 0.011), at(0.022, 0.052, 0.019), at(0.012, 0.025, 0.013), at(0.004, 0.004, 0.003)], 0.0092),
                ([at(0.008, 0.092, 0.013), at(0.006, 0.052, 0.022), at(0.002, 0.023, 0.016), at(-0.002, 0.002, 0.005)], 0.0095),
                ([at(-0.011, 0.089, 0.012), at(-0.012, 0.054, 0.017), at(-0.012, 0.031, 0.004), at(-0.009, 0.02, -0.012)], 0.009),
                ([at(-0.028, 0.082, 0.009), at(-0.029, 0.054, 0.011), at(-0.027, 0.036, 0.0), at(-0.023, 0.028, -0.013)], 0.008)
            ]
            var skin = fingers.map { digit($0.joints, thick: $0.thick) }
            // The thumb, from the heel of the hand round to meet the forefinger.
            let thumb = [at(0.036, 0.128, 0.0), at(0.047, 0.09, -0.01), at(0.033, 0.047, -0.017), at(0.008, 0.007, -0.008)]
            skin.append(digit(thumb, thick: 0.0118))
            // The back of the hand, narrowing to the wrist, and the forearm into the sleeve.
            let back = (0..<7).map { i in SIMD3<Double>(0, 0.08 + 0.014 * Double(i), 0.011 - 0.0006 * Double(i)) }
            skin.append(MeshGeometry.tube(back, sides: 14, radius: { i in [0.03, 0.041, 0.042, 0.04, 0.036, 0.031, 0.028][i] },
                                          flatten: 0.34, toward: SIMD3(0, 0, 1)))
            let arm = (0..<3).map { i in SIMD3<Double>(0, 0.158 + 0.035 * Double(i), 0.008) }
            skin.append(MeshGeometry.tube(arm, sides: 12, radius: { i in 0.027 + 0.0015 * Double(i) }, flatten: 0.74,
                                          toward: SIMD3(0, 0, 1)))
            hand.addChild(ModelEntity(MeshGeometry.merged(skin), material: skinTone))
            // The knuckles, the muscle at the base of the thumb, and the nails.
            for finger in fingers {
                hand.addChild(lump(finger.joints[0] + SIMD3(0, -0.002, 0.004), SIMD3(0.0105, 0.011, 0.008), skinTone))
            }
            hand.addChild(lump(at(0.027, 0.112, -0.004), SIMD3(0.019, 0.03, 0.015), skinTone))
            for finger in fingers.prefix(2) {
                let tip = finger.joints[3], toward = simd_normalize(finger.joints[2] - tip)
                hand.addChild(lump(tip + toward * 0.01 + SIMD3(0, 0, finger.thick * 0.72), SIMD3(0.0058, 0.0075, 0.0022), nailTone))
            }
            let cuffLine = (0..<8).map { i in SIMD3<Double>(0, 0.2 + 0.09 * Double(i), 0.008) }
            hand.addChild(ModelEntity(MeshGeometry.tube(cuffLine, sides: 12, radius: { i in i == 0 ? 0.034 : 0.037 + 0.003 * Double(i) },
                                                        flatten: 0.8, toward: SIMD3(0, 0, 1)), material: sleeve))
            hand.isEnabled = false
            anchor.addChild(hand)
        }
    }

    /// Where the sun or the moon stands. tools/make_sky.py paints it in the same place.
    private static func lightDirection(_ light: Light) -> SIMD3<Float> {
        let (azimuth, elevation): (Float, Float)
        switch light {
        case .day: (azimuth, elevation) = (-32, 38)
        case .dusk: (azimuth, elevation) = (-9, 4.5)
        case .night: (azimuth, elevation) = (-8, 17)
        }
        let a = azimuth * .pi / 180, e = elevation * .pi / 180
        return SIMD3(cos(e) * cos(a), sin(e), cos(e) * sin(a))
    }

    /// The painted sky as a light: what the water and everything wet mirrors.
    private func mirroredSky(_ light: Light, under cloud: SIMD3<Double>?) -> EnvironmentResource? {
        let name = light.rawValue + (cloud.map { "\($0)" } ?? "")
        if let made = mirrored[name] { return made }
        guard let url = GameAssets.url("sky_\(light.rawValue).jpg"), let clear = UIImage(contentsOfFile: url.path)?.cgImage,
              let image = cloud.map({ Self.clouded(clear, $0, thick: sim.sea.sky != .overcast) }) ?? clear,
              let sky = try? EnvironmentResource(equirectangular: image) else { return nil }
        mirrored[name] = sky
        return sky
    }

    /// The color the clouds turn the sky, if there are any.
    private static func cloud(_ sky: Sea.Sky, _ light: Light) -> SIMD3<Double>? {
        guard sky != .fair else { return nil }
        if sky == .fog {
            return switch light {
            case .day: [0.74, 0.77, 0.79]
            case .dusk: [0.56, 0.47, 0.47]
            case .night: [0.075, 0.09, 0.115]
            }
        }
        let gray: SIMD3<Double> = switch light {
        case .day: [0.66, 0.7, 0.74]
        case .dusk: [0.45, 0.39, 0.42]
        case .night: [0.045, 0.06, 0.09]
        }
        return gray * (sky == .storm ? 0.55 : sky == .rain ? 0.72 : 1)
    }

    /// The same sky behind cloud: most of it gone to gray, the sun no more than a pale patch, and not even that through rain or fog.
    private static func clouded(_ image: CGImage, _ cloud: SIMD3<Double>, thick: Bool) -> CGImage? {
        let gray = thick ? 0.1 : 0.22, keep = thick ? 0.02 : 0.1, over = thick ? 0.88 : 0.68
        func row(_ i: Int) -> CIVector {
            var v = SIMD3<Double>(0.3, 0.59, 0.11) * gray
            v[i] += keep
            return CIVector(x: v.x, y: v.y, z: v.z, w: 0)
        }
        let source = CIImage(cgImage: image)
        let made = source.applyingFilter("CIColorMatrix", parameters: [
            "inputRVector": row(0), "inputGVector": row(1), "inputBVector": row(2),
            "inputBiasVector": CIVector(x: cloud.x * over, y: cloud.y * over, z: cloud.z * over, w: 0)])
        // The numbers are those of the picture as it is stored, so no color space comes between.
        return CIContext(options: [.workingColorSpace: NSNull()]).createCGImage(made, from: source.extent, format: .RGBA8, colorSpace: image.colorSpace ?? CGColorSpace(name: CGColorSpace.sRGB)!)
    }

    private static func sky(_ file: String, under cloud: SIMD3<Double>?, thick: Bool) -> UnlitMaterial {
        var material = UnlitMaterial(applyPostProcessToneMap: false)
        if let cloud, let url = GameAssets.url(file), let clear = UIImage(contentsOfFile: url.path)?.cgImage, let image = clouded(clear, cloud, thick: thick),
           let texture = try? TextureResource(image: image, options: .init(semantic: .color)) {
            material.color = .init(tint: .white, texture: .init(texture))
            return material
        }
        if let texture = GameAssets.texture(file) { material.color = .init(tint: .white, texture: .init(texture)) }
        return material
    }

    /// Flecks of foam on clear water, thickest along the middle.
    private static let flecks: TextureResource? = {
        let format = UIGraphicsImageRendererFormat(for: .init(displayScale: 1))
        format.opaque = false
        let size = CGSize(width: 128, height: 256)
        var chance = SystemRandomNumberGenerator()
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            for _ in 0..<1500 {
                let across = (CGFloat.random(in: -1...1, using: &chance) + CGFloat.random(in: -1...1, using: &chance)) / 2
                let width = CGFloat.random(in: 1.5...8, using: &chance), height = CGFloat.random(in: 1...6, using: &chance)
                UIColor(white: 1, alpha: .random(in: 0.25...0.95, using: &chance)).setFill()
                context.cgContext.fillEllipse(in: CGRect(x: 64 + across * 54 - width / 2, y: .random(in: 0...256, using: &chance) - height / 2,
                                                         width: width, height: height))
            }
        }
        return image.cgImage.flatMap { try? TextureResource(image: $0, options: .init(semantic: .color)) }
    }()

    private static func foam(_ color: UIColor, _ strength: Float) -> UnlitMaterial {
        var material = UnlitMaterial(applyPostProcessToneMap: false)
        if let flecks { material.color = .init(tint: color, texture: .init(flecks)) }
        material.blending = .transparent(opacity: .init(floatLiteral: strength))
        material.writesDepth = false
        material.faceCulling = .none
        return material
    }

    /// A vertical fade between two colors, as a texture: `top` at the top.
    private static func fade(top: UIColor, bottom: UIColor) -> TextureResource? {
        let size = CGSize(width: 4, height: 128)
        let format = UIGraphicsImageRendererFormat(for: .init(displayScale: 1))
        format.opaque = false
        let image = UIGraphicsImageRenderer(size: size, format: format).image { context in
            guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [top.cgColor, bottom.cgColor] as CFArray,
                                            locations: [0, 1]) else { return }
            context.cgContext.drawLinearGradient(gradient, start: .zero, end: CGPoint(x: 0, y: size.height), options: [])
        }
        return image.cgImage.flatMap { try? TextureResource(image: $0, options: .init(semantic: .color)) }
    }

    // MARK: Under the water

    /// Height of the sand at a point. The simulation's seabed, plus ripples that are only for looks.
    private func bed(_ x: Float, _ z: Float) -> Float {
        let ripples = 0.05 * sin(x * 1.3 + z * 0.7) + 0.03 * sin(x * 3.1 - z * 2.3) + 0.04 * sin(z * 1.7 + 1)
        return -Float(sim.seabedDepth(at: Double(x))) + ripples
    }

    /// Seeded, so the spot looks the same every time.
    private var sceneryState: UInt64 = 20261212
    private func random() -> Float {
        sceneryState = sceneryState &* 6364136223846793005 &+ 1442695040888963407
        return Float(sceneryState >> 40) / Float(1 << 24)
    }

    private func buildSeabed() {
        let xs = Array(stride(from: Float(-8), through: 76, by: 0.4))
        let zs = Array(stride(from: Float(-20), through: 5, by: 0.5))
        var positions: [SIMD3<Float>] = []
        var uvs: [SIMD2<Float>] = []
        for x in xs {
            for z in zs {
                positions.append(SIMD3(x, bed(x, z), z))
                uvs.append(SIMD2(x, z) / 1.6)
            }
        }
        let sand = MeshGeometry.grid(rows: xs.count, cols: zs.count, positions, uvs, closedAround: false, flip: true)
        let sandLook = SurfaceTexture.make(light: [0.78, 0.71, 0.56], dark: [0.52, 0.46, 0.35], cells: 32, ripples: 9,
                                           relief: 2.2, seed: 1)
        floor.addChild(ModelEntity(sand, material: sandLook?.material(roughness: 1) ?? SimpleMaterial()))

        // Scattered rocks give the eye something to judge the lure's movement against.
        let rockLook = SurfaceTexture.make(light: [0.5, 0.48, 0.44], dark: [0.16, 0.16, 0.17], cells: 8, relief: 3, seed: 2)
        let rockMaterial: any RealityKit.Material = rockLook?.material(roughness: 0.9) ?? SimpleMaterial()
        let rockMeshes = (0..<5).compactMap { try? MeshResource.generate(from: MeshResource.Contents(Scenery.rock(seed: $0))) }
        for i in 0..<110 where !rockMeshes.isEmpty {
            let x = random() * 74 - 2
            // Keep the lure's own lane clear.
            let z = random() < 0.8 ? -0.7 - random() * 8 : 0.7 + random() * 1.2
            let size = 0.12 + pow(random(), 2) * 0.7
            let entity = ModelEntity(mesh: rockMeshes[i % rockMeshes.count], materials: [rockMaterial])
            entity.scale = SIMD3(size * (1 + random() * 0.6), size * (0.6 + random() * 0.4), size * (1 + random() * 0.4))
            entity.position = SIMD3(x, bed(x, z) + entity.scale.y * 0.15, z)
            entity.orientation = simd_quatf(angle: random() * 6.28, axis: [0, 1, 0])
            floor.addChild(entity)
        }

        // Seaweed tufts that sway with the swell.
        var weedMaterial = GameAssets.material(tint: UIColor(red: 0.2, green: 0.33, blue: 0.12, alpha: 1), roughness: 0.6)
        weedMaterial.faceCulling = .none
        let weedMeshes = (0..<4).compactMap { try? MeshResource.generate(from: MeshResource.Contents(Scenery.seaweed(seed: $0))) }
        for i in 0..<70 where !weedMeshes.isEmpty {
            let x = 3 + random() * 44
            let z = random() < 0.8 ? -0.8 - random() * 6 : 0.8 + random() * 1.0
            let entity = ModelEntity(mesh: weedMeshes[i % weedMeshes.count], materials: [weedMaterial])
            entity.position = SIMD3(x, bed(x, z) - 0.02, z)
            entity.scale = SIMD3(repeating: 0.7 + random() * 0.8)
            seaweed.append((entity, random() * 6.28))
            floor.addChild(entity)
        }
    }

    /// The underside of the surface, bright with daylight.
    private let surface = ModelEntity(mesh: .generatePlane(width: 200, depth: 80), materials: [UnlitMaterial()])

    private func buildSurface() {
        surface.orientation = simd_quatf(angle: .pi, axis: [1, 0, 0])   // face down
        surface.position = [35, -0.2, -15]
        anchor.addChild(surface)
    }

    /// Sheets of water color standing behind the lure: things fade the farther back they are.
    private func buildHaze() {
        for i in 0..<14 {
            let z = -0.8 - 0.07 * Float(i * i) - 0.25 * Float(i)
            let plane = ModelEntity(mesh: .generatePlane(width: 80, height: 40), materials: [UnlitMaterial()])
            plane.position.z = z
            hazePlanes.append(plane)
            anchor.addChild(plane)
        }
    }

    /// Fog stands over the sea in sheets, each hiding a little of what is behind it. Rain leaves rings on the water.
    private func buildWeather() {
        for i in 0..<12 {
            let far = 6 * pow(1.5, Float(i))
            let sheet = ModelEntity(mesh: .generatePlane(width: 4 * far, height: 4 * far), materials: [UnlitMaterial()])
            sheet.position.x = far
            sheet.orientation = simd_quatf(angle: -.pi / 2, axis: [0, 1, 0])
            fogSheets.append(sheet)
            anchor.addChild(sheet)
        }
        let turn = (0...20).map { Float($0) / 20 * 2 * .pi }
        let ring = MeshGeometry.grid(rows: 2, cols: turn.count, [0.82, 1].flatMap { r in turn.map { SIMD3(r * cos($0), 0, r * sin($0)) } },
                                     [0, 1].flatMap { v in turn.map { SIMD2($0, v) } }, closedAround: false)
        var white = UnlitMaterial(color: .white)
        white.blending = .transparent(opacity: 0.5)
        white.faceCulling = .none
        for i in 0..<60 {
            let entity = ModelEntity(ring, material: white)
            rings.append((entity, Float(i) * 0.618))
            anchor.addChild(entity)
        }
    }

    private func updateWeather(under: Bool) {
        for sheet in fogSheets { sheet.isEnabled = !under && sim.sea.sky == .fog }
        let shown = !under && sim.sea.raining
        for (ring, seed) in rings {
            ring.isEnabled = shown
            guard shown else { continue }
            // Each lives half a second, then falls somewhere else.
            let beat = Float(time) / 0.5 + seed, turn = beat.rounded(.down), t = beat - turn
            func chance(_ k: Float) -> Float { let v = sin(turn * 12.9898 + seed * k) * 4375.85; return v - v.rounded(.down) }
            let x = 1.5 + 13 * chance(78.2) * chance(31.7), z = (chance(45.1) - 0.5) * (2.5 + 1.1 * x)
            ring.position = [x, seaHeight(x, z) + 0.012, z]
            ring.scale = SIMD3(repeating: 0.02 + 0.11 * t)
            ring.components.set(OpacityComponent(opacity: 1 - t))
        }
    }

    /// Light coming down through the surface in slow, leaning shafts.
    private func buildShafts() {
        for i in 0..<6 {
            let top: Float = 0.25 + 0.1 * Float(i % 3), bottom = top * 2.6, length: Float = 7
            let positions = [SIMD3<Float>(-top, 0, 0), SIMD3(top, 0, 0), SIMD3(-bottom, -length, 0), SIMD3(bottom, -length, 0)]
            let sheet = MeshGeometry.grid(rows: 2, cols: 2, positions, [SIMD2(0, 1), SIMD2(1, 1), SIMD2(0, 0), SIMD2(1, 0)],
                                          closedAround: false)
            let shaft = ModelEntity(sheet, material: Self.shaft(0.5))
            shafts.append((shaft, Float(i) * 1.9))
            anchor.addChild(shaft)
        }
    }

    private static func shaft(_ strength: Float) -> UnlitMaterial {
        var material = UnlitMaterial()
        if let light = GameAssets.texture("shaft.png") {
            material.color = .init(tint: UIColor(red: 0.6, green: 0.88, blue: 0.95, alpha: 1), texture: .init(light))
        }
        material.blending = .transparent(opacity: .init(floatLiteral: strength))
        material.faceCulling = .none
        return material
    }

    /// Drifting specks. They stay put in the water, so they show how fast the lure sinks.
    private func buildSnow() {
        let mesh = MeshResource.generateSphere(radius: 0.004)
        var material = UnlitMaterial(color: .white)
        material.blending = .transparent(opacity: .init(floatLiteral: 0.45))
        for i in 0..<70 {
            let n = Float(i)
            let seed = SIMD3<Float>(n * 0.618034, n * 0.754878, n * 0.569840)
            let entity = ModelEntity(mesh: mesh, materials: [material])
            snow.append((entity, seed - seed.rounded(.down)))
            anchor.addChild(entity)
        }
    }

    private func buildLine() {
        var material = UnlitMaterial(color: .white)
        material.blending = .transparent(opacity: .init(floatLiteral: 0.6))
        let mesh = MeshResource.generateBox(size: 1)
        for _ in 0..<10 {
            let segment = ModelEntity(mesh: mesh, materials: [material])
            lineSegments.append(segment)
            anchor.addChild(segment)
        }
    }

    // MARK: Per-frame update

    private func update(_ dt: TimeInterval) {
        guard !covered else { return }
        time += dt
        frame += 1
        if frame % 60 == 0 { spare() }
        let ease = { (rate: Double) in Float(min(1, rate * dt)) }

        let inWater: Bool
        switch sim.phase {
        case .inWater, .bite, .fight: inWater = true
        default: inWater = false
        }
        settle(at: sim.sea.place)
        bailSwing += ((sim.bailOpen ? 1 : 0) - bailSwing) * ease(14)
        updateRod(dt: dt)
        let landedLure = updateLanding(dt: dt)
        updateSplash(dt: dt)

        dangle.step(dt)
        let hanging = rodTip + Float(Dangle.length) * SIMD3(0, -cos(Float(dangle.angle)), sin(Float(dangle.angle)))

        // Where the lure is: hanging from the rod tip, in the air, or where the simulation has it.
        var egiPosition: SIMD3<Float>
        switch sim.phase {
        case .ready, .charging:
            egiPosition = hanging
        case .flying:
            // The lure rides the tip through the swing and leaves it as the rod comes forward past upright.
            let t = Float(min(1, sim.flightProgress))
            if launch == nil, rodAngle < 1.15 || t > 0.25 { launch = (hanging, t) }
            if let launch {
                let u = (t - launch.at) / (1 - launch.at)
                let landing = SIMD3<Float>(Float(sim.castDistance), 0, 0)
                let arc = 2 + 0.12 * Float(sim.castDistance)
                egiPosition = simd_mix(launch.from, landing, SIMD3(repeating: u)) + SIMD3(0, 4 * u * (1 - u) * arc, 0)
            } else {
                egiPosition = hanging
            }
        default:
            egiPosition = SIMD3(Float(sim.egiX), -Float(sim.egiDepth), 0)
            egiPosition.y = max(egiPosition.y, bed(egiPosition.x, 0) + 0.03)
        }
        if sim.phase != .flying { launch = nil }
        if let landedLure { egiPosition = landedLure }

        // Camera under water: follow the lure, and move in when a squid is on it.
        let wantDive = inWater && !blind
        if dive == 0 {
            focus = egiPosition
        } else if wantDive {
            focus += (egiPosition - focus) * ease(5)
        }
        let squidClose = sim.phase == .bite || sim.squids.contains {
            $0.mode == .following && abs($0.x - sim.egiX) < 1.6 && abs($0.depth - sim.egiDepth) < 1.2
        }
        // Far enough back that the screen shows about 2 m of water across, whatever its shape.
        let underFOV: Float = 50
        let bounds = view?.bounds.size ?? .zero
        let aspect = bounds.width > 0 && bounds.height > 0 ? Float(bounds.width / bounds.height) : 0.46
        let heightPerDistance = 2 * tan(underFOV / 2 * .pi / 180)
        let across: Float = squidClose || sim.phase == .fight ? 1.35 : 1.7
        let distance = across / (heightPerDistance * aspect)
        cameraDistance += (distance - cameraDistance) * ease(1.5)
        // A following squid sits behind the lure (farther out), so lean the view that way.
        let lean: Float = squidClose ? 0.35 : 0.2
        cameraLean += (lean - cameraLean) * ease(1.5)
        var underEye = focus + SIMD3(cameraLean, 0.25, cameraDistance)
        underEye.y = min(-0.3, max(underEye.y, bed(underEye.x, underEye.z) + 0.25))
        // The controls cover the lower part of the screen, so the lure sits above the middle.
        let underGaze = focus + SIMD3(cameraLean, -0.15 * heightPerDistance * cameraDistance, 0)

        // The line always runs straight out from the eye. Turned to throw another way, it is the shore, the islands
        // and the sky that swing round the angler, the other way.
        facing += (Float(sim.aim) - facing) * ease(8)
        let swing = simd_quatf(angle: facing, axis: [0, 1, 0]), stand = Self.anglerEye * SIMD3(1, 0, 1)
        ground.transform = Transform(rotation: swing, translation: stand - swing.act(stand))
        horizon.transform = ground.transform
        farSea.transform = Transform(rotation: swing, translation: ground.position + SIMD3(0, -0.15, 0))
        for sky in [skyDome, skyView, stars] as [Entity] { sky.orientation = swing }

        // Camera above water: watch the lure fly, then the water where the line goes in.
        let gazeTarget: SIMD3<Float>
        switch sim.phase {
        case .charging: gazeTarget = [20, 2.5, 0]
        case .flying: gazeTarget = egiPosition * SIMD3(1, 0.35, 1)   // follow it out, but keep the sea in view
        // Fixed out to sea: following the line in would bow the head down to the angler's feet as it is wound.
        case .inWater, .bite, .fight: gazeTarget = [20, 0, 0]
        case .landed where trophy != nil:
            // The squid on the line, and then the whole of it held up.
            gazeTarget = landingReal < Feel.Landing.grab ? (trophy?.position ?? egiPosition) + SIMD3(0, 0.12, 0) : held
        default: gazeTarget = [20, 0.8, 0]
        }
        gaze += (gazeTarget - gaze) * ease(trophy == nil ? 4 : 10)

        // Going under takes a moment; coming back up is quicker.
        dive = min(1, max(0, dive + Float(dt) * (wantDive ? 1 / 1.3 : -1 / 0.7)))
        let blend = SIMD3<Float>(repeating: dive * dive * (3 - 2 * dive))
        var eye = simd_mix(Self.anglerEye, underEye, blend)
        var fieldOfView = 60 + (underFOV - 60) * blend.x
        if trophy != nil {
            // The eruption shakes the view, and the eye snaps in on the squid.
            let jolt = Float(0.07 * exp(-4 * landingClock))
            eye += SIMD3(0, sin(Float(time) * 47), cos(Float(time) * 39)) * jolt
            let punch = Float(min(1, landingClock / 0.2))
            fieldOfView -= 18 * punch * (1 - blend.x)
        }
        // Above the water the angler may hold their head higher or lower.
        // But a squid on the line is looked at, wherever the head was.
        camera.look(at: simd_mix(gaze + SIMD3(0, trophy == nil ? 6 * tilt : 0, 0), underGaze, blend), from: eye, relativeTo: nil)
        camera.camera.fieldOfViewInDegrees = fieldOfView
        if sim.sea.place.isAfloat, eye.y > 0 {
            // A boat is never still.
            let roll = 0.013 * sin(Float(time) * 0.8) + 0.006 * sin(Float(time) * 1.37)
            camera.orientation *= simd_quatf(angle: roll, axis: [0, 0, 1])
        }

        let under = eye.y < 0
        underwater = under
        skyDome.isEnabled = !under
        skyView.isEnabled = !under
        // Above, the light comes from the sun or moon in the sky; below, the surface sends it all straight down.
        let from = under ? SIMD3<Float>(0.3, 1, 0.5) : swing.act(Self.lightDirection(sim.light))     // and the sun goes round with its sky
        sun.look(at: .zero, from: from, relativeTo: nil)
        // Shadows are a second drawing of the whole scene: left out under water, and when the phone is hot or saving its battery.
        let shaded = !under && !thrifty
        if sun.shadow == nil, shaded { sun.shadow = .init(maximumDistance: 120, depthBias: 1.5) }
        if sun.shadow != nil, !shaded { sun.shadow = nil }
        fill.isEnabled = !under
        // A squid held up against the sun is seen from its dark side, so the angler's side lends it more light.
        fill.light.intensity += (sky * (trophy == nil ? 0.7 : 1.4) - fill.light.intensity) * ease(3)
        for (shaft, phase) in shafts {
            shaft.isEnabled = under
            guard under else { continue }
            let sway = sin(Float(time) * 0.35 + phase)
            shaft.position = SIMD3(focus.x + 2.6 * sin(phase * 2.4), -0.2, -2 - 2.2 * abs(sin(phase * 1.7)))
            shaft.orientation = simd_quatf(angle: 0.28 + 0.05 * sway, axis: [0, 0, 1])
            // Its material is made once and faded here; a new one every frame cost more than the light was worth.
            shaft.components.set(OpacityComponent(opacity: ((sim.light == .night ? 0.12 : 0.4) + 0.1 * sway) / 0.5))
        }
        if under {
            for weed in seaweed {
                let sway = 0.12 * sin(Float(time) * 1.1 + weed.phase)
                weed.entity.orientation = simd_quatf(angle: sway, axis: [0, 0, 1]) * simd_quatf(angle: sway * 0.6, axis: [1, 0, 0])
            }
        }
        for plane in hazePlanes { plane.isEnabled = under }
        for speck in snow { speck.entity.isEnabled = under }
        if !under {
            // The swell is slow; a hot phone reshapes it every other frame.
            if !thrifty || frame % 2 == 0 { sea.reshape(waves()) }
            // Wind ripples run over the swell.
            let drift = Float(time) * SIMD2<Float>(-0.035, 0.018)
            seaMaterial.textureCoordinateTransform.offset = drift
            farSeaMaterial.textureCoordinateTransform.offset = drift * 0.3
            sea.model?.materials = [seaMaterial]
            farSea.model?.materials = [farSeaMaterial]
        }

        waterfront?.root.isEnabled = !under
        if !under { waterfront?.move(time, swell: swell) }
        updateFoam(under: under, dt: dt)
        updateWeather(under: under)
        updateLook(depth: Double(max(0, -eye.y)))
        for plane in hazePlanes {
            plane.position.x = eye.x
            plane.position.y = eye.y
        }
        for speck in snow {
            let box = Self.snowBox
            let center = focus + SIMD3(0, 0, -1)
            var offset = speck.seed - center / box
            offset -= offset.rounded(.down)
            speck.entity.position = center + (offset - 0.5) * box
        }

        let egiVisible: Bool
        switch sim.phase {
        case .landed: egiVisible = trophy != nil
        case .lost: egiVisible = false
        default: egiVisible = true
        }
        updateEgi(at: egiPosition, visible: egiVisible, dt: dt)
        updateLine(visible: egiVisible, eye: eye, dt: dt)
        updateSquids(egiPosition: egiPosition, lineOut: inWater, dt: dt)
    }

    /// Water color, haze, and light for the conditions and the camera's depth.
    private func updateLook(depth: Double) {
        let next = Look(place: sim.sea.place, light: sim.light, water: sim.water, sky: sim.sea.sky, egi: sim.egi, depthStep: Int(depth * 4))
        guard next != look else { return }
        let lightChanged = look?.place != next.place || look?.light != next.light || look?.water != next.water || look?.sky != next.sky || look?.egi != next.egi
        look = next

        let stained = sim.water == .stained
        let top: SIMD3<Double> = stained ? [0.2, 0.42, 0.4] : [0.12, 0.45, 0.62]
        let bottom: SIMD3<Double> = stained ? [0.07, 0.18, 0.17] : [0.03, 0.14, 0.28]
        // Below the surface, then above it: the light itself, its color, and how brightly the sky is mirrored.
        let dim: Double, sunlight: Float, ambient: Float, skylight: Float, glare: UIColor, mirror: Float
        switch sim.light {
        case .day:
            dim = 1; sunlight = 3500; ambient = 1
            skylight = 3500; glare = UIColor(red: 1, green: 0.97, blue: 0.9, alpha: 1); mirror = 0.6
        case .dusk:
            dim = 0.75; sunlight = 2000; ambient = 0.6
            skylight = 2600; glare = UIColor(red: 1, green: 0.68, blue: 0.38, alpha: 1); mirror = 0.6
        case .night:
            dim = 0.3; sunlight = 500; ambient = 0
            skylight = 700; glare = UIColor(red: 0.72, green: 0.84, blue: 1, alpha: 1); mirror = 0.8
        }
        let cloud = Self.cloud(sim.sea.sky, sim.light)
        func color(_ rgb: SIMD3<Double>) -> UIColor {
            UIColor(red: rgb.x * dim, green: rgb.y * dim, blue: rgb.z * dim, alpha: 1)
        }
        let water = color(simd_mix(top, bottom, SIMD3(repeating: min(1, depth / sim.sea.depth(at: 45)))))
        view?.environment.background = .color(water)

        // Each sheet hides a little more than the one before it, and the last hides everything, edges and all.
        for (i, plane) in hazePlanes.enumerated() {
            let far = Float(i) / Float(hazePlanes.count - 1), clear: Float = stained ? 0.3 : 0.15
            var haze = UnlitMaterial(color: water)
            haze.blending = .transparent(opacity: .init(floatLiteral: clear + (1 - clear) * far * far * far))
            plane.model?.materials = [haze]
        }
        surface.model?.materials = [UnlitMaterial(color: color(simd_mix(top, [1, 1, 1], SIMD3(repeating: 0.45))))]

        sun.light.intensity = depth > 0 ? sunlight : skylight * (cloud == nil ? 1 : sim.sea.sky == .overcast ? 0.4 : 0.008)     // no sun on the water in rain or fog
        sun.light.color = depth > 0 || cloud != nil ? .white : glare
        view?.environment.lighting.intensityExponent = depth > 0 ? ambient : mirror

        if lightChanged {
            let hour = sim.light.rawValue
            skyDome.model?.materials = [Self.sky("sky_\(hour).jpg", under: cloud, thick: sim.sea.sky != .overcast)]
            skyView.model?.materials = [Self.sky("view_\(hour).jpg", under: cloud, thick: sim.sea.sky != .overcast)]
            view?.environment.lighting.resource = mirroredSky(sim.light, under: cloud)
            // Far islands: a dark ridge whose foot dissolves into the air over the sea.
            let ridge: SIMD3<Double>, foot: SIMD3<Double>
            switch sim.light {
            case .day: ridge = [0.36, 0.52, 0.64]; foot = [0.6, 0.76, 0.86]
            case .dusk: ridge = [0.4, 0.24, 0.32]; foot = [0.82, 0.46, 0.32]
            case .night: ridge = [0.025, 0.045, 0.085]; foot = [0.06, 0.105, 0.175]
            }
            func plain(_ rgb: SIMD3<Double>) -> UIColor {
                let rgb = cloud.map { simd_mix(rgb, $0, SIMD3(repeating: sim.sea.sky == .overcast ? 0.6 : 0.85)) } ?? rgb
                return UIColor(red: rgb.x, green: rgb.y, blue: rgb.z, alpha: 1)
            }
            var land = UnlitMaterial(applyPostProcessToneMap: false)
            if let texture = Self.fade(top: plain(ridge), bottom: plain(foot)) { land.color = .init(tint: .white, texture: .init(texture)) }
            for island in islands { island.model?.materials = [land] }
            if sim.sea.sky == .fog, let cloud {
                for (i, sheet) in fogSheets.enumerated() {
                    var fog = UnlitMaterial(applyPostProcessToneMap: false)
                    fog.color = .init(tint: UIColor(red: cloud.x, green: cloud.y, blue: cloud.z, alpha: 1))
                    fog.blending = .transparent(opacity: .init(floatLiteral: 0.1 + 0.02 * Float(i)))
                    sheet.model?.materials = [fog]
                }
            }
            stars.isEnabled = sim.light == .night && cloud == nil
            let lit = sim.light != .day
            waterfront?.light(sim.light)
            lampLight.isEnabled = lit && ![.breakwater, .rocks].contains(sim.sea.place)
            lampLight.position = sim.sea.place.isAfloat ? [1.2, 3.6, -0.6] : [-1.5, 5.5, 3]
            lampLight.light.color = UIColor(red: 1, green: 0.96, blue: 0.84, alpha: 1)
            lampLight.light.intensity = sim.light == .night ? 60_000 : 30_000
            lampLight.light.attenuationRadius = 22
            let foamLook: (UIColor, Float) = switch sim.light {
            case .day: (.white, 0.75)
            case .dusk: (UIColor(red: 1, green: 0.9, blue: 0.84, alpha: 1), 0.95)
            case .night: (UIColor(red: 0.6, green: 0.7, blue: 0.85, alpha: 1), 0.55)
            }
            for line in foamLines { line.entity.model?.materials = [Self.foam(foamLook.0, foamLook.1)] }
            // The sea has little color of its own: deep water below, and over it whatever the sky is doing.
            seaMaterial = GameAssets.material(tint: color(top * 0.4), roughness: sim.sea.raining ? 0.18 : 0.07)     // drops break the mirror
            if let url = GameAssets.url("ripples.png"),
               let ripples = try? TextureResource.load(contentsOf: url, options: .init(semantic: .normal)) {
                seaMaterial.normal = .init(texture: .init(ripples))
            }
            farSeaMaterial = seaMaterial
            farSeaMaterial.textureCoordinateTransform.scale = [400, 400]
            sky = skylight
            fill.light.color = .init(red: 0.8, green: 0.88, blue: 1, alpha: 1)
            let glow = sim.light == .night ? 2.0 : (sim.light == .dusk ? 0.5 : 0)
            egi.dress(as: sim.egi, glow: sim.egi.glow * glow)
        }
    }

    private func updateEgi(at position: SIMD3<Float>, visible: Bool, dt: TimeInterval) {
        egi.root.isEnabled = visible
        let sinkSpeed = dt > 0 ? (sim.egiDepth - lastEgiDepth) / dt : 0
        lastEgiDepth = sim.egiDepth
        guard visible else { return }

        // Nose down on the fall, nose up on a jerk, tail up when resting on the sand.
        let pitch: Float
        switch sim.phase {
        case .ready, .charging: pitch = -1.4          // hanging from the tip, nose up
        case .flying: pitch = -0.3
        case .inWater where sim.onBottom: pitch = 0.5
        case .inWater where sim.reeling: pitch = -0.15
        case .inWater: pitch = Float(min(0.7, max(-0.9, 0.25 + sinkSpeed * 1.5)))
        default: pitch = 0.1 + 0.15 * Float(sin(time * 9))
        }
        egiPitch += (pitch - egiPitch) * Float(min(1, 7 * dt))
        egi.root.position = position
        // The nose (+z in the lure's own space) points back at the angler.
        let hangs = sim.phase == .ready || sim.phase == .charging || (sim.phase == .flying && launch == nil)
        egi.root.orientation = simd_quatf(angle: hangs ? -Float(dangle.angle) : 0, axis: [1, 0, 0])     // in line with the line
            * simd_quatf(angle: egiPitch, axis: [0, 0, 1]) * simd_quatf(angle: -.pi / 2, axis: [0, 1, 0])
    }

    /// The line from the lure's nose toward the rod tip; it bellies when the lure rests.
    private func updateLine(visible: Bool, eye: SIMD3<Float>, dt: TimeInterval) {
        for segment in lineSegments { segment.isEnabled = visible }
        guard visible else { return }
        let start = egi.root.convert(position: egi.lineEye, to: nil)
        let end = rodTip
        let length = simd_distance(start, end)
        let sag: Float
        switch sim.phase {
        case .inWater: sag = sim.onBottom ? 0.07 : (sim.reeling ? 0 : 0.02)
        case .fight: sag = 0.12 * Float(max(sim.slackDanger, min(1, sim.slack / 1.5)))
        default: sag = 0
        }
        lineSag += (sag - lineSag) * Float(min(1, 4 * dt))
        let control = (start + end) / 2 - SIMD3(0, lineSag * length, 0)
        func point(_ i: Int) -> SIMD3<Float> {
            // Shorter pieces near the lure, where the curve is on screen.
            let t = pow(Float(i) / Float(lineSegments.count), 2)
            return simd_mix(simd_mix(start, control, SIMD3(repeating: t)), simd_mix(control, end, SIMD3(repeating: t)),
                            SIMD3(repeating: t))
        }
        for (i, segment) in lineSegments.enumerated() {
            let a = point(i), b = point(i + 1)
            segment.position = (a + b) / 2
            segment.orientation = simd_quatf(from: [0, 0, 1], to: simd_normalize(b - a))
            // Thick enough to stay about a pixel wide however far away it is.
            let width = max(0.003, 0.0012 * simd_distance(segment.position, eye))
            segment.scale = SIMD3(width, width, simd_distance(a, b))
        }
    }

    // MARK: Squid

    private func updateSquids(egiPosition: SIMD3<Float>, lineOut: Bool, dt: TimeInterval) {
        var present = sim.squids
        if let hooked = sim.hooked { present.append(hooked) }

        for id in squids.keys where !present.contains(where: { $0.id == id }) {
            squids.removeValue(forKey: id)?.actor.root.removeFromParent()
        }
        lastHooked = sim.hooked?.id ?? lastHooked
        for squid in present {
            // Squid far from the camera are neither built nor animated.
            // A hooked squid stays on the lure wherever the fight takes it.
            let near = squid.id == sim.hooked?.id || abs(Float(squid.x) - focus.x) < 4.5
            guard near || squids[squid.id] != nil else { continue }
            let state = squids[squid.id] ?? makeSquid(squid)
            guard let state else { continue }
            state.actor.root.isEnabled = near
            if near {
                pose(state, as: squid, egiPosition: egiPosition, lineOut: lineOut, dt: dt)
            } else {
                state.placed = false
            }
        }
    }

    private func makeSquid(_ squid: Squid) -> SquidState? {
        guard let actor = makeActor(squid.species, weightKg: squid.weight) else { return nil }
        let state = SquidState(actor: actor, seed: Double(abs(squid.id.hashValue % 1000)) / 1000)
        squids[squid.id] = state
        anchor.addChild(actor.root)
        return state
    }

    private func pose(_ state: SquidState, as squid: Squid, egiPosition: SIMD3<Float>, lineOut: Bool, dt: TimeInterval) {
        let scale = state.actor.root.scale.x
        let isHooked = sim.hooked?.id == squid.id
        let isHolding = sim.phase == .bite && squid.x == sim.egiX && squid.depth == sim.egiDepth

        var manner: Manner
        var forward: SIMD3<Float>
        var position: SIMD3<Float>
        var quickness = 5.0

        if isHooked || isHolding {
            // The arms are on the lure, and the squid pulls away from the angler, mantle first.
            manner = isHooked ? .hooked : .holding
            if isHooked { manner.flush = sin(time * 2.3 + state.seed * 6) }
            let struggle = Float(sin(time * (isHooked ? 6 : 3) + state.seed * 6)) * (isHooked ? 0.25 : 0.1)
            forward = simd_normalize(SIMD3(-1, 0.12 + struggle, 0))
            let grip = Float(state.actor.grip) * scale
            position = egiPosition - forward * grip
            quickness = 14
        } else {
            // Idle squid hang back from the lure's lane and come into it as they close in.
            var center = SIMD3<Float>(Float(squid.x), -Float(squid.depth), 0)
            let toEgi = egiPosition - center
            let gap = lineOut ? simd_length(toEgi) : .infinity
            center.z = -Float(0.3 + 0.9 * state.seed) * min(1, max(0, gap - 0.8))
            center.y += 0.03 * Float(sin(time * 0.8 + state.seed * 6))
            let heading = SIMD3<Float>(state.seed < 0.5 ? -1 : 1, 0.05, 0)

            switch squid.mode {
            case .following:
                manner = .following
                manner.flush = 0.3 + 0.7 * squid.interest
                forward = simd_normalize(egiPosition - center)
                // A touch: a quick reach at the lure with the arms opening.
                let sinceTouch = (Squid.punchRest - squid.touchCooldown) / 0.35
                if squid.touchCooldown > 0, sinceTouch < 1 {
                    let lunge = Float(sin(Double.pi * sinceTouch))
                    center += forward * 0.3 * lunge
                    manner.armSpread += 0.5 * Double(lunge)
                    quickness = 12
                }
            case .spooked:
                manner = .spooked
                forward = gap.isFinite ? simd_normalize(egiPosition - center) : heading
            case .idle:
                manner = .idle
                forward = heading
            }
            center.y = max(center.y, bed(center.x, center.z) + 0.12)
            position = center - forward * Float(state.actor.centerZ) * scale
        }

        if state.placed {
            state.position += (position - state.position) * Float(min(1, quickness * dt))
            state.forward = simd_normalize(state.forward + (forward - state.forward) * Float(min(1, 6 * dt)))
            state.manner.ease(toward: manner, min(1, 6 * dt))
        } else {
            state.position = position
            state.forward = forward
            state.manner = manner
            state.placed = true
        }
        draw(state, up: [0, 1, 0], dt: dt, always: isHooked || isHolding)
    }

    /// Put the squid where its state says and rebuild its body for this frame. `up` is where its back faces.
    private func draw(_ state: SquidState, up: SIMD3<Float>, dt: TimeInterval, always: Bool) {
        let root = state.actor.root
        // From above, the sea is a mirror: what swims under it is neither shaped nor drawn until it comes up to the surface.
        // Shaping a squid is the heaviest thing a frame does.
        guard underwater || state.position.y > -0.6 else {
            root.isEnabled = false
            state.shaped = false
            return
        }
        let right = simd_normalize(simd_cross(up, state.forward))
        root.position = state.position
        root.orientation = simd_quatf(simd_float3x3(right, simd_cross(state.forward, right), state.forward))

        state.finPhase += state.manner.finSpeed * dt
        state.breathPhase += state.manner.breathRate * dt
        // It is moved every frame and reshaped every other one, half of them on each: fins and arms are slow, and the
        // eye cannot tell thirty shapes a second from sixty. The one on the line or held up is always reshaped.
        guard always || !state.shaped || (frame + (state.seed < 0.5 ? 0 : 1)) % 2 == 0 else { return }
        state.shaped = true
        var pose = SquidPose()
        pose.time = time + state.seed * 10
        pose.breath = state.manner.breathAmp * sin(state.breathPhase)
        pose.finPhase = state.finPhase
        pose.finAmp = state.manner.finAmp
        pose.armWave = state.manner.armWave
        pose.armSpread = state.manner.armSpread
        pose.armCurl = state.manner.armCurl
        state.actor.update(pose: pose, flush: state.manner.flush)
    }
}
