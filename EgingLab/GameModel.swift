import CoreMotion
import LeeoKit
import Foundation
import Observation
import QuartzCore
import UIKit

/// Display-link driven frame timer.
final class GameLoop: NSObject {
    var onTick: ((Double) -> Void)?
    private var link: CADisplayLink?
    private var lastTimestamp: CFTimeInterval = 0

    func start() {
        stop()
        lastTimestamp = 0
        let newLink = CADisplayLink(target: self, selector: #selector(tick(_:)))
        newLink.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 60, preferred: 60)     // the hand feels nothing finer
        newLink.add(to: .main, forMode: .common)
        link = newLink
    }

    func stop() {
        link?.invalidate()
        link = nil
    }

    @objc private func tick(_ link: CADisplayLink) {
        let dt = lastTimestamp == 0 ? 1.0 / 60.0 : min(link.timestamp - lastTimestamp, 1.0 / 20.0)
        lastTimestamp = link.timestamp
        onTick?(dt)
    }
}

/// Glue between the simulation, haptics, the frame loop, and motion input.
@Observable
final class GameModel {
    let sim = EgingSimulation()
    let log = CatchLog()
    let contest = Contest()
    let purse = Purse()
    let tally = EgiTally()
    /// Whether the water was looked into at any time since the lure went in.
    @ObservationIgnored private var hasLooked = false
    /// The water whose fish they have seen laid out on the finder: what is caught there was not caught by feel.
    @ObservationIgnored private var scouted: String?
    private var water: String { "\(sim.sea.place) \(sim.sea.trip.map { "\($0)" } ?? "") \(sim.sea.light)" }
    func scout() { scouted = water }
    @ObservationIgnored private var toldWeary: String?     // the egi the angler was last told the squid are tired of
    /// Whether the squid just landed filled an empty place in the collection.
    private(set) var isNewInCollection = false
    private(set) var prize: Notebook.Prize?       // what the notebook paid for this catch
    private(set) var newTraits: [Individual.Trait] = []     // seen for the first time in this kind
    /// Fishing by feel is the game: the camera stays above the water. Turning this off is practice
    /// mode, where the camera follows the lure under water.
    var blindMode = true
    /// Strength of each haptic and sound signal; saved whenever it changes.
    var tuning = FeelTuning.load() {
        didSet {
            tuning.save()
            sound.volume = tuning.sound
        }
    }

    /// A line shown for a few seconds when something went wrong that the hand alone would not explain.
    private(set) var notice: String?
    @ObservationIgnored private var noticeEnds = 0.0
    @ObservationIgnored private var noticePhase = Phase.ready      // a line belongs to the moment it was said in

    /// Winding from the wrist, for whoever wears a watch.
    let watch = WatchLink()
    @ObservationIgnored private var isRunning = false
    @ObservationIgnored private var wristTurnedAt = -Double.infinity
    /// The wrist is winding, so the thumb need not.
    private(set) var isWristWinding = false
    /// Whether the player has ever wound the reel. Until then the screen says how.
    private(set) var hasWound = UserDefaults.standard.bool(forKey: "hasWound")
    /// Whether the player has ever drawn a squid with the rod. Until then a heavy one brings a line that says how.
    @ObservationIgnored private var hasPumped = UserDefaults.standard.bool(forKey: "hasPumped")

    @ObservationIgnored private let haptics = HapticsEngine()
    @ObservationIgnored private let sound = SoundEngine()
    @ObservationIgnored private var clock = 0.0
    @ObservationIgnored private var sinceLanding = Double.infinity
    @ObservationIgnored private var crankPending = 0.0     // handle turns since the last frame
    @ObservationIgnored private var crankRate = 0.0        // turns per second, smoothed
    @ObservationIgnored private var gearTurn = 0.0         // toward the next gear tick
    @ObservationIgnored let handle = ReelHandle()          // for the scene to draw
    /// Whether the player has ever let line run off the reel by hand. Until then the screen says how.
    @ObservationIgnored private var toldRefusal = ""
    @ObservationIgnored private var toldWorn: Set<String> = []
    private(set) var hasLoosed = UserDefaults.standard.bool(forKey: "hasLoosed")
    /// Advice is for those still finding their way: after a handful of catches the sea speaks for itself.
    var isBeginner: Bool { log.entries.count < 5 }
    @ObservationIgnored private let loop = GameLoop()
    @ObservationIgnored private let motion = CMMotionManager()

    init() {
        purse.dress(sim)
        sim.onEvent = { [weak self] event in
            self?.handle(event)
        }
        loop.onTick = { [weak self] dt in
            self?.tick(dt)
        }
        watch.onTurns = { [weak self] turns in
            guard let self, self.isRunning else { return }    // not while the game is away
            self.wristTurnedAt = self.clock
            self.crank(turns: turns)
        }
    }

    func start() {
        isRunning = true
        haptics.start()
        sound.volume = tuning.sound
        sound.start()
        loop.start()
        startMotion()
        watch.start()
    }

    func stop() {
        isRunning = false
        loop.stop()
        haptics.stop()
        sound.stop()
        motion.stopDeviceMotionUpdates()
    }

