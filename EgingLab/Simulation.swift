import Foundation
import Observation

// Pure game logic. No UIKit, SwiftUI, or haptics in here so it can be tuned and tested on its own.
// Units: meters, seconds, kilograms.

struct CatchRecord: Identifiable, Equatable {
    let id = UUID()
    var species = Species.bigfin
    let weightKg: Double
    let egiName: String
    let fightSeconds: Double
}

enum Phase: Equatable {
    case ready
    case charging
    case flying     // the lure is in the air, between the cast and the splash
    case inWater
    case bite
    case fight
    case landed(CatchRecord)
    case lost(String)
}

enum SimEvent {
    case cast
    case splash(force: Double)      // the lure hits the water, as hard as its weight makes it
    case bottomTouch
    case jerk(rattle: Bool)
    case punch      // a squid jabs the egi with its two long arms to test it, without taking hold
    case whiff      // the rod was struck on a punch: nothing there to hook
    case refused(Refusal)   // one came for a look at a rig that does not suit it, and turned away
    case bite
    case hookset
    case missed
    case jet(force: Double)     // a hooked squid kicks off on a new jet; kg of pull reaching the hand
    case heave(force: Double)   // the raised rod has dragged it another arm's length; kg hanging on
    case dragTick
    case snagFreed
    case bail(open: Bool)
    case landed
    case lost
}

/// Why a squid that has come up to the egi will not take it, however it is worked.
enum Refusal: Equatable {
    case wrongLure, tooBig, tooSmall, unseen, lineSeen
}

struct Squid: Identifiable {
    enum Mode { case idle, following, spooked }
    static let punchRest = 3.0      // seconds between one punch and the next

    let id = UUID()
    var species = Species.bigfin
    var x: Double
    var depth: Double
    let weight: Double      // kg
    let wariness: Double    // 0...1, bigger squid are warier
    var interest: Double = 0
    var mode: Mode = .idle
    var spookTime: Double = 0
    var touchCooldown: Double = 0
    var punchTime: Double = 0       // seconds left in which striking at its punch only puts it off
    var lookTime: Double = 0        // seconds spent looking over a rig that does not suit it
    var temptedTime: Double = 0     // seconds left of being keener, for having been left alone after one
}

@Observable
final class EgingSimulation {

    // MARK: Loadout and conditions

    /// What was bought in the shop, by id.
    var bought: Set<String> = [] { didSet { fitEgi() } }
    /// Lures left in the box, by id, once any was bought or lost; and bags of chum.
    var stock: [String: Int] = [:]
    /// How worn rod, reel and line are, by id: 1 is new. They go on working when worn out, only not as well.
    private(set) var health: [String: Double] = [:]
    /// The lure that went with the line on this cast, if one did.
    private(set) var lostLure: Egi?
    /// Whether that lure was not lost to the sea but torn to rags.
    private(set) var isRagged = false
    /// The one that has just got away, and how much fight it had left. Until the next cast a charm brings it back on.
    private(set) var escaped: (squid: Squid, stamina: Double)?
    /// How many times each thing has been mended, by id.
    var mends: [String: Int] = [:]
    /// The rigs made up and kept in the box.
    var rigs: [Rig] = []
    /// What the angler calls their things, by id.
    var nicknames: [String: String] = [:]
    /// The handle put on each reel in place of its own, by the reel's id.
    var handles: [String: String] = [:]
    var handle: Handle { handles[reel.id].flatMap { id in Handle.all.first { $0.id == id } } ?? .stock }
    @ObservationIgnored private var wrecked: [String] = []
    /// Chum has been thrown here: they are bolder for it.
    private(set) var isBaited = false
    var egi: Egi = GearCatalog.egis[1] { didSet { fitEgi() } }
    /// Whether legs were bought for this egi. Bought once, every one of its kind in the box wears them.
    func hasLegs(_ egi: Egi) -> Bool { bought.contains("legs." + egi.id) }
    private func fitEgi() { if !egi.legs, hasLegs(egi) { egi = egi.legged() } }
    var rod: Rod = GearCatalog.rods[2]
    var reel: Reel = GearCatalog.reels[0]
    var line: Line = GearCatalog.lines[1]
    private(set) var sea = Sea()
    var light: Light { sea.light }
    var water: Water { sea.water }

    // MARK: Player inputs

    var reeling = false
    var handleTurnsPerSecond = 2.2      // how fast the hand is trying to turn the reel handle while reeling
    /// How the rod is moving right now: 1 is a hard lift (pulling), -1 a fast drop of the tip (giving line).
    var rodLift = 0.0
    /// How high the rod is held: 0 points down the line, 1 is held up high. A raised rod stays bent.
    var rodRaise = 0.0
    private var wasLifting = false
    private var lastRaise = 0.0     // where the rod was held a step ago
    private var hopSpeed = 0.0      // what is left of the last jerk: m/s up
    private var dartSpeed = 0.0     // and m/s toward shore
    var drag = 1.5          // kg

    // MARK: Observable state

