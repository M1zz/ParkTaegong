import Combine
import RealityKit
import SwiftUI
import UIKit

/// The four places gear goes. Each knows how to show, name, and tune what the angler has on.
enum GearSlot: String, CaseIterable, Identifiable {
    case egi, rod, reel, line
    var id: String { rawValue }
    var label: String { self == .egi ? "루어" : self == .rod ? "로드" : self == .reel ? "릴" : "라인" }

    func picture(_ sim: EgingSimulation) -> GearPicture.Item {
        switch self {
        case .egi: .egi(sim.egi)
        case .rod: .rod(sim.rod)
        case .reel: .reel(sim.reel)
        case .line: .line(sim.line)
        }
    }

    func name(_ sim: EgingSimulation) -> String {
        switch self {
        case .egi: sim.egi.name.localized
        case .rod: sim.rod.name.localized
        case .reel: sim.reel.name.localized
        case .line: String(format: "PE %.1f호".localized, sim.line.pe)
        }
    }

    func spec(_ sim: EgingSimulation) -> String {
        switch self {
        case .egi: sim.egi.specText
        case .rod: sim.rod.specText
        case .reel: sim.reel.specText
        case .line: sim.line.specText
        }
    }

    /// What the one tuning slider does, and what each end of it is.
    var tuning: (title: String, low: String, high: String) {
        let (title, low, high) = switch self {
        case .egi: ("무게 튜닝", "가볍게 · 느린 폴", "무겁게 · 빠른 폴")
        case .rod: ("초릿대 튜닝", "힘 있게", "예민하게")
        case .reel: ("드랙 와셔 튜닝", "강하게", "부드럽게")
        case .line: ("리더 튜닝", "가늘게 · 예민", "굵게 · 튼튼")
        }
        return (title.localized, low.localized, high.localized)
    }

    func tune(_ sim: EgingSimulation) -> Double {
        switch self {
        case .egi: sim.egi.tune
        case .rod: sim.rod.tune
        case .reel: sim.reel.tune
        case .line: sim.line.tune
        }
    }

    /// Tuning always starts again from the catalog item, so it never piles up.
    func setTune(_ tune: Double, _ sim: EgingSimulation) {
        switch self {
        case .egi: sim.egi = (GearCatalog.egis.first { $0.id == sim.egi.id } ?? sim.egi).tuned(tune)
        case .rod: sim.rod = (GearCatalog.rods.first { $0.id == sim.rod.id } ?? sim.rod).tuned(tune)
        case .reel:
            sim.reel = (GearCatalog.reels.first { $0.id == sim.reel.id } ?? sim.reel).tuned(tune)
            sim.drag = min(sim.drag, sim.reel.maxDrag)
        case .line: sim.line = (GearCatalog.lines.first { $0.id == sim.line.id } ?? sim.line).tuned(tune)
        }
    }

    /// Step to the next or previous item of this kind in the catalog.
    func step(_ by: Int, _ sim: EgingSimulation) {
        func next<Item: Identifiable>(_ items: [Item], after current: Item) -> Item where Item.ID == String {
            let index = items.firstIndex { $0.id == current.id } ?? 0
            return items[(index + by + items.count) % items.count]
        }
        switch self {
        case .egi: sim.egi = next(GearCatalog.egis.filter(sim.owns), after: sim.egi)
        case .rod: sim.rod = next(GearCatalog.rods.filter(sim.owns), after: sim.rod)
        case .reel:
            sim.reel = next(GearCatalog.reels.filter(sim.owns), after: sim.reel)
            sim.drag = min(sim.drag, sim.reel.maxDrag)
        case .line: sim.line = next(GearCatalog.lines.filter(sim.owns), after: sim.line)
        }
    }
}