    /// What another go at the one that got away would take: a charm from the box, or else the price of one.
    /// Nothing when there is neither, or nothing got away.
    var rematchOffer: (charms: Int, price: Int)? {
        guard sim.escaped != nil, log.saves, let charm = GearCatalog.kits.first(where: { $0.id == GearCatalog.rematch }) else { return nil }
        let charms = sim.stock[charm.id, default: 0], price = sim.cost(of: charm)
        return charms > 0 || purse.money >= price ? (charms, price) : nil
    }

    /// Fights it again, buying the charm on the spot if the box has none.
    func rematch() {
        guard let offer = rematchOffer, let charm = GearCatalog.kits.first(where: { $0.id == GearCatalog.rematch }) else { return }
        if offer.charms == 0 { purse.buy(charm, for: sim) }
        sim.rematch()
        purse.keep(sim)
    }

    /// The sound of money at the market: spent, or come in.
    func ring(spent: Bool) { sound.till(spent: spent) }
    /// One call of the auctioneer, higher as the bids climb (0...1).
    func call(_ height: Double) { sound.click(pitch: 700 + 900 * height, gain: 0.2, seconds: 0.05) }

    /// Flick the phone to jerk the rod, or to set the hook on a bite. There is no button for it.
    private func startMotion() {
        guard motion.isDeviceMotionAvailable, !motion.isDeviceMotionActive else { return }
        motion.deviceMotionUpdateInterval = 1.0 / 60.0
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, _ in
            guard let self, let acceleration = data?.userAcceleration else { return }
            let magnitude = (acceleration.x * acceleration.x
                             + acceleration.y * acceleration.y
                             + acceleration.z * acceleration.z).squareRoot()
            // The phone is the rod: tipping its top back toward you lifts, tipping it away drops the tip.
            let tipping = data?.rotationRate.x ?? 0
            let lift = max(-1, min(1, tipping / 2.5))
            self.feelCast(forward: -tipping)
            // Turning where they stand, the angler faces another way: so much to the right as the phone turns about the plumb line.
            if let turn = data?.rotationRate, let down = data?.gravity {
                let right = turn.x * down.x + turn.y * down.y + turn.z * down.z
                if abs(right) > 0.06 { self.sim.face(self.sim.aim + right * self.motion.deviceMotionUpdateInterval) }
            }
            // Moved sideways, or turned either way, the rod tip goes along and the lure under it swings.
            self.dangle.move(push: 9.8 * acceleration.x, turn: (data?.rotationRate.y ?? 0) + (data?.rotationRate.z ?? 0),
                             dt: self.motion.deviceMotionUpdateInterval)
            self.sim.rodLift += (lift - self.sim.rodLift) * 0.4
            // A hard snap that is not a drop of the tip jerks too, even with little turn in it.
            if magnitude > 1.4, lift > -0.2 {
                self.sim.jerk()
            }
            // And where it is held: lying flat the rod points down the line, upright it is held high.
            if let gravity = data?.gravity {
                let pitch = atan2(-gravity.y, -gravity.z)
                let raise = max(0, min(1, (pitch - 0.35) / 0.95))
                self.sim.rodRaise += (raise - self.sim.rodRaise) * 0.15
            }
        }
    }

    // MARK: Frame update

    @ObservationIgnored private var chargeNotch = 0
    @ObservationIgnored private var snap = CastSnap()
    /// Whether the player has ever thrown with the wrist. Until then the screen says how.
    private(set) var hasSnapped = UserDefaults.standard.bool(forKey: "hasSnapped")
    /// Off while something covers the sea, so moving the phone there throws nothing.
    @ObservationIgnored var mayCast = true
    @ObservationIgnored let dangle = Dangle()

    /// When lightning last struck. The thunder comes after it, later the farther off it was.
    private(set) var bolt: Date?
    @ObservationIgnored private var nextBolt = 4.0
    @ObservationIgnored private var thunderAt = Double.infinity
    @ObservationIgnored private var boltNear = 0.0

    /// The wind in the ears and on the hanging lure, and the storm if there is one.
    private func blow() {
        let sea = sim.sea, gust = sea.gust(clock), across = gust * sqrt(max(0, 1 - sea.headwind * sea.headwind))
        sound.setWind(min(1, gust / 11))
        dangle.breeze = 0.07 * across * across
        guard sea.sky == .storm else { return thunderAt = .infinity }
        if clock >= nextBolt {
            bolt = .now
            boltNear = .random(in: 0...1)
            thunderAt = clock + 0.8 + 3 * (1 - boltNear)
            nextBolt = clock + .random(in: 9...24)
        }
        if clock >= thunderAt {
            thunderAt = .infinity
            sound.thunder(near: boltNear)
        }
    }
    /// The last squid as it was held up over the water, to show to friends.
    @ObservationIgnored var trophyPhoto: UIImage?
    /// When the rod was last ready to throw; the jerks that brought the lure in must not send it out again.
    @ObservationIgnored private var readySince = 0.0
    @ObservationIgnored private var strandsGone = 0
    @ObservationIgnored private var hookSlips = 0
    @ObservationIgnored private var holdAt: Double?
    #if DEBUG
    @ObservationIgnored private var demo: DemoAngler?
    /// Black until the film begins, so that picture and sound can be laid together where it lifts.
    private(set) var isCurtained = false
    #endif
    @ObservationIgnored private var fightTune = 0
    /// The radio: which station it is on, what is playing, and until when.
    var station = UserDefaults.standard.string(forKey: "station").flatMap(Station.init) ?? .mix {
        didSet {
            UserDefaults.standard.set(station.rawValue, forKey: "station")
            tuneIn()
        }
    }
    private(set) var song = 0
    @ObservationIgnored private var songEnds = 0.0

    /// Puts the next tune of the station on.
    private func tuneIn() {
        var rng = SystemRandomNumberGenerator()
        song = station.next(after: song, using: &rng)
        songEnds = clock + Station.airtime(of: song)
    }

    private func tick(_ dt: Double) {
        clock += dt
        if let holdAt, clock > holdAt { return }    // a staged scene, held still for its photograph
        #if DEBUG
        if var demo {
            crank(turns: demo.fish(sim, dt: dt))
            self.demo = demo
            // Under the water while the squid comes to the egi, and back above it for the fight.
            blindMode = !(sim.phase == .inWater && demo.isLooking || sim.phase == .bite)
        }
        #endif
        sim.step(dt)
        if sim.phase != .ready, sim.phase != .charging { readySince = clock }
        if !blindMode, [.inWater, .bite, .fight].contains(sim.phase) { hasLooked = true }
        if notice != nil, clock > noticeEnds || sim.phase != noticePhase { notice = nil }
        let winding = clock - wristTurnedAt < 1
        if isWristWinding != winding { isWristWinding = winding }
        if !hasPumped, sim.phase == .fight, sim.slackWound > 2 {
            hasPumped = true
            UserDefaults.standard.set(true, forKey: "hasPumped")
        }

        // The continuous feel of the line.
        sinceLanding += dt
        let frame = Feel.frame(sim, time: clock, tuning: tuning, sinceLanding: sinceLanding, handle: handle.turns)
        if case .landed = sim.phase, sinceLanding < 3 {
            // Water running off the squid, and a chime once it is yours.
            if Double.random(in: 0...1) < 14 * dt * exp(-sinceLanding) {
                sound.click(pitch: Double.random(in: 1400...3200), gain: 0.06, seconds: 0.03)
            }
            if sinceLanding - dt < 2.6, sinceLanding >= 2.6 {
                sound.tone(pitch: 880, gain: 0.25, seconds: 0.5)
                sound.tone(pitch: 1320, gain: 0.2, seconds: 0.9)
            }
        }
        if case .landed(let record) = sim.phase {
            // The hand closes on it: its weight, all at once. Then the hooks come out of its arms one by one.
            let heft = Feel.press(1.75 * record.weightKg), gain = tuning.fight * tuning.master
            func passed(_ moment: Double) -> Bool { sinceLanding - dt < moment && sinceLanding >= moment }
            if passed(Feel.Landing.grab + 0.45) {
                haptics.play([HapticsEngine.Tap(time: 0, intensity: (0.3 + 0.7 * heft) * gain, sharpness: 0.15),
                              HapticsEngine.Tap(time: 0.07, intensity: (0.2 + 0.5 * heft) * gain, sharpness: 0.05)])
                sound.burst(gain: 0.15 + 0.2 * heft, seconds: 0.12, brightness: 0.15)
            }
            for (index, moment) in [-0.25, -0.1, 0.0].enumerated() where passed(Feel.Landing.unhook + moment) {
                haptics.play([HapticsEngine.Tap(time: 0, intensity: (0.35 + 0.15 * Double(index)) * gain, sharpness: 0.9)])
                sound.click(pitch: 2600 + 500 * Double(index), gain: 0.08, seconds: 0.02)
            }
        }
        // Drawing the rod back passes four notches, each higher and harder, so the hand knows how far it has gone.
        if sim.phase == .charging {
            let notch = Int(sim.castPower * 4 + 0.02)
            if notch > chargeNotch {
                chargeNotch = notch
                haptics.play([HapticsEngine.Tap(time: 0, intensity: (0.3 + 0.15 * Double(notch)) * tuning.cast * tuning.master,
                                                sharpness: 0.5)])
                sound.click(pitch: 1000 + 250 * Double(notch), gain: 0.1 + 0.03 * Double(notch))
            }
        }
        // Strands of the line part one by one as it wears, each sharper and louder than the last; on a slack
        // line the hooks slip through the arms in small, loose taps. The last of either is the squid gone.
        let strands = sim.phase == .fight ? Int(sim.breakDanger * 6) : 0
        if strands > strandsGone {
            let near = Double(strands) / 6
            haptics.play([HapticsEngine.Tap(time: 0, intensity: (0.55 + 0.45 * near) * tuning.fight * tuning.master, sharpness: 1)])
            sound.click(pitch: 2200 + 1600 * near, gain: 0.2 + 0.25 * near, seconds: 0.03)
        }
        strandsGone = strands
        let slips = sim.phase == .fight ? Int(sim.slackDanger * 6) : 0
        if slips > hookSlips {
            haptics.play([HapticsEngine.Tap(time: 0, intensity: (0.2 + 0.05 * Double(slips)) * tuning.fight * tuning.master, sharpness: 0.6),
                          HapticsEngine.Tap(time: 0.09, intensity: 0.15 * tuning.fight * tuning.master, sharpness: 0.4)])
        }
        hookSlips = slips
        // Something slow and healing until a squid is on; the fight has its own music; the landing has none.
        switch sim.phase {
        case .fight: sound.setTune(fightTune)
        case .landed: sound.setTune(0)
        default:
            if song == 0 && station != .sea || song > 0 && clock > songEnds { tuneIn() }
            sound.setTune(song)
        }
        haptics.setContinuous(.weight, intensity: frame.weight.intensity, sharpness: frame.weight.sharpness)
        haptics.setContinuous(.texture, intensity: frame.texture.intensity, sharpness: frame.texture.sharpness)
        // Line: hissing off the spool in flight, and silent after.
        sound.setHiss((sim.phase == .flying ? 0.12 * (1 - sim.flightProgress) : 0) + (sim.sea.raining ? 0.035 : 0))
        blow()
        let lineOut = sim.phase == .inWater || sim.phase == .bite || sim.phase == .fight

        // The reel turns as fast as the thumb moves.
        crankRate += (crankPending / dt - crankRate) * min(1, 10 * dt)
        crankPending = 0
        sim.handleTurnsPerSecond = min(4, crankRate)
        sim.reeling = crankRate > 0.15
        // The handle goes only as far as what is on the line lets it, and its teeth tick as it does.
        turnHandle(by: sim.handleSpeed * dt)
        sound.setReel(turns: lineOut ? sim.handleSpeed : 0, load: sim.phase == .fight ? min(1, sim.tension / 2) : 0)
    }

    /// A tap on the sea flips the bail open, and line runs off the spool.
    func loosen() {
        sim.openBail()
        guard sim.bailOpen, sim.phase == .inWater, !hasLoosed else { return }
        hasLoosed = true
        UserDefaults.standard.set(true, forKey: "hasLoosed")
    }

    /// The thumb moved far enough to wind `turns` (a fraction of one turn). How far the handle follows is up to the squid.
    func crank(turns: Double) {
        crankPending += turns
    }

    /// Gear ticks follow the handle exactly: one in the hand and the ear every sixth of a turn.
    private func turnHandle(by turns: Double) {
        guard turns > 0 else { return }
        handle.turns += turns
        if !hasWound, handle.turns > 8 {
            hasWound = true
            UserDefaults.standard.set(true, forKey: "hasWound")
        }
        gearTurn += turns * 6
        if gearTurn >= 1 {
            gearTurn -= gearTurn.rounded(.down)
            // The gears say what is on the line: light and crisp on an empty one, slow heavy knocks under a squid.
            let load: Double
            switch sim.phase {
            case .fight: load = Feel.press(sim.tension)
            case .bite: load = 0.3
            case .inWater: load = 0.1
            default: load = 0
            }
            haptics.play(HapticRecipe.reelTick(tuning: tuning, load: load))
            sound.reelClick()
        }
    }

    /// The rod goes back: the hand closes on it, and you feel and hear it.
    private func beginCast() {
        sim.beginCharge()
        guard sim.phase == .charging else { return }
        chargeNotch = 0
        haptics.play([HapticsEngine.Tap(time: 0, intensity: min(1, 1.0 * tuning.cast * tuning.master), sharpness: 0.5),
                      HapticsEngine.Tap(time: 0.05, intensity: min(1, 0.7 * tuning.cast * tuning.master), sharpness: 0.2)])
        sound.tone(pitch: 240, gain: 0.45, seconds: 0.09)      // a low knock: the grip taken
        sound.click(pitch: 900, gain: 0.3, seconds: 0.03)
    }

    /// Throwing takes the phone alone: tip it back and snap it forward.
    private func feelCast(forward: Double) {
        guard mayCast, sim.phase == .ready || sim.phase == .charging, clock - readySince > 1 else {
            snap = CastSnap()
            return
        }
        switch snap.feel(forward: forward, dt: motion.deviceMotionUpdateInterval) {
        case .drawn: beginCast()
        case .lowered: sim.cancelCharge()
        case .thrown(let power):
            hasSnapped = true
            UserDefaults.standard.set(true, forKey: "hasSnapped")
            cast(power: power)
        case nil: break
        }
    }

    /// Throws with a set power. Also for those who cannot swing the phone.
    func cast(power: Double) {
        guard sim.phase == .ready || sim.phase == .charging else { return }
        sim.beginCharge()
        sim.releaseCast(snap: power)
    }

    private func say(_ line: String, for seconds: Double = 3.5) {
        notice = line
        noticeEnds = clock + seconds
        noticePhase = sim.phase
    }

    // MARK: Event haptics and sounds

    private func handle(_ event: SimEvent) {
        haptics.play(HapticRecipe.taps(for: event, sensitivity: sim.sensitivity,
                                       dragSmoothness: sim.reel.dragSmoothness, tuning: tuning, take: sim.take))
        switch event {
        case .cast:
            sound.click(pitch: 1100, gain: 0.25, seconds: 0.04)   // the bail flips open
            sound.burst(gain: 0.3, seconds: 0.25, brightness: 0.9)
        case .splash:
            sound.plop(force: sim.egi.splash, distance: sim.egiX)
            tally.cast(sim.egi)
            hasLooked = scouted == water
            if !sim.isWeary(of: sim.egi) {
                if toldWeary == sim.egi.id { toldWeary = nil }
            } else if toldWeary != sim.egi.id, isBeginner {
                toldWeary = sim.egi.id
                say("이 루어에 다들 질렸어요\n다른 것으로 바꿔 보세요")
            }
            // What broke in that fight is said at once: it is out of their hands until it is mended.
            if let broke = sim.takeWrecked().first {
                let isRod = GearCatalog.rods.contains { $0.id == broke }
                say((isRod ? "낚싯대가 부러졌어요\n기본 낚싯대로 바꿨어요. 상점에서 고칠 수 있어요" : "릴이 고장 났어요\n기본 릴로 바꿨어요. 상점에서 고칠 수 있어요").localized, for: 6)
                purse.remember(sim)
                purse.keep(sim)
            } else {
            // Told once for each thing as it wears thin.
            for (ware, advice) in [(sim.line.id, "줄이 많이 낡았어요\n상점에서 새로 감으세요"), (sim.reel.id, "릴이 뻑뻑해졌어요\n상점에서 손보세요"), (sim.rod.id, "낚싯대가 많이 낡았어요\n상점에서 손보세요")]
            where !toldWorn.contains(ware) && (sim.health[ware] ?? 1) < 0.35 {
                toldWorn.insert(ware)
                say(advice, for: 4.5)
                break
            }
            }
            sound.burst(gain: 0.5, seconds: 0.5, brightness: 0.08)
            sound.burst(gain: 0.2, seconds: 0.2, brightness: 0.6)
        case .jerk(let rattle):
            sound.swish(gain: 0.3, seconds: 0.3)
            if rattle { sound.click(pitch: 5200, gain: 0.08) }
        case .hookset:
            sound.swish(gain: 0.45, seconds: 0.35)
            if !hasPumped, let squid = sim.hooked, EgingSimulation.winch(squid.weight) < 0.8 {
                say("묵직해요. 폰을 천천히 세워 끌어오고\n숙이면서 그만큼 감으세요", for: 7)
            }
            // The quiet music gives way to something driving, and not the same one twice running.
            fightTune = SoundEngine.fightTunes.filter { $0 != fightTune }.randomElement() ?? 1
            tuneIn()
        case .heave(let force):
            // The blank groans under it.
            sound.burst(gain: 0.22 * Feel.press(1.75 * force), seconds: 0.16, brightness: 0.05)
        case .dragTick:
            // A rough drag clicks lower and harsher than a smooth one.
            sound.dragClick(smoothness: sim.reel.dragSmoothness)
        case .landed:
            if log.saves { purse.keep(sim) }
            // The squid breaks the surface: a deep crash of water with spray on top.
            if case .landed(let record) = sim.phase {
                let before = SquidCollection(log.entries).filled, seen = log.entries.filter { $0.species == record.species }.flatMap(\.individual.traits)
                log.add(record, sea: sim.sea, blind: !hasLooked)
                // 깔 이유가 되는 행동 — 한 마리를 낚아 올렸다. 하루 한 번만 나간다.
                if log.saves { LeeoAnalyticsCenter.track(.coreAction("land")) }
                prize = log.saves ? purse.reward(record.species, in: log.entries, for: sim) : nil
                MainActor.assumeIsolated { contest.refresh(log) }
                isNewInCollection = SquidCollection(log.entries).filled > before
                newTraits = (log.entries.first?.individual.traits ?? []).filter { !seen.contains($0) }
            }
            sinceLanding = 0
            trophyPhoto = nil
            sound.burst(gain: 0.9, seconds: 0.9, brightness: 0.06)
            sound.burst(gain: 0.45, seconds: 0.5, brightness: 0.5)
            sound.burst(gain: 0.25, seconds: 1.4, brightness: 0.9)
        case .lost:
            if log.saves { purse.keep(sim) }
            sound.tone(pitch: 196, gain: 0.3, seconds: 0.6)
        case .missed, .whiff:
            if isBeginner { say(sim.message) }
        case .refused(let why):
            // Said once for each thing wrong with each rig, to anyone: nothing else would tell them.
            let key = "\(sim.egi.id) \(sim.line.id) \(why)"
            if toldRefusal != key {
                toldRefusal = key
                say(why.advice, for: 4.5)
            }
        case .bail(let open):
            sound.click(pitch: open ? 1100 : 900, gain: 0.3, seconds: 0.05)
            if !open { sound.click(pitch: 2300, gain: 0.2, seconds: 0.03) }
        case .bite:
            tally.bite(sim.egi)
        case .bottomTouch, .punch, .snagFreed, .jet:
            break   // under water: felt, not heard
        }
    }

    /// Plays one event's haptics with chosen gear values. For the hidden tuning screen.
    func playTuning(_ event: SimEvent, sensitivity: Double, dragSmoothness: Double) {
        haptics.play(HapticRecipe.taps(for: event, sensitivity: sensitivity, dragSmoothness: dragSmoothness, tuning: tuning))
    }
}

