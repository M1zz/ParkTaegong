import RealityKit
import UIKit
import Foundation
import Testing
@testable import EgingLab

// Headless checks of the simulation, played by a scripted angler at a fixed 60 Hz step.
// Every run uses a seeded generator, so results repeat exactly.

/// SplitMix64: small, fast, and good enough for gameplay randomness.
struct SeededRNG: RandomNumberGenerator {
    private var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// Drives the simulation the way a player would, one frame at a time.
final class Angler {
    static let dt = 1.0 / 60.0
    let sim: EgingSimulation
    private(set) var time = 0.0

    init(seed: UInt64, egi: Egi = GearCatalog.egis[0], light: Light = .day, water: Water = .clear,
         residents: [Species] = Array(repeating: .bigfin, count: 4)) {
        sim = EgingSimulation(rng: SeededRNG(seed: seed), residents: residents)
        sim.egi = egi
        sim.setConditions(light: light, water: water)
    }

    func step() {
        sim.step(Self.dt)
        time += Self.dt
    }

    /// Steps until the condition holds. Returns false on timeout.
    @discardableResult
    func run(for seconds: Double, until done: () -> Bool) -> Bool {
        let end = time + seconds
        while time < end {
            if done() { return true }
            step()
        }
        return done()
    }

    /// Holds the cast button to full power, then releases.
    func castFull() {
        sim.beginCharge()
        run(for: 3) { sim.castPower > 0.99 }
        sim.releaseCast()
    }

    /// Standard pattern: let it sink to the bottom, pause, three jerks, let it fall again, wind in the slack.
    /// Reels in and recasts when the egi gets close. Returns the seconds until the first bite.
    func secondsToFirstBite(limit: Double) -> Double? {
        var jerksLeft = 0
        var wait = 0.0
        while time < limit {
            switch sim.phase {
            case .ready:
                castFull()
            case .bite:
                return time
            case .lost, .landed:
                sim.nextCast()
            case .inWater:
                if !sim.reeling {
                    if sim.egiX < 10 {
                        sim.reeling = true
                    } else if jerksLeft > 0 {
                        wait -= Self.dt
                        if wait <= 0 {
                            sim.jerk()
                            jerksLeft -= 1
                            wait = 0.5
                        }
                    } else if sim.onBottom {
                        // What the last jerks left lying loose is wound in first, or the next ones would move nothing.
                        if sim.loose > 1 {
                            sim.reeling = true
                        } else {
                            jerksLeft = 3
                            wait = 0.5
                        }
                    }
                } else if sim.egiX >= 10, sim.loose < 0.2 {
                    sim.reeling = false
                }
                step()
            default:
                step()
            }
        }
        return nil
    }
}

private func egi(_ id: String) -> Egi {
    GearCatalog.egis.first { $0.id == id }!
}

private let sardine = egi("tg35n-sardine")
private let orange = egi("tg35n-orange")
private let glow = egi("nr35n-glow")
private let keimura = egi("tg25s-keimura")

/// Mean time to first bite over many seeded sessions; sessions with no bite count as the limit.
private struct BiteStats {
    let mean: Double
    let bitten: Int
    let runs: Int
}

private func biteStats(_ egi: Egi, _ light: Light, _ water: Water = .clear,
                       runs: Int = 40, limit: Double = 300) -> BiteStats {
    var total = 0.0
    var bitten = 0
    for seed in 1...runs {
        let angler = Angler(seed: UInt64(seed), egi: egi, light: light, water: water)
        if let seconds = angler.secondsToFirstBite(limit: limit) {
            total += seconds
            bitten += 1
        } else {
            total += limit
        }
    }
    return BiteStats(mean: total / Double(runs), bitten: bitten, runs: runs)
}

// MARK: - Sinking

@Suite struct SinkTests {
    private func secondsToBottom(_ egi: Egi) -> Double {
        let angler = Angler(seed: 7, egi: egi)
        angler.castFull()
        let start = angler.time
        #expect(angler.run(for: 200) { angler.sim.onBottom })
        return angler.time - start
    }

    @Test func deepNormalShallowSinkClearlyDifferent() {
        let deep = secondsToBottom(egi("tg35d-purple"))
        let normal = secondsToBottom(sardine)
        let shallow = secondsToBottom(egi("tg35s-pink"))
        print(String(format: "sink to bottom: deep %.1fs, normal %.1fs, shallow %.1fs", deep, normal, shallow))
        #expect(normal > deep * 1.25)
        #expect(shallow > normal * 1.5)
    }

    @Test func liftingTheRodLiftsTheEgiWithIt() {
        let angler = Angler(seed: 3, egi: egi("tg35d-purple"))
        angler.castFull()
        let sim = angler.sim
        for _ in 0..<6_000 where !(sim.phase == .inWater && sim.onBottom) { sim.step(Angler.dt) }
        #expect(sim.onBottom)
        let depth = sim.egiDepth, distance = sim.egiX
        // A slow lift, too gentle to count as a jerk, still brings the egi up and in while it lasts.
        sim.rodLift = 0.3
        for _ in 0..<30 { sim.step(Angler.dt) }
        #expect(sim.egiDepth < depth - 0.3)
        #expect(sim.egiX < distance)
        // When the rod stops, the egi falls again.
        sim.rodLift = 0
        let top = sim.egiDepth
        for _ in 0..<120 { sim.step(Angler.dt) }
        #expect(sim.egiDepth > top)
    }

    @Test func everyBoatHasItsOwnCrowdAtItsOwnHours() {
        for place in Place.allCases { #expect(place.trips.count >= 2) }
        for trip in Trip.allCases {
            #expect(!trip.hours.isEmpty && (trip.fare > 0) == trip.place.isAfloat)      // only a walk is free
            #expect(Sea(place: trip.place, trip: trip).depth(at: 20) > 1)
            for light in Light.allCases {
                let sea = Sea.on(.now, at: trip.place, light, trip: trip)
                #expect(!sea.residents.isEmpty)
                // While the boat is out, it is over what it went for; at other hours, whoever lives at the place.
                if trip.hours.contains(light) {
                    #expect(sea.residents == trip.residents(light) && !trip.residents(light).isEmpty, "\(trip) \(light)")
                }
            }
        }
        // A boat is only a boat where it goes; ashore the place is as it always was.
        #expect(Sea(place: .breakwater, trip: .tairaba, light: .day).residents == Place.breakwater.residents(.day))
        #expect(Sea.on(.now, at: .boat, .day).residents == Place.boat.residents(.day))
    }

    @Test func badgesAreEarnedFromTheLogAlone() {
        func caught(_ species: Species = .bigfin, _ kilos: Double = 0.4, blind: Bool = false, at place: Place = .breakwater, _ light: Light = .day, day: Int = 0, sold: Int? = nil) -> CatchLog.Entry {
            CatchLog.Entry(date: Date(timeIntervalSince1970: 1_800_000_000 + 86_400 * Double(day)), species: species, weightKg: kilos, egiName: "", fightSeconds: 10,
                           hour: light.clock, blind: blind, place: place, soldFor: sold)
        }
        // Nothing caught, nothing earned; and all of them together come to no more than Game Center's thousand.
        #expect(Badge.allCases.allSatisfy { $0.progress([]) == 0 })
        #expect(Badge.allCases.map(\.points).reduce(0, +) <= 1000 && Badge.allCases.allSatisfy { $0.points <= 100 })
        #expect(Set(Badge.allCases.map(\.id)).count == Badge.allCases.count)
        let one = [caught()]
        #expect(Badge.first.progress(one) == 1 && Badge.ten.progress(one) == 0.1 && Badge.kilo.progress(one) == 0.4)
        // A big cuttlefish is no kilo bigfin.
        #expect(Badge.kilo.progress([caught(.cuttlefish, 1.2)]) == 0 && Badge.monster.progress([caught(.bigfin, 1.6)]) == 1)
        // Ten in a day fills the cooler; ten over ten days does not.
        #expect(Badge.limit.progress((0..<10).map { _ in caught() }) == 1 && Badge.limit.progress((0..<10).map { caught(day: $0) }) == 0.1)
        #expect(Badge.blind.progress((0..<10).map { caught(blind: $0 < 5) }) == 0.5)
        #expect(Badge.night.progress((0..<10).map { _ in caught(.swordtip, 0.2, .night) }) == 1)
        #expect(Badge.squids.progress(Species.allCases.filter { !$0.isFish }.map { caught($0) }) == 1)
        #expect(Badge.everything.progress(Species.allCases.map { caught($0) }) == 1 && Badge.everything.progress(one) < 0.1)
        #expect(Badge.everywhere.progress(Place.allCases.map { caught(at: $0) }) == 1)
        #expect(Badge.merchant.progress([caught(sold: 400_000), caught(sold: 600_000), caught()]) == 1)
    }

    @Test func legsAreBoughtOnceAndWornByThatEgiFromThenOn() {
        let store = UserDefaults(suiteName: "legs-test")!
        store.removePersistentDomain(forName: "legs-test")
        let purse = Purse(store: store), sim = EgingSimulation(rng: SeededRNG(seed: 1))
        purse.earn(10_000)
        let bare = egi("tg35n-sardine"), born = egi("sp20s-shrimp")
        #expect(bare.takesLegs && !born.takesLegs)      // the shrimp comes with its own
        sim.egi = bare
        #expect(!sim.egi.legs)
        purse.fit(bare, for: sim)
        // Tied on at once, paid for once, and they change how it falls and shows.
        #expect(sim.egi.legs && purse.money == 10_000 - Egi.legsPrice)
        #expect(sim.egi.secondsPerMeter > bare.secondsPerMeter && sim.egi.silhouette > bare.silhouette)
        purse.fit(bare, for: sim)
        #expect(purse.money == 10_000 - Egi.legsPrice)
        // Put away and taken out again, or tuned, it still has them; another egi does not.
        sim.egi = egi("tg35n-orange")
        #expect(!sim.egi.legs)
        sim.egi = bare.tuned(1)
        #expect(sim.egi.legs && sim.egi.tune == 1)
        // And after the game is closed and opened.
        let later = EgingSimulation(rng: SeededRNG(seed: 1))
        Purse(store: store).dress(later)
        later.egi = bare
        #expect(later.egi.legs)
        store.removePersistentDomain(forName: "legs-test")
    }

    @Test func liftingAloneNeverWalksTheEgiToShore() {
        let angler = Angler(seed: 3, egi: egi("tg35d-purple"))
        angler.castFull()
        let sim = angler.sim
        for _ in 0..<6_000 where !(sim.phase == .inWater && sim.onBottom) { sim.step(Angler.dt) }
        let distance = sim.egiX
        // Lifted and dropped again and again without a turn of the handle: it comes in by one sweep of the rod and no more.
        for _ in 0..<40 {
            sim.rodLift = 0.45
            for _ in 0..<30 { sim.step(Angler.dt) }
            sim.rodLift = 0
            for _ in 0..<150 { sim.step(Angler.dt) }
        }
        #expect(sim.phase == .inWater)
        #expect(distance - sim.egiX < EgingSimulation.rodSweep + 0.5)
        #expect(distance - sim.egiX > 0.5)
    }

    @Test func egiNeverGoesBelowSeabed() {
        let angler = Angler(seed: 3, egi: egi("tg35d-purple"))
        var deepestBelow = 0.0
        angler.castFull()
        // Sink, jerk, reel, and fight through several casts while watching the egi depth.
        for _ in 0..<20_000 {
            let sim = angler.sim
            deepestBelow = max(deepestBelow, sim.egiDepth - sim.seabedDepth(at: sim.egiX))
            switch sim.phase {
            case .ready: angler.castFull()
            case .bite: sim.jerk(); sim.reeling = true
            case .landed, .lost: sim.nextCast()
            case .inWater:
                if sim.onBottom { sim.jerk() }
                sim.reeling = sim.egiX < 12
            default: break
            }
            angler.step()
        }
        #expect(deepestBelow <= 1e-9)
    }
}

// MARK: - Color and light

@Suite struct ColorTests {
    @Test func nightGlowBitesMuchSooner() {
        let glowStats = biteStats(glow, .night)
        let natural = biteStats(sardine, .night)
        print("night: glow \(glowStats), natural \(natural)")
        #expect(glowStats.mean < natural.mean * 0.5)
    }

    @Test func clearDaylightNaturalWins() {
        let natural = biteStats(sardine, .day)
        let orangeStats = biteStats(orange, .day)
        let glowStats = biteStats(glow, .day)
        print("day clear: natural \(natural), orange \(orangeStats), glow \(glowStats)")
        #expect(natural.mean < orangeStats.mean)
        #expect(natural.mean < glowStats.mean)
    }

    @Test func duskOrangeWins() {
        let orangeStats = biteStats(orange, .dusk)
        let natural = biteStats(sardine, .dusk)
        let glowStats = biteStats(glow, .dusk)
        print("dusk clear: orange \(orangeStats), natural \(natural), glow \(glowStats)")
        #expect(orangeStats.mean < natural.mean)
        #expect(orangeStats.mean < glowStats.mean)
    }

    @Test func badlyMismatchedColorGetsFewBites() {
        // A clear, flashy egi at night has nothing to show.
        let stats = biteStats(keimura, .night)
        print("night keimura: \(stats)")
        #expect(Double(stats.bitten) <= Double(stats.runs) * 0.15)
    }
}

// MARK: - The wrong rig

@Suite struct RefusalTests {
    /// Fishes for five minutes; whether anything bit, and what the ones that turned away did not like.
    private func fish(_ egi: Egi, _ light: Light, _ species: Species, line: Line = GearCatalog.lines[0], seed: UInt64) -> (bit: Bool, refused: [Refusal]) {
        let angler = Angler(seed: seed, egi: egi, light: light, residents: Array(repeating: species, count: 4))
        angler.sim.line = line
        // Wound as that kind wants it wound: no faster than it will chase, and no slower.
        if let pace = species.habits.pace { angler.sim.handleTurnsPerSecond = min(pace.upperBound - 0.2, max(pace.lowerBound + 0.2, 2.2)) }
        var refused: [Refusal] = []
        angler.sim.onEvent = { if case .refused(let why) = $0 { refused.append(why) } }
        return (angler.secondsToFirstBite(limit: 300) != nil, refused)
    }

    @Test func theWrongRigIsLookedAtAndNeverTaken() {
        let big = egi("bw40n-mackerel"), small = egi("sp20s-shrimp"), thick = GearCatalog.lines.first { $0.id == "pe08" }!
        let wrong: [(Egi, Light, Species, Line, Refusal)] = [
            (big, .dusk, .swordtip, GearCatalog.lines[0], .tooBig), (small, .day, .bigfin, GearCatalog.lines[0], .tooSmall),
            (sardine, .night, .bigfin, GearCatalog.lines[0], .unseen), (sardine, .day, .bigfin, thick, .lineSeen)]
        for (egi, light, species, line, why) in wrong {
            let runs = (1...8).map { fish(egi, light, species, line: line, seed: $0) }
            #expect(runs.allSatisfy { !$0.bit && $0.refused.allSatisfy { $0 == why } })
            #expect(runs.count { !$0.refused.isEmpty } >= 6, "\(why)")      // seen to come, look and leave
        }
        // The same thick line is no matter if it is the color of water.
        let faint = GearCatalog.lines.first(where: \.faint)!
        #expect((1...8).count { fish(sardine, .day, .bigfin, line: faint, seed: $0).bit } >= 6)
    }

    /// What is not food to it is not even looked at: no bite, and no turning away either.
    @Test func eachFishTakesItsOwnKindOfLure() {
        let worm = egi("wr15-shrimp"), jig = egi("jg20-silver")
        for seed in 1...4 as ClosedRange<UInt64> {
            for (lure, species) in [(sardine, Species.rockfish), (worm, .bigfin), (worm, .mackerel)] {
                let run = fish(lure, .dusk, species, seed: seed)
                #expect(!run.bit && run.refused.isEmpty, "\(lure.id) \(species)")
            }
        }
        #expect((1...6).count { fish(worm, .dusk, .rockfish, seed: $0).bit } >= 4)
        #expect((1...6).count { fish(jig, .dusk, .mackerel, seed: $0).bit } >= 4)
    }

    /// Fish that chase take a lure that swims steadily past, off the bottom.
    @Test func aSwimmingLureIsChased() {
        func bites(winding: Bool) -> Int {
            (1...6 as ClosedRange<UInt64>).count { seed in
                let angler = Angler(seed: seed, egi: egi("mn120-red"), light: .dusk, residents: Array(repeating: .seaBass, count: 4))
                angler.castFull()
                let sim = angler.sim
                for _ in 0..<(60 * 60) where sim.phase == .inWater || sim.phase == .flying {
                    sim.reeling = winding && (sim.reeling || sim.egiDepth > 1.5)
                    sim.handleTurnsPerSecond = 1.4
                    sim.step(Angler.dt)
                }
                return sim.phase == .bite
            }
        }
        #expect(bites(winding: true) >= 4 && bites(winding: false) <= 1)
    }