    private(set) var phase: Phase = .ready
    private(set) var castPower = 0.0
    private(set) var castDistance = 0.0     // where the lure in the air will land
    private(set) var flightProgress = 0.0   // 0...1 through the flight
    private(set) var egiX = 0.0         // distance from the angler
    private(set) var egiDepth = 0.0
    private(set) var onBottom = false
    /// The bail is open: line runs freely off the spool, so the egi drops fast and straight, but little of what touches it
    /// reaches the hand. Closed, the egi hangs from the rod and falls slowly, in an arc toward the angler.
    private(set) var bailOpen = false
    private(set) var dragging = false   // crawling along the bottom behind a slow reel
    private(set) var count = 0.0        // seconds since splash or last jerk
    private(set) var tipLoad = 0.0      // 0...1, how much the rod tip is bent
    private(set) var tension = 0.0      // kg, during the fight
    private(set) var slipping = false   // the drag is giving line right now
    private(set) var surge = 0.0        // 0...1, the hooked squid's jet pulse right now
    /// Meters of line off the spool. Only the reel takes it back.
    private(set) var lineOut = 0.0
    /// Meters the rod has been raised that the squid has not come yet. The blank holds them in its bend, and draws it in slowly.
    private(set) var bend = 0.0
    /// Meters of loose line between the rod and the hooked squid, left by lowering the rod and not yet wound up.
    private(set) var slack = 0.0
    /// Meters of loose line wound up so far in this fight: the angler has found out how to pump the rod.
    private(set) var slackWound = 0.0
    /// How close something is to giving: the squid's arms tearing or the line parting, whichever is nearer. Past 1 it goes.
    private(set) var strain = 0.0
    /// How much of the time allowed with the line slack, or overloaded, is used up. At 1 the squid is lost.
    private(set) var slackDanger = 0.0
    private(set) var breakDanger = 0.0
    static let slackPull = 0.12                                     // kg; less than this and the line is slack
    private static let slackLimit = 2.4, tearLimit = 0.7, snapLimit = 0.9   // seconds; long enough to feel it and react
    private(set) var egiVY = 0.0        // m/s, positive = sinking
    private(set) var squids: [Squid] = []
    /// How tired the squid here are of each egi, by its id: 0 is new to them. Every bite teaches them a
    /// little more of it, and they forget while something else is thrown.
    private(set) var weariness: [String: Double] = [:]
    static let wearyFrom = 0.3
    /// Which way the angler faces, in radians: 0 straight out, right of it above 0. A throw goes that way,
    /// anywhere in the fan that can be reached from where they stand.
    private(set) var aim = 0.0
    static let fan = 0.5     // the painted sky reaches no further round
    /// The fan is five strips of water, each with its own squid, who have seen only what was thrown at them.
    var lane: Int { Int((aim / Self.fan * 2).rounded()) }
    @ObservationIgnored private var waters: [Int: (squids: [Squid], weariness: [String: Double])] = [:]
    /// How long the bait has been wandering, and how thick each strip was with fish when it was last stocked.
    @ObservationIgnored private(set) var wandered = 0.0
    @ObservationIgnored private var stocked: [Int: Int] = [:]
    /// Where across the fan the bait is running now, -2 the far left ... 2 the far right: it starts where the day put
    /// it and never stays, whether anyone is watching or not. Nothing where no bait runs.
    var shoal: Double? { shoal(after: 0) }
    func shoal(after seconds: Double) -> Double? {
        guard let run = sea.run else { return nil }
        let t = wandered + seconds
        return max(-2, min(2, Double(run) + 1.4 * sin(t / 30) + 0.6 * sin(t / 11)))
    }
    /// What the bait does to a strip: one more fish where it is, one fewer two strips or more away from it.
    func plenty(in lane: Int) -> Int {
        guard let shoal else { return 0 }
        let away = abs(Double(lane) - shoal)
        return away <= 0.5 ? 1 : away <= 1.5 ? 0 : -1
    }
    /// The bait wanders on, and the fish go with it: a strip it has come to or left is other water at the next throw.
    func wander(_ dt: Double) {
        wandered += dt
        for strip in -2...2 where stocked[strip] != nil && stocked[strip] != plenty(in: strip) {
            if strip != lane {
                waters[strip] = nil
                stocked[strip] = nil
            } else if phase == .ready {
                squids = dwellers.map(makeSquid)
            }
        }
    }
    private(set) var hooked: Squid?
    private(set) var catches: [CatchRecord] = []
    private(set) var message = "캐스팅 버튼을 길게 눌렀다 놓으세요"

    @ObservationIgnored var onEvent: ((SimEvent) -> Void)?

    // MARK: Private state

    private var chargeClock = 0.0
    private var bottomTime = 0.0
    private var jerkCooldown = 0.0
    private var tipTarget = 0.0
    private var gripLeft = 0.0      // seconds of leaning on it before what clings to the bottom comes off it
    private var biteIndex: Int?
    private var biteClock = 0.0
    private var biteWindow = 0.0
    /// How the one on the lure now is taking it.
    private(set) var take = Take.hold
    private var woundOn = 0.0       // seconds a red bream has been wound on since it began to tap
    /// Whether it has the lure, and is not only touching it.
    var hasTaken: Bool { phase == .bite && biteClock >= take.prelude }
    private var surgeClock = 0.0
    private var stamina = 1.0
    private var slackTime = 0.0
    private var tearTime = 0.0
    private var snapTime = 0.0      // seconds the line has spent loaded past its strength
    private var jetPeriod = 1.0     // seconds from this jet's kick to the next
    private var jetPower = 1.0      // how hard this jet is, 0...1
    private var fightClock = 0.0
    private var hasBolted = false   // the last run, made once within sight of the shore
    private static let lastRun = 7.0    // meters out
    private var payoutAccumulator = 0.0
    private var heaved = 0.0        // meters the rod has drawn the squid since the last knock of its weight

    /// Every random draw goes through this, so tests can pass a seeded generator.
    @ObservationIgnored private var rng: any RandomNumberGenerator

    static let lookingOver = 2.2    // seconds before one that will not bite turns away
    static let punchWindow = 0.6, whiffCost = 0.1
    static let maxDistance = 45.0
    static let freeFall = 1.4       // how much faster the egi drops with the bail open

    /// Slower than this, in turns of the handle a second, the reel draws a resting egi along the bottom instead of off it.
    static let dragPace = 1.0

    /// Who lives here, if not the animals of the place. For tests.
    @ObservationIgnored private let residents: [Species]?

    init(rng: any RandomNumberGenerator = SystemRandomNumberGenerator(), residents: [Species]? = nil) {
        self.rng = rng
        self.residents = residents
        respawnSquids()
    }

    // MARK: Derived values