/// Event-to-haptic mapping. The game and the tuning screen both read from here,
/// so the numbers on the tuning screen are exactly what the game plays.
/// Rod and line sensitivity scale the faint signals, so better gear reveals more.
enum HapticRecipe {
    typealias Tap = HapticsEngine.Tap

    /// A bite as each kind gives it. A squid's, all weight and no knock, is the one the others are told from.
    static func bite(_ take: Take, feel: Double) -> [Tap] {
        let soft = 0.2 + 0.6 * feel, hard = 0.3 + 0.5 * feel
        switch take {
        case .hold:
            return [Tap(time: 0, intensity: 0.25 + 0.6 * feel, sharpness: 0.1), Tap(time: 0.1, intensity: 0.2 + 0.5 * feel, sharpness: 0.05),
                    Tap(time: 0.22, intensity: 0.1 + 0.4 * feel, sharpness: 0.05)]
        case .sit:      // weight coming on slowly, with nothing sharp in it anywhere
            return (0..<6).map { Tap(time: 0.16 * Double($0), intensity: soft * (0.3 + 0.14 * Double($0)), sharpness: 0) }
        case .peck:     // pecks, light and sharp, and then the pull
            return [0, 0.16, 0.3, 0.52, 0.66].map { Tap(time: $0, intensity: 0.5 * hard, sharpness: 0.9) }
                + [Tap(time: 0.9, intensity: 0.9 * soft + 0.2, sharpness: 0.15), Tap(time: 1.02, intensity: 0.8 * soft + 0.2, sharpness: 0.1)]
        case .rattle:   // quick and small, like a finger drummed on the rod
            return (0..<7).map { Tap(time: 0.045 * Double($0), intensity: hard * (0.75 - 0.05 * Double($0)), sharpness: 0.8) }
        case .slam:     // one blow, and the weight of it after
            return [Tap(time: 0, intensity: 1, sharpness: 0.6), Tap(time: 0.05, intensity: 0.9, sharpness: 0.3), Tap(time: 0.14, intensity: 0.6, sharpness: 0.1)]
        case .tug:      // a knock, nothing, and then it goes
            return [Tap(time: 0, intensity: 0.8 * hard, sharpness: 0.7),
                    Tap(time: 0.55, intensity: 0.8 * soft + 0.15, sharpness: 0.15), Tap(time: 0.7, intensity: 0.9 * soft + 0.15, sharpness: 0.1)]
        case .wind:     // taps that go on as long as the handle turns
            return (0..<8).map { Tap(time: 0.13 * Double($0), intensity: hard * (0.45 + 0.05 * Double($0)), sharpness: 0.6) }
        case .slack:    // hardly there: a tick, and then nothing where the weight of the jig was
            return [Tap(time: 0, intensity: 0.4 * hard, sharpness: 1)]
        }
    }

