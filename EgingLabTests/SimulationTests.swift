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

    init(seed: UInt64, egi: Egi = GearCatalog.egis[0], light: Light = .day, water: Water = .clear) {
        sim = EgingSimulation(rng: SeededRNG(seed: seed))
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

    /// Standard pattern: let it sink to the bottom, pause, three jerks, let it fall again.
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
                        jerksLeft = 3
                        wait = 0.5
                    }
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

// MARK: - Fight

@Suite struct FightTests {
    private let roughReel = GearCatalog.reels.first { $0.id == "current-2500s" }!

    /// Hooks a squid of the given weight at 30 m and plays the fight with a fixed reeling plan.
    private func fight(weight: Double, drag: Double, reel: Reel,
                       reeling: (Double, EgingSimulation) -> Bool, limit: Double = 180) -> Phase {
        let angler = Angler(seed: 11)
        angler.sim.reel = reel
        angler.sim.drag = drag
        let squid = Squid(x: 30, depth: 3, weight: weight, wariness: 0.25 + 0.3 * weight / 2)
        angler.sim.startFight(with: squid, at: 30)
        let start = angler.time
        angler.run(for: limit) {
            angler.sim.reeling = reeling(angler.time - start, angler.sim)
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

    @Test func windingThroughTheSurgesBreaksTheLine() {
        let phase = fight(weight: 0.8, drag: 0.8, reel: roughReel) { _, _ in true }
        #expect(lostReason(phase)?.contains("끊어") == true, "got \(phase)")
    }

    @Test func smallSquidLostToSlackWhenReelingStops() {
        let phase = fight(weight: 0.3, drag: 0.8, reel: roughReel) { t, _ in t < 3 }
        #expect(lostReason(phase)?.contains("느슨") == true, "got \(phase)")
    }

    @Test func largeSquidCannotBeLandedAtMinimumDrag() {
        let phase = fight(weight: 2.0, drag: 0.3, reel: roughReel) { _, _ in true }
        if case .landed = phase { Issue.record("landed a 2kg squid at 0.3kg drag") }
    }

    @Test func largeSquidTearsAtMaxDragOnRoughReel() {
        let phase = fight(weight: 2.0, drag: roughReel.maxDrag, reel: roughReel) { _, _ in true }
        #expect(lostReason(phase)?.contains("다리") == true, "got \(phase)")
    }
}

// MARK: - Squid model

@Suite struct SquidMeshTests {
    @Test func meshBuildsFromBundledOutline() throws {
        let url = try #require(Bundle.main.url(forResource: "squid_aori.json", withExtension: nil, subdirectory: "Assets"))
        let mesh = SquidMesh(shape: try SquidShape.load(from: url))
        var pose = SquidPose()
        pose.time = 3.7
        pose.breath = 0.04
        pose.finAmp = 0.3
        let parts = mesh.parts(pose)
        #expect(parts.count == 14)   // mantle, head, 2 fins, 2 eyes, 8 arms
        for part in parts.map(\.geometry) {
            #expect(part.positions.count == part.uvs.count && part.positions.count == part.normals.count)
            #expect(part.positions.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
            #expect(part.indices.allSatisfy { Int($0) < part.positions.count })
        }
        // Real size: a 30 cm mantle plus head and arms.
        #expect(mesh.totalLength > 0.4 && mesh.totalLength < 0.55)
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
        #expect(sim.phase == .inWater && events.last == "splash")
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
