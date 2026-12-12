import Foundation

// What the line feels like in the hand, worked out from the simulation. Pure logic: no Core Haptics
// in here, so it can be read and tested on its own. HapticsEngine plays what this describes.

/// Per-signal strengths, adjustable on the hidden tuning screen and kept between launches.
struct FeelTuning: Codable, Equatable {
    var master = 1.0
    var cast = 1.0      // rod loading up, line leaving the spool
    var line = 1.0      // the faint life in a sinking line
    var reel = 1.0      // gear ticks while winding
    var jerk = 1.0      // the lure's weight on a jerk
    var bite = 1.0      // a squid's weight coming onto the line
    var fight = 1.0     // the pull of a hooked squid
    var drag = 1.0      // the drag clicking as line pays out
    var sound = 0.7

    private static let key = "feelTuning"

    static func load() -> FeelTuning {
        guard let data = UserDefaults.standard.data(forKey: key),
              let tuning = try? JSONDecoder().decode(FeelTuning.self, from: data) else { return FeelTuning() }
        return tuning
    }

    func save() {
        UserDefaults.standard.set(try? JSONEncoder().encode(self), forKey: Self.key)
    }
}

enum Feel {
    /// One continuous vibration: how strong, and how crisp (0 is a dull thud, 1 a sharp buzz).
    struct Channel: Equatable {
        var intensity = 0.0
        var sharpness = 0.0
    }

    /// The two continuous layers at one instant.
    struct Frame: Equatable {
        var weight = Channel()      // dull: load on the rod
        var texture = Channel()     // crisp: line running, arms tearing
    }

    /// The continuous feel of the line right now. `time` only drives the small flutters.
    /// `sinceLanding` is the time since a squid came out of the water, while it still hangs from the rod.
    static func frame(_ sim: EgingSimulation, time: Double, tuning: FeelTuning,
                      sinceLanding: Double = .infinity) -> Frame {
        let feel = sim.sensitivity
        var frame = Frame()
        // What the rod hand is doing: pulling loads the line, dropping the tip leaves it slack.
        let lift = max(0, sim.rodLift), give = max(0, -sim.rodLift)
        // A rod held high keeps the line tight, so more of what happens down there reaches the hand.
        let raise = sim.rodRaise
        let heft = 0.6 + 0.4 * sim.egi.weight / 20
        switch sim.phase {
        case .charging:
            // The rod loads up as you draw it back.
            frame.weight = Channel(intensity: tuning.cast * (0.25 + 0.6 * sim.castPower), sharpness: 0.15)

        case .flying:
            // Line hissing through the guides, fading as the lure slows.
            frame.texture = Channel(intensity: tuning.cast * 0.35 * (1 - sim.flightProgress), sharpness: 0.8)

        case .inWater:
            if sim.onBottom {
                // A lure on the sand is a dead line. That silence is how you know it has landed.
                break
            }
            if sim.reeling {
                // Water drag on the lure grows with how fast you wind.
                let turns = sim.handleTurnsPerSecond
                let ripple = 0.05 * sin(2 * Double.pi * turns * time)
                frame.weight = Channel(intensity: tuning.reel * (0.05 + 0.035 * turns + ripple), sharpness: 0.35)
            } else {
                // A lure falling on a slack line sends nothing up it. Only with the rod held up, the line
                // tight to the lure, does its fall come through, faintly, and only on sensitive gear.
                let flutter = 0.07 + 0.04 * sin(2 * Double.pi * 1.7 * time) + 0.03 * sin(2 * Double.pi * 4.1 * time + 1)
                frame.weight = Channel(intensity: tuning.line * feel * flutter * 1.4 * raise * (1 - give), sharpness: 0.55)
            }
            // Lifting the rod drags the lure up through the water: heavy while you pull, gone when you stop.
            if lift > 0 {
                frame.weight.intensity += tuning.jerk * lift * 0.35 * heft
                frame.weight.sharpness = 0.25
            }
            // After a jerk the rod stays loaded for a moment: the lure's weight against the water.
            let load = max(0, sim.tipLoad - 0.35)
            if load > 0 {
                frame.weight.intensity += tuning.jerk * load * 0.9 * heft
                frame.weight.sharpness = 0.2
            }

        case .bite:
            // Weight comes onto the line and throbs as the squid moves off with the lure.
            let held = tuning.bite * (0.1 + 0.55 * feel) * (1 + 0.4 * raise) * sim.tipLoad / 0.4
            frame.weight = Channel(intensity: (held + tuning.bite * lift * 0.4) * (1 - give), sharpness: 0.1)

        case .fight:
            // Each jet of the squid is a heavy surge; between them the line eases.
            // The drag caps the tension, so the squid's own size has to come through in the surge:
            // a big one hits the top of what the phone can do.
            let size = min(1.5, sim.hooked?.weight ?? 0.5)
            frame.weight = Channel(intensity: tuning.fight * min(1, 0.12 + 0.6 * sim.tension
                                                                  + (0.35 * sim.surge + 0.3 * lift + 0.1 * raise) * size * (1 - give)),
                                   sharpness: 0.12 + 0.25 * sim.surge + 0.15 * lift)   // the blank creaks as it loads
            // Close to tearing the arms, the pull turns gritty.
            if sim.strain > 0.85 {
                let grit = 0.5 + 0.5 * sin(2 * Double.pi * 23 * time)
                frame.texture = Channel(intensity: tuning.fight * min(0.6, (sim.strain - 0.85) * 3) * grit, sharpness: 1)
            }

        case .landed:
            // Out of the water its full weight is on the rod, kicking as it pumps its mantle.
            if sinceLanding < 3 {
                let kick = 0.6 + 0.4 * sin(2 * Double.pi * 5 * sinceLanding)
                frame.weight = Channel(intensity: tuning.fight * exp(-0.45 * sinceLanding) * kick, sharpness: 0.15)
            }

        case .ready, .lost:
            break
        }
        frame.weight.intensity = min(1, frame.weight.intensity * tuning.master)
        frame.texture.intensity = min(1, frame.texture.intensity * tuning.master)
        return frame
    }
}