    /// Combined feel of rod and line: how much of the underwater signal reaches the hand.
    var sensitivity: Double {
        rod.sensitivity * (0.8 + 0.2 * health(of: rod)) * line.sensitivity * sea.quiet(line) * (bailOpen ? 0.5 : 1) * (1 - 0.6 * min(1, tipRinging / 0.8))
    }
    /// Seconds the rod's tip will go on shaking after the last jerk: long on a soft cheap blank, hardly at all on a good one.
    private(set) var tipRinging = 0.0
    @ObservationIgnored private var casts = 0
    /// Whether the last throw wrapped its line round a guide and fell short.
    private(set) var snarled = false
    /// The egi's own pace, as a running tide holds it up by the line: the thicker the line, the more.
    private func sinkPace(_ egi: Egi, _ line: Line) -> Double { (1.0 / egi.secondsPerMeter) * line.sinkFactor * (1 - 0.35 * sea.current * line.pe) }
    private var lineStrength: Double { line.strength * (0.65 + 0.35 * health(of: line)) }
    private var smoothness: Double { reel.dragSmoothness * (0.6 + 0.4 * health(of: reel)) }
    var terminalSink: Double { sinkPace(egi, line) * sea.rig * (bailOpen ? Self.freeFall : 1) }
    /// How well squid like the way it falls. Slow is best, unless the tide is strong enough to carry a slow one off.
    private func fallQuality(_ pace: Double) -> Double {
        min(1.7 + (1 - sea.current), max(0.45, 0.33 / pace)) * (1 - 0.6 * sea.current * max(0, min(1, (0.34 - pace) / 0.2)))
    }
    /// A wary squid lets its guard down for an egi that hangs in front of it, and not for one that drops past.
    private func caution(_ pace: Double) -> Double { max(0.55, min(1.35, pace / 0.3)) }
    /// What is wrong with this rig for one kind, here and now. Nothing, and it may bite.
    func refusal(of species: Species, egi: Egi? = nil, line: Line? = nil) -> Refusal? {
        let egi = egi ?? self.egi, line = line ?? self.line, habits = species.habits
        if !habits.takes.contains(egi.kind) { return .wrongLure }
        if egi.size - habits.egiSize > 0.9 { return .tooBig }
        if habits.egiSize - egi.size > 0.9 { return .tooSmall }
        if egi.appeal(light: light, water: water) < 0.3, !hasLamp { return .unseen }
        // Those on the bottom see the egi and not the line; the others look along it, in clear water by day.
        if line.pe > 0.7, !line.faint, light == .day, water == .clear, !habits.bottomDweller { return .lineSeen }
        return nil
    }
    /// How readily one kind would take this egi, here and now, by the same rules it bites by.
    func worth(_ egi: Egi, on line: Line, to species: Species) -> Double {
        let habits = species.habits, pace = sinkPace(egi, line)
        let appeal = egi.appeal(light: light, water: water) * (1 - weariness[egi.id, default: 0]) * habits.liking(egi)
            * (refusal(of: species, egi: egi, line: line) == nil ? 1 : 0.01)
        if habits.bottomDweller { return appeal }       // it is led along the bottom, and how it falls is no matter
        return max(0.01, appeal * (0.8 + 0.2 * egi.dart) - 0.6 * habits.wariness * caution(pace)) * fallQuality(pace)
    }
    /// Meters from the angler to the egi. Not the line out: raising the rod brings the egi nearer and winds nothing.
    var reach: Double { hypot(egiX, egiDepth) }
    /// Line that is out and not held straight by the egi: what lifts and jerks have left lying on the water.
    var loose: Double { max(0, lineOut - reach) }
    var reelSpeed: Double { reel.retrievePerTurn * handleSpeed }
    /// Turns per second the handle really makes. An empty reel goes as fast as the hand; under a squid it
    /// lags behind, all but stops while the squid jets or the drag slips, and comes light again as it rests.
    var handleSpeed: Double {
        guard reeling else { return 0 }
        let handle = handle, handleTurnsPerSecond = handleTurnsPerSecond * handle.wind
        guard phase == .fight, let squid = hooked else { return handleTurnsPerSecond }
        let held = 0.4 * Feel.press(tension), run = 0.9 * surge * min(1, squid.weight)
        let loaded = slipping ? 0.1 : (1 - held) * (1 - run) * min(1, Self.winch(squid.weight) * reel.stiffness * handle.power)
        return handleTurnsPerSecond * (1 - tautness + tautness * loaded)      // loose line comes in freely
    }
    /// How well the reel alone brings in a squid of this weight. A reel takes up line; it is not a winch. A small one
    /// is wound straight in, and a big one is drawn by raising the rod, with the line wound up as it is lowered.
    static func winch(_ weight: Double) -> Double { max(0.35, min(1, 1.5 - weight)) }
    /// 1 is a line straight to the squid, 0 one hanging loose. A little belly in it still holds.
    var tautness: Double { 1 - min(1, slack / 0.4) }
    /// Seconds a squid takes to start after the rod.
    static func heaveTime(_ weight: Double) -> Double { 0.1 + 0.2 * weight }
    private static let springBend = 0.3         // meters
    static let rodSweep = 3.0       // meters the tip travels from pointing down the line to held high
    /// What the egi's color is worth right now, to squid that may have seen too much of it.
    private var egiAppeal: Double { egi.appeal(light: light, water: water) * (1 - weariness[egi.id, default: 0]) }
    func isWeary(of egi: Egi) -> Bool { weariness[egi.id, default: 0] >= Self.wearyFrom }
    var isFalling: Bool { phase == .inWater && !onBottom && !reeling && egiVY > 0.05 }

    /// Meters a full cast goes with this tackle in this wind.
    var longestCast: Double { 34 * rod.castFactor * line.castFactor * egi.castFactor * sea.carry(egi, facing: aim) }

    func seabedDepth(at x: Double) -> Double { sea.depth(at: x) }

    /// Draws the egi along its line toward the rod, or lets it out again if less than 0.
    private func haul(_ length: Double) {
        let share = length / max(0.1, reach)
        egiX -= egiX * share
        egiDepth = min(seabedDepth(at: egiX), max(0.3, egiDepth - egiDepth * share))
    }

    /// Takes line back on the spool. What jerks and lifts have left lying loose, more than it takes to be `holding` the egi,
    /// comes in along with it.
    private func wind(_ length: Double, holding: Double) {
        lineOut -= length
        lineOut -= max(0, min(length, lineOut - holding))
    }

    // MARK: Setup

    func setConditions(light: Light, water: Water) {
        var sea = sea
        sea.light = light
        sea.water = water
        go(to: sea)
    }

    /// Off to another place or hour. The squid there have not seen these egis.
    func go(to sea: Sea) {
        guard phase == .ready else { return }
        if sea.place != self.sea.place || sea.trip != self.sea.trip { weariness = [:] }
        self.sea = sea
        isBaited = false
        // A lamp over the water draws the bait in under it.
        if hasLamp, let school = sea.school { self.sea.school = max(sea.place.reach.lowerBound, school - 4) }
        respawnSquids()
    }

    private var hasLamp: Bool { light == .night && bought.contains("lamp") }
    /// How far out it can be taken from the water: at arm's length, or with a net.
    private var netReach: Double { bought.contains("net-long") ? 5 : bought.contains("net-short") ? 3.5 : 2.5 }

    /// Throws a bag of chum: what is here comes in close, and forgets to be careful.
    func scatter() {
        guard phase == .ready, !isBaited, let left = stock["chum"], left > 0 else { return }
        stock["chum"] = left - 1
        isBaited = true
        sea.school = max(sea.place.reach.lowerBound, min(sea.school ?? 13, 13))
        respawnSquids()
    }

    // MARK: Wear

    /// How many of this lure are left. One kind never runs out, and those that come with the game start at three.
    func left(_ egi: Egi) -> Int {
        egi.id == GearCatalog.endless ? 99 : stock[egi.id] ?? (bought.contains(egi.id) ? 1 : egi.price == 0 ? 3 : 0)
    }
    func health(of ware: some Identifiable<String>) -> Double { health[ware.id] ?? 1 }
    func setHealth(_ kept: [String: Double]) { health = kept }
    /// Made as good as new by a hand that has now been at it once more: every mending is dearer than the last.
    func mend(_ ware: some Identifiable<String>) {
        health[ware.id] = 1
        mends[ware.id, default: 0] += 1
    }
    /// Thrown out for a new one of the same, which nobody has mended yet.
    func renew(_ ware: some Identifiable<String>) {
        health[ware.id] = 1
        mends[ware.id] = nil
    }
    /// A rod or a reel worn right through is broken, and fishes no more until it is mended.
    func isBroken(_ ware: some Ware) -> Bool { (ware is Rod || ware is Reel) && health(of: ware) <= 0 }

    /// The rod and reel that came with the game wear thin and no further, so that there is always something to fish with.
    private func wear(_ ware: some Ware, by share: Double) {
        health[ware.id] = max(ware.price == 0 && (ware is Rod || ware is Reel) ? 0.15 : 0, health(of: ware) - share)
    }

    /// Whatever has just broken is put down, and what everyone has is taken up in its place.
    private func putDownTheBroken() {
        if isBroken(rod), let spare = GearCatalog.rods.first(where: { $0.price == 0 }) {
            wrecked.append(rod.id)
            rod = spare
        }
        if isBroken(reel), let spare = GearCatalog.reels.first(where: { $0.price == 0 }) {
            wrecked.append(reel.id)
            reel = spare
            drag = min(drag, spare.maxDrag)
        }
    }
    /// What broke since this was last asked, by id.
    func takeWrecked() -> [String] {
        defer { wrecked = [] }
        return wrecked
    }

