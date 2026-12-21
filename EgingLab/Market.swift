import Foundation
import Observation

/// What the fish market pays today. Prices wander from day to day like a real auction's, the same for the whole day,
/// and rise when rain keeps the boats in.
enum Market {
    /// Won for a kilo on a common day.
    private static func usual(_ species: Species) -> Double {
        switch species {
        case .bigfin: 32_000
        case .cuttlefish: 24_000
        case .octopus: 28_000
        case .swordtip: 36_000
        case .flying: 16_000
        case .webfoot: 30_000
        case .rockfish: 42_000
        case .blackRockfish: 24_000
        case .flounder: 30_000
        case .seaBass: 22_000
        case .scad: 14_000
        case .mackerel: 10_000
        case .blackBream: 38_000
        case .redBream: 33_000
        case .hairtail: 34_000
        case .kingMackerel: 15_000
        }
    }

    static func perKilo(_ species: Species, on date: Date, calendar: Calendar = .current) -> Int {
        let day = Sea.day(of: date, calendar: calendar), kind = Species.allCases.firstIndex(of: species) ?? 0
        // Three days' chances together, so a price climbs and falls instead of jumping about.
        let mood = (0..<3).map { (back: Int) -> Double in
            var chance = Sea.DayChance(state: UInt64(bitPattern: Int64((day - back) * 101 + kind * 13 + 5)))
            return chance.next()
        }.reduce(0.0, +) / 3
        let rain = Sea.on(date, at: .breakwater, .day, calendar: calendar).raining ? 1.15 : 1
        return Int((usual(species) * (0.6 + 0.8 * mood) * rain / 100).rounded()) * 100
    }

    /// For one squid: by weight, and a large one is worth more for every gram of it.
    static func price(_ species: Species, weightKg: Double, on date: Date, freshness: Double = 1, individual: Individual? = nil, calendar: Calendar = .current) -> Int {
        let size = species.size(of: weightKg), grade = 0.85 + 0.4 * Double(size.id) / Double(species.sizes.count - 1)
        return max(500, Int((Double(perKilo(species, on: date, calendar: calendar)) * weightKg * grade * freshness * (individual?.worth ?? 1) / 100).rounded()) * 100)
    }
}

/// Something the shop may sell. What costs nothing every angler has from the start.
protocol Ware: Identifiable where ID == String {
    var price: Int { get }
    /// What another costs, for what came with the game.
    static var common: Int { get }
}
extension Ware {
    var cost: Int { price > 0 ? price : Self.common }
}
extension Egi: Ware { static let common = 5_000 }
extension Rod: Ware { static let common = 60_000 }
extension Reel: Ware { static let common = 60_000 }
extension Line: Ware { static let common = 16_000 }
extension Extra: Ware { static let common = 0 }

extension EgingSimulation {
    func owns(_ ware: some Ware) -> Bool {
        if let egi = ware as? Egi { return left(egi) > 0 }
        if let kit = ware as? Extra, kit.isUsedUp { return stock[kit.id, default: 0] > 0 }
        return ware.price == 0 || bought.contains(ware.id)
    }
    /// Won to make it as good as new: the worse it is, the more. Nothing while it hardly shows.
    func mending(_ ware: some Ware) -> Int? {
        let worn = 1 - health(of: ware)
        return worn < 0.05 ? nil : max(1_000, Int((0.45 * worn * Double(ware.cost) / 500).rounded()) * 500)
    }
    /// How much more the market gives for what comes in on ice.
    var freshness: Double { bought.contains("box-large") ? 1.12 : bought.contains("box-small") ? 1.05 : 1 }
}

/// The angler's money, what it bought, and the tackle last in use, kept between launches.
@Observable
final class Purse {
    private(set) var money: Int
    @ObservationIgnored private let store: UserDefaults

    init(store: UserDefaults = .standard) {
        self.store = store
        money = store.integer(forKey: "money")
    }

    func earn(_ won: Int) {
        money += won
        store.set(money, forKey: "money")
    }

