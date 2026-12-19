import CoreGraphics
import Foundation

/// Winds by how far a thumb moves while it is down, whatever shape it draws: circles, ovals, strokes up and down.
/// What counts is the rubbing, so nobody has to look for a handle or keep to its path.
struct DragWinder {
    /// Points of movement to one turn of the handle: once round an easy circle, or one stroke up and back.
    static let pointsPerTurn = 220.0
    /// A resting thumb rolls a little. Less than this, in points, is not movement.
    private static let stride = 3.0

    private var last: CGPoint?

    /// Turns wound since the last call.
    mutating func move(to point: CGPoint) -> Double {
        guard let from = last else {
            last = point
            return 0
        }
        let moved = hypot(point.x - from.x, point.y - from.y)
        guard moved >= Self.stride else { return 0 }
        last = point
        return moved / Self.pointsPerTurn
    }
}