    /// Nobody is ever left without a rig that is taken, with only what everyone starts with.
    /// A few fish are for the lures in the shop, but never all that live in a place.
    @Test func whatEveryoneHasAlwaysSuitsEveryKind() {
        let start = Date(timeIntervalSince1970: 1_797_600_000), sim = EgingSimulation(residents: [])
        for day in 0..<60 {
            for place in Place.allCases {
                for light in Light.allCases {
                    sim.go(to: Sea.on(start.addingTimeInterval(Double(day) * 86_400), at: place, light))
                    for species in sim.sea.kinds {
                        Tackle.best(for: species, in: sim).put(on: sim)
                        if [.seaBass, .redBream, .hairtail].contains(species) {
                            let sold = GearCatalog.egis.contains { sim.refusal(of: species, egi: $0, line: GearCatalog.lines[0]) == nil }
                            #expect(sim.refusal(of: species) != nil && sold, "\(species) \(place) \(light) \(sim.water)")
                            continue
                        }
                        #expect(sim.refusal(of: species) == nil, "\(species) \(place) \(light) \(sim.water) \(sim.egi.id)")
                    }
                }
            }
        }
    }
}

// MARK: - Punch

@Suite struct PunchTests {
    /// Fishes until a squid punches the egi, and stops there.
    private func punched(seed: UInt64) -> Angler? {
        let angler = Angler(seed: seed)
        var seen = false
        angler.sim.onEvent = { if case .punch = $0 { seen = true } }
        var wait = 0.0
        while angler.time < 400 {
            switch angler.sim.phase {
            case .ready: angler.castFull()
            case .landed, .lost: angler.sim.nextCast()
            case .inWater:
                wait -= Angler.dt
                if angler.sim.egiX < 10 { angler.sim.nextCast() }
                else if wait <= 0, angler.sim.onBottom || angler.sim.count > 4 { angler.sim.jerk(); wait = 2 }
            default: break
            }
            angler.step()
            if seen { return angler.sim.phase == .inWater ? angler : nil }
        }
        return nil
    }

    @Test func strikingOnAPunchCostsInterestAndWaitingTemptsTheSquid() throws {
        var checked = 0
        for seed in 1...20 {
            guard let angler = punched(seed: UInt64(seed)), let other = punched(seed: UInt64(seed)),
                  let before = angler.sim.squids.first(where: { $0.punchTime > 0 }) else { continue }
            checked += 1
            // Struck: warier, told why, still not hooked, and not frightened off for good.
            var whiffed = false
            angler.sim.onEvent = { if case .whiff = $0 { whiffed = true } }
            for _ in 0..<15 { angler.step() }
            angler.sim.jerk()
            let struck = try #require(angler.sim.squids.first { $0.id == before.id })
            #expect(whiffed && angler.sim.phase == .inWater)
            #expect(struck.interest < before.interest && struck.mode != .spooked)
            // Left alone: no bite while the punch lasts, then keener than before.
            let id = try #require(other.sim.squids.first { $0.punchTime > 0 }).id
            for _ in 0..<40 where other.sim.phase == .inWater { other.step() }
            if let waited = other.sim.squids.first(where: { $0.id == id }) { #expect(waited.temptedTime > 0) }
        }
        #expect(checked >= 5)
    }

    /// A jab is all crack and a bite is all weight, on the dullest gear and the best.
    @Test func punchAndBiteAreToldApartOnAnyGear() {
        for feel in [0.3, 0.6, 1.0] {
            let punch = HapticRecipe.taps(for: .punch, sensitivity: feel, dragSmoothness: 0.6)
            let bite = HapticRecipe.taps(for: .bite, sensitivity: feel, dragSmoothness: 0.6)
            #expect(punch.allSatisfy { $0.intensity > 0.25 && $0.sharpness > 0.9 })
            #expect(bite.allSatisfy { $0.sharpness < 0.2 })
        }
    }
}

// MARK: - Fight

/// An angler who pumps the rod: raises it while the squid lets them, then lowers it and winds up the line that leaves.
struct Pumper {
    var raising = false
    var down = 0.6      // how fast the rod is lowered, in rod heights a second

    mutating func play(_ sim: EgingSimulation, mayPull: Bool) {
        var rate = 0.0
        if raising {
            sim.reeling = false
            if mayPull { rate = 0.8 }
            if sim.rodRaise >= 1 { raising = false }
        } else {
            if sim.rodRaise > 0.3 { rate = -down }
            sim.reeling = sim.slack > 0.1 || mayPull
            if sim.rodRaise <= 0.3, sim.slack < 0.15 { raising = true }
        }
        sim.rodRaise = min(1, max(0.25, sim.rodRaise + rate * Angler.dt))
        sim.rodLift = rate * 0.38      // the same movement, as the gyroscope reads it
    }
}

@Suite struct FightTests {
    private let roughReel = GearCatalog.reels.first { $0.id == "current-2500s" }!

    /// Hooks a squid of the given weight at 30 m and plays the fight with a fixed reeling plan.
    private func fight(weight: Double, drag: Double, reel: Reel, line: Line = GearCatalog.lines[1], rodLift: Double = 0,
                       seed: UInt64 = 11, pumps: Bool = false, reeling: (Double, EgingSimulation) -> Bool, limit: Double = 180) -> Phase {
        let angler = Angler(seed: seed)
        angler.sim.reel = reel
        angler.sim.line = line
        angler.sim.drag = drag
        angler.sim.rodLift = rodLift
        let squid = Squid(x: 30, depth: 3, weight: weight, wariness: 0.25 + 0.3 * weight / 2)
        angler.sim.startFight(with: squid, at: 30)
        let start = angler.time
        var pumper = Pumper()
        angler.run(for: limit) {
            let mayPull = reeling(angler.time - start, angler.sim)
            if pumps { pumper.play(angler.sim, mayPull: mayPull) } else { angler.sim.reeling = mayPull }
            return angler.sim.phase != .fight
        }
        return angler.sim.phase
    }

    private func lostReason(_ phase: Phase) -> String? {
        if case .lost(let reason) = phase { return reason }
        return nil
    }

    @Test func midSquidLandsWhenWoundBetweenItsSurges() {
        let phase = fight(weight: 0.8, drag: 0.8, reel: roughReel) { _, sim in sim.surge < 0.3 }
        if case .landed = phase {} else { Issue.record("expected landed, got \(phase)") }
    }

    private func isLanded(_ phase: Phase) -> Bool {
        if case .landed = phase { return true }
        return false
    }

    /// Whether the line parts is a matter of the squid's weight: a small one has not the mass to break it.
    @Test func smallSquidIsWoundStraightInThroughItsSurges() {
        for seed in 1...8 {
            let phase = fight(weight: 0.5, drag: 0.8, reel: roughReel, seed: UInt64(seed)) { _, _ in true }
            #expect(isLanded(phase), "seed \(seed): \(phase)")
        }
    }

    @Test func bigSquidWoundThroughItsSurgesBreaksTheLine() {
        for seed in 1...8 {
            let phase = fight(weight: 1.8, drag: 1.5, reel: roughReel, seed: UInt64(seed)) { _, _ in true }
            #expect(lostReason(phase)?.contains("끊어") == true, "seed \(seed): \(phase)")
        }
    }

    @Test func bigSquidLandsWhenDrawnBetweenItsSurges() {
        for seed in 1...8 {
            let phase = fight(weight: 1.8, drag: 1.5, reel: roughReel, seed: UInt64(seed), pumps: true) { _, sim in sim.surge < 0.1 }
            #expect(isLanded(phase), "seed \(seed): \(phase)")
        }
    }

    /// Raising the rod into its runs is no safer than winding into them.
    @Test func bigSquidHeavedThroughItsSurgesBreaksTheLine() {
        // As wary as one its size really is, so its runs are as long as they really are.
        let wariness = Species.bigfin.habits.wariness + 0.3 * 1.8 / Species.bigfin.habits.weights.upperBound + 0.125
        func lost(mayPull: (EgingSimulation) -> Bool) -> Int {
            (1...60).count { seed in
                let sim = EgingSimulation(rng: SeededRNG(seed: UInt64(seed)))
                var pumper = Pumper()
                sim.startFight(with: Squid(x: 25, depth: 3, weight: 1.8, wariness: wariness), at: 25)
                for _ in 0..<(120 * 60) where sim.phase == .fight { pumper.play(sim, mayPull: mayPull(sim)); sim.step(Angler.dt) }
                return lostReason(sim.phase)?.contains("끊어") == true
            }
        }
        let heaved = lost { _ in true }, eased = lost { $0.surge < 0.1 }
        #expect(heaved >= 15 && eased == 0, "heaved \(heaved), eased \(eased)")
    }

    /// A reel is not a winch: a small squid is as well wound in, a big one comes far sooner to the rod.
    @Test func rodBringsInABigSquidAndTheReelASmallOne() {
        func seconds(_ weight: Double, pumps: Bool) -> Double {
            let sim = EgingSimulation(rng: SeededRNG(seed: 6))
            var pumper = Pumper(), time = 0.0
            sim.startFight(with: Squid(x: 25, depth: 3, weight: weight, wariness: 0.5), at: 25)
            while sim.phase == .fight, time < 300 {
                let mayPull = sim.surge < 0.1
                if pumps { pumper.play(sim, mayPull: mayPull) } else { sim.reeling = mayPull }
                sim.step(Angler.dt)
                time += Angler.dt
            }
            #expect(isLanded(sim.phase), "\(weight)kg: \(sim.phase)")
            return time
        }
        #expect(seconds(0.3, pumps: false) <= seconds(0.3, pumps: true))
        #expect(seconds(1.6, pumps: false) > 1.5 * seconds(1.6, pumps: true))
    }

    /// Lowering the rod leaves line that winds freely. Left hanging, it costs a small squid.
    @Test func lineLeftByALoweredRodWindsFreelyOrLosesTheSquid() {
        func lowered(reeling: Bool) -> EgingSimulation {
            let sim = EgingSimulation(rng: SeededRNG(seed: 5))
            sim.rodRaise = 1
            sim.step(Angler.dt)
            sim.startFight(with: Squid(x: 20, depth: 3, weight: 0.3, wariness: 0.5), at: 20)
            for _ in 0..<60 { sim.step(Angler.dt) }
            sim.rodRaise = 0.2
            sim.step(Angler.dt)
            #expect(sim.slack > 2 && sim.tautness == 0)
            sim.reeling = reeling
            #expect(!reeling || sim.handleSpeed == sim.handleTurnsPerSecond)
            for _ in 0..<(3 * 60) where sim.phase == .fight { sim.step(Angler.dt) }
            return sim
        }
        let wound = lowered(reeling: true)
        #expect(wound.phase == .fight && wound.slack < 0.1 && wound.slackWound > 1)
        #expect(lostReason(lowered(reeling: false).phase)?.contains("느슨") == true)
    }

    /// A hand is never quite still; the squid must not come in for that.
    /// The rod goes up by its whole sweep in half a second, with the reel still, and the squid is followed for `seconds`.
    private func raised(_ weight: Double, for seconds: Double) -> (sim: EgingSimulation, knocks: Int, lineBefore: Double) {
        let sim = EgingSimulation(rng: SeededRNG(seed: 5))
        sim.drag = 10
        sim.step(Angler.dt)
        sim.startFight(with: Squid(x: 20, depth: 3, weight: weight, wariness: 0.5), at: 20)
        let before = sim.lineOut
        var knocks = 0
        sim.onEvent = { if case .heave = $0 { knocks += 1 } }
        for step in 1...Int(seconds * 60) {
            sim.rodRaise = min(1, Double(step) / 30)
            sim.step(Angler.dt)
        }
        return (sim, knocks, before)
    }

    @Test func raisingTheRodWindsNoLine() {
        let (sim, knocks, before) = raised(0.8, for: 2)
        #expect(sim.reach < before - 1.5 && sim.lineOut == before && knocks > 4)
        sim.reeling = true
        sim.handleTurnsPerSecond = 2
        for _ in 0..<60 { sim.step(Angler.dt) }
        #expect(sim.lineOut < before - 0.2)
    }

    @Test func heavySquidComesSlowlyAfterTheRodAndFillsTheHand() {
        let small = raised(0.3, for: 0.6).sim, big = raised(2, for: 0.6).sim
        #expect(small.reach < big.reach - 0.5 && big.bend > 1.5 * small.bend)
        let light = Feel.frame(small, time: 0, tuning: FeelTuning()).weight, heavy = Feel.frame(big, time: 0, tuning: FeelTuning()).weight
        #expect(heavy.intensity > 1.5 * light.intensity && heavy.sharpness < 0.1)
    }

    @Test func jerkingWindsNoLine() {
        let sim = EgingSimulation(rng: SeededRNG(seed: 5), residents: [])
        sim.beginCharge()
        sim.releaseCast(snap: 0.8)
        for _ in 0..<600 { sim.step(Angler.dt) }
        let before = sim.lineOut, near = sim.egiX
        for step in 0..<240 {
            if step % 60 == 0 { sim.jerk() }
            sim.step(Angler.dt)
        }
        #expect(sim.egiX < near - 1 && sim.lineOut == before)
    }

    @Test func tremblingHandBringsNothingIn() {
        let sim = EgingSimulation(rng: SeededRNG(seed: 5))
        sim.rodRaise = 0.6
        sim.step(Angler.dt)
        sim.startFight(with: Squid(x: 20, depth: 3, weight: 0.8, wariness: 0.5), at: 20)
        for step in 0..<600 {
            sim.rodRaise = 0.6 + 0.02 * sin(Double(step) * 0.8)
            sim.step(Angler.dt)
        }
        #expect(sim.phase == .fight && sim.egiX > 19)
    }

    /// The heaviest squid a line stands when wound straight through every surge. Thicker line stands more.
    @Test func thickerLineForgivesABiggerSquid() {
        func heaviest(_ line: Line) -> Double {
            var best = 0.0
            for weight in stride(from: 0.2, through: 2.0, by: 0.1) {
                let drag = max(0.8, 0.5 + 0.5 * weight)
                let phase = fight(weight: weight, drag: drag, reel: roughReel, line: line) { _, _ in true }
                if lostReason(phase)?.contains("끊어") == true { break }
                best = weight
            }
            return best
        }
        let limits = GearCatalog.lines.map(heaviest)
        print("heaviest squid wound straight in, by line: \(limits)")
        #expect(limits[0] >= 0.3)                    // the thinnest line still takes the small ones
        #expect(limits[0] < limits[1] && limits[1] < limits[2])
        #expect(limits[1] < 0.8)                     // and on the usual one anything decent has to be played
    }

    /// Brought in close it bolts once more, however tired, and only once.
    @Test func squidMakesOneLastRunNearTheShore() {
        var kicks: [(x: Double, force: Double)] = []
        let sim = EgingSimulation(rng: SeededRNG(seed: 4))
        sim.onEvent = { [unowned sim] in if case .jet(let force) = $0 { kicks.append((sim.egiX, force)) } }
        sim.startFight(with: Squid(x: 25, depth: 3, weight: 1.2, wariness: 0.5), at: 25)
        for _ in 0..<7200 where sim.phase == .fight {
            sim.reeling = sim.surge < 0.1
            sim.step(Angler.dt)
        }
        #expect(isLanded(sim.phase))
        let tired = kicks.filter { $0.x > 7 }.suffix(4).map(\.force).max() ?? 0
        let last = kicks.first { $0.x <= 7 }?.force ?? 0
        #expect(last > 1.2 * tired, "last \(last), tired \(tired)")
    }

    /// Big squid must not stall: played well with the rod pumped and the drag as it comes, every size comes in.
    @Test func everySizeComesInWithinAMinuteOrTwoWhenPlayed() {
        for weight in [0.5, 1.2, 2.0] {
            let sim = EgingSimulation(rng: SeededRNG(seed: 6))
            var pumper = Pumper()
            sim.startFight(with: Squid(x: 25, depth: 3, weight: weight, wariness: 0.5), at: 25)
            for _ in 0..<(100 * 60) where sim.phase == .fight { pumper.play(sim, mayPull: sim.surge < 0.1); sim.step(Angler.dt) }
            #expect(isLanded(sim.phase), "\(weight)kg: \(sim.phase) at \(sim.egiX) m")
        }
    }

    /// Every jet starts with a kick the hand is told about, sized by the squid.
    @Test func jetsAreAnnouncedAndSizedByWeight() {
        func kicks(_ weight: Double) -> [Double] {
            let sim = EgingSimulation(rng: SeededRNG(seed: 5))
            var forces: [Double] = []
            sim.onEvent = { if case .jet(let force) = $0 { forces.append(force) } }
            sim.drag = 1.5
            sim.rodRaise = 1     // held high: tight without pulling
            sim.startFight(with: Squid(x: 30, depth: 3, weight: weight, wariness: 0.5), at: 30)
            for _ in 0..<600 where sim.phase == .fight { sim.step(1.0 / 60) }
            return forces
        }
        let small = kicks(0.3), big = kicks(1.5)
        #expect(small.count >= 4 && big.count >= 4)
        #expect(big.max()! > small.max()! * 3)
        let tap = { (force: Double) in HapticRecipe.taps(for: .jet(force: force), sensitivity: 0.8, dragSmoothness: 0.6)[0].intensity }
        #expect(tap(1.5) > tap(0.3) * 1.8)
    }