    /// Sells those of `log` that are named. They stay in the log and the collection, only marked as sold.
    func sell(_ ids: Set<UUID>, of log: CatchLog, on date: Date, freshness: Double = 1) {
        var sum = 0
        var entries = log.entries
        for i in entries.indices where ids.contains(entries[i].id) && entries[i].soldFor == nil {
            let won = Market.price(entries[i].species, weightKg: entries[i].weightKg, on: date, freshness: freshness, individual: entries[i].individual)
            entries[i].soldFor = won
            sum += won
        }
        guard sum > 0 else { return }
        log.entries = entries
        earn(sum)
    }

    func buy(_ ware: some Ware, for sim: EgingSimulation) {
        let runsOut = ware is Egi || (ware as? Extra)?.isUsedUp == true
        guard runsOut || !sim.owns(ware), money >= ware.cost else { return }
        if let egi = ware as? Egi {
            sim.stock[egi.id] = sim.left(egi) + 1
        } else if runsOut {
            sim.stock[ware.id, default: 0] += 1
        }
        if ware.price > 0 { sim.bought.insert(ware.id) }
        keep(sim)
        earn(-ware.cost)
    }

    /// Buys legs for an egi that came without.
    func fit(_ egi: Egi, for sim: EgingSimulation) {
        guard egi.takesLegs, !sim.hasLegs(egi), money >= Egi.legsPrice else { return }
        sim.bought.insert("legs." + egi.id)
        keep(sim)
        earn(-Egi.legsPrice)
    }

    func mend(_ ware: some Ware, for sim: EgingSimulation) {
        guard let cost = sim.mending(ware), money >= cost else { return }
        sim.mend(ware)
        keep(sim)
        earn(-cost)
    }

    /// Pays for the way to a place. Whoever stays there past the day comes home.
    func pay(for place: Place, trip: Trip? = nil) -> Bool {
        let fare = trip?.fare ?? place.fare
        guard money >= fare else { return false }
        if fare > 0 {
            earn(-fare)
            store.set(Sea.day(of: .now, calendar: .current), forKey: "tripDay")
        }
        return true
    }
    /// Whether the trip paid for is still going.
    func isAway(on date: Date = .now) -> Bool { store.object(forKey: "tripDay") as? Int == Sea.day(of: date, calendar: .current) }

    /// What is left in the box, and how worn it all is.
    func keep(_ sim: EgingSimulation) {
        store.set(sim.bought.sorted(), forKey: "bought")
        store.set(sim.stock, forKey: "stock")
        store.set(sim.health, forKey: "health")
    }

    /// What was on the rod when the game was last played goes back on it.
    func dress(_ sim: EgingSimulation) {
        sim.bought = Set(store.stringArray(forKey: "bought") ?? [])
        sim.stock = store.dictionary(forKey: "stock") as? [String: Int] ?? [:]
        sim.setHealth(store.dictionary(forKey: "health") as? [String: Double] ?? [:])
        guard let worn = store.dictionary(forKey: "worn") as? [String: String] else { return }
        let tune = store.dictionary(forKey: "tunes") as? [String: Double] ?? [:]
        func last<W: Ware>(_ slot: String, _ all: [W]) -> W? { all.first { $0.id == worn[slot] && sim.owns($0) } }
        if let egi = last("egi", GearCatalog.egis) { sim.egi = egi.tuned(tune["egi"] ?? 0) }
        if let rod = last("rod", GearCatalog.rods) { sim.rod = rod.tuned(tune["rod"] ?? 0) }
        if let reel = last("reel", GearCatalog.reels) { sim.reel = reel.tuned(tune["reel"] ?? 0) }
        if let line = last("line", GearCatalog.lines) { sim.line = line.tuned(tune["line"] ?? 0) }
        sim.drag = min(tune["drag"] ?? sim.drag, sim.reel.maxDrag)
    }

    func remember(_ sim: EgingSimulation) {
        store.set(["egi": sim.egi.id, "rod": sim.rod.id, "reel": sim.reel.id, "line": sim.line.id], forKey: "worn")
        store.set(["egi": sim.egi.tune, "rod": sim.rod.tune, "reel": sim.reel.tune, "line": sim.line.tune, "drag": sim.drag], forKey: "tunes")
    }
}

extension Int {
    /// This many won, the way a price tag says it.
    var won: String { String(format: "%@원".localized, formatted()) }
}