    static func taps(for event: SimEvent, sensitivity feel: Double, dragSmoothness: Double,
                     tuning: FeelTuning = FeelTuning(), take: Take = .hold) -> [Tap] {
        if case .bite = event, take != .hold {
            return bite(take, feel: feel).map { Tap(time: $0.time, intensity: min(1, $0.intensity * tuning.bite * tuning.master), sharpness: $0.sharpness) }
        }
        let (taps, gain) = recipe(for: event, feel: feel, dragSmoothness: dragSmoothness, tuning: tuning)
        return taps.map { Tap(time: $0.time, intensity: $0.intensity * gain * tuning.master, sharpness: $0.sharpness) }
    }

    /// One tooth of the reel's gear passing.
    /// `load` (0...1) is how much the line is holding: the tooth lands harder and duller the more there is.
    static func reelTick(tuning: FeelTuning, load: Double = 0) -> [Tap] {
        [Tap(time: 0, intensity: (0.16 + 0.45 * load) * tuning.reel * tuning.master, sharpness: 0.9 - 0.45 * load)]
    }

    /// The taps for an event, and which tuning strength scales them.
    private static func recipe(for event: SimEvent, feel: Double, dragSmoothness: Double,
                               tuning: FeelTuning) -> ([Tap], Double) {
        switch event {
        case .cast:
            // The rod snapping forward.
            return ([Tap(time: 0, intensity: 0.9, sharpness: 0.6), Tap(time: 0.04, intensity: 0.5, sharpness: 0.3)], tuning.cast)
        case .splash(let force):
            // Felt up the line: the lure hitting, then the water closing over it. A light one is hardly felt at all.
            return ([Tap(time: 0, intensity: 0.12 + 0.4 * force, sharpness: 0.5), Tap(time: 0.07, intensity: 0.22 * force, sharpness: 0.1)], tuning.cast)
        case .bottomTouch:
            // A hard little knock, then the line goes dead.
            return ([Tap(time: 0, intensity: 0.1 + 0.65 * feel, sharpness: 0.85),
                     Tap(time: 0.07, intensity: 0.3 * feel, sharpness: 0.6)], tuning.line)
        case .jerk(let rattle):
            var taps = [Tap(time: 0, intensity: 0.75, sharpness: 0.3)]
            if rattle {
                taps.append(Tap(time: 0.05, intensity: 0.35, sharpness: 0.95))
                taps.append(Tap(time: 0.10, intensity: 0.3, sharpness: 0.95))
            }
            return (taps, tuning.jerk)
        case .punch:
            // Two quick jabs, sharp as a touch of static, and nothing after: all crack and no weight, the
            // opposite of a bite. Any gear passes it on; sensitive gear makes it plainer.
            return ([Tap(time: 0, intensity: 0.3 + 0.45 * feel, sharpness: 1),
                     Tap(time: 0.07, intensity: 0.2 + 0.4 * feel, sharpness: 1)], tuning.bite)
        case .whiff, .refused:
            return ([], 1)      // an empty strike: only the jerk itself
        case .bite:
            // No tick at all: weight sliding onto the line.
            return ([Tap(time: 0, intensity: 0.25 + 0.6 * feel, sharpness: 0.1),
                     Tap(time: 0.1, intensity: 0.2 + 0.5 * feel, sharpness: 0.05),
                     Tap(time: 0.22, intensity: 0.1 + 0.4 * feel, sharpness: 0.05)], tuning.bite)
        case .hookset:
            return ([Tap(time: 0, intensity: 1.0, sharpness: 0.5),
                     Tap(time: 0.06, intensity: 0.8, sharpness: 0.2),
                     Tap(time: 0.14, intensity: 0.5, sharpness: 0.1)], tuning.fight)
        case .missed:
            return ([Tap(time: 0, intensity: 0.3, sharpness: 0.1)], tuning.bite)
        case .jet(let force):
            // The squid kicks: a thud, and its weight behind it. A small one taps; a big one hits.
            guard force > 0.03 else { return ([], 1) }
            let heft = Feel.press(1.75 * force)
            return ([Tap(time: 0, intensity: 0.1 + 0.9 * heft, sharpness: 0.3),
                     Tap(time: 0.06, intensity: 0.75 * heft, sharpness: 0.08)], tuning.fight)
        case .heave(let force):
            // Dead weight giving way a little at a time: dull, deep knocks that come slower as it catches up.
            let heft = Feel.press(1.75 * force)
            return ([Tap(time: 0, intensity: 0.15 + 0.85 * heft, sharpness: 0.12),
                     Tap(time: 0.05, intensity: 0.8 * heft, sharpness: 0)], tuning.fight)
        case .dragTick:
            return ([Tap(time: 0, intensity: 0.4, sharpness: 0.55 + 0.45 * dragSmoothness)], tuning.drag)
        case .bail(let open):
            return ([Tap(time: 0, intensity: open ? 0.35 : 0.5, sharpness: 0.8)], tuning.reel)
        case .snagFreed:
            return ([Tap(time: 0, intensity: 0.9, sharpness: 0.8)], tuning.line)
        case .landed:
            // It bursts out of the water: one slam, and the weight swinging on the line.
            return ([Tap(time: 0, intensity: 1.0, sharpness: 0.35),
                     Tap(time: 0.05, intensity: 1.0, sharpness: 0.15),
                     Tap(time: 0.14, intensity: 0.8, sharpness: 0.1),
                     Tap(time: 0.3, intensity: 0.6, sharpness: 0.1)], 1)
        case .lost:
            return ([Tap(time: 0, intensity: 0.9, sharpness: 0.9),
                     Tap(time: 0.2, intensity: 0.3, sharpness: 0.1)], 1)
        }
    }
}

