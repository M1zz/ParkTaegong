import Foundation

/// Reads a cast from how fast the phone is tipping: the rod drawn back, then the forward snap of the wrist.
/// The lure leaves as the snap passes its fastest, the way a rod lets go, and the speed there is the power.
struct CastSnap {
    enum Move: Equatable {
        case drawn              // the rod goes back over the shoulder
        case thrown(Double)     // and the lure leaves, with this power, 0...1
        case lowered            // drawn, but no throw came
    }

    /// Radians per second. Slower than `least` is only moving the phone about; `most` is a full-power throw.
    /// Without drawing back first it takes a hard snap, `cold`, so putting the phone down throws nothing.
    static let drawing = 2.5, least = 4.0, cold = 7.0, most = 13.0
    static let patience = 1.5       // seconds a drawn rod waits for its throw

    private var sinceDrawn: Double?
    private var peak = 0.0
    private var spent = false       // this snap is over; the wrist has to come to rest before the next

    /// `forward` is how fast the top of the phone tips away from the player, in radians per second.
    mutating func feel(forward: Double, dt: Double) -> Move? {
        if spent {
            spent = forward > 1
            return nil
        }
        if forward < -Self.drawing {
            defer { sinceDrawn = 0 }
            return sinceDrawn == nil ? .drawn : nil
        }
        sinceDrawn = sinceDrawn.map { $0 + dt }
        if forward > peak {
            peak = forward
            return nil
        }
        if forward < peak * 0.8 {
            let speed = peak
            peak = 0
            if speed >= (sinceDrawn == nil ? Self.cold : Self.least) {
                sinceDrawn = nil
                spent = true
                return .thrown(min(1, (speed - Self.least) / (Self.most - Self.least)))
            }
        }
        if let waited = sinceDrawn, waited > Self.patience {
            sinceDrawn = nil
            return .lowered
        }
        return nil
    }
}
