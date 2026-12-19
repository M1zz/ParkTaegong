import Foundation

/// The lure hanging from the rod tip before a cast: a weight on a short line, swung sideways as the phone is.
/// The phone moves the top of the line and the weight lags behind it, then swings on by itself until it settles.
final class Dangle {
    static let length = 0.45        // meters of line
    private static let damping = 0.9, widest = 1.25
    private static let reach = 0.45 // meters from the wrist to the top of the line, for how far a turn of the phone moves it

    private(set) var angle = 0.0    // radians from straight down, to the right
    private var speed = 0.0
    private var lastTurn = 0.0

    /// What the phone does in one reading: pushed sideways (m/s², to the right) and turned (rad/s, to the left).
    func move(push: Double, turn: Double, dt: Double) {
        let moved = push * dt - Self.reach * (turn - lastTurn)
        lastTurn = turn
        speed -= moved * cos(angle) / Self.length
    }

    func step(_ dt: Double) {
        // In small steps, so a slow frame does not add swing of its own.
        let steps = max(1, Int((dt * 120).rounded(.up))), h = min(dt, 0.1) / Double(steps)
        for _ in 0..<steps {
            speed += (-9.8 / Self.length * sin(angle) - Self.damping * speed) * h
            angle += speed * h
        }
        // Past this it would wrap round the rod.
        if abs(angle) > Self.widest {
            angle = angle > 0 ? Self.widest : -Self.widest
            speed *= -0.2
        }
    }
}
