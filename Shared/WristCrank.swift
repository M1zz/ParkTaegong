import Foundation
import simd

/// Reads winding from the wrist of a hand going round as if it held a reel handle.
///
/// A hand on a circle is always being pulled toward the middle of it, so the pull goes round exactly once a turn,
/// whatever the size or tilt of the circle. A hand that only shakes is pulled to and fro along a line, which never
/// goes round. Which way it turns does not matter: handles come on either side of a reel, and none winds backward.
struct WristCrank {
    /// Pull weaker than this, in g, is a hand at rest.
    private static let least = 0.04
    /// Turns that must be plainly a circle before any of it winds, so that a passing gesture does not.
    private static let proof = 0.35
    /// Faster than any hand winds, in turns a second.
    private static let most = 5.0

    private var pull: SIMD3<Double>?
    private var axis = SIMD3<Double>.zero   // what it has been turning about lately; near 1 long when it keeps to one circle
    private var proven = 0.0

    /// `acceleration` is the hand's own, without gravity, in g and in directions that stay put as the wrist turns.
    /// Returns the turns wound since the last call.
    mutating func feel(_ acceleration: SIMD3<Double>, dt: Double) -> Double {
        guard let last = pull else {
            pull = acceleration
            return 0
        }
        let now = last + (acceleration - last) * min(1, dt / 0.05)
        pull = now
        var about = SIMD3<Double>.zero, angle = 0.0
        if length(now) > Self.least, length(last) > Self.least {
            let across = cross(last, now), size = length(across)
            angle = atan2(size, dot(last, now))
            if size > 1e-9 { about = across / size }
        }
        axis += (about - axis) * min(1, dt / 0.25)
        guard length(axis) > 0.7 else {
            proven = max(0, proven - dt)
            return 0
        }
        let turns = min(Self.most * dt, max(0, angle * dot(about, normalize(axis)) / (2 * .pi)))
        guard proven >= Self.proof else {
            proven += turns
            return 0
        }
        return turns
    }
}

/// What the watch tells the phone: how far it has wound in all since it was opened. A message lost on the way
/// costs nothing, since the next one carries its turns too.
struct WristTurns: Equatable {
    var session: Int
    var total: Double

    var message: [String: Any] { ["session": session, "turns": total] }

    init(session: Int, total: Double) {
        self.session = session
        self.total = total
    }

    init?(_ message: [String: Any]) {
        guard let session = message["session"] as? Int, let total = message["turns"] as? Double else { return nil }
        self.init(session: session, total: total)
    }

    /// Turns wound since `last`. The first message of a session only says where it stands.
    func since(_ last: WristTurns?) -> Double {
        guard let last, last.session == session else { return 0 }
        return max(0, min(3, total - last.total))
    }
}
