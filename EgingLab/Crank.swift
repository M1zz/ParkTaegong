import CoreGraphics
import Foundation

/// The shortest way from one angle to another, in turns (-0.5...0.5).
func turnDelta(from: Double, to: Double) -> Double {
    let delta = to - from
    return delta - delta.rounded()
}

/// Reads winding from a circling thumb, wherever on the screen it circles. It follows which way the thumb is
/// heading, not where it is around some middle: once round is one turn, whatever the circle's size or place,
/// so the thumb can drift without anyone looking at it.
struct TurnTracker {
    /// Points the thumb must travel before its heading means anything.
    private static let stride = 6.0
    /// Circles smaller than this radius count for less, so twiddling on the spot is not a faster way to wind.
    private static let smallestRadius = 18.0

    private var last: CGPoint?
    private var heading: Double?
    private var owed = 0.0      // turns back the other way, to be made up before winding counts again

    /// Clockwise turns wound since the last call; never negative, as a reel does not run backward.
    mutating func move(to point: CGPoint) -> Double {
        guard let from = last else {
            last = point
            return 0
        }
        let dx = point.x - from.x, dy = point.y - from.y
        let distance = (dx * dx + dy * dy).squareRoot()
        guard distance >= Self.stride else { return 0 }
        let now = atan2(dy, dx) / (2 * .pi)
        defer {
            last = point
            heading = now
        }
        guard let heading else { return 0 }
        let delta = turnDelta(from: heading, to: now)
        guard abs(delta) < 0.3 else { return 0 }        // doubling back is not winding
        let most = distance / (2 * .pi * Self.smallestRadius)
        owed = max(-0.1, owed + max(-most, min(most, delta)))
        guard owed > 0 else { return 0 }
        defer { owed = 0 }
        return owed
    }
}