    /// Beaks and hooks tear at a lure. One that is torn to rags is thrown away like one that was lost.
    private func chew(by share: Double) {
        guard egi.id != GearCatalog.endless else { return }
        health[egi.id] = health(of: egi) - share
        guard health(of: egi) <= 0 else { return }
        health[egi.id] = nil
        isRagged = true
        loseLure()
    }

    /// The lure is gone. The last of its kind leaves the one that never runs out on the line.
    private func loseLure() {
        lostLure = egi
        guard egi.id != GearCatalog.endless else { return }
        let rest = left(egi) - 1
        stock[egi.id] = rest
        if rest <= 0, let spare = GearCatalog.egis.first(where: { $0.id == GearCatalog.endless }) { egi = spare }
    }

    /// What one fight takes out of the tackle.
    private func wearFromFight(_ weight: Double) {
        wear(line, by: 0.014 + 0.012 * min(2, weight))
        wear(reel, by: 0.007 + 0.005 * min(2, weight))
        wear(rod, by: 0.005 + 0.004 * min(2, weight))
        putDownTheBroken()
    }

    func respawnSquids() {
        waters = [:]
        squids = dwellers.map(makeSquid)
    }

    /// Who is in the water faced now: one more of the commonest where the bait runs, one fewer well away from it.
    private var dwellers: [Species] { dwellers(in: lane) }
    private func dwellers(in lane: Int) -> [Species] {
        let all = residents ?? sea.residents, plenty = plenty(in: lane)
        stocked[lane] = plenty
        return plenty > 0 ? all + all.prefix(1) : plenty < 0 && all.count > 1 ? Array(all.dropLast()) : all
    }

    /// Most are with the bait, and a few are anywhere.
    private func haunt(_ species: Species) -> Double {
        guard let school = sea.ground(of: species), random(in: 0...1) < 0.85 else { return random(in: 9...38) }
        return max(5, school + random(in: -2...2) + random(in: -2...2))
    }

    private func makeSquid(_ species: Species) -> Squid {
        let habits = species.habits, most = habits.weights.upperBound
        let x = haunt(species)
        let floor = seabedDepth(at: x)
        // Big ones are as rare as the species and the place make them; the rest are not all the smallest there is,
        // but spread over the lower third of what the species grows to.
        // One draw gives both: its size as a whole says how rare, and its finer digits, which have nothing to do with that, where among the common.
        let draw = random(in: 0...1), rare = pow(draw, habits.rarity * sea.place.rarity)
        let common = (draw * 7_919).truncatingRemainder(dividingBy: 1) * (draw * 104_729).truncatingRemainder(dividingBy: 1)
        let weight = habits.weights.lowerBound + (rare + (1 - rare) * 0.35 * common) * (most - habits.weights.lowerBound)
        var wariness = habits.wariness + 0.3 * (weight / most) + random(in: 0...0.25)
        if light == .dusk { wariness *= 0.85 }
        if light == .day && water == .clear && sea.sky == .fair { wariness *= 1.1 }
        wariness *= 1 - 0.12 * min(1.5, sea.wave)       // a broken surface hides the angler and the line
        if isBaited { wariness *= 0.75 }
        return Squid(species: species,
                     x: x,
                     depth: max(0.5, floor - random(in: habits.height)),
                     weight: weight,
                     wariness: min(0.95, wariness))
    }

    /// Where they lie across the whole fan, strip by strip, for the finder. Water not faced yet is stocked now and
    /// kept, so that what is shown there is what will be found there.
    func shoals() -> [(lane: Int, out: Double, id: UUID)] {
        (-2...2).flatMap { strip -> [(lane: Int, out: Double, id: UUID)] in
            if strip != lane, waters[strip] == nil { waters[strip] = (dwellers(in: strip).map(makeSquid), [:]) }
            return (strip == lane ? squids : waters[strip]?.squids ?? []).map { (strip, $0.x, $0.id) }
        }
    }

    // MARK: Player actions

    /// Turns to face another way before a throw. Past the edge of a strip, the water there is other water.
    func face(_ radians: Double) {
        guard phase == .ready else { return }
        let from = lane
        aim = max(-Self.fan, min(Self.fan, radians))
        guard lane != from else { return }
        waters[from] = (squids, weariness)
        (squids, weariness) = waters[lane] ?? (dwellers.map(makeSquid), [:])
    }

    func beginCharge() {
        guard phase == .ready else { return }
        chargeClock = 0
        castPower = 0
        phase = .charging
    }

    /// The rod comes forward again with nothing thrown.
    func cancelCharge() {
        guard phase == .charging else { return }
        phase = .ready
        castPower = 0
    }

    /// Lets the lure go. `snap` is the power of a throw made with the wrist; without one, how far back the rod was drawn.
    func releaseCast(snap: Double? = nil) {
        guard phase == .charging else { return }
        if let snap { castPower = snap }
        let power = 0.35 + 0.65 * castPower
        castDistance = min(Self.maxDistance - 2, longestCast * power)
        // Into a wind, loose coils catch on big cheap guides and the lure is pulled up short. Told by the count of
        // throws and not by chance, so that a day's fishing is the same day fished again.
        casts += 1
        snarled = sea.wind > 3 && (casts &* 37 &+ 11) % 100 < rod.snarl
        if snarled {
            castDistance *= 0.6
            message = "줄이 가이드에 감겨 덜 날아갔어요\n좋은 가이드는 바람에도 줄이 감기지 않아요"
        }
        flightProgress = 0
        egiX = 0
        egiDepth = 0
        reeling = false
        bailOpen = true
        phase = .flying
        message = "캐스팅!"
        emit(.cast)
    }

    private func stepFlight(_ dt: Double) {
        // Longer casts hang in the air longer.
        flightProgress += dt / (0.7 + 0.02 * castDistance)
        egiX = castDistance * min(1, flightProgress)
        lineOut = egiX
        guard flightProgress >= 1 else { return }
        egiDepth = 0.3
        egiVY = 0
        onBottom = false
        bottomTime = 0
        count = 0
        phase = .inWater
        for id in weariness.keys where id != egi.id { weariness[id] = max(0, weariness[id, default: 0] - 0.12) }
        message = String(format: "%.0fm 착수. 카운트를 세며 바닥을 기다리세요", egiX)
        emit(.splash(force: egi.splash))
    }

    /// Lets line run off the spool. Winding, or jerking the rod, shuts the bail again.
    func openBail() {
        guard phase == .inWater, !bailOpen, !onBottom else { return }
        bailOpen = true
        emit(.bail(open: true))
    }

    private func shutBail() {
        guard bailOpen else { return }
        bailOpen = false
        emit(.bail(open: false))
    }

    /// Jerk the rod. In open water this works the egi; during a bite it sets the hook.
    func jerk() {
        guard jerkCooldown <= 0 else { return }
        jerkCooldown = 0.25
        switch phase {
        case .inWater:
            shutBail()
            onBottom = false
            bottomTime = 0
            count = 0
            // The rod loads, then the egi follows: it is drawn up and in over a moment, not thrown.
            tipRinging = rod.ringing
            hopSpeed = 4.0 * rod.jerkPower
            dartSpeed = 3.0 + 1.2 * egi.dart
            emit(.jerk(rattle: egi.rattle))
            exciteSquids(except: strikePunchers())
        case .bite:
            // Each is hooked in its own way: one still pecking is not yet on, and a red bream is wound on, never struck.
            if take == .wind {
                loseBite("채서 빠졌어요\n참돔은 채지 말고 같은 속도로 계속 감으세요")
            } else if !hasTaken {
                loseBite("아직 건드리는 중이었어요\n톡톡 뒤에 쭉 가져갈 때 채세요")
            } else {
                startFight()
            }
        default:
            break
        }
    }

