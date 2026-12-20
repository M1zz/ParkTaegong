import Combine
import RealityKit
import SwiftUI
import UIKit

/// The landed squid: a live squid built from photos (see SquidMesh), shown at a size
/// that follows the catch weight. It breathes, ripples its fins, and flushes and pales.
/// Drag to turn it.
struct SquidModelView: UIViewRepresentable {
    let species: Species
    let weightKg: Double

    func makeCoordinator() -> SquidRenderer { SquidRenderer() }

    func makeUIView(context: Context) -> ARView {
        let view = ModelView(frame: .zero, cameraMode: .nonAR, automaticallyConfigureSession: false)
        view.environment.background = .color(UIColor(red: 0.1, green: 0.14, blue: 0.2, alpha: 1))
        context.coordinator.attach(to: view, species: species, weightKg: weightKg)
        return view
    }

    func updateUIView(_ uiView: ARView, context: Context) {}

    static func dismantleUIView(_ uiView: ARView, coordinator: SquidRenderer) {
        coordinator.detach()
    }
}

/// A 3D view for a screen that otherwise stands still. A plain one shows each frame only along with some other change to the
/// screen, so in a quiet sheet it stays at its first frame, often before the model is in it.
final class ModelView: ARView {
    private var updates: (any Cancellable)?

    override func didMoveToWindow() {
        super.didMoveToWindow()
        // The view turns this on again by itself, so it is looked at every frame.
        updates = window == nil ? nil : scene.subscribe(to: SceneEvents.Update.self) { [weak self] _ in
            for case let drawn as CAMetalLayer in self?.layer.sublayers ?? [] where drawn.presentsWithTransaction {
                drawn.presentsWithTransaction = false
            }
        }
    }
}

@MainActor
final class SquidRenderer: NSObject {
    private var squid: (any SeaActor)?
    private let turntable = Entity()
    private var updates: (any Cancellable)?
    private var time = 0.0
    private var yaw = 0.6
    private var tilt = 0.0
    private var dragging = false
    private var swings = false      // to and fro, rather than round and round

    func attach(to view: ARView, species: Species, weightKg: Double) {
        guard let squid = makeActor(species, weightKg: weightKg) else { return }
        self.squid = squid
        if species.isFish {      // shown from its side, and one that lies flat from above
            swings = true
            yaw = -1.5
            tilt = [.flounder].contains(species) ? 0.5 : -0.35
        }

        // Lay the squid across the view, centered, back up.
        let centered = Entity()
        centered.addChild(squid.root)
        squid.root.position = [0, 0, -Float(squid.centerZ)] * squid.root.scale
        turntable.addChild(centered)
        // A long fish is drawn back from until all of it is in the picture.
        let long = squid.root.visualBounds(relativeTo: nil).extents.z
        if species.isFish { centered.scale = SIMD3(repeating: 0.44 / max(0.2, long) * min(1.12, max(0.78, squid.root.scale.x))) }

        let anchor = AnchorEntity(world: .zero)
        anchor.addChild(turntable)

        let camera = PerspectiveCamera()
        camera.camera.fieldOfViewInDegrees = 30
        camera.look(at: .zero, from: [0, 0.5, 0.82], relativeTo: nil)
        anchor.addChild(camera)

        let sun = DirectionalLight()
        sun.light.intensity = 2200
        sun.look(at: .zero, from: [0.4, 1.0, 0.6], relativeTo: nil)
        anchor.addChild(sun)

        view.scene.addAnchor(anchor)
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
        tilt = min(0.9, max(-0.9, tilt + Double(move.y) * 0.008))
        dragging = gesture.state == .began || gesture.state == .changed
    }

    private func update(_ dt: TimeInterval) {
        time += dt
        if !dragging { yaw += dt * (swings ? 0.3 * cos(time * 0.5) : 0.35) }
        turntable.orientation = simd_quatf(angle: Float(tilt), axis: [1, 0, 0])
            * simd_quatf(angle: Float(yaw), axis: [0, 1, 0])

        // Out of the water the squid pumps its mantle hard and its fins only quiver.
        var pose = SquidPose()
        pose.time = time
        pose.breath = 0.035 * sin(time * 3.1) + 0.012 * sin(time * 7.3)
        pose.finPhase = time * 4.0
        pose.finAmp = 0.22 + 0.1 * sin(time * 0.9)
        pose.armWave = 0.3
        pose.armSpread = 0.2 + 0.08 * sin(time * 0.6)

        // Skin: slow waves of flushing (dark red-brown) and blanching.
        squid?.update(pose: pose, flush: sin(time * 1.3) * sin(time * 0.37 + 1))
    }
}