    /// The hand turns harsh well before the line parts, so a player who feels it can still let go,
    /// with the drag left where it was: it cannot be reached during a fight.
    @Test func lettingGoWhenTheHandTurnsHarshSavesABigSquid() {
        for weight in [0.3, 0.8, 1.2, 1.8, 2.0] { for seed in 1...8 {
            var harshFor = 0.0, calmFor = 1.0
            let phase = fight(weight: weight, drag: EgingSimulation().drag, reel: roughReel, seed: UInt64(seed), pumps: true) { t, sim in
                // Stops 0.3 s after feeling it, even if it has passed by then, and winds again after a moment of calm.
                let harsh = Feel.frame(sim, time: t, tuning: FeelTuning()).texture.intensity > 0.3
                if harsh || harshFor > 0 {
                    harshFor += Angler.dt
                    if harshFor > 0.3 { calmFor = 0; if !harsh { harshFor = 0 } }
                } else {
                    calmFor += Angler.dt
                }
                return calmFor > 0.6
            }
            #expect(isLanded(phase), "\(weight)kg seed \(seed): \(phase)")
        } }
    }

    /// The handle tells you when to wind: it all but stops under a running squid and comes light as it rests.
    @Test func handleIsHeavyWhileTheSquidRunsAndLightAsItRests() {
        func speeds(_ weight: Double) -> (slowest: Double, fastest: Double) {
            let sim = EgingSimulation(rng: SeededRNG(seed: 5))
            sim.startFight(with: Squid(x: 30, depth: 3, weight: weight, wariness: 0.5), at: 30)
            sim.drag = 3
            sim.reeling = true
            var all: [Double] = []
            for step in 0..<150 where sim.phase == .fight { sim.step(Angler.dt); if step > 30 { all.append(sim.handleSpeed) } }
            return (all.min()! / sim.handleTurnsPerSecond, all.max()! / sim.handleTurnsPerSecond)
        }
        let big = speeds(1.8), small = speeds(0.3)
        print("handle, big \(big), small \(small)")
        #expect(big.slowest < 0.1 && big.fastest > 2.5 * big.slowest)
        #expect(small.fastest > 0.6 && big.fastest < 0.5)     // and a big one is heavy even at rest
        #expect(small.slowest > big.slowest * 2)
    }

    /// Each way of losing a squid has its own feel: an empty hand, and a harsh one. Between them it is smooth.
    @Test func slackSafeAndOverloadedLinesFeelDifferent() {
        func feel(weight: Double, reeling: Bool, lift: Double) -> (weight: Double, texture: Double) {
            let sim = EgingSimulation(rng: SeededRNG(seed: 5), residents: Array(repeating: .bigfin, count: 4))
            sim.startFight(with: Squid(x: 30, depth: 3, weight: weight, wariness: 0.5), at: 30)
            sim.drag = 1.5
            sim.reeling = reeling
            sim.rodLift = lift
            var last = 0.0, harshest = 0.0
            for step in 0..<120 where sim.phase == .fight {
                sim.step(Angler.dt)
                let frame = Feel.frame(sim, time: Double(step) * Angler.dt, tuning: FeelTuning())
                last = frame.weight.intensity
                harshest = max(harshest, frame.texture.intensity)
            }
            return (last, harshest)
        }
        let slack = feel(weight: 0.3, reeling: false, lift: -1)
        let safe = feel(weight: 0.3, reeling: true, lift: 0)
        let overloaded = feel(weight: 2, reeling: true, lift: 0)
        #expect(slack.weight < 0.02 && slack.texture == 0)
        #expect(safe.weight > 0.15 && safe.texture == 0)
        #expect(overloaded.texture > 0.4)
    }

    @Test func smallSquidLostToSlackWhenReelingStops() {
        let phase = fight(weight: 0.3, drag: 0.8, reel: roughReel) { t, _ in t < 3 }
        #expect(lostReason(phase)?.contains("느슨") == true, "got \(phase)")
    }

    @Test func largeSquidCannotBeLandedAtMinimumDrag() {
        let phase = fight(weight: 2.0, drag: 0.3, reel: roughReel) { _, _ in true }
        if case .landed = phase { Issue.record("landed a 2kg squid at 0.3kg drag") }
    }

    @Test func smallSquidTearsWhenHeavedOnATightDrag() {
        let phase = fight(weight: 0.4, drag: roughReel.maxDrag, reel: roughReel, rodLift: 1) { _, _ in true }
        #expect(lostReason(phase)?.contains("다리") == true, "got \(phase)")
    }
}

// MARK: - Kinds

@Suite struct SpeciesTests {
    private enum Way { case jerking, crawling }

    /// Fishes one way over both kinds, and counts which of them bites first in each session.
    private func bites(_ way: Way, _ residents: [Species] = [.bigfin, .bigfin, .bigfin, .bigfin, .cuttlefish, .cuttlefish], runs: Int = 30) -> [Species: Int] {
        var counts: [Species: Int] = [:]
        for seed in 1...runs {
            let angler = Angler(seed: UInt64(seed), residents: residents)
            let sim = angler.sim
            if way == .jerking {
                _ = angler.secondsToFirstBite(limit: 200)
            } else {
                while angler.time < 200, sim.phase != .bite {
                    if sim.phase == .ready { angler.castFull() }
                    if case .lost = sim.phase { sim.nextCast() }
                    sim.handleTurnsPerSecond = 0.5
                    sim.reeling = sim.phase == .inWater && sim.onBottom
                    angler.step()
                }
            }
            angler.step()       // the taker is drawn onto the egi
            guard sim.phase == .bite, let taker = sim.squids.first(where: { $0.x == sim.egiX && $0.depth == sim.egiDepth })
            else { continue }
            counts[taker.species, default: 0] += 1
        }
        return counts
    }

    @Test func crawlingTheBottomIsForCuttlefishAndJerkingForBigfin() {
        let crawled = bites(.crawling), jerked = bites(.jerking)
        print("crawled: \(crawled), jerked: \(jerked)")
        #expect(crawled[.cuttlefish, default: 0] >= 20 && crawled[.bigfin, default: 0] <= 3)
        #expect(jerked[.bigfin, default: 0] >= 3 * max(1, jerked[.cuttlefish, default: 0]))
    }

    @Test func aSlowReelCrawlsAndAQuickOneLifts() {
        let angler = Angler(seed: 3, residents: []), sim = angler.sim
        angler.castFull()
        #expect(angler.run(for: 120) { sim.onBottom })
        let start = sim.egiX
        sim.reeling = true
        sim.handleTurnsPerSecond = 0.5
        angler.run(for: 2) { false }
        #expect(sim.dragging && sim.onBottom && sim.egiX < start - 0.5)
        #expect(abs(sim.egiDepth - sim.seabedDepth(at: sim.egiX)) < 0.001)
        sim.handleTurnsPerSecond = 2.2
        angler.run(for: 0.5) { false }
        #expect(!sim.dragging && !sim.onBottom && sim.egiDepth < sim.seabedDepth(at: sim.egiX))
    }