/// One piece of gear up close: turn it with a finger, step through the others, tune it.
struct GearDetailView: View {
    let sim: EgingSimulation
    let tally: EgiTally
    let slot: GearSlot

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                arrow("chevron.left") { slot.step(-1, sim) }
                GearModelView(item: slot.picture(sim))
                    .id(modelKey)   // a new model for a new item
                    .frame(height: 300)
                    .clipShape(RoundedRectangle(cornerRadius: 20))
                arrow("chevron.right") { slot.step(1, sim) }
            }
            VStack(spacing: 4) {
                Text(title)
                    .font(.headline)
                Text(slot.spec(sim))
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
                if case .egi = slot {
                    Text(tally.summary(of: sim.egi))
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .padding(.top, 4)
                    if sim.isWeary(of: sim.egi) {
                        Text("다들 질려 함")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.orange)
                    }
                }
            }
            if case .reel = slot {
                @Bindable var sim = sim
                // How hard the line is held before the reel gives some. Set here, not on the water.
                VStack(alignment: .leading, spacing: 8) {
                    Text(String(format: "드랙 %.1fkg".localized, sim.drag))
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                    Slider(value: $sim.drag, in: 0.3...sim.reel.maxDrag)
                        .tint(.teal)
                        .accessibilityLabel(String(format: "드랙 %.1fkg".localized, sim.drag))
                    HStack {
                        Text("잘 풀림")
                        Spacer()
                        Text("꽉 잡음")
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                .padding(16)
                .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16))
            }
            VStack(spacing: 8) {
                HStack {
                    Text(slot.tuning.title)
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    Button("기본값") { slot.setTune(0, sim) }
                        .font(.caption)
                        .disabled(slot.tune(sim) == 0)
                }
                Slider(value: Binding(get: { slot.tune(sim) }, set: { slot.setTune($0, sim) }), in: -1...1, step: 0.25)
                    .tint(.teal)
                HStack {
                    Text(slot.tuning.low)
                    Spacer()
                    Text(slot.tuning.high)
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            .padding(16)
            .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 16))
            Spacer()
        }
        .padding(16)
        .navigationBarTitleDisplayMode(.inline)
    }

    private var title: String {
        if let called = sim.nickname(of: slot.picture(sim).ware) { return called }
        if case .egi = slot { return "\(sim.egi.name.localized) · \(sim.egi.colorLabel.localized)" }
        if case .line = slot { return "\(sim.line.name.localized) \(slot.name(sim))" }
        return slot.name(sim)
    }

    /// The model only changes with the item, not with its tuning.
    private var modelKey: String {
        switch slot {
        case .egi: sim.egi.id
        case .rod: sim.rod.id
        case .reel: sim.reel.id
        case .line: sim.line.id
        }
    }

    private func arrow(_ systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.title3.weight(.semibold))
                .frame(width: 30, height: 60)
        }
    }
}

/// A piece of gear in 3D on a slow turntable. Drag to turn it.
struct GearModelView: UIViewRepresentable {
    let item: GearPicture.Item

    func makeCoordinator() -> GearRenderer { GearRenderer() }

    func makeUIView(context: Context) -> ARView {
        let view = ModelView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
        view.environment.background = .color(UIColor(red: 0.1, green: 0.14, blue: 0.2, alpha: 1))
        context.coordinator.attach(to: view, model: GearModel.entity(for: item), radius: item.closeUp)
        return view
    }

    func updateUIView(_ uiView: ARView, context: Context) {}

    static func dismantleUIView(_ uiView: ARView, coordinator: GearRenderer) {
        coordinator.detach()
    }
}

@MainActor
final class GearRenderer: NSObject {
    private let turntable = Entity()
    private var updates: (any Cancellable)?
    private var yaw = 1.2
    private var tilt = 0.25
    private var dragging = false