    /// Hooks whatever is on, however it wants hooking. For the demo and for tests of what comes after.
    func hook() { if phase == .bite { startFight() } }

    /// Return to the ready state for the next cast.
    func nextCast() {
        phase = .ready
        reeling = false
        bailOpen = false
        dragging = false
        hooked = nil
        egiX = 0
        egiDepth = 0
        lineOut = 0
        lostLure = nil
        isRagged = false
        escaped = nil
        tension = 0
        tipTarget = 0
        castPower = 0
        message = "캐스팅 버튼을 길게 눌렀다 놓으세요"
    }

    // MARK: Main loop

    func step(_ dt: Double) {
        wander(dt)
        jerkCooldown = max(0, jerkCooldown - dt)
        // A sharp lift of the rod is a jerk, the moment it turns sharp.
        let lifting = rodLift > 0.5
        if lifting, !wasLifting { jerk() }
        wasLifting = lifting
        let sweep = (rodRaise - lastRaise) * Self.rodSweep
        lastRaise = rodRaise
        switch phase {
        case .charging:
            chargeClock += dt
            // Holding takes the rod back and keeps it there; letting go throws.
            let back = min(1, chargeClock / 0.55)
            castPower = back * (2 - back)
        case .flying:
            stepFlight(dt)
        case .inWater:
            stepWater(dt)
        case .bite:
            stepBite(dt)
        case .fight:
            stepFight(dt, sweep: sweep)
        default:
            tipTarget = 0
        }
        lineOut = max(lineOut, reach)       // what sinks or swims off takes line with it
        tipLoad += (tipTarget - tipLoad) * min(1, 10 * dt)
    }

    // MARK: Egi in the water

    private func stepWater(_ dt: Double) {
        tipRinging = max(0, tipRinging - dt)
        count += dt
        // With the bail open the rod moves the line and not the egi, until there is a bottom to lift it from.
        let lifted = rodLift > 0.12 && (!bailOpen || onBottom)
        if reeling || lifted { shutBail() }
        dragging = onBottom && reeling && egiX > 3.2 && handleSpeed < Self.dragPace && !lifted && hopSpeed <= 0.2

        if dragging {
            egiX -= reelSpeed * dt
            wind(reelSpeed * dt, holding: reach)
            egiDepth = seabedDepth(at: egiX)
            bottomTime = 0
            tipTarget = 0.12
        } else if reeling {
            haul(reelSpeed * dt)
            wind(reelSpeed * dt, holding: reach)
            egiVY = 0
            onBottom = false
            bottomTime = 0
            tipTarget = 0.35
            if egiX <= 3.2, egiDepth <= 3 {
                nextCast()
                return
            }
            hopSpeed = 0
            dartSpeed = 0
        } else if lifted || hopSpeed > 0.2 {
            // The line is tight to the rod: while the tip rises the egi rises with it, as fast as it is
            // lifted. A jerk carries on a moment after the hand stops. The egi eases into either.
            let lift = max(0, rodLift), up = max(4.5 * lift * rod.jerkPower, hopSpeed)
            onBottom = false
            bottomTime = 0
            egiVY += (-up - egiVY) * min(1, 14 * dt)
            // The rod brings the egi in only by the line it takes up, one sweep of it at most. What a lift has left lying
            // loose has to be wound in before another lift can move the egi again; lifting alone never walks it to the shore.
            egiX = max(3, egiX - min((1.5 * lift + dartSpeed) * dt, max(0, Self.rodSweep - loose)))
            // The seabed slopes up toward shore, so keep the egi clear of it as it comes in.
            egiDepth = max(0.3, min(egiDepth + egiVY * dt, seabedDepth(at: egiX) - 0.05))
            tipTarget = 0.15 + 0.75 * min(1, up / 4)
            hopSpeed *= exp(-dt / 0.25)
            dartSpeed *= exp(-dt / 0.18)
        } else if !onBottom {
            egiVY = min(terminalSink, egiVY + 6 * dt)
            egiDepth += egiVY * dt
            // On a tight line it swings in toward the rod as it falls; on a loose one it falls where it is.
            if !bailOpen, loose < 0.05 { egiX = max(3, egiX - 0.25 * egiVY * dt) }
            if egiDepth < 0.3 {
                egiDepth = 0.3
                egiVY = max(0, egiVY)
            }
            let floor = seabedDepth(at: egiX)
            if egiDepth >= floor {
                egiDepth = floor
                egiVY = 0
                onBottom = true
                bottomTime = 0
                message = String(format: "바닥 착지 (%.0f카운트). 샤크리로 띄우세요", count)
                emit(.bottomTouch)
            }
            tipTarget = 0.15
        } else {
            bottomTime += dt
            tipTarget = 0.04
            if bottomTime > 5, chance(rate: 0.12, dt: dt) {
                if random(in: 0...1) < line.snagRecovery {
                    bottomTime = 0
                    message = "밑걸림을 뜯어냈습니다. 바닥에 오래 두지 마세요"
                    emit(.snagFreed)
                } else {
                    wear(line, by: 0.05)
                    loseLure()
                    lose("밑걸림으로 채비를 잃었습니다")
                    return
                }
            }
        }

        stepSquids(dt)
    }

    /// Striking on a punch pulls the egi away from a squid that was only testing it, and it grows a little wary.
    /// Returns the squid this happened to.
    private func strikePunchers() -> Set<UUID> {
        var struck: Set<UUID> = []
        for index in squids.indices where squids[index].punchTime > 0 {
            squids[index].punchTime = 0
            squids[index].interest = max(0, squids[index].interest - Self.whiffCost)
            struck.insert(squids[index].id)
        }
        guard !struck.isEmpty else { return struck }
        message = "이카펀치였어요\n툭 칠 때는 참고, 묵직해지면 채세요"
        emit(.whiff)
        return struck
    }

