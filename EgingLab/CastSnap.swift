import Foundation

/// Finds the forward snap of the wrist that throws the lure, from how fast the phone is tipping.
/// The lure leaves as the snap passes its fastest, the way a rod lets go, and the speed there is the power.
struct CastSnap {
    /// Radians per second: slower than `least` is only moving the phone about; `most` is a full-power throw.
    static let least = 4.0, most = 13.0
    private var peak = 0.0
    private var spent = false       // this snap has thrown; the wrist has to come to rest before the next

    /// The power, 0...1, of the snap under way; nil when the wrist is not snapping.
    var power: Double? {
        peak < Self.least ? nil : min(1, (peak - Self.least) / (Self.most - Self.least))
    }

    /// `forward` is how fast the top of the phone tips away from the player, in radians per second.
    /// Returns the power once, at the moment the lure leaves.
    mutating func feel(forward: Double) -> Double? {
        if spent {
            spent = forward > 1
            return nil
        }
        if forward > peak {
            peak = forward
            return nil
        }
        guard forward < peak * 0.8 else { return nil }
        defer { peak = 0 }
        spent = power != nil
        return power
    }
}