    func attach(to view: ARView, model: Entity, radius: Float) {
        turntable.addChild(GearModel.fitted(model, radius: radius))
        view.scene.addAnchor(GearModel.studio(around: turntable))
        view.addGestureRecognizer(UIPanGestureRecognizer(target: self, action: #selector(pan(_:))))
        updates = view.scene.subscribe(to: SceneEvents.Update.self) { [weak self] event in
            self?.update(event.deltaTime)
        }
        update(0)
    }

    func detach() {
        updates?.cancel()
        updates = nil
    }

    @objc private func pan(_ gesture: UIPanGestureRecognizer) {
        let move = gesture.translation(in: gesture.view)
        gesture.setTranslation(.zero, in: gesture.view)
        yaw += Double(move.x) * 0.012
        tilt = min(1.3, max(-1.3, tilt + Double(move.y) * 0.008))
        dragging = gesture.state == .began || gesture.state == .changed
    }

    private func update(_ dt: TimeInterval) {
        if !dragging { yaw += dt * 0.5 }
        turntable.orientation = simd_quatf(angle: Float(tilt), axis: [1, 0, 0])
            * simd_quatf(angle: Float(yaw), axis: [0, 1, 0])
    }
}

/// The gear as simple solids, in meters. The egi is the same model the game fishes with.
@MainActor
enum GearModel {
    static func entity(for item: GearPicture.Item) -> Entity {
        switch item {
        case .egi(let egi):
            let actor = EgiActor()
            actor.dress(as: egi, glow: 0.4 * egi.glow)
            return actor.root
        case .rod(let rod): return self.rod(rod)
        case .reel(let reel): return self.reel(reel).root
        case .line(let line): return self.line(line)
        case .kit(let kit): return self.kit(kit)
        }
    }

    private static func box(_ size: SIMD3<Float>, at: SIMD3<Float>, round: Float, _ material: any RealityKit.Material) -> ModelEntity {
        let box = ModelEntity(mesh: .generateBox(size: size, cornerRadius: round), materials: [material])
        box.position = at
        return box
    }

    private static func kit(_ kit: Extra) -> Entity {
        let root = Entity(), tint = GameAssets.material(tint: kit.tint.ui, roughness: 0.4)
        let pale = GameAssets.material(tint: UIColor(white: 0.93, alpha: 1), roughness: 0.4)
        switch kit.id {
        case "net-short", "net-long":
            // A hoop with a bag of netting under it, on a pole that slides out.
            let long = kit.id == "net-long" ? 1.1 : 0.55, r = 0.2
            func hoop(_ u: Double, _ deep: Double) -> SIMD3<Double> {
                let wide = r * (1 - 0.55 * deep * deep)
                return SIMD3(wide * cos(u), -0.26 * deep, wide * 1.15 * sin(u))
            }
            let rim: [SIMD3<Double>] = (0...32).map { hoop(Double($0) / 32 * 2 * .pi, 0) }
            root.addChild(wire(rim, 0.006, tint))
            var cords: [MeshGeometry] = []
            for way in [-1.0, 1.0] {
                for i in 0..<18 {
                    let start = Double(i) / 18 * 2 * .pi
                    let cord: [SIMD3<Double>] = (0...10).map { hoop(start + way * Double($0) * 0.09, Double($0) / 10) }
                    cords.append(.tube(cord, sides: 4) { _ in 0.0014 })
                }
            }
            root.addChild(ModelEntity(.merged(cords), material: pale))
            root.addChild(bar([0, 0, 0.22], [0, 0, 0.26], 0.014, metal))
            root.addChild(bar([0, 0, 0.25], [0, 0, 0.25 + long], 0.009, 0.013, dark))
            root.addChild(bar([0, 0, 0.17 + long], [0, 0, 0.26 + long], 0.016, tint))
            root.orientation = simd_quatf(angle: .pi / 2, axis: [0, 1, 0])
        case "lamp":
            var light = GameAssets.material(tint: kit.tint.ui, roughness: 0.2)
            light.emissiveColor = .init(color: kit.tint.ui)
            light.emissiveIntensity = 2.5
            root.addChild(box([0.2, 0.13, 0.04], at: [0, 0.2, 0], round: 0.01, dark))
            root.addChild(box([0.18, 0.11, 0.01], at: [0, 0.2, 0.019], round: 0.005, light))
            root.addChild(bar([0, 0.02, 0], [0, 0.15, 0], 0.007, metal))
            for angle in [0.4, 2.5, 4.6] { root.addChild(bar([0, 0.06, 0], [0.1 * cos(angle), -0.09, 0.1 * sin(angle)], 0.006, 0.005, metal)) }
        case "box-small", "box-large":
            let size: Float = kit.id == "box-large" ? 1.25 : 1
            root.addChild(box([0.3 * size, 0.17, 0.19], at: .zero, round: 0.02, kit.id == "box-large" ? tint : pale))
            root.addChild(box([0.31 * size, 0.045, 0.2], at: [0, 0.1, 0], round: 0.015, kit.id == "box-large" ? GameAssets.material(tint: UIColor(red: 0.2, green: 0.45, blue: 0.75, alpha: 1), roughness: 0.4) : tint))
            root.addChild(box([0.05, 0.05, 0.012], at: [0, 0.075, 0.102], round: 0.004, dark))
            let w = Double(0.155 * size)
            root.addChild(wire([SIMD3(-w, 0.06, 0), SIMD3(-w, 0.2, 0), SIMD3(w, 0.2, 0), SIMD3(w, 0.06, 0)], 0.008, dark))
        default:
            // A bucket of chum.
            root.addChild(bar([0, -0.08, 0], [0, 0.08, 0], 0.075, 0.1, pale))
            root.addChild(bar([0, 0.078, 0], [0, 0.09, 0], 0.103, dark))
            for i in 0..<26 {
                let angle = Double(i) * 2.4, r = 0.085 * (Double(i) / 26).squareRoot()
                let ball = ModelEntity(mesh: .generateSphere(radius: 0.017), materials: [tint])
                ball.position = [Float(r * cos(angle)), 0.092 + 0.016 * Float(1 - r / 0.085), Float(r * sin(angle))]
                root.addChild(ball)
            }
            let handle: [SIMD3<Double>] = (0...12).map { i in
                let angle = Double(i) / 12 * .pi
                return SIMD3(0.1 * cos(angle), 0.085 + 0.1 * sin(angle), 0)
            }
            root.addChild(wire(handle, 0.003, metal))
        }
        return root
    }

    /// Whatever its real size, the model is centered and made to fill the view.
    static func fitted(_ model: Entity, radius: Float = 0.24) -> Entity {
        let bounds = model.visualBounds(relativeTo: nil)
        let scale = radius / max(0.001, bounds.boundingRadius)
        let holder = Entity()
        model.scale *= SIMD3(repeating: scale)
        model.position = -bounds.center * scale
        holder.addChild(model)
        return holder
    }

    /// A camera and two lights looking at `subject`.
    static func studio(around subject: Entity) -> AnchorEntity {
        let anchor = AnchorEntity(world: .zero)
        anchor.addChild(subject)
        let camera = PerspectiveCamera()
        camera.camera.fieldOfViewInDegrees = 30
        camera.look(at: .zero, from: [0, 0.25, 0.95], relativeTo: nil)
        anchor.addChild(camera)
        for (from, intensity) in [(SIMD3<Float>(0.4, 1.0, 0.6), Float(2600)), (SIMD3<Float>(-0.6, 0.2, 0.5), Float(900))] {
            let light = DirectionalLight()
            light.light.intensity = intensity
            light.look(at: .zero, from: from, relativeTo: nil)
            anchor.addChild(light)
        }
        return anchor
    }

    private static let metal = GameAssets.material(tint: UIColor(white: 0.8, alpha: 1), roughness: 0.25, metallic: 0.9)
    private static let dark = GameAssets.material(tint: UIColor(white: 0.12, alpha: 1), roughness: 0.4, metallic: 0.3)
    private static let braid = GameAssets.material(tint: UIColor(red: 0.6, green: 0.95, blue: 0.3, alpha: 1), roughness: 0.9)

    private static func paint(_ color: UIColor, metallic: Float = 0.6) -> PhysicallyBasedMaterial {
        GameAssets.material(tint: color, roughness: 0.3, metallic: metallic)
    }

    /// A closed round bar from `a` to `b`, `r0` thick at one end and `r1` at the other.
    private static func bar(_ a: SIMD3<Double>, _ b: SIMD3<Double>, _ r0: Double, _ r1: Double,
                            _ material: any RealityKit.Material) -> ModelEntity {
        let step = simd_normalize(b - a) * 1e-5, radii = [0, r0, r1, 0]
        return ModelEntity(MeshGeometry.tube([a, a + step, b - step, b], sides: 24, radius: { radii[$0] },
                                             toward: abs(step.y) > abs(step.x) ? SIMD3(1, 0, 0) : SIMD3(0, 1, 0)),
                           material: material)
    }

    private static func bar(_ a: SIMD3<Double>, _ b: SIMD3<Double>, _ r: Double, _ material: any RealityKit.Material) -> ModelEntity {
        bar(a, b, r, r, material)
    }

    /// A thin wire along `points`.
    private static func wire(_ points: [SIMD3<Double>], _ radius: Double, _ material: any RealityKit.Material) -> ModelEntity {
        ModelEntity(MeshGeometry.tube(points, sides: 8, radius: { _ in radius }), material: material)
    }

    /// Grip, reel seat, a tapering blank, and guides that shrink toward the tip.
    /// Drawn several times thicker than life, or a rod this long would be a hair.
    private static func rod(_ rod: Rod) -> Entity {
        let root = Entity(), length = rod.lengthMeters, thick = 3.5, grade = rod.grade
        let cork = GameAssets.material(tint: UIColor(red: 0.72, green: 0.55, blue: 0.36, alpha: 1), roughness: 0.9)
        let foam = GameAssets.material(tint: UIColor(white: 0.16, alpha: 1), roughness: 0.95)
        let gold = paint(UIColor(red: 0.85, green: 0.68, blue: 0.3, alpha: 1), metallic: 0.95)
        let blank = paint(rod.finish.ui, metallic: grade == 0 ? 0.1 : 0.4)
        // The grip: one length of foam on a first rod; cork in two parts on a good one; on the best, cork with
        // trim rings and a seat of bare carbon.
        let grip = grade == 0 ? foam : cork
        root.addChild(bar([0, 0, 0], [0, 0, 0.3], 0.012 * thick, grip))
        root.addChild(bar([0, 0, 0.3], [0, 0, 0.42], 0.011 * thick, dark))
        root.addChild(bar([0, 0, 0.42], [0, 0, 0.5], 0.012 * thick, grip))
        if grade >= 1 { for z in [0.0, 0.3, 0.42, 0.5] { root.addChild(bar([0, 0, z - 0.004], [0, 0, z + 0.004], 0.0128 * thick, grade == 2 ? gold : metal)) } }
        if grade == 2 { root.addChild(bar([0, 0, 0.34], [0, 0, 0.38], 0.0114 * thick, paint(rod.finish.ui, metallic: 0.9))) }
        // The blank: thick and dull where glass is mixed in, thin where the carbon is good.
        let girth = [1.3, 1, 0.8][grade], butt = 0.0055 * thick * girth
        let tip = (rod.action == .fast ? 0.0008 : 0.0011) * thick * girth
        root.addChild(bar([0, 0, 0.5], [0, 0, length], butt, tip, blank))
        func shaft(_ z: Double) -> Double { butt + (tip - butt) * (z - 0.5) / (length - 0.5) }
        if grade == 2 {
            // Carbon tape wound crosswise up the butt, which keeps a thin blank from twisting.
            for turn in [1.0, -1.0] {
                let wrap = (0...60).map { k -> SIMD3<Double> in
                    let z = 0.52 + 0.5 * Double(k) / 60, angle = turn * Double(k) / 60 * 9 * 2 * .pi, r = shaft(z) * 1.04
                    return SIMD3(r * cos(angle), r * sin(angle), z)
                }
                root.addChild(wire(wrap, 0.0012, dark))
            }
        }
        // The guides: few, big and heavy-framed on a first rod; many, small and fine on the best, each whipped on in thread.
        let guides = [6, 8, 10][grade], frame = [0.004, 0.0025, 0.0016][grade]
        let steel = GameAssets.material(tint: UIColor(white: 0.55, alpha: 1), roughness: 0.6, metallic: 0.6)
        let titanium = paint(UIColor(red: 0.62, green: 0.6, blue: 0.56, alpha: 1), metallic: 0.95)
        for i in 0..<guides {
            let u = Double(i) / Double(guides - 1), z = 0.85 + (length - 0.86) * (1 - (1 - u) * (1 - u))
            let ring = (0.016 - 0.012 * u) * [2.0, 1.6, 1.25][grade]
            let circle = (0...16).map { k -> SIMD3<Double> in
                let angle = Double(k) / 16 * 2 * .pi
                return SIMD3(ring * cos(angle), -shaft(z) - ring + ring * sin(angle), z)
            }
            root.addChild(wire(circle, frame, grade == 0 ? steel : grade == 1 ? metal : titanium))
            if grade >= 1 {
                let thread = grade == 2 ? gold : paint(rod.finish.ui.withAlphaComponent(1), metallic: 0.2)
                root.addChild(bar([0, 0, z - 0.012], [0, 0, z + 0.012], shaft(z) * 1.25, thread))
            }
        }
        // Lying across the view rather than pointing into it.
        root.orientation = simd_quatf(angle: .pi / 2, axis: [0, 1, 0])
        return root
    }

    /// A reel with what turns on it: the handle about x, the rotor with its bail about z, and the spool that rides along z.
    @MainActor struct ReelParts {
        let root = Entity(), handle = Entity(), rotor = Entity(), bail = Entity(), spool = Entity()
    }

    /// A spinning reel: foot, body, rotor and bail, spool with line on it, handle.
    static func reel(_ reel: Reel) -> ReelParts {
        let parts = ReelParts(), root = parts.root
        for part in [parts.handle, parts.rotor, parts.spool] { root.addChild(part) }
        let grade = reel.grade, gold = paint(UIColor(red: 0.85, green: 0.68, blue: 0.3, alpha: 1), metallic: 0.95)
        // Moulded resin has no shine to it; machined metal has.
        let accent = paint(reel.finish.ui, metallic: grade == 0 ? 0.15 : 0.6)
        let shell = grade == 0 ? GameAssets.material(tint: reel.shell.ui, roughness: 0.75, metallic: 0.05) : paint(reel.shell.ui, metallic: grade == 2 ? 0.95 : 0.8)
        let body = ModelEntity(mesh: .generateSphere(radius: 0.03), materials: [shell])
        body.scale = [0.42, 0.86, 1.02]
        root.addChild(body)
        // The gear housing is a drum across the body, closed by a plate on each side; behind it the body tapers to a cap.
        root.addChild(bar([-0.015, 0, 0], [0.015, 0, 0], 0.0245, dark))
        for side in [-1.0, 1.0] { root.addChild(bar([0.015 * side, 0, 0], [0.0185 * side, 0, 0], 0.0225, 0.019, shell)) }
        root.addChild(bar([0.0185, 0, 0], [0.0215, 0, 0], 0.0095, accent))
        root.addChild(bar([0, -0.001, -0.018], [0, -0.001, -0.037], 0.0165, 0.009, dark))
        root.addChild(bar([0, 0.02, 0], [0, 0.078, 0.004], 0.008, 0.006, metal))
        root.addChild(bar([0, 0.08, -0.05], [0, 0.08, 0.05], 0.007, metal))
        parts.rotor.addChild(bar([0, 0, 0.026], [0, 0, 0.056], 0.031, 0.029, dark))
        for side in [-1.0, 1.0] {       // the arms that carry the bail round the spool
            parts.rotor.addChild(bar([0.03 * side, 0, 0.03], [0.036 * side, 0, 0.062], 0.006, 0.004, dark))
        }
        parts.spool.addChild(bar([0, 0, 0.056], [0, 0, 0.062], 0.027, accent))
        parts.spool.addChild(bar([0, 0, 0.062], [0, 0, 0.084], 0.0245, braid))
        parts.spool.addChild(bar([0, 0, 0.084], [0, 0, 0.09], 0.029, 0.027, accent))
        parts.spool.addChild(bar([0, 0, 0.09], [0, 0, 0.097], 0.014, 0.011, grade == 2 ? gold : metal))
        if grade >= 1 { parts.spool.addChild(bar([0, 0, 0.0895], [0, 0, 0.0905], 0.0295, grade == 2 ? gold : metal)) }     // a hard lip the line slides off
        if grade == 2 {
            // The spool's skirt drilled through, to take weight off what has to start and stop.
            for k in 0..<12 {
                let angle = Double(k) / 12 * 2 * .pi
                let hole = ModelEntity(mesh: .generateSphere(radius: 0.0032), materials: [dark])
                hole.position = SIMD3<Float>(Float(0.0268 * cos(angle)), Float(0.0268 * sin(angle)), 0.059)
                parts.spool.addChild(hole)
            }
            parts.rotor.addChild(bar([0, 0, 0.0255], [0, 0, 0.027], 0.0315, gold))
        }
        let bail = (0...20).map { k -> SIMD3<Double> in
            let angle = Double(k) / 20 * .pi
            return SIMD3(0.036 * cos(angle), 0.01 * sin(angle), 0.06 * sin(angle))
        }
        parts.bail.addChild(wire(bail, [0.0024, 0.0016, 0.0013][grade], metal))      // on its hinge, so it can be flipped open
        parts.bail.position.z = 0.05
        parts.rotor.addChild(parts.bail)
        parts.handle.addChild(bar([0.012, 0, 0], [0.042, 0, 0], 0.0045, metal))
        // A stamped plate of a handle on a first reel; a slim arm on a good one, of carbon on the best.
        parts.handle.addChild(bar([0.042, 0.007, 0], [0.042, -0.058, 0], [0.007, 0.0052, 0.004][grade], [0.006, 0.003, 0.0026][grade], grade == 2 ? dark : metal))
        parts.handle.addChild(bar([0.044, -0.058, 0], [0.068, -0.058, 0], 0.0075, 0.0098, dark))
        parts.handle.addChild(bar([0.068, -0.058, 0], [0.0695, -0.058, 0], 0.0085, accent))
        if reel.maxDrag >= 6 {      // made to be leaned on: a round knob that fills the palm
            let knob = ModelEntity(mesh: .generateSphere(radius: 0.0155), materials: [accent])
            knob.position = [0.06, -0.058, 0]
            parts.handle.addChild(knob)
        }
        return parts
    }

    static let seatHeight: Float = 0.089     // of the rod's middle above the reel's

    /// The reel on the grip of a rod: the seat, the foregrip ahead of it and the long handle behind. The blank is drawn by the scene.
    static func mountedReel(_ reel: Reel) -> ReelParts {
        let parts = self.reel(reel), y = Double(seatHeight)
        let foam = GameAssets.material(tint: UIColor(white: 0.07, alpha: 1), roughness: 0.95)
        let ring = paint(UIColor(white: 0.7, alpha: 1), metallic: 0.9)
        parts.root.addChild(bar([0, y, -0.34], [0, y, -0.31], 0.014, 0.0125, foam))
        parts.root.addChild(bar([0, y, -0.31], [0, y, -0.058], 0.0095, 0.0115, foam))
        parts.root.addChild(bar([0, y, -0.058], [0, y, 0.058], 0.0105, dark))
        for z in [-0.06, 0.054, 0.13] { parts.root.addChild(bar([0, y, z], [0, y, z + 0.005], 0.0128, ring)) }
        parts.root.addChild(bar([0, y, 0.058], [0, y, 0.13], 0.0125, 0.0105, foam))
        return parts
    }

    /// One of the rings along a rod that the line runs through, hanging from a short leg. Its top is at the origin, down is -y.
    static func guide(_ size: Double) -> Entity {
        let root = Entity()
        let ring = (0...16).map { k -> SIMD3<Double> in
            let angle = Double(k) / 16 * 2 * .pi
            return SIMD3(size * sin(angle), -1.6 * size + size * cos(angle), 0)
        }
        root.addChild(wire(ring, max(0.0009, size * 0.12), metal))
        root.addChild(wire([SIMD3(0, 0, 0), SIMD3(0, -0.6 * size, 0)], max(0.0009, size * 0.12), metal))
        return root
    }

    /// A spool of braid; a heavier line fills more of it.
    private static func line(_ line: Line) -> Entity {
        let root = Entity()
        let plastic = GameAssets.material(tint: UIColor(white: 0.2, alpha: 1), roughness: 0.5)
        root.addChild(bar([0, 0, -0.013], [0, 0, -0.01], 0.04, plastic))
        root.addChild(bar([0, 0, 0.01], [0, 0, 0.013], 0.04, plastic))
        root.addChild(bar([0, 0, -0.01], [0, 0, 0.01], 0.016 + 0.022 * min(1, line.pe), GameAssets.material(tint: line.dye.ui, roughness: 0.9)))
        root.addChild(bar([0, 0, -0.015], [0, 0, 0.015], 0.008, metal))
        return root
    }
}

extension GearPicture.Item: Hashable {
    static func == (a: Self, b: Self) -> Bool { a.key == b.key }
    func hash(into hasher: inout Hasher) { hasher.combine(key) }
}

/// Thumbnails are photographs of the 3D models, taken once each and kept.
@MainActor
@Observable
final class GearThumbnails {
    static let shared = GearThumbnails()
    private(set) var images: [String: UIImage] = [:]

    fileprivate func keep(_ image: UIImage, for key: String) { images[key] = image }
}

extension GearPicture.Item {
    /// One name per model: tuning does not change how a thing looks.
    var key: String {
        switch self {
        case .egi(let egi): "egi." + egi.id + (egi.legs ? "+legs" : "")
        case .rod(let rod): "rod." + rod.id
        case .reel(let reel): "reel." + reel.id
        case .line(let line): "line." + line.id
        case .kit(let kit): "kit." + kit.id
        }
    }

    /// How large it stands on the turntable. Long, low things have the width of the view to turn in.
    fileprivate var closeUp: Float {
        switch self {
        case .egi: 0.31
        case .rod: 0.36
        case .reel, .line, .kit: 0.24
        }
    }

    /// How each kind of gear is photographed: turn, tilt, and how large. Long things are shot closer,
    /// and the rod from its grip end, so it does not come out as a hair.
    fileprivate var pose: (yaw: Float, tilt: Float, size: Float) {
        switch self {
        case .egi: (1.25, 0.15, 0.33)
        case .rod: (1.2, 0.3, 0.42)
        case .reel: (0.75, 0.15, 0.23)
        case .line: (0.6, 0.3, 0.27)
        case .kit: (0.6, 0.3, 0.28)
        }
    }
}

/// A small 3D view kept out of sight behind the gear list. It photographs every model in the catalog, one at a time.
struct GearDarkroom: UIViewRepresentable {
    func makeCoordinator() -> Photographer { Photographer() }

    func makeUIView(context: Context) -> ARView {
        let view = ModelView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
        view.environment.background = .color(UIColor(red: 0.13, green: 0.17, blue: 0.22, alpha: 1))
        context.coordinator.start(in: view)
        return view
    }

    func updateUIView(_ uiView: ARView, context: Context) {}

    static func dismantleUIView(_ uiView: ARView, coordinator: Photographer) {
        coordinator.stop()
    }

    @MainActor
    final class Photographer {
        private var waiting: [GearPicture.Item] = []
        private var current: GearPicture.Item?
        private let stage = Entity()
        private var done: [Entity] = []       // hidden, until the renderer is surely through with them
        private var frames = 0
        private var updates: (any Cancellable)?
        private weak var view: ARView?

        func start(in view: ARView) {
            self.view = view
            // What each shelf of the shop shows first is taken first.
            let shelves = [GearCatalog.egis.filter { $0.kind == .egi }.map(GearPicture.Item.egi), GearCatalog.egis.filter { $0.kind != .egi }.map(GearPicture.Item.egi),
                           GearCatalog.kits.map(GearPicture.Item.kit), GearCatalog.rods.map(GearPicture.Item.rod),
                           GearCatalog.reels.map(GearPicture.Item.reel), GearCatalog.lines.map(GearPicture.Item.line)]
            waiting = (shelves.flatMap { $0.prefix(6) } + shelves.flatMap { $0.dropFirst(6) }).filter { GearThumbnails.shared.images[$0.key] == nil }
            view.scene.addAnchor(GearModel.studio(around: stage))
            updates = view.scene.subscribe(to: SceneEvents.Update.self) { [weak self] _ in self?.frame() }
            next()
        }

        func stop() {
            updates?.cancel()
            updates = nil
        }

        private func next() {
            // Taken away while a frame is still being drawn, a model brings the renderer down.
            done += stage.children.filter(\.isEnabled)
            done.forEach { $0.isEnabled = false }
            if done.count > 3 { done.removeFirst().removeFromParent() }
            current = waiting.isEmpty ? nil : waiting.removeFirst()
            frames = 0
            guard let current else { return stop() }
            stage.addChild(GearModel.fitted(GearModel.entity(for: current), radius: current.pose.size))
            stage.orientation = simd_quatf(angle: current.pose.tilt, axis: [1, 0, 0]) * simd_quatf(angle: current.pose.yaw, axis: [0, 1, 0])
        }

        /// A model needs a few frames on the stage before it is really drawn.
        private func frame() {
            frames += 1
            guard frames == 4, let current, let view, view.bounds.width > 0 else { return }
            view.snapshot(saveToHDR: false) { [weak self] image in
                if let image { GearThumbnails.shared.keep(image, for: current.key) }
                self?.next()
            }
        }
    }
}