    @Test func cuttlefishStayOnTheBottomAndNeverPunch() {
        let angler = Angler(seed: 5, residents: Array(repeating: .cuttlefish, count: 6)), sim = angler.sim
        var punches = 0
        sim.onEvent = { if case .punch = $0 { punches += 1 } }
        for _ in 0..<60 {
            angler.run(for: 3) { sim.phase == .bite }
            if sim.phase == .ready { angler.castFull() }
            if sim.phase == .bite { sim.nextCast() }
            sim.jerk()
            for squid in sim.squids { #expect(sim.seabedDepth(at: squid.x) - squid.depth < 0.5) }
        }
        #expect(punches == 0)
    }

    @Test func cuttlefishTearsOffWhenWoundFastAndComesInWhenWoundSlowly() {
        func land(_ turns: Double) -> Phase {
            let sim = EgingSimulation(rng: SeededRNG(seed: 8))
            sim.startFight(with: Squid(species: .cuttlefish, x: 20, depth: 4, weight: 0.4, wariness: 0.4), at: 20)
            sim.reeling = true
            sim.handleTurnsPerSecond = turns
            for _ in 0..<7200 where sim.phase == .fight { sim.step(Angler.dt) }
            return sim.phase
        }
        if case .landed = land(1.5) {} else { Issue.record("slow: \(land(1.5))") }
        if case .lost(let reason) = land(3.8) { #expect(reason.contains("갑오징어")) } else { Issue.record("fast: \(land(3.8))") }
    }

    /// One squid at a time: its punches come singly, with room between them to think.
    @Test func punchesComeFromOneSquidAtATime() {
        for seed in 1...10 {
            let angler = Angler(seed: UInt64(seed), egi: orange, light: .dusk)
            var times: [Double] = []
            angler.sim.onEvent = { [unowned angler] in if case .punch = $0 { times.append(angler.time) } }
            _ = angler.secondsToFirstBite(limit: 120)
            let gaps = zip(times.dropFirst(), times).map { $0 - $1 }
            #expect(gaps.filter { $0 < 2 }.count * 5 <= gaps.count, "seed \(seed): \(gaps)")
        }
    }

    /// Squid tire of one egi and come back to it once others have been thrown.
    @Test func sameEgiOverAndOverDrawsFewerBitesAndChangingItBringsThemBack() {
        func bites(changing: Bool) -> (count: Int, weary: Bool) {
            var total = 0, weary = false
            for seed in 1...6 {
                let angler = Angler(seed: UInt64(seed), egi: orange, light: .dusk)
                let pair = [orange, egi("tg35d-purple"), egi("df30n-brown")]
                var turn = 0
                while angler.time < 900 {
                    guard angler.secondsToFirstBite(limit: 900) != nil else { break }
                    total += 1
                    angler.sim.nextCast()
                    turn += 1
                    if changing { angler.sim.egi = pair[turn % 3] }
                }
                weary = weary || angler.sim.isWeary(of: orange)
            }
            return (total, weary)
        }
        let same = bites(changing: false), changed = bites(changing: true)
        print("bites in 90 minutes, same egi \(same), changing \(changed)")
        #expect(same.weary && !changed.weary)
        #expect(Double(changed.count) > 1.3 * Double(same.count))
        #expect(same.count > 45)        // tired of it, not gone: still a bite every two minutes
    }

    @Test func hitRateIsCastsThatDrewABite() {
        let tally = EgiTally(counts: [:])
        tally.saves = false
        #expect(tally.counts[orange.id]?.rate == nil)
        for bites in [0, 1, 3, 0] {
            tally.cast(orange)
            for _ in 0..<bites { tally.bite(orange) }
        }
        #expect(tally.counts[orange.id] == .init(casts: 4, bitten: 2))
        #expect(tally.counts[orange.id]?.rate == 0.5 && tally.counts[glow.id] == nil)
    }

    /// Pound for pound a cuttlefish is the heavier pull and the weaker kick.
    @Test func cuttlefishIsADeadWeightAndSquidAKick() {
        func fight(_ species: Species) -> (rest: Double, peak: Double, landed: Bool) {
            let angler = Angler(seed: 9), sim = angler.sim
            sim.startFight(with: Squid(species: species, x: 25, depth: 3, weight: 0.5, wariness: 0.4), at: 25)
            var pulls: [Double] = []
            angler.run(for: 2.9) { pulls.append(sim.tension); return false }
            let settled = pulls.dropFirst(30).sorted()
            sim.reeling = true
            sim.handleTurnsPerSecond = 1.5
            angler.run(for: 90) { sim.phase != .fight }
            var landed = false
            if case .landed(let record) = sim.phase { landed = record.species == species }
            return (settled[settled.count / 10], settled.last ?? 0, landed)
        }
        let cuttlefish = fight(.cuttlefish), bigfin = fight(.bigfin)
        #expect(cuttlefish.rest > 1.5 * bigfin.rest)
        #expect(cuttlefish.peak - cuttlefish.rest < 0.7 * (bigfin.peak - bigfin.rest))
        #expect(cuttlefish.landed && bigfin.landed)
    }
}

// MARK: - Collection

@Suite struct CollectionTests {
    private func entry(_ kg: Double, _ light: Light, _ species: Species = .bigfin) -> CatchLog.Entry {
        CatchLog.Entry(species: species, weightKg: kg, egiName: "egi", fightSeconds: 20, hour: light.clock)
    }

    @Test func everyCatchGoesToItsSizeAndHourHeaviestFirst() {
        let book = SquidCollection([entry(0.3, .day), entry(1.1, .dusk), entry(1.4, .dusk), entry(1.2, .night), entry(0.3, .day, .cuttlefish)])
        #expect(book.filled(.bigfin) == 3 && book.filled(.cuttlefish) == 1 && book.filled == 4)
        #expect(SquidCollection.total(.bigfin) == 15 && SquidCollection.total(.cuttlefish) == 9)
        #expect(book.catches[.init(species: .bigfin, size: Species.bigfin.sizes[3], light: .dusk)]?.map(\.weightKg) == [1.4, 1.1])
        #expect(book.catches[.init(species: .bigfin, size: Species.bigfin.sizes[0], light: .day)]?.count == 1)
        #expect(SquidCollection([]).filled == 0)
    }

    @Test func classesMeetAtTheirEdges() {
        let bigfin = Species.bigfin
        #expect([0.349, 0.35, 0.999, 1, 1.5].map { bigfin.size(of: $0).id } == [0, 1, 2, 3, 4])
        #expect(Species.cuttlefish.size(of: 0.4).id == 2)
        #expect(bigfin.sizes[0].range == "~0.35kg" && bigfin.sizes[3].range == "1~1.5kg" && bigfin.sizes[4].range == "1.5kg~")
    }

    @Test func onlyCatchesMadeByFeelTurnAPlaceGold() {
        var looked = entry(1.2, .dusk), felt = entry(0.3, .day)
        looked.blind = false
        felt.blind = true
        let book = SquidCollection([looked, felt, entry(0.9, .night)])
        #expect(book.filled(.bigfin) == 3 && book.golden(.bigfin) == 1 && book.golden(.cuttlefish) == 0)
        looked.blind = true
        #expect(SquidCollection([looked, felt]).golden(.bigfin) == 2)
    }

    /// Logs kept by earlier versions must open whole.
    @Test func catchesLoggedBeforeThereWereTwoKindsAreBigfin() throws {
        let old = #"[{"id":"3F2504E0-4F89-41D3-9A0C-0305E82C3301","date":0,"weightKg":1.2,"egiName":"egi","fightSeconds":20,"hour":"18:30","memo":"첫 수"}]"#
        let entries = try JSONDecoder().decode([CatchLog.Entry].self, from: Data(old.utf8))
        #expect(entries.first?.species == .bigfin && entries.first?.memo == "첫 수")
        #expect(entries.first?.blind == nil)        // unknown, and not claimed either way
        let cuttlefish = [entry(0.3, .day, .cuttlefish)]
        #expect(try JSONDecoder().decode([CatchLog.Entry].self, from: JSONEncoder().encode(cuttlefish)) == cuttlefish)
    }

    /// No place may be impossible to fill: every size has to swim at every hour.
    @Test func everyPlaceCanBeFilled() {
        for light in Light.allCases {
            var seen: Set<SquidCollection.Place> = []
            for place in Place.allCases {
                let sim = EgingSimulation(rng: SeededRNG(seed: 2))
                sim.go(to: Sea(place: place, light: light))
                for _ in 0..<100 { sim.respawnSquids(); seen.formUnion(sim.squids.map { .init(species: $0.species, size: $0.species.size(of: $0.weight), light: light) }) }
            }
            #expect(seen.allSatisfy { $0.species.lights.contains(light) })
            #expect(seen.count == Species.allCases.filter { $0.lights.contains(light) }.reduce(0) { $0 + $1.sizes.count })
        }
    }
}

// MARK: - The sea

@Suite struct SeaTests {
    /// Casts to a set distance, works the egi there, and says whether anything took it within the time.
    private func bites(_ sea: Sea, power: Double, seconds: Double = 200) -> Int {
        (1...20).count { seed in
            let sim = EgingSimulation(rng: SeededRNG(seed: UInt64(seed)))
            sim.go(to: sea)
            var time = 0.0, jerks = 0, wait = 0.0
            while time < seconds, sim.phase != .bite {
                if case .lost = sim.phase { sim.nextCast() }
                if sim.phase == .ready { sim.beginCharge(); sim.releaseCast(snap: power); jerks = 0 }
                if sim.phase == .inWater {
                    wait -= Angler.dt
                    if sim.egiX < 7 { sim.nextCast() } else if sim.onBottom, jerks == 0 { jerks = 3; wait = 0.4 }
                    if jerks > 0, wait <= 0 { sim.jerk(); jerks -= 1; wait = 0.5 }
                }
                sim.step(Angler.dt)
                time += Angler.dt
            }
            return sim.phase == .bite
        }
    }

    @Test func throwingShortPaysOnlyWhenTheSquidAreIn() {
        let far = Sea(light: .day, school: 32), near = Sea(light: .day, school: 13)
        #expect(bites(far, power: 1) >= 18 && bites(far, power: 0.05) <= 8)
        #expect(bites(near, power: 0.05) >= 18)
    }

    @Test func highWaterBringsThemInAndLowWaterSendsThemOut() {
        let start = Date(timeIntervalSince1970: 1_797_600_000)
        let days = (0..<60).map { Sea.on(start.addingTimeInterval(Double($0) * 86_400), at: .breakwater, .day) }
        func mean(_ seas: [Sea]) -> Double { seas.compactMap(\.school).reduce(0, +) / Double(seas.count) }
        let high = days.filter { $0.tide > 0.4 }, low = days.filter { $0.tide < -0.4 }
        #expect(high.count > 5 && low.count > 5 && mean(high) + 8 < mean(low))
        #expect(days.allSatisfy { Place.breakwater.reach.contains($0.school!) && (0...1).contains($0.current) })
        #expect((10...30).contains(days.count { $0.water == .stained }))
        #expect(days[3] == Sea.on(start.addingTimeInterval(3 * 86_400 + 60), at: .breakwater, .day))     // one day, one sea
    }

    /// What the trip screen says to tie on has to be worth tying on.
    @Test func theRigForAKindCatchesThatKind() {
        func taken(_ species: Species, rigged: Bool) -> Int {
            (1...12).count { seed in
                let sim = EgingSimulation(rng: SeededRNG(seed: UInt64(seed)))
                sim.go(to: Sea(place: .breakwater, light: .night, tide: 0, school: 20))
                if rigged { Tackle.best(for: species, in: sim).put(on: sim) }
                let out = sim.sea.ground(of: species) ?? 20
                var time = 0.0
                while time < 250 {
                    if case .lost = sim.phase { sim.nextCast() }
                    if sim.phase == .ready { sim.beginCharge(); sim.releaseCast(snap: max(0, ((out + 1.5) / sim.longestCast - 0.35) / 0.65)) }
                    if sim.phase == .bite, sim.squids.contains(where: { $0.species == species && $0.x == sim.egiX && $0.depth == sim.egiDepth }) { return true }
                    sim.reeling = sim.phase == .inWater && sim.onBottom
                    sim.handleTurnsPerSecond = 0.5
                    if sim.phase == .inWater, sim.egiX < out - 6 { sim.nextCast() }
                    sim.step(Angler.dt)
                    time += Angler.dt
                }
                return false
            }
        }
        for species in [Species.octopus, .cuttlefish] {
            #expect(taken(species, rigged: true) >= taken(species, rigged: false) + 5)
        }
    }

    @Test func aRigIsThereForEveryKindAndReachesIt() {
        let start = Date(timeIntervalSince1970: 1_797_600_000)
        for day in 0..<40 {
            for place in Place.allCases {
                for light in Light.allCases {
                    let sim = EgingSimulation(rng: SeededRNG(seed: 1), residents: [])
                    sim.go(to: Sea.on(start.addingTimeInterval(Double(day) * 86_400), at: place, light))
                    for species in sim.sea.kinds {
                        let rig = Tackle.best(for: species, in: sim)
                        rig.put(on: sim)
                        #expect(sim.owns(rig.egi) && rig.reasons.count == 4 && sim.longestCast > (sim.sea.ground(of: species) ?? 99) - 4)
                    }
                }
            }
        }
    }

    @Test func theWeatherIsFeltInTheTackle() {
        let light = GearCatalog.egis.first { $0.weight == 10 }!, heavy = GearCatalog.egis.first { $0.weight == 24 }!
        let calm = Sea(), gale = Sea(wind: 9, headwind: 1), behind = Sea(wind: 9, headwind: -1)
        #expect(gale.carry(light) < gale.carry(heavy) && gale.carry(heavy) < 0.85 && calm.carry(light) == 1 && behind.carry(heavy) > 1)
        let thin = GearCatalog.lines[0], thick = GearCatalog.lines[2]
        #expect(calm.quiet(thick) == 1 && gale.quiet(thick) < gale.quiet(thin) && gale.quiet(thick) >= 0.6)
        let days = (0..<200).map { Sea.on(Date(timeIntervalSince1970: 1_797_600_000 + Double($0) * 86_400), at: .breakwater, .day) }
        #expect((15...45).contains(days.count(where: \.raining)) && days.allSatisfy { (0...12).contains($0.wind) && (0.1...2).contains($0.wave) })
        // Every weather comes round, fog lies on still air, and a day's hours do not all share one sky.
        #expect(Set(days.map(\.sky)).count == 5 && days.allSatisfy { $0.sky != .fog || $0.wind < 2 })
        let nights = (0..<200).map { Sea.on(Date(timeIntervalSince1970: 1_797_600_000 + Double($0) * 86_400), at: .breakwater, .night) }
        #expect(zip(days, nights).contains { $0.sky != $1.sky } && days.allSatisfy { day in (0..<60).allSatisfy { (0...day.wind).contains(day.gust(Double($0))) } })
    }

    @Test func openBailDropsTheEgiFastAndStraightAndDullsTheLine() {
        func fall(open: Bool) -> (seconds: Double, drift: Double, feel: Double) {
            let angler = Angler(seed: 4, residents: []), sim = angler.sim
            angler.castFull()
            angler.run(for: 10) { sim.phase == .inWater }
            #expect(sim.bailOpen)       // a cast leaves it open
            sim.handleTurnsPerSecond = 2
            sim.reeling = true
            angler.step()
            sim.reeling = false
            #expect(!sim.bailOpen)      // and the first turn shuts it
            if open { sim.openBail() }
            let x = sim.egiX, start = angler.time
            angler.run(for: 100) { sim.onBottom }
            return (angler.time - start, x - sim.egiX, sim.sensitivity)
        }
        let open = fall(open: true), shut = fall(open: false)
        #expect(shut.seconds > 1.25 * open.seconds && open.drift < 0.01 && shut.drift > 1 && open.feel < 0.6 * shut.feel)
    }

    @Test func bailStaysShutInAFight() {
        let sim = EgingSimulation(rng: SeededRNG(seed: 4))
        sim.startFight(with: Squid(x: 15, depth: 3, weight: 1, wariness: 0.4), at: 15)
        sim.openBail()
        #expect(!sim.bailOpen)
    }

    @Test func octopusHoldsTheBottomUntilItIsLeanedOn() {
        let sim = EgingSimulation(rng: SeededRNG(seed: 4))
        sim.go(to: Sea(place: .harbor))
        sim.startFight(with: Squid(species: .octopus, x: 12, depth: 3.5, weight: 1, wariness: 0.3), at: 5)
        let from = sim.reach
        sim.reeling = true
        sim.handleTurnsPerSecond = 1.5
        for _ in 0..<60 { sim.step(Angler.dt) }
        #expect(sim.reach >= from - 0.05)
        for _ in 0..<3600 where sim.phase == .fight { sim.step(Angler.dt) }
        if case .landed = sim.phase {} else { Issue.record("\(sim.phase)") }
    }

    @Test func theEgiComesUpFromTheDeepUnderABoat() {
        let sim = EgingSimulation(rng: SeededRNG(seed: 9), residents: [])
        sim.go(to: Sea(place: .boat, light: .night, school: 12))
        sim.beginCharge()
        sim.releaseCast(snap: 0)
        for _ in 0..<6000 where !sim.onBottom { sim.step(Angler.dt) }
        #expect(sim.onBottom && sim.egiDepth > 20 && sim.lineOut > sim.egiDepth)
        // Wound in with nothing on, it comes all the way up and not just to the side of the boat.
        sim.reeling = true
        var last = sim.egiDepth
        while sim.phase == .inWater { last = sim.egiDepth; sim.step(Angler.dt) }
        #expect(last < 3.1)         // a step before it is out
    }
}

// MARK: - The month's contest

@Suite struct ContestTests {
    @Test @MainActor func theFiveHeaviestOfTheMonthAreWeighedTogether() {
        let start = Date(timeIntervalSince1970: 1_798_729_200), end = start.addingTimeInterval(30 * 86_400)
        func caught(_ kg: Double, _ seconds: Double) -> CatchLog.Entry {
            CatchLog.Entry(date: start.addingTimeInterval(seconds), weightKg: kg, egiName: "", fightSeconds: 1, hour: "18:30")
        }
        #expect(Contest.grams([], from: start, to: end) == 0)
        #expect(Contest.grams([caught(0.5, 1), caught(1.234, 2)], from: start, to: end) == 1734)
        // A sixth only counts by pushing out the lightest, and the months before and after are their own.
        let month = [0.3, 1.0, 0.4, 0.5, 0.6, 2.0].enumerated().map { caught($1, Double($0)) }
        #expect(Contest.grams(month + [caught(2, -1), caught(2, 30 * 86_400)], from: start, to: end) == 4500)
        // Sold ones were still caught.
        var sold = caught(1, 5); sold.soldFor = 30_000
        #expect(Contest.grams([sold], from: start, to: end) == 1000)
    }
}

// MARK: - The market

@Suite struct MarketTests {
    private let start = Date(timeIntervalSince1970: 1_797_600_000)
    private func day(_ i: Int) -> Date { start.addingTimeInterval(Double(i) * 86_400) }
    private func store() -> UserDefaults {
        let name = "market-test-\(UUID())"
        return UserDefaults(suiteName: name)!
    }

    @Test func pricesMoveADayAtATimeAndStaySensible() {
        for species in Species.allCases {
            let prices = (0..<200).map { Market.perKilo(species, on: day($0)) }
            #expect(Set(prices).count > 60 && Double(prices.max()!) < 3 * Double(prices.min()!) && prices.min()! > 5_000)
            #expect(zip(prices, prices.dropFirst()).allSatisfy { Double($1) / Double($0) < 1.8 && Double($0) / Double($1) < 1.8 })
            #expect(Market.perKilo(species, on: day(3)) == Market.perKilo(species, on: day(3).addingTimeInterval(60)))
            let weights = stride(from: 0.1, through: 2.5, by: 0.1).map { Market.price(species, weightKg: $0, on: day(3)) }
            #expect(weights == weights.sorted())
        }
        // Two small ones are worth less than one of their weight together.
        #expect(2 * Market.price(.bigfin, weightKg: 0.8, on: day(3)) < Market.price(.bigfin, weightKg: 1.6, on: day(3)))
    }

    @Test func aSquidIsSoldOnceAndStaysInTheLog() {
        let log = CatchLog(), purse = Purse(store: store())
        log.saves = false
        log.entries = [0.5, 1.2].map { CatchLog.Entry(weightKg: $0, egiName: "", fightSeconds: 1, hour: "18:30") }
        let first = log.entries[0].id, won = Market.price(.bigfin, weightKg: 0.5, on: day(1), individual: log.entries[0].individual)
        purse.sell([first], of: log, on: day(1))
        purse.sell([first], of: log, on: day(2))
        #expect(purse.money == won && log.entries.count == 2 && log.entries[0].soldFor == won && log.entries[1].soldFor == nil)
        #expect(SquidCollection(log.entries).filled == 2)
    }

    @Test func oneThingOnEachShelfIsMarkedDownForTheWholeDay() throws {
        let purse = Purse(store: store()), sim = EgingSimulation()
        let morning = Date(timeIntervalSince1970: 1_800_000_000), night = morning.addingTimeInterval(3_600 * 5)
        let egi = try #require(GearCatalog.egis.first { $0.kind == .egi && $0.id != GearCatalog.endless })
        let id = try #require(sim.bargain(beside: egi, on: morning))
        let deal = try #require(GearCatalog.egis.first { $0.id == id })
        // The same one all day, wherever the angler goes, and still after one is bought.
        sim.go(to: Sea.on(night, at: .rocks, .day))
        #expect(sim.bargain(beside: egi, on: night) == id && id != GearCatalog.endless)
        #expect(sim.cost(of: deal, on: morning) == deal.cost * 4 / 5)
        #expect(GearCatalog.shelf(of: egi).filter { sim.cost(of: $0, on: morning) < $0.cost }.count == 1)
        purse.earn(deal.cost)
        purse.buy(deal, for: sim, on: morning)
        #expect(purse.money == deal.cost / 5 && sim.bargain(beside: egi, on: night) == id)
        // Another day, another thing, sooner or later.
        #expect((1...30).contains { sim.bargain(beside: egi, on: morning.addingTimeInterval(86_400 * Double($0))) != id })
        // A rod is kept for good: once it is owned, the tag moves to one that is still to be had.
        let rod = try #require(GearCatalog.rods.first { $0.id == sim.bargain(beside: GearCatalog.rods[0], on: morning) })
        purse.earn(rod.cost)
        purse.buy(rod, for: sim, on: morning)
        #expect(sim.owns(rod) && sim.bargain(beside: rod, on: morning) != rod.id)
    }

    @Test func turningToThrowAnotherWayFindsOtherWater() {
        let sim = EgingSimulation(residents: [.bigfin, .bigfin])
        sim.respawnSquids()
        let ahead = sim.squids.map(\.id)
        sim.face(0.1)
        #expect(sim.lane == 0 && sim.squids.map(\.id) == ahead)       // a little to one side is the same strip
        sim.face(2)
        #expect(sim.aim == EgingSimulation.fan && sim.lane == 2)       // no further than the fan
        let aside = sim.squids.map(\.id)
        #expect(aside.count == 2 && Set(aside).isDisjoint(with: ahead))
        sim.face(0)
        #expect(sim.squids.map(\.id) == ahead)                         // and those ahead are still there
        sim.face(-2)
        sim.beginCharge()
        sim.releaseCast(snap: 0.5)
        sim.face(0)
        #expect(sim.lane == -2)                                        // once the lure is out, it stays where it went
    }

    @Test func buyingTakesTheMoneyOnceAndIsKept() throws {
        let kept = store(), purse = Purse(store: kept), sim = EgingSimulation()
        let rod = try #require(GearCatalog.rods.last)
        purse.buy(rod, for: sim)
        #expect(!sim.owns(rod) && purse.money == 0)         // not without the money
        purse.earn(sim.cost(of: rod) + 1_000)
        purse.buy(rod, for: sim)
        purse.buy(rod, for: sim)
        #expect(sim.owns(rod) && purse.money == 1_000)
        sim.rod = rod.tuned(0.5)
        purse.remember(sim)
        let again = EgingSimulation(), later = Purse(store: kept)
        later.dress(again)
        #expect(later.money == 1_000 && again.owns(rod) && again.rod.id == rod.id && again.rod.tune == 0.5)
    }

    /// Everyone keeps what there was before the shop, and a rig is never made of what is not owned.
    @Test func theShopOnlyAdds() {
        let sim = EgingSimulation(residents: [])
        #expect(GearCatalog.egis.count(where: sim.owns) == 11 && GearCatalog.rods.count(where: sim.owns) == 3)
        #expect(GearCatalog.reels.count(where: sim.owns) == 2 && GearCatalog.lines.count(where: sim.owns) == 3)
        let all = EgingSimulation(residents: [])
        func sold<W: Ware>(_ wares: [W]) -> [String] { wares.filter { $0.price > 0 }.map { $0.id } }
        all.bought = Set(sold(GearCatalog.egis) + sold(GearCatalog.rods) + sold(GearCatalog.reels) + sold(GearCatalog.lines))
        #expect(all.bought.union(sold(GearCatalog.kits)) == Set(GearCatalog.pitch.keys))
        var chosen: Set<String> = [], better: Set<String> = []
        for i in 0..<30 {
            for place in Place.allCases {
                for light in Light.allCases {
                    let sea = Sea.on(day(i), at: place, light)
                    sim.go(to: sea)
                    all.go(to: sea)
                    for species in sea.kinds {
                        let rig = Tackle.best(for: species, in: sim), dream = Tackle.best(for: species, in: all)
                        #expect(sim.owns(rig.egi) && sim.owns(rig.rod) && sim.owns(rig.reel) && sim.owns(rig.line))
                        chosen.formUnion([dream.rod.id, dream.reel.id, dream.line.id])
                        let line = GearCatalog.lines[0]
                        func worth(_ egi: Egi) -> Double { all.worth(egi, on: line, to: species) }
                        let best = GearCatalog.egis.filter(sim.owns).map(worth).max()!
                        better.formUnion(GearCatalog.egis.filter { $0.price > 0 && worth($0) > best }.map(\.id))
                    }
                }
            }
        }
        // Every egi sold outdoes the ones everyone has somewhere, and nearly all the rest is the best at something.
        #expect(better == Set(sold(GearCatalog.egis)), "\(Set(sold(GearCatalog.egis)).subtracting(better))")
        let rest = Set(sold(GearCatalog.rods) + sold(GearCatalog.reels) + sold(GearCatalog.lines)).subtracting(chosen)
        #expect(rest.count <= 2, "\(rest)")
    }
}

// MARK: - The lure before a cast

@Suite struct DangleTests {
    private func run(_ dangle: Dangle, _ seconds: Double, fps: Double = 60) -> [Double] {
        (0..<Int(seconds * fps)).map { _ in dangle.step(1 / fps); return dangle.angle }
    }

    @Test func theLureLagsThenSwingsAndSettles() {
        let dangle = Dangle()
        #expect(run(dangle, 1).allSatisfy { $0 == 0 })      // held still, it hangs still
        for _ in 0..<6 { dangle.move(push: 8, turn: 0, dt: 1.0 / 60); dangle.step(1.0 / 60) }
        #expect(dangle.angle < -0.05)                       // the phone goes right, the lure is left behind
        let swing = run(dangle, 2)
        #expect(swing.max()! > 0.1 && swing.min()! < -0.1)
        _ = run(dangle, 8)
        #expect(run(dangle, 1).allSatisfy { abs($0) < 0.02 })
    }

    @Test func turningSwingsItAndShakingHardNeverWrapsIt() {
        let dangle = Dangle()
        dangle.move(push: 0, turn: 2, dt: 1.0 / 60)         // turned left, the tip goes left and the lure is left behind on the right
        #expect(run(dangle, 0.1).last! > 0.05)
        for i in 0..<600 {
            dangle.move(push: i / 20 % 2 == 0 ? 25 : -25, turn: i / 20 % 2 == 0 ? -6 : 6, dt: 1.0 / 60)
            dangle.step(i % 50 == 0 ? 0.3 : 1.0 / 60)       // even when a frame is late
            #expect(abs(dangle.angle) <= 1.25)
        }
    }
}

// MARK: - Casting

@Suite struct CastSnapTests {
    /// A swing of the wrist, read 60 times a second: drawn back at `back`, snapped forward at `speed` (radians per second), then rest.
    private func swing(back: Double, speed: Double) -> [CastSnap.Move] {
        var snap = CastSnap(), moves: [CastSnap.Move] = []
        func feel(_ rate: Double) { if let move = snap.feel(forward: rate, dt: 1.0 / 60) { moves.append(move) } }
        for i in 0..<20 { feel(-back * sin(.pi * Double(i) / 20)) }
        for i in 0..<12 { feel(speed * sin(.pi * Double(i) / 11)) }
        for _ in 0..<120 { feel(0) }
        return moves
    }

    private func power(_ moves: [CastSnap.Move]) -> Double? {
        for case .thrown(let power) in moves { return power }
        return nil
    }

    @Test func drawingBackAndSnappingThrowsOnceAndHarderGoesFarther() throws {
        let soft = swing(back: 4, speed: 6), hard = swing(back: 4, speed: 12)
        #expect(soft.count == 2 && soft.first == .drawn && hard.count == 2 && hard.first == .drawn)
        #expect(try #require(power(hard)) > #require(power(soft)) + 0.4)
        func distance(_ power: Double) -> Double {
            let sim = EgingSimulation(rng: SeededRNG(seed: 1))
            sim.beginCharge()
            sim.releaseCast(snap: power)
            return sim.castDistance
        }
        #expect(distance(1) > distance(0.2) * 1.5)
    }

    @Test func withoutDrawingBackOnlyAHardSnapThrows() {
        #expect(swing(back: 0, speed: 6).isEmpty)
        #expect(power(swing(back: 0, speed: 10)) != nil)
    }

    @Test func drawingBackAndThinkingBetterOfItLowersTheRod() {
        #expect(swing(back: 4, speed: 2) == [.drawn, .lowered])
        #expect(swing(back: 2, speed: 3).isEmpty)
    }
}

// MARK: - Winding

@Suite struct DragWinderTests {
    /// Turns wound by a thumb that follows `path` (0...1) at 60 samples a second.
    private func wind(seconds: Double = 2, _ path: (Double) -> CGPoint) -> Double {
        var winder = DragWinder(), total = 0.0
        let steps = Int(seconds * 60)
        for i in 0...steps { total += winder.move(to: path(Double(i) / Double(steps))) }
        return total
    }

    @Test func everyShapeWindsByHowFarTheThumbMoves() {
        let length = 4 * DragWinder.pointsPerTurn
        let round = wind { t in      // four laps, each a turn long
            let r = DragWinder.pointsPerTurn / (2 * .pi), a = 8 * Double.pi * t
            return CGPoint(x: 200 + r * cos(a), y: 400 - r * sin(a))      // and it does not matter which way
        }
        let stroke = wind { t in     // up and down, four times
            let leg = (t * 8).truncatingRemainder(dividingBy: 2)
            return CGPoint(x: 200, y: 400 + length / 8 * (leg < 1 ? leg : 2 - leg))
        }
        let line = wind { t in CGPoint(x: 10 + 0.6 * length * t, y: 100 + 0.8 * length * t) }
        for turns in [round, stroke, line] { #expect(abs(turns - 4) < 0.25, "\(turns)") }
    }

    @Test func thumbAtRestWindsNothingAndAnEasyPaceIsSlowEnoughToDragTheEgi() {
        #expect(wind { t in CGPoint(x: 200 + sin(t * 90), y: 400 + cos(t * 70)) } == 0)
        // A thumb crossing a third of the screen in a second crawls the lure along the bottom.
        let slow = wind(seconds: 1) { t in CGPoint(x: 200, y: 300 + 150 * t) }
        #expect(slow > 0.5 && slow < EgingSimulation.dragPace)
    }
}

// MARK: - No two alike

@Suite struct IndividualTests {
    private let january = Date(timeIntervalSince1970: 1_799_000_000), may = Date(timeIntervalSince1970: 1_810_000_000)

    private func many(_ species: Species, on date: Date, from: Double = 0, to: Double = 1) -> [Individual] {
        let range = species.habits.weights
        var rng = SeededRNG(seed: 9)
        return (0..<3_000).map { _ in Individual(species, weightKg: range.lowerBound + (range.upperBound - range.lowerBound) * .random(in: from...to, using: &rng), on: date) }
    }

    @Test(arguments: Species.allCases) func everyLookCanBeFoundInEveryKind(_ species: Species) {
        for date in [january, may] {
            let all = many(species, on: date)
            let seen = Dictionary(grouping: all.flatMap(\.traits)) { $0 }.mapValues(\.count)
            #expect(Set(seen.keys) == Set(Individual.Trait.allCases), "\(species)")
            #expect(seen[.golden]! < 80 && seen[.female]! > 400 && seen[.male]! > 400, "\(species) \(seen)")
            #expect(all.allSatisfy { !$0.traits.contains(.roe) || $0.isFemale })
            #expect(all.allSatisfy { (0.75...1.35).contains($0.girth) && abs($0.shade) <= 1 })
        }
    }

    @Test func oneIsTheSameWheneverItIsLookedAt() throws {
        let weight = 1.2345678901234567
        let entry = CatchLog.Entry(weightKg: weight, egiName: "", fightSeconds: 1, hour: "18:30")
        let kept = try JSONDecoder().decode(CatchLog.Entry.self, from: JSONEncoder().encode(entry))
        #expect(kept.individual == Individual(.bigfin, weightKg: weight, on: entry.date))
        // A gram apart, they are not the same animal.
        #expect(Set((0..<50).compactMap { Individual(.bigfin, weightKg: 1 + Double($0) / 1000, on: may).length.map { Int($0 * 10) } }).count > 20)
    }

    @Test func theyGrowAsTheyReallyDo() {
        func females(_ species: Species, _ from: Double, _ to: Double) -> Int { many(species, on: may, from: from, to: to).count(where: \.isFemale) }
        #expect(females(.blackBream, 0.8, 1) > 2 * females(.blackBream, 0, 0.2))     // they begin as males
        #expect(females(.flounder, 0.8, 1) > females(.flounder, 0, 0.2))
        let roe = [january, may].map { many(.blackBream, on: $0).count { $0.traits.contains(.roe) } }
        #expect(roe[1] > 2 * roe[0])
    }

    @Test func looksAreCollectedAndPaidFor() {
        let entries = (0..<200).map { CatchLog.Entry(date: may, weightKg: 0.3 + Double($0) * 0.00713, egiName: "", fightSeconds: 1, hour: "18:30") }
        let book = SquidCollection(entries)
        let females = book.looks[.init(species: .bigfin, trait: .female)]?.count ?? 0, males = book.looks[.init(species: .bigfin, trait: .male)]?.count ?? 0
        #expect(females + males == 200 && females > 20 && males > 20)
        let roe = entries.first { $0.individual.traits == [.female, .roe] }!, plain = entries.first { $0.individual.traits == [.male] }!
        #expect(roe.individual.worth > plain.individual.worth)
    }
}

// MARK: - Wear, and the way there

@Suite struct WearTests {
    private func fought(_ sim: EgingSimulation, times: Int) {
        for _ in 0..<times {
            sim.startFight(with: Squid(x: 2, depth: 1, weight: 1, wariness: 0.2), at: 2)
            for _ in 0..<2_000 where sim.phase == .fight { sim.reeling = true; sim.handleTurnsPerSecond = 2; sim.step(Angler.dt) }
            sim.nextCast()
        }
    }

    @Test func tackleWearsWithEveryFightAndIsMadeGoodForMoney() {
        let sim = EgingSimulation(rng: SeededRNG(seed: 1), residents: [])
        let purse = Purse(store: UserDefaults(suiteName: "wear-\(UUID())")!)
        #expect(sim.mending(sim.line) == nil)
        fought(sim, times: 10)
        #expect(sim.health(of: sim.line) < sim.health(of: sim.reel) && sim.health(of: sim.reel) < sim.health(of: sim.rod) && sim.health(of: sim.rod) < 1)
        fought(sim, times: 200)
        #expect(sim.health(of: sim.line) == 0 && sim.sensitivity > 0.5 * sim.rod.sensitivity)      // worn out, and still fishes
        let cost = sim.mending(sim.line)!
        purse.mend(sim.line, for: sim)
        #expect(sim.health(of: sim.line) == 0)          // not without the money
        purse.earn(cost)
        purse.mend(sim.line, for: sim)
        #expect(sim.health(of: sim.line) == 1 && purse.money == 0 && cost < sim.line.cost)
    }

    @Test func aRodWornThroughBreaksAndMendingItOverAndOverCostsMoreThanANewOne() throws {
        let kept = UserDefaults(suiteName: "break-\(UUID())")!, purse = Purse(store: kept), sim = EgingSimulation(rng: SeededRNG(seed: 2), residents: [])
        let rod = try #require(GearCatalog.rods.first { $0.price > 0 }), basic = try #require(GearCatalog.rods.first { $0.price == 0 })
        sim.bought = [rod.id]
        sim.rod = rod
        fought(sim, times: 220)
        // Worn right through, it is put down for the one everybody has, which wears thin but never breaks.
        #expect(sim.isBroken(rod) && sim.rod.id == basic.id && sim.takeWrecked() == [rod.id] && sim.takeWrecked().isEmpty)
        fought(sim, times: 220)
        #expect(!sim.isBroken(basic) && sim.health(of: basic) > 0 && !sim.isBroken(sim.reel) && !sim.isBroken(sim.line))
        // Each mending is dearer than the last, until a new one is cheaper.
        var costs: [Int] = []
        for _ in 0..<5 {
            sim.setHealth([rod.id: 0])
            let cost = try #require(sim.mending(rod))
            costs.append(cost)
            purse.earn(cost)
            purse.mend(rod, for: sim)
            #expect(!sim.isBroken(rod) && purse.money == 0)
        }
        #expect(costs == costs.sorted() && Set(costs).count == 5 && costs[0] < rod.cost && costs[4] > rod.cost && costs[0] + costs[1] > rod.cost)
        // A new one has never been mended.
        sim.setHealth([rod.id: 0])
        purse.earn(rod.cost)
        purse.renew(rod, for: sim, on: Date(timeIntervalSince1970: 0))
        #expect(sim.health(of: rod) == 1 && sim.mends[rod.id] == nil)
        sim.setHealth([rod.id: 0])
        #expect(sim.mending(rod) == costs[0])
        // What they call it is kept with the rest.
        sim.call(rod, "  십년지기  ")
        purse.keep(sim)
        let again = EgingSimulation(residents: [])
        Purse(store: kept).dress(again)
        #expect(again.nickname(of: rod) == "십년지기" && again.isBroken(rod))
        again.call(rod, " ")
        #expect(again.nickname(of: rod) == nil)
    }

    @Test func theNotebookIsWrittenALeafAtATimeByLandingThem() {
        func landed(_ count: Int, _ species: Species = .rockfish, at spot: Trip = .cove, on lure: String = "웜") -> [CatchLog.Entry] {
            (0..<count).map { CatchLog.Entry(species: species, weightKg: 0.2 + Double($0) * 0.01, egiName: lure, fightSeconds: 5, hour: Light.night.clock, place: .rocks, spot: spot) }
        }
        // Nothing is known of a kind never landed, and each leaf comes with more of them.
        let none = Notebook(.rockfish, in: landed(4, .bigfin))
        #expect(none.count == 0 && none.leaves == 0 && none.next == .met && none.toGo == 1)
        let written = [1, 2, 3, 5, 6, 9, 10, 30].map { Notebook(.rockfish, in: landed($0)).leaves }
        #expect(written == [1, 1, 2, 2, 3, 3, 4, 4])
        let two = Notebook(.rockfish, in: landed(2))
        #expect(two.knows(.met) && !two.knows(.bite) && two.next == .bite && two.toGo == 1 && two.progress == 0.5)
        let full = Notebook(.rockfish, in: landed(10))
        #expect(full.next == nil && full.toGo == 0 && full.progress == 1)
        // Their own secret is out of their own log: where and on what it came up most.
        let mixed = Notebook(.rockfish, in: landed(3, at: .wallEnd, on: "지그") + landed(7, at: .cove, on: "웜"))
        #expect(mixed.bestSpot == .cove && mixed.bestLure == "웜" && mixed.bestHour == .night)
        // Where it lives is every shore and boat that has it, and every kind lives somewhere.
        #expect(Notebook(.webfoot, in: []).haunts.contains(.webfootBoat))
        #expect(Species.allCases.allSatisfy { !Notebook($0, in: []).haunts.isEmpty })
        // The angler is what all their leaves make of them.
        #expect(Notebook.leaves(in: landed(10) + landed(1, .bigfin)) == 5)
        #expect(Notebook.title(for: 0) == "초보 낚시꾼" && Notebook.title(for: Notebook.allLeaves) == "바다의 박태공")
    }

    @Test func theNotebookPaysForEveryLeafOnceAndGivesTheRodThatIsNotSold() {
        let store = UserDefaults(suiteName: "notebook-prizes")!
        store.removePersistentDomain(forName: "notebook-prizes")
        let purse = Purse(store: store), sim = EgingSimulation()
        func landed(_ count: Int, _ species: Species) -> [CatchLog.Entry] {
            (0..<count).map { _ in CatchLog.Entry(species: species, weightKg: 0.3, egiName: "웜", fightSeconds: 5, hour: Light.night.clock) }
        }
        // The first one writes a leaf and is paid for it; the second writes nothing.
        #expect(purse.reward(.rockfish, in: landed(1, .rockfish), for: sim) == Notebook.Prize(leaf: .met, money: 2_000))
        #expect(purse.reward(.rockfish, in: landed(2, .rockfish), for: sim) == nil && purse.money == 2_000)
        // A leaf struck from the log and written again is not paid twice.
        #expect(purse.reward(.rockfish, in: landed(1, .rockfish), for: sim) == nil)
        // The last leaf of a kind comes with more of the lure that did it, unless it is the one that never runs out.
        sim.egi = GearCatalog.egis.first { $0.id != GearCatalog.endless }!
        let had = sim.left(sim.egi)
        let last = purse.reward(.rockfish, in: landed(10, .rockfish), for: sim)
        #expect(last == Notebook.Prize(leaf: .secret, money: 47_000, lures: 3) && sim.left(sim.egi) == had + 3 && purse.money == 49_000)
        // The rod is not sold and can not be bought; it comes when enough is written over all kinds, and once.
        let rod = GearCatalog.rods.first { $0.id == GearCatalog.prize }!
        #expect(!sim.owns(rod) && rod.grade == 2 && !GearCatalog.shelf(of: rod).contains { $0.id == rod.id })
        purse.earn(1_000_000); purse.buy(rod, for: sim)
        #expect(!sim.owns(rod))
        let many = Species.allCases.prefix(5).flatMap { landed(10, $0) }
        #expect(Notebook.leaves(in: many) >= Notebook.rodAt)
        #expect(purse.reward(.rockfish, in: many, for: sim)?.rod == true && sim.owns(rod))
        #expect(purse.reward(.rockfish, in: many, for: sim) == nil)
        store.removePersistentDomain(forName: "notebook-prizes")
    }

    @Test func theBaitWandersAcrossTheFanAndTheFishGoWithIt() {
        var sea = Sea()
        sea.run = 0
        let sim = EgingSimulation(rng: SeededRNG(seed: 5), residents: [.rockfish, .rockfish, .scad])
        sim.go(to: sea)
        // It starts where the day put it: thickest straight ahead, thinnest at the edges.
        #expect(sim.shoal == 0 && sim.plenty(in: 0) == 1 && sim.plenty(in: 1) == 0 && sim.plenty(in: 2) == -1)
        #expect(sim.shoals().count { $0.lane == 0 } == 4 && sim.squids.count == 4)
        // It does not stay there, whether the finder is open or not, and it never leaves the fan.
        var seen: Set<Int> = []
        for _ in 0..<(400 * 60) {
            sim.step(1.0 / 60)
            if let at = sim.shoal {
                #expect(abs(at) <= 2)
                seen.insert(Int(at.rounded()))
            }
        }
        #expect(seen.count >= 4)
        // And the fish are where it is now: each strip holds what the bait makes of it.
        let thick = (-2...2).first { sim.plenty(in: $0) > 0 }, thin = (-2...2).first { sim.plenty(in: $0) < 0 }
        let counts = Dictionary(grouping: sim.shoals(), by: \.lane).mapValues(\.count)
        if let thick { #expect(counts[thick] == 4) }
        if let thin { #expect(counts[thin] == 2) }
        // Where no bait runs, every strip is alike and stays so.
        sea.run = nil
        sim.go(to: sea)
        for _ in 0..<600 { sim.step(0.1) }
        #expect(sim.shoal == nil && Set(Dictionary(grouping: sim.shoals(), by: \.lane).values.map(\.count)) == [3])
    }

    @Test func aHandlePutOnAReelGivesOneWayAndTakesAnother() {
        let store = UserDefaults(suiteName: "handles")!
        store.removePersistentDomain(forName: "handles")
        let purse = Purse(store: store), sim = EgingSimulation()
        let long = Handle.all.first { $0.id == "handle-long" }!, short = Handle.all.first { $0.id == "handle-short" }!
        // The reel's own is on it until another is, and one that can not be paid for does not go on.
        #expect(sim.handle == .stock)
        purse.fit(long, for: sim)
        #expect(sim.handle == .stock && purse.money == 0)
        purse.earn(100_000)
        purse.fit(long, for: sim)
        #expect(sim.handle == long && purse.money == 100_000 - long.price)
        // Paid for once: back to its own and on again costs nothing, and it goes on another reel too.
        purse.fit(.stock, for: sim); purse.fit(long, for: sim)
        #expect(sim.handle == long && purse.money == 100_000 - long.price)
        // A long arm turns slower for the same hand and a short one faster.
        sim.reeling = true
        sim.handleTurnsPerSecond = 2
        let slow = sim.handleSpeed
        purse.fit(short, for: sim)
        #expect(slow < 2 && sim.handleSpeed > 2 && sim.reelSpeed > sim.reel.retrievePerTurn * 2)
        // Each reel keeps its own, and it is all there the next time the game is opened.
        let first = sim.reel.id
        sim.reel = GearCatalog.reels.first { $0.id != first }!
        #expect(sim.handle == .stock)
        purse.fit(long, for: sim)
        let again = EgingSimulation()
        Purse(store: store).dress(again)
        #expect(again.handles[first] == short.id && again.handles[sim.reel.id] == long.id && again.bought.contains(long.id))
        // Every one of them gives something and takes something, but the one that costs most.
        #expect(Handle.all.filter { $0.price > 0 && $0.price < 50_000 }.allSatisfy { ($0.wind > 1) != ($0.power > 1) })
        store.removePersistentDomain(forName: "handles")
    }

    @Test func theClassroomStartsEveryoneWithARigAndShowsWhatTheOthersTake() {
        let sim = EgingSimulation()
        // Every kind of fishing it teaches is of real tackle, and of a fish that can be met somewhere.
        for game in Classroom.games {
            #expect(game.rig(sim).count == 3, "\(game.id)")
            #expect(!Notebook(game.species, in: []).haunts.isEmpty)
        }
        // The first is the one everybody is given: nothing to buy before the first throw.
        #expect(Classroom.games[0].isReady(sim) && Classroom.games[0].missing(sim) == 0)
        // The others say what is still to be bought, and are ready once it is.
        let light = Classroom.games.first { $0.id == "light" }!
        #expect(!light.isReady(sim) && light.missing(sim) > 0)
        for piece in light.rig(sim) where !piece.owned { sim.bought.insert(piece.ware.id) }
        #expect(light.isReady(sim) && light.missing(sim) == 0)
        // The rig is taught in the order the line runs, from the hand to the lure.
        #expect(Classroom.parts.map(\.id) == Array(0..<6) && Classroom.steps.count == 6)
    }

    @Test func theChartCountsWhatCameUpWhere() throws {
        func entry(_ species: Species, _ kg: Double, _ place: Place?, _ spot: Trip? = nil) -> CatchLog.Entry {
            CatchLog.Entry(species: species, weightKg: kg, egiName: "", fightSeconds: 1, hour: "", place: place, spot: spot)
        }
        let landed = Dictionary(grouping: [entry(.bigfin, 0.6, nil), entry(.bigfin, 1.2, .breakwater, .wallEnd), entry(.cuttlefish, 0.4, .breakwater, .wallEnd),
                                           entry(.redBream, 3.1, .offshore, .tairaba), entry(.bigfin, 0.9, .rocks)], by: \.home)
        // What was logged before there were places came from the wall, and before there were spots, from the first of its place.
        #expect(landed[.wallFoot]?.count == 1 && landed[.wallEnd]?.count == 2 && landed[.tairaba]?.count == 1 && landed[.cove]?.count == 1 && landed.count == 4)
        // Everywhere that can be fished is on the chart, each in a place of its own and inside it.
        let charted = Trip.allCases.map(\.charted)
        #expect(charted.allSatisfy { (40...1060).contains($0.x) && (40...300).contains($0.y) })
        for (i, a) in charted.enumerated() { for b in charted[(i + 1)...] { #expect(hypot(a.x - b.x, a.y - b.y) > 90) } }
        // The stretch of shore is kept with the rest, and old entries without one still read.
        let kept = try JSONDecoder().decode([CatchLog.Entry].self, from: JSONEncoder().encode([entry(.bigfin, 1, .rocks, .cove)]))
        #expect(kept[0].spot == .cove)
        let old = try JSONDecoder().decode(CatchLog.Entry.self, from: Data(#"{"id":"\#(UUID().uuidString)","date":0,"weightKg":1,"egiName":"","fightSeconds":1,"hour":"","memo":""}"#.utf8))
        #expect(old.spot == nil && old.place == nil)
    }

    @Test func rigsAreMadeUpAshoreAndAreAllThereIsOnABoat() throws {
        let kept = UserDefaults(suiteName: "rigs-\(UUID())")!, purse = Purse(store: kept), sim = EgingSimulation(residents: [])
        let rod = try #require(GearCatalog.rods.first { $0.price > 0 }), first = sim.rod
        #expect(sim.mayRig && !sim.keepRig(named: "  ") && sim.keepRig(named: "방파제 무늬") && sim.rigs[0].isReady(sim))
        sim.bought = [rod.id]
        sim.rod = rod
        sim.drag = 2
        #expect(sim.keepRig(named: "큰 놈") && sim.rigs.count == 2)
        for n in 0..<9 { sim.keepRig(named: "채비 \(n)") }
        #expect(sim.rigs.count == Rig.room)
        // Tied on whole, drag and all.
        sim.tie(sim.rigs[0])
        #expect(sim.rod.id == first.id && sim.rigs[0].tackle?.fits(sim) == true)
        // Aboard, nothing new can be made up, but what was brought can be tied on.
        sim.go(to: Sea(place: .boat, trip: .downshot))
        #expect(!sim.mayRig && !sim.keepRig(named: "배에서"))
        sim.tie(sim.rigs[1])
        #expect(sim.rod.id == rod.id && sim.drag == min(2, sim.reel.maxDrag))
        // A rig with a broken rod waits for the mending.
        sim.setHealth([rod.id: 0])
        #expect(!sim.rigs[1].isReady(sim))
        // Kept with the rest.
        purse.keep(sim)
        let again = EgingSimulation(residents: [])
        Purse(store: kept).dress(again)
        #expect(again.rigs == sim.rigs)
    }

    @Test func whichWayTheThrowGoesMatters() {
        // A wind from the right: turned into it the lure falls short, turned from it it carries.
        let sim = EgingSimulation(residents: [.bigfin, .cuttlefish])
        sim.go(to: Sea(wind: 8, headwind: 0, windSide: 1, run: 2))
        sim.respawnSquids()
        let ahead = sim.longestCast
        sim.face(EgingSimulation.fan)
        let into = sim.longestCast
        #expect(sim.sea.headwind(facing: sim.aim) > 0.4 && into < ahead - 1)
        // And that way the bait is running: there are more there than straight out, and fewest on the far side.
        #expect(sim.squids.count == 3)
        sim.face(0)
        #expect(sim.squids.count == 1)
        sim.face(-EgingSimulation.fan)
        #expect(sim.longestCast > ahead + 1 && sim.squids.count == 1 && sim.plenty(in: sim.lane) < 0)
        sim.face(EgingSimulation.fan / 2)
        #expect(sim.squids.count == 2)
        // Every day's sea has its run somewhere in the fan.
        for day in 0..<30 {
            let sea = Sea.on(Date(timeIntervalSince1970: 1.7e9 + 86400 * Double(day)), at: .breakwater, .day)
            #expect((-2...2).contains(sea.run ?? 9) && abs(sea.windSide) == 1)
        }
    }

    @Test func everyBoatAndSpotHasItsFishAtEveryHourItIsOpen() {
        // The webfoot boat is out for webfoot, by day and at dusk; and nothing is open at an hour when no one is there.
        #expect(Trip.webfootBoat.hours.allSatisfy { Trip.webfootBoat.residents($0).contains(.webfoot) })
        // And what a boat is out for leads the list of who is there, where it cannot be missed.
        #expect(Trip.webfootBoat.hours.allSatisfy { Sea(place: .boat, trip: .webfootBoat, light: $0).kinds.first == .webfoot })
        #expect(Sea(place: .offshore, trip: .tairaba, light: .day).kinds.first == .redBream && Sea(place: .boat, trip: .swordtipBoat, light: .night).kinds.first == .swordtip)
        for trip in Trip.allCases { for hour in trip.hours { #expect(!trip.residents(hour).isEmpty, "\(trip) \(hour)") } }
    }

    @Test func everyKindBitesInItsOwnWayAndIsHookedInItsOwn() {
        /// A sim with one of them on the lure.
        func bitten(_ species: Species) -> EgingSimulation {
            let sim = EgingSimulation(rng: SeededRNG(seed: 3), residents: [])
            sim.beginCharge(); sim.releaseCast(snap: 0.5)
            while sim.phase == .flying { sim.step(1.0 / 60) }
            sim.invite(Squid(species: species, x: sim.egiX, depth: sim.egiDepth, weight: 0.5, wariness: 0.1, interest: 1, mode: .following))
            sim.bite()
            return sim
        }
        func wait(_ sim: EgingSimulation, _ seconds: Double) { for _ in 0..<Int(seconds * 60) { sim.step(1.0 / 60) } }
        // A squid is struck at once.
        var sim = bitten(.bigfin)
        #expect(sim.take == .hold && sim.hasTaken)
        sim.jerk()
        #expect(sim.phase == .fight)
        // A flounder pecks first: struck on the pecks it is gone, and struck on the pull it is on.
        sim = bitten(.flounder)
        #expect(sim.take == .peck && !sim.hasTaken)
        sim.jerk()
        #expect(sim.phase == .inWater)
        sim = bitten(.flounder)
        wait(sim, 1.1)
        #expect(sim.hasTaken)
        sim.jerk()
        #expect(sim.phase == .fight)
        // A red bream is never struck: it is wound on.
        sim = bitten(.redBream)
        sim.jerk()
        #expect(sim.phase == .inWater)
        sim = bitten(.redBream)
        sim.reeling = true
        wait(sim, 1)
        #expect(sim.phase == .fight)
        sim = bitten(.redBream)
        sim.reeling = false
        wait(sim, 5)
        #expect(sim.phase == .inWater)       // the handle stopped at the taps, and it let go
        // A scad is gone sooner than a cuttlefish, which sits.
        let quick = bitten(.scad), slow = bitten(.cuttlefish)
        wait(quick, 1.6); wait(slow, 1.6)
        #expect(quick.phase == .inWater && slow.phase == .bite)
        // And each is felt apart from a squid's: the bites are not one pattern.
        let felt = Take.allCases.map { HapticRecipe.bite($0, feel: 0.6).map { "\($0.time) \($0.intensity) \($0.sharpness)" } }
        #expect(Set(felt).count == Take.allCases.count)
        #expect(HapticRecipe.bite(.slam, feel: 0.6)[0].intensity > HapticRecipe.bite(.slack, feel: 0.6)[0].intensity * 2)
    }

    @Test func eachIsDrawnOnlyByItsOwnWayOfWorkingALure() {
        // Wound at the pace it hunts at, a lure draws it; too fast for a rockfish or too slow for a king mackerel, hardly.
        for species in Species.allCases {
            guard let pace = species.habits.pace else { continue }
            #expect(species.habits.swimAppeal > 0 && pace.lowerBound < pace.upperBound, "\(species)")
        }
        #expect(!Species.rockfish.habits.pace!.contains(3) && !Species.kingMackerel.habits.pace!.contains(1.5) && Species.redBream.habits.pace!.contains(1.2))
        // A lure snatched away from one that wants it crawling puts it off; a squid only comes on the harder.
        func after(_ species: Species) -> Double {
            let sim = EgingSimulation(rng: SeededRNG(seed: 3), residents: [])
            sim.beginCharge(); sim.releaseCast(snap: 0.5)
            while sim.phase == .flying { sim.step(1.0 / 60) }
            sim.invite(Squid(species: species, x: sim.egiX + 1, depth: sim.egiDepth, weight: 0.2, wariness: 0.1, interest: 0.6, mode: .following))
            sim.jerk()
            return sim.squids[0].interest
        }
        let webfoot = after(.webfoot), octopus = after(.octopus), bigfin = after(.bigfin)
        #expect(webfoot < 0.4, "\(webfoot)")
        #expect(octopus < 0.4, "\(octopus)")
        #expect(bigfin > 0.6, "\(bigfin)")
    }

    @Test func theGamesClockRunsTwelveTimesAsFastAsTheWalls() {
        let now = Date(timeIntervalSince1970: 1_798_100_000)
        #expect(GameClock.time(at: now.addingTimeInterval(300)).timeIntervalSince(GameClock.time(at: now)) == 3600)   // five minutes is an hour
        #expect(GameClock.wait(Place.boat.stay) == 40 * 60 && GameClock.wait(Place.offshore.stay) == 60 * 60 && GameClock.wait(Place.rocksRest) == 2 * 3600)
        // No boat is more than a few hours of the game off, which is minutes of the player's.
        let game = GameClock.time(at: now)
        for trip in Place.boat.trips {
            let next = trip.departures(after: game)[0]
            #expect(GameClock.wait(next.timeIntervalSince(game)) <= 70 * 60, "\(trip)")
        }
    }

    @Test func theFinderShowsWhatIsThereInEveryStrip() {
        let sim = EgingSimulation(residents: [.bigfin, .cuttlefish])
        sim.go(to: Sea(run: 1))
        sim.respawnSquids()
        let shown = sim.shoals()
        let counts: [Int] = (-2...2).map { strip in shown.filter { $0.lane == strip }.count }
        #expect(counts == [1, 1, 2, 3, 2])     // most where the bait runs
        #expect(Set(shown.filter { $0.lane == 0 }.map(\.id)) == Set(sim.squids.map(\.id)))
        // What was shown in a strip is what is found on turning to it.
        sim.face(EgingSimulation.fan / 2)
        #expect(Set(sim.squids.map(\.id)) == Set(shown.filter { $0.lane == 1 }.map(\.id)))
        let again: Set<UUID> = Set(sim.shoals().map(\.id)), before: Set<UUID> = Set(shown.map(\.id))
        #expect(again == before)
    }

    @Test func whatMoneyBuysInARodAndAReelIsMoreThanNumbers() throws {
        let rods = GearCatalog.rods, reels = GearCatalog.reels
        // There is something of every grade in the shop, and what is given free is a first rod and a first reel.
        #expect(Set(rods.map(\.grade)) == [0, 1, 2] && Set(reels.map(\.grade)) == [0, 1, 2])
        #expect(rods.filter { $0.price == 0 }.allSatisfy { $0.grade == 0 } && reels.filter { $0.price == 0 }.allSatisfy { $0.grade == 0 })
        let first = try #require(rods.first { $0.grade == 0 }), best = try #require(rods.first { $0.grade == 2 })
        // A first rod's tip rings on after a jerk and drowns what comes up the line; the best is still at once.
        func feltAfterJerk(_ rod: Rod) -> Double {
            let sim = EgingSimulation(rng: SeededRNG(seed: 3), residents: [])
            sim.rod = rod
            sim.beginCharge(); sim.releaseCast(snap: 0.5)
            while sim.phase == .flying { sim.step(1.0 / 60) }
            sim.jerk()
            for _ in 0..<120 { sim.step(1.0 / 60) }     // until it has come to rest
            let still = sim.sensitivity
            sim.jerk()
            for _ in 0..<6 { sim.step(1.0 / 60) }
            return sim.sensitivity / still
        }
        #expect(feltAfterJerk(first) < 0.6 && feltAfterJerk(best) > 0.95)
        // Into a wind a first rod's guides catch the line now and then; the best never do.
        func shortThrows(_ rod: Rod) -> Int {
            let sim = EgingSimulation(rng: SeededRNG(seed: 3), residents: [])
            sim.rod = rod
            sim.go(to: Sea(wind: 6))
            return (0..<100).count { _ in
                sim.beginCharge(); sim.releaseCast(snap: 0.5)
                defer { sim.nextCast() }
                return sim.snarled
            }
        }
        #expect((8...20).contains(shortThrows(first)) && shortThrows(best) == 0)
        // Cheap gears are felt in the handle, and a body that flexes wastes the winding.
        let plain = try #require(reels.first { $0.grade == 0 }), fine = try #require(reels.first { $0.grade == 2 })
        #expect(plain.grit > fine.grit && fine.grit == 0 && plain.stiffness < fine.stiffness)
    }

    @Test func aLureIsChewedToRagsAfterEnoughFights() {
        let sim = EgingSimulation(rng: SeededRNG(seed: 3), residents: [])
        sim.egi = sardine
        sim.stock[sardine.id] = 2
        fought(sim, times: 3)
        #expect(sim.left(sardine) == 2 && sim.health(of: sardine) < 1 && sim.mending(sardine) == nil)      // a lure is not mended
        fought(sim, times: 12)
        #expect(sim.left(sardine) < 2)
    }

    @Test func aBrokenLineTakesTheLureWithIt() {
        let sim = EgingSimulation(rng: SeededRNG(seed: 4), residents: [])
        sim.egi = sardine
        sim.drag = sim.reel.maxDrag
        func breakOff() {
            sim.startFight(with: Squid(x: 30, depth: 3, weight: 2, wariness: 0.4), at: 30)
            for _ in 0..<20_000 where sim.phase == .fight { sim.reeling = true; sim.handleTurnsPerSecond = 3; sim.step(Angler.dt) }
        }
        for left in [2, 1, 0] {
            sim.drag = sim.reel.maxDrag
            for _ in 0..<20 where sim.left(sardine) > left { breakOff(); if sim.lostLure == nil { sim.nextCast() } }
            #expect(sim.left(sardine) == left && sim.lostLure?.id == sardine.id)
            sim.nextCast()
        }
        // Out of them, the one that never runs out is on the line, and stays however often it is lost.
        #expect(!sim.owns(sardine) && sim.egi.id == GearCatalog.endless)
        for _ in 0..<3 { breakOff(); sim.nextCast() }
        #expect(sim.owns(sim.egi) && sim.egi.id == GearCatalog.endless)
    }

    @Test func aCharmPutsTheOneThatGotAwayBackOn() {
        let sim = EgingSimulation(rng: SeededRNG(seed: 4), residents: [])
        let squid = Squid(x: 30, depth: 3, weight: 2, wariness: 0.4)
        sim.egi = sardine
        sim.stock[sardine.id] = 2
        /// Winds flat out against it until the line parts and takes the lure.
        func breakOff() {
            for _ in 0..<20 where sim.lostLure == nil {
                sim.nextCast()
                sim.drag = sim.reel.maxDrag
                sim.startFight(with: squid, at: 30)
                for _ in 0..<20_000 where sim.phase == .fight { sim.reeling = true; sim.handleTurnsPerSecond = 3; sim.step(Angler.dt) }
            }
        }
        breakOff()
        #expect(sim.left(sardine) == 1 && sim.escaped?.squid.id == squid.id)
        // Without a charm there is nothing to be done about it.
        sim.rematch()
        #expect(sim.phase != .fight && sim.left(sardine) == 1)
        // With one, the same squid is on again where it came off, and the lure is back on the line.
        sim.stock[GearCatalog.rematch] = 2
        sim.rematch()
        #expect(sim.phase == .fight && sim.hooked?.id == squid.id && sim.reach > 5)
        #expect(sim.left(sardine) == 2 && sim.egi.id == sardine.id && sim.lostLure == nil)
        #expect(sim.stock[GearCatalog.rematch] == 1 && sim.escaped == nil)
        #expect(!sim.squids.contains { $0.id == squid.id })
        // Once the next cast is made it is gone for good, and the charm is kept.
        breakOff()
        sim.nextCast()
        sim.rematch()
        #expect(sim.phase == .ready && sim.stock[GearCatalog.rematch] == 1)
    }

    @Test func luresAreBoughtOneByOneAndKept() {
        let kept = UserDefaults(suiteName: "stock-\(UUID())")!, purse = Purse(store: kept), sim = EgingSimulation(residents: [])
        let chum = GearCatalog.kits.first { $0.id == "chum" }!
        purse.earn(100_000)
        purse.buy(sardine, for: sim)
        purse.buy(chum, for: sim)
        #expect(sim.left(sardine) == 4 && sim.stock["chum"] == 1)
        sim.go(to: Sea(place: .breakwater, light: .dusk))
        sim.scatter()
        sim.scatter()
        #expect(sim.isBaited && sim.stock["chum"] == 0 && (sim.sea.school ?? 99) <= 13)
        purse.keep(sim)
        let again = EgingSimulation(residents: [])
        Purse(store: kept).dress(again)
        #expect(again.left(sardine) == 4 && again.stock["chum"] == 0)
        #expect(Purse(store: kept).money == 100_000 - sim.cost(of: sardine) - sim.cost(of: chum))
    }

    @Test func theNetAndTheIceBoxHelp() {
        func landed(_ bought: Set<String>) -> Double {
            let sim = EgingSimulation(rng: SeededRNG(seed: 3), residents: [])
            sim.bought = bought
            sim.startFight(with: Squid(x: 8, depth: 1, weight: 0.4, wariness: 0.2), at: 8)
            for _ in 0..<5_000 where sim.phase == .fight { sim.reeling = true; sim.handleTurnsPerSecond = 2; sim.step(Angler.dt) }
            return sim.egiX
        }
        #expect(landed(["net-long"]) > landed(["net-short"]) && landed(["net-short"]) > landed([]))
        let now = Date(timeIntervalSince1970: 1_797_600_000), sim = EgingSimulation(residents: [])
        sim.bought = ["box-large"]
        #expect(Market.price(.bigfin, weightKg: 1, on: now, freshness: sim.freshness) > Market.price(.bigfin, weightKg: 1, on: now))
    }

    @Test func aBoatIsBookedForItsHourAndIsOutOnlySoLong() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(identifier: "Asia/Seoul"))
        let purse = Purse(store: UserDefaults(suiteName: "trip-\(UUID())")!)
        let monday = try #require(calendar.date(from: DateComponents(year: 2026, month: 12, day: 21, hour: 11)))
        #expect(Place.breakwater.fare == 0 && Place.harbor.fare == 0 && Place.rocks.fare == 0)
        // A near boat goes every day at its hours, and waits for nobody.
        let near = Trip.tipRun.departures(after: monday, calendar: calendar)
        #expect(near.map { calendar.component(.hour, from: $0) } == [14, 17, 6] && near.allSatisfy { $0 > monday })
        // A far one goes only on its days.
        for trip in Place.offshore.trips {
            let days = try #require(trip.weekdays)
            #expect(trip.departures(after: monday, count: 6, calendar: calendar).allSatisfy { days.contains(calendar.component(.weekday, from: $0)) })
        }
        #expect(Place.boat.trips.allSatisfy { $0.weekdays == nil })
        #expect(Trip.swordtipBoat.sailings.allSatisfy { Trip.swordtipBoat.light(leavingAt: $0) != .day })
        // Not without the fare, not for a boat that has left, and one seat at a time.
        #expect(!purse.book(.tipRun, leaving: near[0], on: monday) && purse.booking == nil)
        purse.earn(Trip.tipRun.fare * 2)
        #expect(!purse.book(.tipRun, leaving: monday.addingTimeInterval(-60), on: monday))
        #expect(purse.book(.tipRun, leaving: near[0], on: monday) && purse.money == Trip.tipRun.fare)
        #expect(!purse.book(.downshot, leaving: near[1], on: monday))
        let seat = try #require(purse.booking)
        #expect(!seat.isOut(at: monday) && seat.isOut(at: near[0]) && seat.isOut(at: near[0].addingTimeInterval(Place.boat.stay - 1)))
        #expect(!seat.isOut(at: seat.returns) && Place.offshore.stay > Place.boat.stay)
        // Given back before it leaves, the fare comes back; after, it does not.
        purse.cancel(on: monday)
        #expect(purse.booking == nil && purse.money == Trip.tipRun.fare * 2)
        #expect(purse.book(.tipRun, leaving: near[0], on: monday))
        purse.settle(on: near[0])
        #expect(purse.booking != nil)
        purse.settle(on: seat.returns)
        #expect(purse.booking == nil && purse.money == Trip.tipRun.fare)
    }

    @Test func everyStationPlaysItsOwnAndNeverTheSameTwiceRunning() {
        var rng = SeededRNG(seed: 7)
        let waiting = Set(SoundEngine.calmTunes).union(SoundEngine.guitarTunes).union(SoundEngine.classicalTunes)
        #expect(Set(Station.mix.tunes) == waiting && waiting.isDisjoint(with: SoundEngine.fightTunes))
        #expect(SoundEngine.guitarTunes.count >= 3 && SoundEngine.classicalTunes.count >= 2)
        for station in Station.allCases where station != .sea {
            var tune = 0
            for _ in 0..<20 {
                let next = station.next(after: tune, using: &rng)
                #expect(station.tunes.contains(next) && next != tune && !SoundEngine.name(of: next).isEmpty)
                #expect(Station.airtime(of: next) >= 120 && Station.airtime(of: next) < 300)
                tune = next
            }
        }
        #expect(Station.sea.next(after: 3, using: &rng) == 0 && Station.airtime(of: 0) == 0)
    }

    @Test func whatTheRadioPlaysIsHeardAndNeverClips() {
        func loud(_ sound: [Float]) -> Float { (sound.reduce(0) { $0 + $1 * $1 } / Float(sound.count)).squareRoot() }
        let sea = loud(SoundEngine.playing(0, seconds: 3))
        for tune in Station.mix.tunes {
            let sound = SoundEngine.playing(tune, seconds: 3)
            #expect(sound.allSatisfy { abs($0) < 1 } && loud(sound) > 1.2 * sea, "\(SoundEngine.name(of: tune))")
        }
    }

    @Test func theRocksAreFreeButAskForARestBetweenVisits() {
        let kept = UserDefaults(suiteName: "rocks-\(UUID())")!, purse = Purse(store: kept), now = Date(timeIntervalSince1970: 1_800_000_000)
        #expect(purse.rocksOpen <= now)
        purse.leaveRocks(on: now)
        #expect(purse.rocksOpen == now.addingTimeInterval(Place.rocksRest) && Purse(store: kept).rocksOpen == purse.rocksOpen)
    }
}

// MARK: - Squid model

@Suite struct SquidMeshTests {
    @Test(arguments: Species.allCases.filter { !$0.isFish }) func meshBuildsFromBundledOutline(_ species: Species) throws {
        let url = try #require(Bundle.main.url(forResource: "squid_\(species.rawValue).json", withExtension: nil, subdirectory: "Assets"))
        let mesh = SquidMesh(shape: try SquidShape.load(from: url), build: species.build)
        var pose = SquidPose()
        pose.time = 3.7
        pose.breath = 0.04
        pose.finAmp = 0.3
        let parts = mesh.parts(pose)
        #expect(parts.count == ([.octopus, .webfoot].contains(species) ? 12 : 14))   // mantle, head, 2 fins, 2 eyes, 8 arms; an octopus has no fins
        for part in parts.map(\.geometry) {
            #expect(part.positions.count == part.uvs.count && part.positions.count == part.normals.count)
            #expect(part.positions.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
            #expect(part.indices.allSatisfy { Int($0) < part.positions.count })
        }
        // Real size: a 30 cm mantle, or the cuttlefish's 16, plus head and arms.
        #expect([.cuttlefish, .webfoot].contains(species) ? (0.18...0.3).contains(mesh.totalLength) : (0.38...0.56).contains(mesh.totalLength))
    }

    @Test(arguments: Species.allCases.filter(\.isFish)) func fishBuildsFromItsOutline(_ species: Species) throws {
        let mesh = FishMesh(shape: try #require(FishShape.load(species.rawValue)))
        var pose = SquidPose()
        pose.finAmp = 0.3
        pose.finPhase = 2
        for part in [mesh.side(true, pose), mesh.side(false, pose), mesh.sheet(pose), mesh.pectoral(true, pose), mesh.pectoral(false, pose)] {
            #expect(part.positions.count == part.uvs.count && part.positions.count == part.normals.count)
            #expect(part.positions.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
            #expect(part.normals.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
            #expect(part.uvs.allSatisfy { (-0.02...1.02).contains($0.x) && (-0.02...1.02).contains($0.y) })
        }
        // Each side faces outward, or it would be seen from inside.
        for left in [true, false] {
            let side = mesh.side(left, SquidPose()), out: Float = left ? 1 : -1
            #expect(side.normals.map { $0.x * out }.reduce(0, +) > 0)
        }
    }

    @Test func lureMeshBuildsFromBundledOutline() throws {
        let url = try #require(Bundle.main.url(forResource: "egi.json", withExtension: nil, subdirectory: "Assets"))
        let mesh = EgiMesh(shape: try EgiShape.load(from: url))
        for part in [mesh.body, mesh.sinker, mesh.hooks] {
            #expect(part.positions.count == part.uvs.count && part.positions.count == part.normals.count)
            #expect(part.positions.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
            #expect(part.indices.allSatisfy { Int($0) < part.positions.count })
        }
        // A 3.5 lure: 10.5 cm of body, with the hooks trailing about 2 cm behind the tail.
        let body = mesh.body.positions.map(\.z), hooks = mesh.hooks.positions.map(\.z)
        #expect(abs(Double(body.max()! - body.min()!) - 0.105) < 0.001)
        #expect(hooks.min()! < body.min()! - 0.015)
        #expect(mesh.lineEye.z > 0.04)
    }

    @Test func everyLureBuildsWithEyesThatStandOut() throws {
        let url = try #require(Bundle.main.url(forResource: "egi.json", withExtension: nil, subdirectory: "Assets"))
        let outline = try EgiShape.load(from: url)
        for egi in GearCatalog.egis {
            let mesh = LureMesh(egi, outline: outline)
            for part in mesh.parts {
                #expect(part.geometry.positions.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite }, "\(egi.id)")
                #expect(part.geometry.indices.allSatisfy { Int($0) < part.geometry.positions.count })
            }
            // The eyes are solids that reach out past the skin beside them, not paint.
            func reach(_ finish: LurePart.Finish) -> Float {
                mesh.parts.filter { $0.finish == finish }.flatMap(\.geometry.positions).map { abs($0.x) }.max() ?? 0
            }
            #expect(reach(.pupil) > 0 && reach(.pupil) >= reach(.iris), "\(egi.id)")
            #expect(mesh.parts.contains { $0.finish == .feather } == (egi.kind == .egi))
            #expect(mesh.parts.contains { $0.finish == .rubber } == (egi.legs || egi.kind == .tairaba))
            #expect(mesh.lineEye.z > 0)
        }
    }
}

@Suite struct FeelTests {
    /// Casts and lets the lure sink for a second.
    private func sinking(rod: Rod, line: Line) -> EgingSimulation {
        let sim = EgingSimulation(rng: SeededRNG(seed: 7))
        sim.rod = rod
        sim.line = line
        sim.beginCharge()
        for _ in 0..<40 { sim.step(1.0 / 60) }
        sim.releaseCast()
        var steps = 0
        while sim.phase != .inWater, steps < 600 { sim.step(1.0 / 60); steps += 1 }
        for _ in 0..<60 { sim.step(1.0 / 60) }
        return sim
    }

    private var rods: [Rod] { GearCatalog.rods.sorted { $0.sensitivity < $1.sensitivity } }
    private var lines: [Line] { GearCatalog.lines.sorted { $0.sensitivity < $1.sensitivity } }

    @Test func castFliesBeforeItSplashes() {
        let sim = EgingSimulation(rng: SeededRNG(seed: 7))
        var events: [String] = []
        sim.onEvent = { events.append("\($0)") }
        sim.beginCharge()
        for _ in 0..<40 { sim.step(1.0 / 60) }
        sim.releaseCast()
        #expect(sim.phase == .flying && events == ["cast"])
        var seconds = 0.0
        while sim.phase == .flying, seconds < 5 { sim.step(1.0 / 60); seconds += 1.0 / 60 }
        #expect(sim.phase == .inWater && events.last?.hasPrefix("splash(force:") == true)
        #expect(seconds > 0.7 && seconds < 2)
    }

    @Test func sensitiveGearCarriesMoreOfASinkingLineHeldTight() {
        // With the rod held up the line is tight to the falling lure, and its fall comes through.
        let dullSim = sinking(rod: rods.first!, line: lines.first!), sharpSim = sinking(rod: rods.last!, line: lines.last!)
        dullSim.rodRaise = 1
        sharpSim.rodRaise = 1
        let dull = Feel.frame(dullSim, time: 0, tuning: FeelTuning())
        let sharp = Feel.frame(sharpSim, time: 0, tuning: FeelTuning())
        #expect(dull.weight.intensity > 0)
        #expect(sharp.weight.intensity > dull.weight.intensity)
    }

    @Test func lureFallingOnASlackLineIsNotFelt() {
        let sim = sinking(rod: rods.last!, line: lines.last!)
        sim.rodRaise = 0
        #expect(Feel.frame(sim, time: 0, tuning: FeelTuning()).weight.intensity == 0)
    }

    @Test func lureOnTheBottomIsADeadLine() {
        let sim = sinking(rod: rods.last!, line: lines.last!)
        var seconds = 0.0
        while !sim.onBottom, seconds < 120 { sim.step(1.0 / 60); seconds += 1.0 / 60 }
        #expect(sim.onBottom)
        for _ in 0..<60 { sim.step(1.0 / 60) }   // let the rod tip settle
        #expect(Feel.frame(sim, time: 0, tuning: FeelTuning()) == Feel.Frame())
    }

    @Test func hookedSquidPullsHarderThanASinkingLure() {
        let sim = sinking(rod: rods.last!, line: lines.last!)
        let before = Feel.frame(sim, time: 0, tuning: FeelTuning()).weight.intensity
        sim.startFight(with: Squid(x: 20, depth: 3, weight: 1.2, wariness: 0.5), at: 20)
        sim.reeling = true
        var peak = 0.0
        for _ in 0..<180 {
            sim.step(1.0 / 60)
            peak = max(peak, Feel.frame(sim, time: 0, tuning: FeelTuning()).weight.intensity)
        }
        #expect(peak > before * 3)
    }

    /// The three pulls have to be told apart: the squid's comes in surges, your own on the rod lasts, and the
    /// reel's teeth land harder under load.
    @Test func squidRodAndReelEachFeelDifferent() {
        func fighting(weight: Double) -> EgingSimulation {
            let sim = sinking(rod: rods.last!, line: lines.last!)
            sim.drag = 1.5
            sim.startFight(with: Squid(x: 20, depth: 3, weight: weight, wariness: 0.5), at: 20)
            return sim
        }
        func peak(_ sim: EgingSimulation, seconds: Double = 2) -> Feel.Frame {
            var best = Feel.Frame()
            for _ in 0..<Int(seconds * 60) {
                sim.step(1.0 / 60)
                let frame = Feel.frame(sim, time: 0, tuning: FeelTuning())
                if frame.weight.intensity > best.weight.intensity { best = frame }
            }
            return best
        }
        // A big squid's first jet is far heavier in the hand than a small one's.
        let small = peak(fighting(weight: 0.3)), big = peak(fighting(weight: 1.6))
        #expect(big.weight.intensity > small.weight.intensity * 1.6)
        #expect(small.weight.intensity > 0.15)       // but the small one is plainly there
        // Your own pull on the rod goes on deep and steady after the hand has stopped, where a jet is over in a moment.
        let heaved = fighting(weight: 0.8)
        heaved.rodRaise = 1
        for _ in 0..<12 { heaved.step(1.0 / 60) }
        let still = fighting(weight: 0.8)
        for _ in 0..<12 { still.step(1.0 / 60) }
        #expect(Feel.frame(heaved, time: 0, tuning: FeelTuning()).weight.intensity > 1.5 * Feel.frame(still, time: 0, tuning: FeelTuning()).weight.intensity)
        // Gear teeth: heavier and duller under load.
        let free = HapticRecipe.reelTick(tuning: FeelTuning(), load: 0)[0], loaded = HapticRecipe.reelTick(tuning: FeelTuning(), load: 0.8)[0]
        #expect(loaded.intensity > free.intensity * 2 && loaded.sharpness < free.sharpness - 0.2)
    }

    @Test func landedSquidWeighsInTheHandByItsSize() {
        func held(_ weight: Double) -> Double {
            let sim = EgingSimulation(rng: SeededRNG(seed: 7))
            sim.startFight(with: Squid(x: 2.4, depth: 1, weight: weight, wariness: 0.5), at: 2.4)
            sim.step(1.0 / 60)
            guard case .landed = sim.phase else { return -1 }
            return Feel.frame(sim, time: 0, tuning: FeelTuning(), sinceLanding: 0.05).weight.intensity
        }
        #expect(held(0.3) > 0.1)
        #expect(held(1.8) > held(0.3) * 1.8)
    }

    @Test func tuningAtZeroSilencesEverything() {
        var tuning = FeelTuning()
        tuning.master = 0
        let sim = sinking(rod: rods.last!, line: lines.last!)
        #expect(Feel.frame(sim, time: 0, tuning: tuning) == Feel.Frame(weight: .init(intensity: 0, sharpness: 0.55)))
        #expect(HapticRecipe.taps(for: .hookset, sensitivity: 0.8, dragSmoothness: 0.5, tuning: tuning).allSatisfy { $0.intensity == 0 })
    }

    /// The line is only heavy while you pull: lifting the rod loads it, dropping the tip empties it.
    @Test func pullingIsHeavyAndGivingLineIsNothing() {
        func settledWeight(rodLift: Double) -> Double {
            let sim = sinking(rod: rods.last!, line: lines.last!)
            sim.startFight(with: Squid(x: 20, depth: 3, weight: 1.2, wariness: 0.5), at: 20)
            sim.drag = sim.reel.maxDrag
            sim.rodLift = rodLift
            var total = 0.0
            for step in 0..<60 {
                sim.step(1.0 / 60)
                if step >= 30 { total += Feel.frame(sim, time: 0, tuning: FeelTuning()).weight.intensity }
            }
            return total / 30
        }
        let holding = settledWeight(rodLift: 0), lifting = settledWeight(rodLift: 1), giving = settledWeight(rodLift: -1)
        #expect(lifting > holding * 1.3)
        #expect(giving < 0.15 && giving < holding * 0.5)
    }
}

// MARK: - Winding with the wrist

@Suite struct WristTests {
    /// Moves a hand as `at` says, in meters, and reads its acceleration back as a watch would, noise and all.
    private func turns(seconds: Double = 10, noise: Double = 0.01, _ at: (Double) -> SIMD3<Double>) -> Double {
        var crank = WristCrank(), rng = SeededRNG(seed: 3), total = 0.0
        let dt = 1.0 / 50, h = 0.004
        for step in 1..<Int(seconds / dt) {
            let t = Double(step) * dt
            let pull = (at(t + h) - 2 * at(t) + at(t - h)) / (h * h) / 9.81
            let shake = SIMD3(Double.random(in: -noise...noise, using: &rng), .random(in: -noise...noise, using: &rng),
                              .random(in: -noise...noise, using: &rng))
            total += crank.feel(pull + shake, dt: dt)
        }
        return total
    }

    private func circle(_ rate: Double, radius: Double, squash: Double = 1) -> (Double) -> SIMD3<Double> {
        { t in
            let a = 2 * Double.pi * rate * t
            // Upright and turned a little aside, as a hand at a reel is.
            return SIMD3(0.9 * cos(a), 0.44 * cos(a), squash * sin(a)) * radius
        }
    }

    @Test func circlingHandWindsOnceARound() {
        for (rate, radius) in [(0.7, 0.08), (1.0, 0.06), (2.0, 0.05), (2.0, 0.12), (3.5, 0.05)] {
            let wound = turns(circle(rate, radius: radius))
            #expect(abs(wound - 10 * rate) < 0.1 * 10 * rate + 0.8, "\(rate) a second, \(radius) m: \(wound)")
        }
        // Nobody draws a true circle, and it does not matter which way it goes.
        #expect(turns(circle(2, radius: 0.08, squash: 0.6)) > 17)
        #expect(turns(circle(-2, radius: 0.08)) > 17)
    }

    @Test func handThatDoesNotCircleWindsNothing() {
        #expect(turns { _ in .zero } == 0)
        #expect(turns { t in SIMD3(0.02, 0.1, 0.05) * sin(2 * .pi * 2 * t) } < 1)          // shaking
        #expect(turns(seconds: 2) { t in SIMD3(0.3, 0, 0.4) * (1 - cos(.pi * min(1, t))) } < 0.5)   // one reach
    }

    @Test func lostAndLateMessagesCostNothing() {
        let first = WristTurns(session: 1, total: 0), later = WristTurns(session: 1, total: 1.5)
        #expect(WristTurns(later.message) == later)
        #expect(later.since(first) == 1.5 && first.since(later) == 0)
        #expect(WristTurns(session: 2, total: 9).since(later) == 0)     // the watch app was opened again
        #expect(later.since(nil) == 0)
    }
}

/// A mesh reshaped where it lies is drawn as one made anew was: the same way up, with the same picture on it.
@MainActor @Test func aLiveMeshIsDrawnAsOneMadeAnew() async throws {
    let size = CGSize(width: 64, height: 64)
    let image = UIGraphicsImageRenderer(size: size).image { c in
        UIColor.red.setFill(); c.fill(CGRect(x: 0, y: 0, width: 64, height: 32))       // top of the image red
        UIColor.blue.setFill(); c.fill(CGRect(x: 0, y: 32, width: 64, height: 32))
    }
    let texture = try await TextureResource(image: image.cgImage!, options: .init(semantic: .color))
    var material = UnlitMaterial()
    material.color = .init(texture: .init(texture))
    func quad(_ x: Float) -> MeshGeometry {
        MeshGeometry(positions: [[x, 0, 0], [x + 1, 0, 0], [x, 1, 0], [x + 1, 1, 0]], normals: Array(repeating: [0, 0, 1], count: 4),
                     uvs: [[0, 0], [1, 0], [0, 1], [1, 1]], indices: [0, 1, 2, 1, 3, 2])
    }
    let view = ARView(frame: CGRect(x: 0, y: 0, width: 200, height: 100), cameraMode: .nonAR, automaticallyConfigureSession: false)
    let window = UIWindow(frame: view.frame); window.addSubview(view); window.isHidden = false
    let anchor = AnchorEntity(world: .zero)
    anchor.addChild(ModelEntity(quad(-1), material: material))
    let live = ModelEntity(); live.model = ModelComponent(mesh: .generateBox(size: 0.1), materials: [material]); live.reshape(quad(0))
    anchor.addChild(live)
    let camera = PerspectiveCamera(); camera.look(at: [0, 0.5, 0], from: [0, 0.5, 2], relativeTo: nil); anchor.addChild(camera)
    view.scene.addAnchor(anchor)
    try await Task.sleep(for: .seconds(2))
    let shot: UIImage? = await withCheckedContinuation { done in view.snapshot(saveToHDR: false) { done.resume(returning: $0) } }
    let cg = shot!.cgImage!, w = cg.width, h = cg.height
    var px = [UInt8](repeating: 0, count: w * h * 4)
    px.withUnsafeMutableBytes { CGContext(data: $0.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h)) }
    func at(_ fx: Double, _ fy: Double) -> [UInt8] { let i = (Int(Double(h) * fy) * w + Int(Double(w) * fx)) * 4; return Array(px[i..<i + 3]) }
    #expect(at(0.3, 0.3) == at(0.7, 0.3) && at(0.3, 0.7) == at(0.7, 0.7))
    #expect(at(0.7, 0.3)[0] > 150 && at(0.7, 0.7)[2] > 150)      // red over blue, and not the other way up
}

// MARK: - 요금제

/// 무료 · Plus · Pro 가 무엇을 여는가. 낚시는 전부 무료이고, 값을 받는 것은 더 큰 채비 보관함뿐이다.
@MainActor @Suite struct PlanTests {
    @Test func 칸이_오를수록_보관함이_커진다() {
        #expect(Plan.rigRoom(.free) == Rig.room && Rig.room == 5)
        #expect(Plan.rigRoom(.plus) == 15 && Plan.rigRoom(.pro) > 1000)
    }

    @Test func 한도는_새로_담을_때만_본다() {
        let sim = EgingSimulation(residents: [])
        for n in 0..<8 { sim.keepRig(named: "채비 \(n)", room: Plan.rigRoom(.plus)) }
        #expect(sim.rigs.count == 8)
        // 칸이 내려가도 담아 둔 채비는 그대로이고, 더 담는 것만 막힌다.
        #expect(!sim.keepRig(named: "하나 더", room: Plan.rigRoom(.free)) && sim.rigs.count == 8)
        #expect(sim.keepRig(named: "하나 더", room: Plan.rigRoom(.pro)) && sim.rigs.count == 9)
    }

    @Test func 가진_상품_가운데_가장_높은_칸() {
        #expect(Plan.tier(owning: []) == .free)
        #expect(Plan.tier(owning: [Plan.plusLifetime]) == .plus)
        #expect(Plan.tier(owning: [Plan.plusYearly, Plan.proLifetime]) == .pro)
        // 응원은 아무것도 열지 않는다.
        #expect(Plan.tier(owning: Set(Plan.tips)) == .free && Set(Plan.tips).isDisjoint(with: Plan.productIDs))
    }

    @Test func 계약에_빈_곳이_없다() {
        let blockers = ParkTaegongSpec.blockers
        #expect(blockers.isEmpty, "\(blockers)")
    }
}

/// 시험용 iCloud 선반. 두 기기가 한 선반을 같이 쓴다.
final class FakeShelf: CloudShelf {
    var held: [String: Any] = [:]
    func data(forKey key: String) -> Data? { held[key] as? Data }
    func set(_ value: Any?, forKey key: String) { held[key] = value }
}

@MainActor @Suite struct CloudSaveTests {
    private func device() -> UserDefaults {
        let name = "cloudsave." + UUID().uuidString
        let store = UserDefaults(suiteName: name)!
        store.removePersistentDomain(forName: name)
        return store
    }
    private let day = Date(timeIntervalSince1970: 1_800_000_000)

    @Test func 새_기기는_다른_기기의_기록을_그대로_받는다() {
        let shelf = FakeShelf(), phone = device(), pad = device()
        phone.set(12_000, forKey: "money")
        phone.set(Data("조과".utf8), forKey: "catchLog")
        phone.set(["egi-a": 3], forKey: "stock")
        phone.set(0.7, forKey: "viewTilt")
        #expect(!CloudSave(local: phone, cloud: shelf).sync(isPro: true, now: day))

        let save = CloudSave(local: pad, cloud: shelf)
        #expect(save.sync(isPro: true, now: day + 60) && save.generation == 1)
        #expect(pad.integer(forKey: "money") == 12_000)
        #expect(pad.data(forKey: "catchLog") == Data("조과".utf8))
        #expect(pad.dictionary(forKey: "stock") as? [String: Int] == ["egi-a": 3])
        #expect(pad.object(forKey: "viewTilt") == nil)       // 기기 설정은 따라가지 않는다
        // 받은 그대로면 다시 맞춰도 아무 일도 없다.
        #expect(!save.sync(isPro: true, now: day + 120) && save.generation == 1)
    }

    @Test func 나중에_낚시한_기기가_이긴다() {
        let shelf = FakeShelf(), phone = device(), pad = device()
        let onPhone = CloudSave(local: phone, cloud: shelf), onPad = CloudSave(local: pad, cloud: shelf)
        phone.set(100, forKey: "money")
        onPhone.sync(isPro: true, now: day)
        onPad.sync(isPro: true, now: day + 10)
        pad.set(250, forKey: "money")                         // 패드에서 더 낚았다
        #expect(!onPad.sync(isPro: true, now: day + 20))      // 올리기만 한다
        #expect(onPhone.sync(isPro: true, now: day + 30) && phone.integer(forKey: "money") == 250)
    }

    @Test func 받기_전에_지금_것을_떠_둔다() {
        let shelf = FakeShelf(), phone = device(), pad = device()
        pad.set(5, forKey: "money")
        let onPad = CloudSave(local: pad, cloud: shelf)
        onPad.sync(isPro: true, now: day)
        phone.set(900, forKey: "money")
        CloudSave(local: phone, cloud: shelf).sync(isPro: true, now: day + 10)
        var kept = 0
        onPad.beforeAdopting = { kept = pad.integer(forKey: "money") }
        #expect(onPad.sync(isPro: true, now: day + 20) && kept == 5 && pad.integer(forKey: "money") == 900)
    }

    @Test func Pro가_아니면_올리지도_받지도_않는다() {
        let shelf = FakeShelf(), phone = device(), pad = device()
        phone.set(100, forKey: "money")
        CloudSave(local: phone, cloud: shelf).sync(isPro: false, now: day)
        #expect(shelf.held.isEmpty)
        CloudSave(local: phone, cloud: shelf).sync(isPro: true, now: day)
        #expect(!CloudSave(local: pad, cloud: shelf).sync(isPro: false, now: day + 10) && pad.object(forKey: "money") == nil)
    }
}
