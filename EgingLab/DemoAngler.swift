#if DEBUG
import Foundation

/// Fishes by itself for a film: `-scene demo` throws, works the egi, and brings in a bigfin of `-weight` kg.
/// The squid is put beside the egi and bites on cue; from the hookset on, the fight goes by the game's own rules.
struct DemoAngler {
    let weight: Double
    private var time = 0.0          // seconds in the present phase
    private var phase = Phase.ready
    private var jerks = 0
    private var isRaising = true

    var isLooking: Bool { jerks > 0 || time > 1.2 }

    init(weight: Double) { self.weight = weight }

    /// Moves the rod for one frame, and says how far the handle is to be wound in it.
    mutating func fish(_ sim: EgingSimulation, dt: Double) -> Double {
        if sim.phase != phase { phase = sim.phase; time = 0 }
        time += dt
        switch sim.phase {
        case .ready:
            if time > 1.2 { sim.beginCharge() }
        case .charging:
            if time > 0.65 { sim.releaseCast(snap: 0.02) }
        case .inWater:
            lean(sim, to: 0.35, at: 1, dt)
            if jerks == 0, sim.onBottom {
                sim.invite(Squid(x: sim.egiX + 2.4, depth: sim.egiDepth - 0.6, weight: weight, wariness: 0.1, interest: 1, mode: .following))
                sim.jerk(); jerks = 1; time = 0
            } else if jerks > 0, jerks < 3, time > 0.5 {
                sim.jerk(); jerks += 1; time = 0
            } else if jerks == 3, time > 2.2 {
                sim.bite()
            }
        case .bite:
            if time > 0.7 { sim.hook() }
        case .fight:
            // Waits out each jet, draws the squid by raising the rod, and winds up the line while lowering it.
            guard sim.surge < 0.3 else { return 0 }
            if isRaising {
                lean(sim, to: 0.95, at: 0.75, dt)
                if sim.rodRaise >= 0.95, sim.bend < 0.2 { isRaising = false }
                return 0
            }
            lean(sim, to: 0.3, at: 0.9, dt)
            if sim.rodRaise <= 0.3, sim.slack < 0.1 { isRaising = true }
            return 3.2 * dt
        default: break
        }
        return 0
    }

    private func lean(_ sim: EgingSimulation, to raise: Double, at speed: Double, _ dt: Double) {
        sim.rodRaise += max(-speed * dt, min(speed * dt, raise - sim.rodRaise))
    }
}
#endif