#if DEBUG
extension GameModel {
    /// Sets up a moment of the game for an App Store screenshot: `-scene fight` and so on at launch.
    func stage(_ scene: String?) {
        // `-species kouika` stages a cuttlefish.
        let species = UserDefaults.standard.string(forKey: "species").flatMap(Species.init) ?? .bigfin
        // `-aim 0.5` faces that far to the right, in radians.
        sim.face(UserDefaults.standard.double(forKey: "aim"))
        if scene != nil {
            tally.stage(["tg35n-sardine": .init(casts: 14, bitten: 8), "tg35n-orange": .init(casts: 23, bitten: 16),
                         "nr35n-glow": .init(casts: 9, bitten: 6), "df30n-brown": .init(casts: 5, bitten: 2)])
        }
        // `-lure jg40-blue` ties on something else.
        if let lure = GearCatalog.egis.first(where: { $0.id == UserDefaults.standard.string(forKey: "lure") }) { sim.egi = lure }
        let korean = Locale.current.language.languageCode?.identifier == "ko"
        switch scene {
        case "fight":
            // `-turns 0.3` has the reel's handle that far round.
            handle.turns = UserDefaults.standard.double(forKey: "turns")
            // `-distance 4` puts the squid nearer or farther.
            let distance = UserDefaults.standard.double(forKey: "distance")
            sim.startFight(with: Squid(species: species, x: 16, depth: 3, weight: species.isFish ? species.habits.weights.upperBound * 0.4732 : 1.237, wariness: 0.5), at: distance > 0 ? distance : 16)
            let raise = UserDefaults.standard.double(forKey: "raise")
            sim.rodRaise = raise > 0 ? raise : 0.6
            // `-live YES` lets it run on, to wind it with a watch.
            if !UserDefaults.standard.bool(forKey: "live") { holdAt = clock + 1.6 }
        case "cast":
            // `-at 0.5` stops it that long into the throw: the rod is drawn back for the first half second.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [self] in
                let at = UserDefaults.standard.double(forKey: "at")
                holdAt = clock + at
                sim.beginCharge()
                if at > 0.5 { DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { [sim] in sim.releaseCast(snap: 0.8) } }
            }
        case "sway":
            // The lure swinging, as after a shake of the phone.
            DispatchQueue.main.asyncAfter(deadline: .now() + 3) { [dangle] in
                _ = Timer.scheduledTimer(withTimeInterval: 1.35, repeats: true) { _ in dangle.move(push: -60, turn: 0, dt: 1.0 / 60) }
            }
        case "bail":
            // The line running off after a cast, or with `-shut YES` held by the bail.
            let shut = UserDefaults.standard.bool(forKey: "shut")
            DispatchQueue.main.asyncAfter(deadline: .now() + 1) { [self] in
                cast(power: 0.6)
                holdAt = clock + 4
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.5) { [sim] in if shut { sim.jerk() } }
            }
        case "landed":
            // Close enough to come straight up, once the scene has had a moment to be built.
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [sim] in
                // `-weight 0.3` lands a squid of another size.
                let weight = UserDefaults.standard.double(forKey: "weight")
                sim.startFight(with: Squid(species: species, x: 2.4, depth: 1, weight: weight > 0 ? weight : species == .bigfin ? 1.237 : species.isFish ? species.habits.weights.upperBound * 0.4732 : 0.436, wariness: 0.5), at: 2.4)
            }
        case "demo":
            // Fishes by itself for a film, `-weight 1.5`. The game's sound goes to Documents/film.caf.
            log.saves = false
            log.entries = []
            isCurtained = true
            let weight = UserDefaults.standard.double(forKey: "weight")
            DispatchQueue.main.asyncAfter(deadline: .now() + 8) { [self] in
                sound.film(to: .documentsDirectory.appending(path: "film.caf"))
                isCurtained = false
                demo = DemoAngler(weight: weight > 0 ? weight : 1.5)
            }
        case "underwater":
            blindMode = false
            sim.startFight(with: Squid(species: species, x: 12, depth: 3, weight: species == .bigfin ? 0.9 : 0.45, wariness: 0.5), at: 12)
            holdAt = clock + 2.5
        case "log", "page", "book", "map":
            MainActor.assumeIsolated { contest.stage(korean: korean) }
            let day = 86_400.0, first = Date(timeIntervalSince1970: 1_797_000_000)
            log.saves = false
            log.entries = [
                CatchLog.Entry(date: first, weightKg: 1.237, egiName: "물비늘 3.5".localized, fightSeconds: 41, hour: "18:30", blind: true,
                               memo: korean ? "해질녘 첫 캐스팅에 바로. 오렌지가 답이었다" : "First cast at dusk. Orange was the answer."),
                CatchLog.Entry(date: first - day, weightKg: 0.846, egiName: "밤여울 3.5".localized, fightSeconds: 28, hour: "23:00", blind: true, place: .rocks, spot: .cove,
                               memo: korean ? "밤에는 야광. 바닥에서 두 번 샤크리 후 입질" : "Glow at night. Bit after two jerks off the bottom."),
                CatchLog.Entry(date: first - 3 * day, weightKg: 0.618, egiName: "쏜살 3.0".localized, fightSeconds: 19, hour: "14:00", blind: false, place: .breakwater, spot: .wallEnd,
                               memo: korean ? "낮에는 예민하다. 작은 것으로 천천히" : "Wary by day. Small lure, slow fall."),
                CatchLog.Entry(date: first - 4 * day, species: .cuttlefish, weightKg: 0.442, egiName: "물비늘 3.5".localized, fightSeconds: 22, hour: "14:00", blind: true, place: .harbor, spot: .slipway,
                               memo: korean ? "바닥을 살살 끌었더니 묵직하게 앉았다" : "Crawled it along the bottom until it went heavy."),
            ]
        case "market", "shop":
            log.saves = false
            log.entries = [1.618, 0.846, 0.483].map { CatchLog.Entry(weightKg: $0, egiName: "물비늘 3.5".localized, fightSeconds: 30, hour: "18:30") }
                + [CatchLog.Entry(species: .octopus, weightKg: 1.094, egiName: "물비늘 3.5 딥".localized, fightSeconds: 50, hour: "14:00")]
        case "unlog":
            // Takes out examples an earlier build wrote into the real log.
            let first = Date(timeIntervalSince1970: 1_797_000_000)
            log.entries.removeAll { [0.0, 86_400, 3 * 86_400].contains(first.timeIntervalSince($0.date)) }
        default:
            break
        }
    }
}
#endif
