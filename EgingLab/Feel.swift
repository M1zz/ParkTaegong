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

    /// How heavy a load feels, 0...1. The hand tells a small weight from nothing far better than a big
    /// one from a bigger one, so the curve is steep at first: 0.2 kg is already there, 3.5 kg is everything.
    static func press(_ kg: Double) -> Double {
        pow(min(1, max(0, kg) / 3.5), 0.6)
    }

    /// The landing, in seconds since the squid broke the surface: it swings from the rod, the hand
    /// takes it, the lure is worked out of its arms, and it lies in the hand.
    enum Landing {
        static let grab = 2.3, unhook = 3.2, held = 3.5, end = 6.0
    }

    /// The continuous feel of the line right now. `time` only drives the small flutters.
    /// `sinceLanding` is the time since a squid came out of the water, while it still hangs from the rod.
    /// `handle` is how far the reel handle has turned in all, in turns: winding has a stroke to it.
    static func frame(_ sim: EgingSimulation, time: Double, tuning: FeelTuning,
                      sinceLanding: Double = .infinity, handle: Double = 0) -> Frame {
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
            if sim.dragging {
                // Crawling over the bottom: small, dry scrapes that come as the ground passes, with nothing between them.
                let ground = pow(max(0, sin(sim.egiX * 31) * sin(sim.egiX * 12.7 + 1)), 2)
                frame.texture = Channel(intensity: tuning.line * (0.12 + 0.3 * feel) * ground, sharpness: 0.75)
                break
            }
            if sim.onBottom {
                // A lure on the sand is a dead line. That silence is how you know it has landed.
                break
            }
            if sim.reeling {
                // Water drag on the lure grows with how fast you wind.
                let turns = sim.handleTurnsPerSecond
                let ripple = 0.05 * sin(2 * Double.pi * handle)
                // Cheap gears are felt tooth by tooth; good ones are not felt at all, and leave the line to speak.
                let grit = sim.reel.grit * sim.handle.grit, teeth = grit * 0.09 * abs(sin(2 * Double.pi * 9 * handle))
                frame.weight = Channel(intensity: tuning.reel * ((0.05 + 0.035 * turns + ripple) * (0.45 + 0.55 * grit) + teeth), sharpness: 0.35 + 0.45 * grit)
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
            // Three things come up the line, and each has its own voice so the hand can tell them apart.
            let weight = sim.hooked?.weight ?? 0.5
            // What the line is holding: a low, steady pressure.
            let hold = 0.06 + 0.42 * press(sim.tension)
            // The squid: each jet a dull, heavy surge that trembles as its mantle pumps. The drag caps
            // the tension, so its size has to come through here: a big one fills the hand.
            let tremble = 0.8 + 0.2 * sin(2 * Double.pi * 7 * time)
            let jet = 0.45 * sim.surge * press(1.75 * weight) * tremble
            // Your own pull on the rod: no life in it, heavier the bigger the squid, and on the hand for as long as the
            // bent rod is still dragging it along. The blank strains under it in slow heaves.
            let strain = 0.85 + 0.15 * sin(2 * Double.pi * 3 * time)
            let pull = (0.3 * lift + 0.55 * min(1, sim.bend / 1.2) * strain + 0.08 * raise) * press(0.5 + 1.5 * weight)
            // Your own winding: the handle's stroke comes round once a turn, harder under load.
            let wind = sim.reeling ? tuning.reel * 0.07 * (0.3 + press(sim.tension)) * (0.5 + 0.5 * sin(2 * Double.pi * handle)) : 0
            // A line gone slack carries nothing: the hand empties, and that is the sign to wind.
            let taut = pow(min(1, sim.tension / EgingSimulation.slackPull), 2)
            // Within its strength the line is smooth. Past it the pull turns gritty, then harsh, and stays so
            // for as long as you keep forcing a line that is wearing through. Let go and it is smooth again.
            let near = max(0, min(1, (sim.strain - 0.8) / 0.2))
            let forcing = sim.reeling && sim.tautness > 0.5 || lift > 0.12
            let grit = max(0.6 * near * near, forcing && sim.breakDanger > 0.05 ? 0.35 + 0.65 * sim.breakDanger : 0)
            // The smooth pull steps back as the grit comes, so the one is not buried under the other.
            frame.weight = Channel(intensity: tuning.fight * min(1, hold + jet + pull + wind) * (1 - give) * taut * (1 - 0.5 * grit),
                                   // The duller, the heavier: both its surge and your own heave go deep.
                                   sharpness: max(0, 0.2 - 0.12 * sim.surge - 0.15 * min(1, sim.bend / 0.6)))
            if grit > 0 {
                let rasp = 0.6 + 0.4 * sin(2 * Double.pi * 17 * time)
                frame.texture = Channel(intensity: tuning.fight * grit * rasp, sharpness: 0.7 + 0.3 * grit)
            }

        case .landed(let record):
            let heft = 0.3 + 0.7 * press(1.75 * record.weightKg)
            if sinceLanding < Landing.grab {
                // Out of the water its full weight is on the rod, kicking as it pumps its mantle.
                let kick = 0.6 + 0.4 * sin(2 * Double.pi * 5 * sinceLanding)
                frame.weight = Channel(intensity: tuning.fight * heft * exp(-0.45 * sinceLanding) * kick, sharpness: 0.15)
            } else if sinceLanding < Landing.end {
                // In the hand: it squirms while the hooks come out, then lies there, pumping slowly.
                let held = sinceLanding - Landing.grab
                let squirm = sinceLanding < Landing.held ? 0.5 + 0.5 * sin(2 * Double.pi * 9 * held) : 0
                let breath = pow(max(0, sin(2 * Double.pi * 1.6 * held)), 2)
                let fade = min(1, (Landing.end - sinceLanding) / 1.0)
                frame.weight = Channel(intensity: tuning.fight * heft * (0.18 + 0.3 * squirm + 0.35 * breath) * fade, sharpness: 0.1)
            }

        case .ready, .lost:
            break
        }
        frame.weight.intensity = min(1, frame.weight.intensity * tuning.master)
        frame.texture.intensity = min(1, frame.texture.intensity * tuning.master)
        return frame
    }
}