    private func exciteSquids(except struck: Set<UUID>) {
        let appeal = egiAppeal
        let radius = 4 + 5 * appeal
        func distance(_ index: Int) -> Double { hypot(squids[index].x - egiX, squids[index].depth - egiDepth) }
        // One of each kind at a time: whichever is already after the egi, or else the nearest. The others keep off,
        // so what comes up the line is a single animal making up its mind.
        let near = squids.indices.filter { squids[$0].mode != .spooked && distance($0) < radius }
        let suitors = Species.allCases.compactMap { species in
            near.filter { squids[$0].species == species }
                .min { (squids[$0].mode == .following ? 0 : 1, distance($0)) < (squids[$1].mode == .following ? 0 : 1, distance($1)) }
        }
        for index in suitors where !struck.contains(squids[index].id) {
            let refusal = refusal(of: squids[index].species)
            if refusal == .wrongLure { continue }       // not food to it: it does not so much as look
            // Wary squid ignore an egi whose color does not suit the conditions.
            let keen = max(0, appeal * squids[index].species.habits.liking(egi) - 0.45 * squids[index].wariness)
            // One that will not bite still comes to see what it is.
            let pull = refusal == nil ? keen : max(0.3, keen)
            if squids[index].species.habits.jerkShy, squids[index].mode == .following {
                // It was coming to something that crawled or swam, and that has leapt away from it.
                squids[index].interest = max(0, squids[index].interest - 0.3)
                continue
            }
            var gain = 0.34 * squids[index].species.habits.jerkAppeal * pull * (0.6 + 0.8 * egi.dart)
            if egi.rattle {
                let lowVisibility = water == .stained || light == .night
                if lowVisibility {
                    gain *= 1.25
                } else if squids[index].wariness > 0.6 {
                    gain *= 0.85   // rattles put off wary squid in clear, bright water
                }
            }
            squids[index].interest = min(1, squids[index].interest + gain)
        }
    }

    private func stepSquids(_ dt: Double) {
        let falling = isFalling, swimming = reeling && !dragging && !onBottom && handleSpeed > 0.4
        let appeal = dragging ? egiAppeal : 0
        for index in squids.indices {
            var squid = squids[index]
            let habits = squid.species.habits, refusal = self.refusal(of: squid.species)
            // A falling egi holds attention; one lying on the bottom loses it quickly.
            squid.interest = max(0, squid.interest - 0.04 * (falling ? 0.25 : 1) * dt)
            if swimming, habits.swimAppeal > 0, squid.mode != .spooked, refusal != .wrongLure, hypot(squid.x - egiX, squid.depth - egiDepth) < 7 {
                // A lure that swims steadily past is prey getting away.
                // Wound at its own pace: too slow is no prey to a hunter, and too fast is more than a small mouth will chase.
                let paced = habits.pace.map { $0.contains(handleSpeed) ? 1 : 0.12 } ?? 1
                squid.interest = min(1, squid.interest + paced * habits.swimAppeal * max(refusal == nil ? 0 : 0.3, egiAppeal * habits.liking(egi) - 0.4 * squid.wariness) * dt)
                if paced < 1, squid.mode == .following { squid.interest = max(0, squid.interest - 0.1 * dt) }
            }
            if dragging, refusal != .wrongLure, squid.mode != .spooked, abs(squid.x - egiX) < 6 {
                // The trail of sand it raises is what draws one that lives down there.
                squid.interest = min(1, squid.interest + habits.dragAppeal * max(refusal == nil ? 0 : 0.3, appeal * habits.liking(egi) - 0.45 * squid.wariness) * dt)
            }
            squid.touchCooldown = max(0, squid.touchCooldown - dt)
            squid.temptedTime = max(0, squid.temptedTime - dt)
            if squid.punchTime > 0 {
                squid.punchTime -= dt
                if squid.punchTime <= 0 { squid.temptedTime = 4 }   // left alone, it makes up its mind to take it
            }

            switch squid.mode {
            case .spooked:
                squid.spookTime -= dt
                squid.x += (squid.x >= egiX ? 1 : -1) * 0.8 * dt
                if squid.spookTime <= 0 {
                    squid.mode = .idle
                    squid.interest = 0
                }

            case .idle:
                // Wherever they were left, they drift back to the bait.
                if let school = sea.ground(of: squid.species), abs(squid.x - school) > 4 { squid.x += (school > squid.x ? 0.15 : -0.15) * dt }
                if squid.interest > squid.wariness * 0.5 {
                    squid.mode = .following
                }

            case .following:
                if squid.interest < squid.wariness * 0.3 {
                    squid.mode = .idle
                } else {
                    // Close in and hover just behind the egi.
                    let targetX = egiX + 0.7
                    // One that lives on the bottom waits there for the egi to come down to it.
                    let targetDepth = habits.bottomDweller ? seabedDepth(at: squid.x) - habits.height.lowerBound : egiDepth + 0.2
                    let dx = targetX - squid.x
                    let dy = targetDepth - squid.depth
                    let gap = (dx * dx + dy * dy).squareRoot()
                    if gap > 0.05 {
                        let move = min(gap, habits.speed * dt)
                        squid.x += dx / gap * move
                        squid.depth += dy / gap * move
                    }

                    let ex = egiX - squid.x
                    let ey = egiDepth - squid.depth
                    let distance = (ex * ex + ey * ey).squareRoot()
                    if distance < 1.0, let refusal {
                        squid.lookTime += dt
                        if squid.lookTime > Self.lookingOver {
                            squid.lookTime = 0
                            squid.interest = 0
                            squid.mode = .spooked
                            squid.spookTime = 8
                            emit(.refused(refusal))
                        }
                    } else if distance < 1.0 {
                        if habits.punches, falling, squid.touchCooldown <= 0, chance(rate: 0.8, dt: dt) {
                            squid.touchCooldown = Squid.punchRest
                            squid.punchTime = Self.punchWindow
                            tipLoad += 0.08 * sensitivity
                            emit(.punch)
                        }
                        // Squid take the egi on the fall, or just after it settles.
                        // On the bottom a cuttlefish takes it for as long as it lies or crawls there.
                        let window = falling || (swimming && habits.swimAppeal > 0) || (onBottom && (habits.bottomDweller || (bottomTime < 2.5 && !dragging)))
                        if window, squid.punchTime <= 0 {     // never both at once: a jab and a hold are told apart
                            let pace = terminalSink / sea.rig, quality = falling ? fallQuality(pace) : swimming ? 0.8 : 0.6
                            let rate = max(0, squid.interest - (0.05 + 0.6 * squid.wariness * (falling ? caution(pace) : 1))) * quality * 0.11
                                * (squid.temptedTime > 0 ? 1.6 : 1)
                            if chance(rate: rate, dt: dt) {
                                squids[index] = squid
                                startBite(index)
                                return
                            }
                        }
                    }
                }
            }

            squid.x = min(Self.maxDistance, max(2, squid.x))
            let ceiling = habits.bottomDweller ? seabedDepth(at: squid.x) - habits.height.upperBound : 0.4
            squid.depth = min(seabedDepth(at: squid.x) - 0.1, max(ceiling, squid.depth))
            squids[index] = squid
        }
    }

    // MARK: Bite

    private func startBite(_ index: Int) {
        biteIndex = index
        biteClock = 0
        take = squids[index].species.take
        woundOn = 0
        biteWindow = take.prelude + (1.2 + 1.3 * (1 - squids[index].wariness)) * take.patience
        if take != .wind { reeling = false }        // a red bream is wound on through its taps
        weariness[egi.id] = min(0.4, weariness[egi.id, default: 0] + 0.11)
        phase = .bite
        emit(.bite)
    }

