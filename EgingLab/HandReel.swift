import RealityKit
import UIKit

/// How far the reel's handle has been turned in all. The game turns it; the scene draws it.
final class ReelHandle {
    var turns = 0.0
}

/// The fitted reel on the rod's grip. It turns as a real one does: the rotor by the gear ratio, the spool riding
/// in and out with the handle, all as slowly as the line is heavy.
@MainActor
final class HandReel {
    let root = Entity()
    private var parts: GearModel.ReelParts?
    private var fitted: Reel?

    /// The rod is held a little rolled over, so the reel under it hangs to the left and its handle faces the angler.
    private static let roll: Float = 0.75

    func fit(_ reel: Reel) {
        guard fitted?.id != reel.id || fitted?.handle != reel.handle else { return }
        fitted = reel
        parts?.root.removeFromParent()
        let made = GearModel.mountedReel(reel)
        root.addChild(made.root)
        parts = made
    }

    /// Puts the grip at `hand` with the rod running out along `forward`.
    func hold(at hand: SIMD3<Float>, forward: SIMD3<Float>) {
        // Measured from the shore's own left, not from what is up, so it does not flip as the rod goes back past upright.
        let shore = SIMD3<Float>(0, 0, -1)
        let left = simd_normalize(shore - forward * simd_dot(shore, forward))
        let upright = simd_quatf(simd_float3x3(left, simd_cross(forward, left), forward))
        root.orientation = simd_quatf(angle: Self.roll, axis: forward) * upright
        root.position = hand - root.orientation.act([0, GearModel.seatHeight, 0])
    }

    /// `open` is how far the bail is flipped back, 0...1.
    func turn(_ handle: ReelHandle, bail open: Float) {
        guard let parts, let fitted else { return }
        func angle(_ turns: Double) -> Float { Float(turns.truncatingRemainder(dividingBy: 1)) * 2 * .pi }
        parts.handle.orientation = simd_quatf(angle: angle(handle.turns), axis: [1, 0, 0])
        parts.rotor.orientation = simd_quatf(angle: angle(handle.turns * fitted.gearRatio), axis: [0, 0, 1])
        parts.bail.orientation = simd_quatf(angle: -1.9 * open, axis: [1, 0, 0])
        parts.spool.position.z = 0.005 * sin(angle(handle.turns))
    }

    /// Which way is under the rod: where the reel and the guides hang.
    var under: SIMD3<Float> { root.orientation.act([0, -1, 0]) }
}
