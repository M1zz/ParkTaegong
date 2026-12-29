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
        case .egi: return .egi(sim.egi)
        case .rod: return .rod(sim.rod)
        case .reel:
            var reel = sim.reel
            reel.handle = sim.handle
            return .reel(reel)
        case .line: return .line(sim.line)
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
    var purse: Purse?

    var body: some View {
        ScrollView { content }.page("돌려 보고 튜닝".localized)
    }

    /// The handles that can go on the reel in place of its own: what each gives and takes, and what it costs the first time.
    private var handles: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("핸들 튜닝").font(.body.weight(.heavy))
            ForEach(Handle.all) { handle in
                let on = sim.handle.id == handle.id, owned = handle.price == 0 || sim.bought.contains(handle.id)
                let short = handle.price - (purse?.money ?? 0)
                Button { withAnimation { purse?.fit(handle, for: sim) } } label: {
                    HStack(alignment: .top, spacing: 10) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(handle.name.localized).font(.body.weight(.heavy)).foregroundStyle(.white)
                            Text(handle.note.localized).font(.body).foregroundStyle(.white.opacity(0.75))
                                .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                        }
                        Spacer(minLength: 0)
                        Text(on ? "쓰는 중".localized : owned ? "달기".localized : handle.price.won)
                            .font(.body.weight(.heavy).monospacedDigit()).foregroundStyle(on ? Board.gold : .white)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(Chunky(color: on ? Color(red: 0.1, green: 0.42, blue: 0.5) : Color(red: 0.14, green: 0.22, blue: 0.32)))
                .disabled(purse == nil || on || (!owned && short > 0))
            }
        }
        .padding(16)
        .background(Board.row, in: RoundedRectangle(cornerRadius: 16))
    }

    private var content: some View {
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
                    .font(.title3.weight(.heavy))
                Text(slot.spec(sim))
                    .font(.body.monospacedDigit())
                    .foregroundStyle(.secondary)
                if case .egi = slot {
                    Text(tally.summary(of: sim.egi))
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .padding(.top, 4)
                    if sim.isWeary(of: sim.egi) {
                        Text("다들 질려 함")
                            .font(.body.weight(.semibold))
                            .foregroundStyle(.orange)
                    }
                }
            }
            if case .reel = slot {
                @Bindable var sim = sim
                // How hard the line is held before the reel gives some. Set here, not on the water.
                VStack(alignment: .leading, spacing: 10) {
                    Text(String(format: "드랙 %.1fkg".localized, sim.drag))
                        .font(.body.weight(.heavy).monospacedDigit())
                    Notches(value: $sim.drag, range: 0.3...sim.reel.maxDrag, step: 0.1, low: "잘 풀림".localized, high: "꽉 잡음".localized)
                        .accessibilityLabel(String(format: "드랙 %.1fkg".localized, sim.drag))
                }
                .padding(16)
                .background(Board.row, in: RoundedRectangle(cornerRadius: 16))
            }
            VStack(spacing: 10) {
                HStack {
                    Text(slot.tuning.title)
                        .font(.body.weight(.heavy))
                    Spacer()
                    Button { slot.setTune(0, sim) } label: {
                        Text("기본값").font(.body.weight(.heavy)).foregroundStyle(.white).padding(.horizontal, 14).frame(height: 34)
                    }
                    .buttonStyle(Chunky(color: Color(red: 0.22, green: 0.26, blue: 0.32), isRound: true))
                    .disabled(slot.tune(sim) == 0)
                    .opacity(slot.tune(sim) == 0 ? 0.4 : 1)
                }
                Notches(value: Binding(get: { slot.tune(sim) }, set: { slot.setTune($0, sim) }), range: -1...1, step: 0.25,
                        low: slot.tuning.low, high: slot.tuning.high)
                    .accessibilityLabel(slot.tuning.title)
            }
            .padding(16)
            .background(Board.row, in: RoundedRectangle(cornerRadius: 16))
            if case .reel = slot { handles }
        }
        .padding(16)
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
        case .reel: sim.reel.id + sim.handle.id
        case .line: sim.line.id
        }
    }

    private func arrow(_ systemImage: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: systemImage)
                .font(.system(size: 16, weight: .black)).foregroundStyle(.white)
                .frame(width: 34, height: 56)
        }
        .buttonStyle(Chunky(color: Color(red: 0.1, green: 0.42, blue: 0.5)))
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
        case GearCatalog.rematch:
            // A charm in its cloth pouch: a pale slip down the front, drawn shut at the neck, on a looped cord.
            root.addChild(box([0.15, 0.22, 0.03], at: .zero, round: 0.012, tint))
            root.addChild(box([0.055, 0.13, 0.004], at: [0, -0.01, 0.015], round: 0.002, pale))
            root.addChild(box([0.1, 0.022, 0.036], at: [0, 0.09, 0], round: 0.008, pale))
            let cord: [SIMD3<Double>] = (0...16).map { i in
                let angle = Double(i) / 16 * 2 * .pi
                return SIMD3(0.035 * sin(angle), 0.165 - 0.055 * cos(angle), 0)
            }
            root.addChild(wire(cord, 0.004, pale))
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

    private static let gold = paint(UIColor(red: 0.85, green: 0.68, blue: 0.3, alpha: 1), metallic: 0.95)
    private static let carbon = GameAssets.material(tint: UIColor(white: 0.05, alpha: 1), roughness: 0.18, metallic: 0.7)

    /// Small round studs in a ring about z, for a knurled edge or a row of screws.
    private static func studs(_ count: Int, radius: Double, at centre: SIMD3<Double>, around axis: Int = 2, size: Float,
                              _ material: any RealityKit.Material, on parent: Entity) {
        for k in 0..<count {
            let angle = Double(k) / Double(count) * 2 * .pi, u = radius * cos(angle), v = radius * sin(angle)
            let stud = ModelEntity(mesh: .generateSphere(radius: size), materials: [material])
            stud.position = SIMD3<Float>(centre + (axis == 0 ? SIMD3(0, u, v) : SIMD3(u, v, 0)))
            parent.addChild(stud)
        }
    }

    /// A rod as rods are really made, which is not alike from the cheap to the dear. A first rod is paint and foam:
    /// a thick bright blank, a few heavy guides on two feet, a grip of foam from end to end. A good one is carbon
    /// and cork, in two parts with the blank bare between. The best shows nothing it does not need: raw dark
    /// carbon crossed with tape, small fine guides standing off on one foot, a hollow carbon grip, and its colour
    /// only in the thread. Drawn several times thicker than life, or a rod this long would be a hair.
    private static func rod(_ rod: Rod) -> Entity {
        let root = Entity(), length = rod.lengthMeters, thick = 3.5, grade = rod.grade
        let cork = GameAssets.material(tint: UIColor(red: 0.72, green: 0.55, blue: 0.36, alpha: 1), roughness: 0.9)
        let foam = GameAssets.material(tint: UIColor(white: 0.16, alpha: 1), roughness: 0.95)
        let colour = paint(rod.finish.ui, metallic: grade == 0 ? 0.1 : 0.6)
        let blank = grade == 2 ? GameAssets.material(tint: UIColor(white: 0.08, alpha: 1), roughness: 0.55, metallic: 0.3) : colour
        let trim = grade == 2 ? gold : metal
        // A light rod is a thin one and a heavy rod a stout one, whatever it cost.
        let girth = [1.3, 1, 0.8][grade] * [0.74, 0.84, 0.93, 1, 1.12, 1.26][rod.power], butt = 0.0055 * thick * girth
        let make = rod.make, cut = rod.cut
        // Its second colour, for the trim: the finish turned a third of the way round the wheel.
        let second = paint(self.second(of: rod), metallic: 0.5)
        let bright = GameAssets.material(tint: tipPaint(of: rod) ?? UIColor(white: 0.95, alpha: 1), roughness: 0.5)
        let tip = (rod.action == .fast ? 0.0008 : 0.0011) * thick * girth
        func shaft(_ z: Double) -> Double { butt + (tip - butt) * (max(0.5, z) - 0.5) / (length - 0.5) }
        func ring(_ z: Double, _ r: Double, _ material: any RealityKit.Material) { root.addChild(bar([0, 0, z - 0.004], [0, 0, z + 0.004], r, material)) }

        // The handle.
        switch grade {
        case 0:
            root.addChild(bar([0, 0, -0.012], [0, 0, 0], 0.013 * thick, dark))                  // a rubber cap
            root.addChild(bar([0, 0, 0], [0, 0, 0.3], 0.012 * thick, foam))
            root.addChild(bar([0, 0, 0.42], [0, 0, 0.5], 0.012 * thick, 0.009 * thick, foam))
        case 1:
            root.addChild(bar([0, 0, 0], [0, 0, 0.1], 0.0125 * thick, 0.0115 * thick, cork))    // split: the blank shows between
            root.addChild(bar([0, 0, 0.1], [0, 0, 0.2], 0.0065 * thick, blank))
            root.addChild(bar([0, 0, 0.2], [0, 0, 0.3], 0.011 * thick, 0.012 * thick, cork))
            root.addChild(bar([0, 0, 0.42], [0, 0, 0.47], 0.012 * thick, 0.008 * thick, cork))
            for z in [0.0, 0.1, 0.2, 0.3, 0.42] { ring(z, 0.0128 * thick * (z == 0.1 || z == 0.2 ? 0.92 : 1), metal) }
        default:
            // One hollow shell of carbon, flared to the palm: it weighs nothing and rings like a bell with every touch.
            root.addChild(bar([0, 0, 0], [0, 0, 0.07], 0.0138 * thick, 0.0122 * thick, carbon))
            root.addChild(bar([0, 0, 0.07], [0, 0, 0.3], 0.0122 * thick, 0.0098 * thick, carbon))
            root.addChild(bar([0, 0, 0.42], [0, 0, 0.44], 0.0108 * thick, 0.0075 * thick, carbon))
            ring(0, 0.0142 * thick, gold)
            ring(0.3, 0.0104 * thick, gold)
            ring(0.444, 0.0078 * thick, gold)
        }
        // The butt says what it is for. A surf rod is thrown with both hands and has a long butt to pull on; a boat
        // rod ends in a ball to sit against the belly; a light rod has no more than a knob.
        let grip: any RealityKit.Material = grade == 0 ? foam : grade == 1 ? cork : carbon
        switch make {
        case .surf:
            root.addChild(bar([0, 0, -0.16], [0, 0, 0], 0.0075 * thick, blank))
            root.addChild(bar([0, 0, -0.24], [0, 0, -0.16], 0.0125 * thick, 0.0115 * thick, grip))
            root.addChild(bar([0, 0, -0.252], [0, 0, -0.24], 0.0135 * thick, trim))
        case .boat:
            let ball = ModelEntity(mesh: .generateSphere(radius: Float(0.017 * thick)), materials: [dark])
            ball.position = [0, 0, Float(-0.012 * thick)]
            ball.scale = [1, 1, 0.8]
            root.addChild(ball)
            // And a trigger under the seat for the finger, since it is fished straight down and held all day.
            root.addChild(bar([0, -0.011 * thick, 0.33], [0, -0.03 * thick, 0.315], 0.0045 * thick, 0.003 * thick, dark))
        case .lightGame:
            root.addChild(bar([0, 0, -0.01], [0, 0, 0], 0.0105 * thick, 0.013 * thick, trim))
        case .shore:
            if cut % 2 == 0 { root.addChild(bar([0, 0, -0.014], [0, 0, 0], 0.0145 * thick, 0.013 * thick, second)) }
        }
        // A stout rod has a long foregrip for the other hand to lift with.
        if rod.power >= 4 { root.addChild(bar([0, 0, 0.47], [0, 0, 0.6], 0.0105 * thick, 0.0075 * thick, grip)) }
        // Above the grip, its maker's band: every rod its own.
        let from = rod.power >= 4 ? 0.62 : 0.52
        switch cut % 4 {
        case 0:
            root.addChild(bar([0, 0, from], [0, 0, from + 0.07], shaft(from) * 1.12, second))
            for z in [from, from + 0.07] { ring(z, shaft(from) * 1.22, trim) }
        case 1:
            for k in 0..<4 { ring(from + 0.018 * Double(k), shaft(from) * 1.18, k % 2 == 0 ? second : trim) }
        case 2:
            root.addChild(bar([0, 0, from], [0, 0, from + 0.03], shaft(from) * 1.12, second))
            root.addChild(bar([0, 0, from + 0.03], [0, 0, from + 0.11], shaft(from) * 1.08, bright))
            ring(from + 0.11, shaft(from) * 1.2, trim)
        default:
            // A spiral of thread up the butt.
            let spiral = (0...48).map { k -> SIMD3<Double> in
                let z = from + 0.12 * Double(k) / 48, angle = Double(k) / 48 * 7 * 2 * .pi, r = shaft(z) * 1.08
                return SIMD3(r * cos(angle), r * sin(angle), z)
            }
            root.addChild(wire(spiral, 0.0016, second))
        }
        // The seat the reel's foot slides into: its hoods, and the nut that screws down on them.
        root.addChild(bar([0, 0, 0.3], [0, 0, 0.42], (grade == 2 ? 0.0098 : 0.011) * thick, grade == 2 ? carbon : dark))
        root.addChild(bar([0, 0, 0.305], [0, 0, 0.325], 0.0118 * thick, dark))
        root.addChild(bar([0, 0, 0.392], [0, 0, 0.418], (grade == 0 ? 0.0135 : 0.0122) * thick, grade == 0 ? dark : colour))
        if grade >= 1 { studs(18, radius: 0.0122 * thick, at: [0, 0, 0.405], size: Float(0.0011 * thick), trim, on: root) }

        // The blank.
        root.addChild(bar([0, 0, 0.5], [0, 0, length], butt, tip, blank))
        if grade == 2 {
            // Carbon tape wound crosswise up the butt, which keeps a thin blank from twisting.
            for turn in [1.0, -1.0] {
                let wrap = (0...72).map { k -> SIMD3<Double> in
                    let z = 0.5 + 0.6 * Double(k) / 72, angle = turn * Double(k) / 72 * 11 * 2 * .pi, r = shaft(z) * 1.05
                    return SIMD3(r * cos(angle), r * sin(angle), z)
                }
                root.addChild(wire(wrap, 0.0011, carbon))
            }
        }
        // A tip made to be watched is painted to be seen: white on a light rod read by eye, orange on a boat rod
        // that nods over the rail when something sits on the lure.
        if make == .boat || make == .lightGame {
            let z = length - (make == .boat ? 0.3 : 0.2) * (length - 0.5)
            root.addChild(bar([0, 0, z], [0, 0, length - 0.02], shaft(z) * 1.06, tip * 1.06, bright))
            ring(z, shaft(z) * 1.25, second)
        }
        // Where its two halves join.
        let joint = 0.5 + (length - 0.5) * 0.5
        root.addChild(bar([0, 0, joint - 0.03], [0, 0, joint + 0.01], shaft(joint) * [1.6, 1.3, 1.18][grade], blank))
        if grade >= 1 { for z in [joint - 0.034, joint + 0.014] { ring(z, shaft(joint) * 1.35, grade == 2 ? colour : metal) } }
        // A loop to hang the lure on between casts.
        if grade >= 1 {
            let keeper = (0...10).map { k -> SIMD3<Double> in
                let angle = Double(k) / 10 * .pi
                return SIMD3(0, -shaft(0.56) - 0.012 * sin(angle), 0.545 + 0.03 * (1 - cos(angle)) / 2)
            }
            root.addChild(wire(keeper, 0.0016, trim))
        }

        // The guides. Each is a ring held off the blank on a frame, its foot bound down in thread.
        let guides = [6, 8, 10][grade] + (make == .surf ? 1 : make == .boat ? -1 : 0), frame = [0.0036, 0.0022, 0.0015][grade]
        let steel = GameAssets.material(tint: UIColor(white: 0.55, alpha: 1), roughness: 0.6, metallic: 0.6)
        let titanium = paint(UIColor(red: 0.5, green: 0.5, blue: 0.52, alpha: 1), metallic: 0.95)
        let wireOf: any RealityKit.Material = grade == 0 ? steel : grade == 1 ? metal : titanium
        let insert = grade == 0 ? paint(UIColor(white: 0.9, alpha: 1), metallic: 0.1) : paint(UIColor(white: 0.12, alpha: 1), metallic: 0.8)
        let thread: any RealityKit.Material = grade == 0 ? dark : colour
        for i in 0..<guides {
            let u = Double(i) / Double(guides - 1), z = 0.85 + (length - 0.9) * (1 - (1 - u) * (1 - u))
            // A rod for long throws has a wide first guide to choke the coils; a boat rod's are all small.
            let size = (0.016 - 0.012 * u) * [2.0, 1.6, 1.2][grade] * (make == .surf ? 1.25 - 0.25 * u : make == .boat ? 0.7 : 1), on = shaft(z)
            // A guide near the reel stands high, to gather the coils coming off the spool.
            let off = size * (grade == 0 ? 0.25 : 0.7 - 0.4 * u), down = -on - off - size
            let circle = (0...20).map { k -> SIMD3<Double> in
                let angle = Double(k) / 20 * 2 * .pi
                return SIMD3(size * cos(angle), down + size * sin(angle), z)
            }
            root.addChild(wire(circle, frame, wireOf))
            root.addChild(wire(circle.map { SIMD3($0.x * 0.82, down + ($0.y - down) * 0.82, z) }, frame * 0.9, insert))     // the hard ring the line runs on
            // One foot, sloped forward so that a loop of line slides off it; a first rod's stand on two.
            let foot = size * 1.7
            for side in [-1.0, 1.0] {
                root.addChild(wire([SIMD3(side * size * 0.75, down + size * 0.66, z), SIMD3(0, -on, z + foot)], frame * 0.8, wireOf))
                if grade == 0 { root.addChild(wire([SIMD3(side * size * 0.75, down + size * 0.66, z), SIMD3(0, -on, z - foot)], frame * 0.8, wireOf)) }
            }
            root.addChild(bar([0, 0, z + foot * 0.75], [0, 0, z + foot * 1.6], on * 1.3, thread))
            if grade == 0 { root.addChild(bar([0, 0, z - foot * 1.6], [0, 0, z - foot * 0.75], on * 1.3, thread)) }
            if grade == 2 { for edge in [0.7, 1.65] { root.addChild(bar([0, 0, z + foot * edge - 0.002], [0, 0, z + foot * edge + 0.002], on * 1.36, gold)) } }
        }
        // The last one sits on the very tip.
        let top = 0.004 * [1.6, 1.3, 1.1][grade]
        root.addChild(bar([0, 0, length - 0.025], [0, 0, length], tip * 1.7, wireOf))
        root.addChild(wire((0...16).map { k -> SIMD3<Double> in
            let angle = Double(k) / 16 * 2 * .pi
            return SIMD3(top * cos(angle), -tip - top + top * sin(angle), length)
        }, frame * 0.8, wireOf))
        // Lying across the view rather than pointing into it.
        root.orientation = simd_quatf(angle: .pi / 2, axis: [0, 1, 0])
        return root
    }

    /// A reel with what turns on it: the handle about x, the rotor with its bail about z, and the spool that rides along z.
    @MainActor struct ReelParts {
        let root = Entity(), handle = Entity(), rotor = Entity(), bail = Entity(), spool = Entity()
    }

    /// A spinning reel: foot, body, rotor and bail, spool with line on it, handle. A first reel is moulded resin
    /// screwed together, with a thick wire bail and a folding handle. A good one is metal. The best is one piece of
    /// metal closed by a single round plate, with everything that turns cut down to nothing: a rotor with one arm
    /// lighter than the other, a drilled spool with a hard lip, a slim arm of a handle.
    static func reel(_ reel: Reel) -> ReelParts {
        let parts = ReelParts(), root = parts.root, grade = reel.grade
        for part in [parts.handle, parts.rotor, parts.spool] { root.addChild(part) }
        // Moulded resin has no shine to it; machined metal has.
        let accent = paint(reel.finish.ui, metallic: grade == 0 ? 0.15 : 0.6)
        let shell = grade == 0 ? GameAssets.material(tint: reel.shell.ui, roughness: 0.75, metallic: 0.05) : paint(reel.shell.ui, metallic: grade == 2 ? 0.95 : 0.8)
        let trim = grade == 2 ? gold : metal
        // A big reel has a deep body for a big gear, and a small one hardly any.
        let bulk = Float(reel.size >= 4000 ? 1.14 : reel.size <= 2000 ? 0.88 : 1), cut = reel.cut
        let body = ModelEntity(mesh: .generateSphere(radius: 0.03), materials: [shell])
        body.scale = [0.42, 0.86 * bulk, 1.02 * bulk]
        root.addChild(body)
        // The gear housing is a drum across the body, closed by a plate on each side; behind it the body tapers to a cap.
        root.addChild(bar([-0.015, 0, 0], [0.015, 0, 0], 0.0245, dark))
        for side in [-1.0, 1.0] { root.addChild(bar([0.015 * side, 0, 0], [0.0185 * side, 0, 0], 0.0225, 0.019, shell)) }
        if grade == 0 {
            // Its side plate is held on by screws.
            for side in [-1.0, 1.0] { studs(3, radius: 0.0155, at: [0.0182 * side, 0, 0], around: 0, size: 0.0022, metal, on: root) }
        } else {
            // One round plate screwed into a body made in one piece: no screws, and room inside for a bigger gear.
            root.addChild(bar([-0.0185, 0, 0], [-0.0208, 0, 0], 0.0185, 0.017, accent))
            root.addChild(bar([-0.0183, 0, 0], [-0.0193, 0, 0], 0.0198, trim))
            if grade == 2 { studs(28, radius: 0.0186, at: [-0.02, 0, 0], around: 0, size: 0.0011, gold, on: root) }
            root.addChild(bar([-0.0208, 0, 0], [-0.0245, 0, 0], 0.0065, 0.0048, trim))        // the cap over the handle's far end
        }
        root.addChild(bar([0.0185, 0, 0], [0.0215, 0, 0], 0.0095, accent))
        // What its maker put on the side plate: a ring in its colour, spokes, or a flat disc.
        switch cut % 3 {
        case 0: studs(6, radius: 0.0125, at: [0.0188, 0, 0], around: 0, size: 0.0026, accent, on: root)
        case 1: for k in 0..<3 {
            let angle = Double(k) / 3 * 2 * .pi
            root.addChild(bar([0.0186, 0.006 * cos(angle), 0.006 * sin(angle)], [0.0186, 0.017 * cos(angle), 0.017 * sin(angle)], 0.0018, accent))
        }
        default: root.addChild(bar([0.0184, 0, 0], [0.0192, 0, 0], 0.016, 0.0145, accent))
        }
        // A reel for salt and heavy work is sealed, and shows it: a thick collar behind the rotor.
        if reel.maxDrag >= 6 { root.addChild(bar([0, 0, 0.018], [0, 0, 0.026], 0.0215, 0.0265, trim)) }
        root.addChild(bar([0, -0.001, -0.018], [0, -0.001, -0.037], 0.0165, 0.009, dark))
        if grade >= 1 { root.addChild(bar([0, -0.001, -0.0275], [0, -0.001, -0.0295], 0.0132, accent)) }
        // The stem up to the foot: stout on a first reel, slim on a good one, cut through on the best.
        let stem = [0.0095, 0.008, 0.0072][grade]
        root.addChild(bar([0, 0.02, 0], [0, 0.078, 0.004], stem, stem * 0.75, shell))
        root.addChild(bar([0, 0.08, -0.05], [0, 0.08, 0.05], grade == 0 ? 0.008 : 0.0065, shell))
        if grade == 2 { root.addChild(bar([-0.0075, 0.05, 0.002], [0.0075, 0.05, 0.002], 0.0032, dark)) }

        // The rotor. Light rotors start and stop with the hand; a heavy one goes on turning.
        if grade == 2 {
            parts.rotor.addChild(bar([0, 0, 0.026], [0, 0, 0.04], 0.027, 0.031, dark))
            parts.rotor.addChild(bar([0, 0, 0.04], [0, 0, 0.056], 0.031, 0.0285, dark))
            parts.rotor.addChild(bar([0, 0, 0.0255], [0, 0, 0.027], 0.0278, gold))
        } else {
            parts.rotor.addChild(bar([0, 0, 0.026], [0, 0, 0.056], 0.031, 0.029, dark))
        }
        // Its two arms carry the bail round the spool. On a good reel they are not alike: the one with the roller is pared thin.
        let arms: [(side: Double, from: Double, to: Double)] = grade == 0 ? [(1, 0.0068, 0.0052), (-1, 0.0068, 0.0052)] : [(1, 0.0048, 0.0034), (-1, 0.0062, 0.0044)]
        for arm in arms { parts.rotor.addChild(bar([0.03 * arm.side, 0, 0.03], [0.036 * arm.side, 0, 0.062], arm.from, arm.to, dark)) }
        // The roller the line turns over on its way to the spool, and across from it the cam that trips the bail.
        parts.rotor.addChild(bar([0.036, 0, 0.0605], [0.036, 0, 0.0665], [0.0052, 0.0044, 0.004][grade], trim))
        parts.rotor.addChild(bar([0.036, 0, 0.0665], [0.036, 0, 0.0685], 0.0052, 0.003, dark))
        let cam = ModelEntity(mesh: .generateSphere(radius: grade == 0 ? 0.0072 : 0.0056), materials: [dark])
        cam.position = [-0.036, 0, 0.063]
        parts.rotor.addChild(cam)

        // The spool. A shallow one, long in its stroke, lets thin braid off in easy coils; a hard lip lets it go.
        parts.spool.addChild(bar([0, 0, 0.056], [0, 0, 0.062], 0.027, accent))
        // A shallow spool, marked S, is nearly all arbor: little line, laid thin. A deep one is cut far down.
        let shallow = reel.name.hasSuffix("S"), deep = reel.size >= 4000
        parts.spool.addChild(bar([0, 0, 0.062], [0, 0, 0.084], (grade == 0 ? 0.0235 : 0.0252) * (deep ? 0.86 : 1), braid))
        if shallow { parts.spool.addChild(bar([0, 0, 0.0615], [0, 0, 0.0665], 0.0262, 0.0252, trim)) }
        if cut % 2 == 0 { for z in [0.0575, 0.0595] { parts.spool.addChild(bar([0, 0, z], [0, 0, z + 0.0008], 0.0274, trim)) } }
        parts.spool.addChild(bar([0, 0, 0.084], [0, 0, 0.0885], 0.0285, 0.027, accent))
        if grade >= 1 { parts.spool.addChild(bar([0, 0, 0.0838], [0, 0, 0.0848], 0.0292, trim)) }
        parts.spool.addChild(bar([0, 0, 0.0885], [0, 0, 0.09], 0.027, 0.019, accent))
        if grade == 2 {
            // Its skirt drilled through, to take weight off what has to start and stop.
            for k in 0..<12 {
                let angle = Double(k) / 12 * 2 * .pi
                let hole = ModelEntity(mesh: .generateSphere(radius: 0.0032), materials: [dark])
                hole.position = SIMD3<Float>(Float(0.0268 * cos(angle)), Float(0.0268 * sin(angle)), 0.059)
                parts.spool.addChild(hole)
            }
        }
        // The drag knob on its face: a plain wing to pinch on a first reel, a knurled cap that clicks on a good one.
        if grade == 0 {
            parts.spool.addChild(bar([0, 0, 0.09], [0, 0, 0.096], 0.013, 0.0115, dark))
            parts.spool.addChild(bar([-0.0125, 0, 0.0975], [0.0125, 0, 0.0975], 0.0032, dark))
        } else {
            parts.spool.addChild(bar([0, 0, 0.09], [0, 0, 0.097], 0.0135, 0.0115, trim))
            studs(16, radius: 0.0128, at: [0, 0, 0.0935], size: 0.0013, trim, on: parts.spool)
            parts.spool.addChild(bar([0, 0, 0.097], [0, 0, 0.0978], 0.0075, accent))
        }
        let bail = (0...20).map { k -> SIMD3<Double> in
            let angle = Double(k) / 20 * .pi
            return SIMD3(0.036 * cos(angle), 0.01 * sin(angle), 0.06 * sin(angle))
        }
        parts.bail.addChild(wire(bail, [0.0024, 0.0016, 0.0013][grade], metal))      // on its hinge, so it can be flipped open
        parts.bail.position.z = 0.05
        parts.rotor.addChild(parts.bail)

        // The handle. A first reel's folds on a hinge and ends in a rubber paddle; a good one is a single slim arm.
        parts.handle.addChild(bar([0.012, 0, 0], [0.042, 0, 0], 0.0045, metal))
        if grade == 0 {
            let hinge = ModelEntity(mesh: .generateSphere(radius: 0.0082), materials: [dark])
            hinge.position = [0.042, 0, 0]
            parts.handle.addChild(hinge)
        } else {
            parts.handle.addChild(bar([0.042, 0, 0], [0.0455, 0, 0], 0.0062, 0.0045, trim))
        }
        let arm: any RealityKit.Material = grade == 2 ? carbon : metal
        switch reel.handle.id {
        case "handle-long":
            // A long arm and a ball of foam that fills the palm.
            parts.handle.addChild(bar([0.042, 0.007, 0], [0.042, -0.078, 0], 0.0055, 0.0042, arm))
            parts.handle.addChild(bar([0.044, -0.078, 0], [0.054, -0.078, 0], 0.0045, metal))
            let knob = ModelEntity(mesh: .generateSphere(radius: 0.0185), materials: [foamKnob])
            knob.position = [0.068, -0.078, 0]
            parts.handle.addChild(knob)
            parts.handle.addChild(bar([0.0855, -0.078, 0], [0.0875, -0.078, 0], 0.0055, accent))
        case "handle-short":
            // A short arm and a little barrel of cork for finger and thumb.
            let cork = GameAssets.material(tint: UIColor(red: 0.74, green: 0.57, blue: 0.38, alpha: 1), roughness: 0.9)
            parts.handle.addChild(bar([0.042, 0.007, 0], [0.042, -0.044, 0], 0.0045, 0.0032, arm))
            parts.handle.addChild(bar([0.044, -0.044, 0], [0.064, -0.044, 0], 0.0058, 0.0078, cork))
            parts.handle.addChild(bar([0.064, -0.044, 0], [0.066, -0.044, 0], 0.0074, 0.0056, accent))
        case "handle-double":
            // One arm of carbon across the middle with a knob at each end, each the other's counterweight.
            parts.handle.addChild(bar([0.042, 0.05, 0], [0.042, -0.05, 0], 0.0046, carbon))
            for end in [-0.05, 0.05] {
                parts.handle.addChild(bar([0.044, end, 0], [0.064, end, 0], 0.006, 0.0082, foamKnob))
                parts.handle.addChild(bar([0.064, end, 0], [0.0662, end, 0], 0.0078, 0.0058, gold))
            }
        default:
            // A high gear takes a long arm to turn; a low one, made to winch, a short one.
            let reach = reel.gearRatio >= 6 ? -0.068 : reel.gearRatio < 4.8 ? -0.05 : -0.058
            parts.handle.addChild(bar([0.042, 0.007, 0], [0.042, reach, 0], [0.007, 0.0052, 0.004][grade], [0.006, 0.003, 0.0026][grade], grade == 2 ? carbon : metal))
            if reel.maxDrag >= 6 {      // made to be leaned on: a round knob that fills the palm
                parts.handle.addChild(bar([0.044, reach, 0], [0.052, reach, 0], 0.0045, metal))
                let knob = ModelEntity(mesh: .generateSphere(radius: 0.0155), materials: [grade == 0 ? dark : accent])
                knob.position = [0.062, Float(reach), 0]
                parts.handle.addChild(knob)
                if grade >= 1 { parts.handle.addChild(bar([0.0765, reach, 0], [0.0785, reach, 0], 0.005, trim)) }
            } else if reel.gearRatio >= 6 {
                // For winding fast: a bar across the fingers, gripped like a T.
                parts.handle.addChild(bar([0.044, reach, 0], [0.058, reach, 0], 0.004, metal))
                parts.handle.addChild(bar([0.06, reach, -0.019], [0.06, reach, 0.019], 0.0068, grade == 0 ? dark : foamKnob))
                for z in [-0.019, 0.019] { parts.handle.addChild(bar([0.06, reach, z - 0.0012], [0.06, reach, z + 0.0012], 0.0072, grade == 0 ? dark : accent)) }
            } else if grade == 0 {
                parts.handle.addChild(bar([0.044, reach, 0], [0.07, reach, 0], 0.0085, 0.0105, dark))
            } else {
                // A slim barrel for finger and thumb, capped in metal.
                parts.handle.addChild(bar([0.044, reach, 0], [0.068, reach, 0], 0.0062, 0.0088, grade == 2 ? foamKnob : dark))
                parts.handle.addChild(bar([0.068, reach, 0], [0.0705, reach, 0], 0.0082, 0.006, trim))
            }
        }
        return parts
    }
    private static let foamKnob = GameAssets.material(tint: UIColor(white: 0.2, alpha: 1), roughness: 0.95)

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

    /// A rod's second colour, for its trim: the finish turned part of the way round the wheel.
    static func second(of rod: Rod) -> UIColor {
        var hue: CGFloat = 0, depth: CGFloat = 0, light: CGFloat = 0
        rod.finish.ui.getHue(&hue, saturation: &depth, brightness: &light, alpha: nil)
        return UIColor(hue: (hue + [0.33, 0.5, 0.08][rod.cut % 3]).truncatingRemainder(dividingBy: 1), saturation: max(0.55, depth), brightness: max(0.75, light), alpha: 1)
    }
    /// The paint on a tip made to be watched: orange on a boat rod, white on a light one, none on the others.
    static func tipPaint(of rod: Rod) -> UIColor? {
        rod.make == .boat ? UIColor(red: 1, green: 0.45, blue: 0.1, alpha: 1) : rod.make == .lightGame ? UIColor(white: 0.95, alpha: 1) : nil
    }
    /// How thick a rod is for what it is: thinner the better its carbon, stouter the more it is made to lift.
    static func girth(of rod: Rod) -> Double { [1.3, 1, 0.8][rod.grade] * [0.74, 0.84, 0.93, 1, 1.12, 1.26][rod.power] }

    /// One of the rings along a rod that the line runs through, hanging from a short leg. Its top is at the origin, down is -y.
    static func guide(_ size: Double, on rod: Rod? = nil) -> Entity {
        let root = Entity()
        if let rod {
            // Bound to the blank in thread of the rod's own colour, edged in gold on the best.
            let thread = paint(rod.grade == 0 ? UIColor(white: 0.1, alpha: 1) : rod.grade == 2 ? rod.finish.ui : second(of: rod), metallic: 0.3)
            let around = 0.0042 + size * 0.22
            root.addChild(bar([0, around * 0.55, -size * 1.4], [0, around * 0.55, size * 1.4], around, thread))
            if rod.grade == 2 { for z in [-size * 1.4, size * 1.4] { root.addChild(bar([0, around * 0.55, z - 0.0012], [0, around * 0.55, z + 0.0012], around * 1.06, gold)) } }
        }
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