    private func stepBite(_ dt: Double) {
        guard let index = biteIndex, squids.indices.contains(index) else {
            phase = .inWater
            return
        }
        biteClock += dt
        // The squid holds the egi and drifts off with it.
        egiX = min(Self.maxDistance, egiX + 0.25 * dt)
        egiDepth = min(seabedDepth(at: egiX), egiDepth + 0.05 * dt)
        squids[index].x = egiX
        squids[index].depth = egiDepth
        // What the rod tip shows of it, each in its way.
        let on = biteClock - take.prelude
        tipTarget = switch take {
        case .hold: 0.3 + 0.1 * sin(biteClock * 9)              // it swims off with it and the line throbs
        case .sit: 0.25 + 0.2 * min(1, biteClock)               // it sits down on it, and the line only grows heavy
        case .peck: on < 0 ? 0.08 + 0.14 * abs(sin(biteClock * 13)) : 0.4 + 0.1 * min(1, on)
        case .rattle: 0.22 + 0.14 * sin(biteClock * 30)
        case .slam: 0.7 * exp(-biteClock) + 0.3
        case .tug: on < 0 ? (biteClock < 0.15 ? 0.3 : 0.05) : 0.35 + 0.2 * min(1, on)
        case .wind: 0.25 + 0.12 * abs(sin(biteClock * 11))
        case .slack: 0.02                                       // it has it and is coming up: the tip straightens
        }
        if take == .wind, reeling, handleSpeed > 0.3 {
            woundOn += dt
            if woundOn > 0.8 {
                startFight()
                return
            }
        }
        if biteClock > biteWindow {
            loseBite(take == .wind ? "입질을 놓쳤어요\n톡톡 칠 때 멈추지 말고 계속 감으세요" : take == .slack ? "입질을 놓쳤어요\n줄이 가벼워지면 바로 채세요"
                     : "입질을 놓쳤어요\n묵직해지면 바로 폰을 들어 채세요")
        }
    }

    /// The one on the lure lets go, or has it pulled away, and is gone a while.
    private func loseBite(_ why: String) {
        if let index = biteIndex, squids.indices.contains(index) {
            squids[index].mode = .spooked
            squids[index].spookTime = 10
            squids[index].interest = 0
        }
        biteIndex = nil
        phase = .inWater
        message = why
        emit(.missed)
    }

    // MARK: Fight

    private func startFight() {
        guard let index = biteIndex, squids.indices.contains(index) else { return }
        biteIndex = nil
        engage(squids.remove(at: index))
    }

    /// Starts a fight with a chosen squid at a given distance. For tests and tuning tools.
    func startFight(with squid: Squid, at distance: Double) {
        egiX = distance
        egiDepth = min(3, seabedDepth(at: distance))
        lineOut = reach
        biteIndex = nil
        engage(squid)
    }

    #if DEBUG
    /// For a film: the only squid about, and its bite on cue.
    func invite(_ squid: Squid) { squids = [squid] }
    func bite() { if phase == .inWater, !squids.isEmpty { startBite(0) } }
    #endif

    private func engage(_ squid: Squid) {
        shutBail()
        hooked = squid
        gripLeft = squid.species.habits.clings && egiDepth > seabedDepth(at: egiX) - 0.5 ? 2.5 : 0
        dragging = false
        slipping = false
        surge = 0
        slack = 0
        bend = 0
        heaved = 0
        slackWound = 0
        strain = 0
        slackDanger = 0
        breakDanger = 0
        stamina = 1
        slackTime = 0
        tearTime = 0
        snapTime = 0
        // The hookset stops it short; it gathers itself for half a beat, then bolts.
        jetPeriod = 1.1 + 0.5 * squid.wariness
        jetPower = 0
        surgeClock = 0.5 * jetPeriod
        fightClock = 0
        hasBolted = reach < Self.lastRun     // hooked this close, it has no last run in it
        payoutAccumulator = 0
        tension = 0
        phase = .fight
        message = "훅셋! 릴링을 유지하고 드랙으로 버티세요"
        emit(.hookset)
    }

    /// `sweep` is how far the rod tip has moved back in this step, in meters; less than 0 is toward the squid.
    private func stepFight(_ dt: Double, sweep: Double) {
        guard let squid = hooked else {
            nextCast()
            return
        }
        let habits = squid.species.habits
        fightClock += dt
        surgeClock += dt
        stamina = max(0.3, stamina - 0.03 * dt * (reeling ? 1.5 : 1))

        // Brought in close it sees the shore, and bolts once more with all it has left.
        if !hasBolted, reach < Self.lastRun {
            hasBolted = true
            stamina = max(stamina, 0.85)
            surgeClock = jetPeriod
        }

        // Squid pull in jets, not a steady run: a kick, a glide that fades, a rest. No two are alike,
        // so the next one has to be felt, not counted. A tired squid kicks less often.
        if surgeClock >= jetPeriod {
            surgeClock = 0
            jetPeriod = (1.1 + 0.5 * squid.wariness) * random(in: 0.75...1.35) * (1.6 - 0.6 * stamina) * habits.rest
            jetPower = random(in: 0.55...1) * habits.kick
            emit(.jet(force: squid.weight * jetPower * stamina * (1 - max(0, -rodLift))))
        }
        let pulse = jetPower * Self.jetShape(surgeClock / jetPeriod)

        // Raising the rod takes up what hangs loose, and then bends under the squid, which comes after it slowly, the
        // heavier the slower. Lowering it lets the bend out, and then leaves line to be wound up, and the squid swims off
        // with what is not.
        let play = bend - slack + sweep
        bend = max(0, play)
        slack = max(0, -play)
        let heave = bend * min(1, dt / Self.heaveTime(squid.weight))
        var drawn = heave, wound = 0.0
        let taken = min(slack, (0.15 + pulse) * dt)
        slack -= taken
        haul(-taken)
        if reeling {
            wound = reelSpeed * 0.8 * dt
            let loose = min(slack, wound)
            slack -= loose
            slackWound += loose
            drawn += wound - loose
        }
        let taut = tautness
        let cushion = rod.action == .regular ? 0.8 : 1.0
        // One that clings to the bottom does not come at all until it has been leaned on.
        if gripLeft > 0, reeling || rodRaise > 0.5 {
            gripLeft -= taut * (rodRaise > 0.5 ? 1.5 : 1) * dt
            if gripLeft <= 0 { emit(.snagFreed) }
        }
        let clinging = gripLeft > 0
        if clinging { drawn = 0 }
        let jet = squid.weight * 1.5 * pulse * cushion * stamina     // kg: the jet alone
        var raw = squid.weight * habits.heft * stamina + jet
        if reeling { raw += taut * (0.35 + 0.25 * squid.weight) * min(1.6, max(0.4, handleTurnsPerSecond / 2.2)) }
        // Lifting the rod pulls against the squid's whole weight. Dropping the tip gives line,
        // and the tension falls away to nothing.
        let lift = max(0, rodLift), give = max(0, -rodLift)
        raw += lift * (0.5 + 0.4 * squid.weight)
        raw += rodRaise * 0.25 * (0.4 + squid.weight)     // a rod held high leans on the squid
        raw *= (1 - give) * taut

        var effective = raw
        slipping = raw > drag
        if slipping {
            // Drag slips: line pays out and a smooth drag hides the spike.
            let over = raw - drag
            let payout = over * 1.2 * dt
            haul(-payout)
            lineOut += payout
            payoutAccumulator += payout
            if payoutAccumulator > 0.035 {   // one click of the drag
                payoutAccumulator = 0
                emit(.dragTick)
            }
            effective = drag + over * (1 - smoothness) * 0.8
        } else {
            haul(drawn)
            if !clinging {
                bend -= heave
                heaved += heave
                if heaved > 0.3 {
                    heaved = 0
                    emit(.heave(force: squid.weight * stamina))
                }
            }
            if wound > 0, !clinging { wind(wound, holding: reach + slack - bend + rodRaise * Self.rodSweep) }
        }
        surge = pulse
        tension += (effective - tension) * min(1, 12 * dt)
        tipTarget = min(1, 0.2 + tension / 2.5)
        egiDepth = min(seabedDepth(at: egiX), max(0.5, egiDepth - (clinging ? 0 : habits.rise * dt)))

        // Egi hooks are barbless: slack line lets the squid drop off.
        // One hooked by the mouth is on a barbed hook, and holds on much less.
        if effective < Self.slackPull * (squid.species.isFish ? 0.35 : min(1, squid.weight / 0.1)) {
            slackTime += dt
        } else {
            slackTime = max(0, slackTime - 2 * dt)
        }
        if slackTime > Self.slackLimit {
            lose("줄이 느슨해져 빠졌어요\n손이 텅 비면 바로 감으세요")
            return
        }

        // Too much pressure tears the tentacles.
        let armStrength = (1.0 + 0.9 * squid.weight) * habits.armStrength     // kg
        strain = effective / armStrength
        if effective > armStrength {
            tearTime += dt
        } else {
            tearTime = max(0, tearTime - 0.1 * dt)   // torn tentacles barely recover between surges
        }
        if tearTime > Self.tearLimit {
            lose(squid.species.isFish ? (habits.armStrength < 1 ? "바늘이 빠졌어요\n입이 약해요. 천천히 감으세요"
                                         : "바늘이 빠졌어요\n너무 세게 당겼어요. 장비에서 드랙을 조금 풀어 보세요")
                 : squid.species == .cuttlefish ? "다리가 끊어졌어요\n갑오징어는 다리가 약해요. 천천히 감으세요"
                 : squid.species == .swordtip ? "다리가 끊어졌어요\n한치는 다리가 약해요. 천천히 감으세요"
                 : "다리가 끊어졌어요\n너무 세게 당겼어요. 장비에서 드랙을 조금 풀어 보세요")
            return
        }

        // Winding or heaving while the squid jets meets its run head-on, and that shock is on the line
        // before the drag can slip. How hard it lands is the squid's own weight: a small one can be
        // wound straight in, a big one has to be let run and pulled only as each jet fades.
        // A blank still bent under the last pull has some give left in it when the reel takes over.
        let spring = min(1, bend / Self.springBend)
        let forcing = max(reeling ? min(1, 0.25 + handleTurnsPerSecond / 3) * (1 - spring) : 0, min(1, 3 * lift)) * (1 - give) * taut
        let heaving = lift > 0.12
        let shock = 10.6 * pow(squid.weight, 0.6) * pulse * cushion * stamina * forcing * (1 - 0.3 * smoothness)
        let lineLoad = (effective + shock) / lineStrength
        strain = max(strain, lineLoad)
        if lineLoad > 1 {
            snapTime += dt * (heaving ? 1.4 : 1)     // a raised rod has no reel behind it to give: the line takes it all
        } else if forcing < 0.1 {
            snapTime = max(0, snapTime - 0.5 * dt)    // let go and the line recovers, slowly; keep winding and the wear adds up
        }
        slackDanger = min(1, slackTime / Self.slackLimit)
        breakDanger = min(1, max(tearTime / Self.tearLimit, snapTime / Self.snapLimit))
        if snapTime > Self.snapLimit {
            wear(line, by: 0.08)
            // Something gave, and not only the line: a rod held high takes the worst of it.
            wear(rod, by: heaving ? 0.14 : 0.04)
            wear(reel, by: 0.03)
            loseLure()
            lose("차고 나갈 때 당겨 줄이 끊어졌어요\n손끝이 거칠게 떨리면 멈추고 기다리세요")
            return
        }

        if reach >= Self.maxDistance + 25 {
            wear(reel, by: 0.12)        // the spool run bare, and the knot jerked hard against it
            lose("라인이 전부 풀려나갔습니다")
            return
        }

        if egiX <= netReach, egiDepth <= 2.5 {
            wearFromFight(squid.weight)
            let lure = egi
            chew(by: 0.09 + 0.05 * min(2, squid.weight))
            let record = CatchRecord(species: squid.species, weightKg: squid.weight, egiName: "\(lure.name.localized) \(lure.colorLabel.localized)", fightSeconds: fightClock)
            catches.insert(record, at: 0)
            hooked = nil
            reeling = false
            tension = 0
            // The others have had a fright, and the bait moves on a little.
            if let school = sea.school {
                let reach = sea.place.reach
                sea.school = min(reach.upperBound, max(reach.lowerBound, school + (random(in: 0...1) < 0.5 ? -1 : 1) * random(in: 3...7)))
            }
            squids.append(makeSquid(squid.species))
            phase = .landed(record)
            emit(.landed)
        }
    }

    /// One jet, from kick to kick (0...1): a fast kick, a glide that fades, then rest while the mantle refills.
    static func jetShape(_ phase: Double) -> Double {
        let kick = 0.12, glide = 0.5
        if phase < kick { return pow(sin(0.5 * Double.pi * phase / kick), 2) }
        if phase < glide { return pow(cos(0.5 * Double.pi * (phase - kick) / (glide - kick)), 2) }
        return 0
    }

    // MARK: Helpers

    /// Spends a charm on the one that has just got away: it is on again where it came off, as tired as it was,
    /// and a lure that went with the line is back on it. What the first fight wore out stays worn.
    func rematch() {
        guard case .lost = phase, let escaped, let charms = stock[GearCatalog.rematch], charms > 0 else { return }
        stock[GearCatalog.rematch] = charms - 1
        squids.removeAll { $0.id == escaped.squid.id }
        if let lure = lostLure, lure.id != GearCatalog.endless {
            stock[lure.id] = left(lure) + 1
            egi = lure
        }
        lostLure = nil
        self.escaped = nil
        // A spool that ran bare has its line back, as far out as it will go.
        egiX = min(egiX, Self.maxDistance)
        lineOut = min(lineOut, Self.maxDistance)
        engage(escaped.squid)
        stamina = escaped.stamina
    }

    private func lose(_ reason: String) {
        if let squid = hooked {
            escaped = (squid, stamina)
            wearFromFight(squid.weight)
            // A lost squid goes back into the water, spooked.
            var returned = squid
            returned.mode = .spooked
            returned.spookTime = 15
            returned.interest = 0
            squids.append(returned)
        }
        hooked = nil
        reeling = false
        tension = 0
        phase = .lost(reason)
        emit(.lost)
    }

    private func chance(rate: Double, dt: Double) -> Bool {
        guard rate > 0 else { return false }
        return random(in: 0...1) < 1 - exp(-rate * dt)
    }

    private func random(in range: ClosedRange<Double>) -> Double {
        Double.random(in: range, using: &rng)
    }

    private func emit(_ event: SimEvent) {
        onEvent?(event)
    }
}
