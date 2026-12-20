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
        }
    }

    static func perKilo(_ species: Species, on date: Date, calendar: Calendar = .current) -> Int {
        let day = Sea.day(of: date, calendar: calendar), kind = Species.allCases.firstIndex(of: species) ?? 0
        // Three days' chances together, so a price climbs and falls instead of jumping about.
        let mood = (0..<3).map { (back: Int) -> Double in
            var chance = Sea.DayChance(state: UInt64(bitPattern: Int64((day - back) * 101 + kind * 13 + 5)))
            return chance.next()
        }.reduce(0.0, +) / 3
        let rain = Sea.on(date, at: .breakwater, .day, calendar: calendar).sky == .rain ? 1.15 : 1
        return Int((usual(species) * (0.6 + 0.8 * mood) * rain / 100).rounded()) * 100
    }

    /// For one squid: by weight, and a large one is worth more for every gram of it.
    static func price(_ species: Species, weightKg: Double, on date: Date, calendar: Calendar = .current) -> Int {
        let size = species.size(of: weightKg), grade = 0.85 + 0.4 * Double(size.id) / Double(species.sizes.count - 1)
        return max(500, Int((Double(perKilo(species, on: date, calendar: calendar)) * weightKg * grade / 100).rounded()) * 100)
    }
}

/// Something the shop may sell. What costs nothing every angler has from the start.
protocol Ware: Identifiable where ID == String {
    var price: Int { get }
}
extension Egi: Ware {}
extension Rod: Ware {}
extension Reel: Ware {}
extension Line: Ware {}

extension EgingSimulation {
    func owns(_ ware: some Ware) -> Bool { ware.price == 0 || bought.contains(ware.id) }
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
    func sell(_ ids: Set<UUID>, of log: CatchLog, on date: Date) {
        var sum = 0
        var entries = log.entries
        for i in entries.indices where ids.contains(entries[i].id) && entries[i].soldFor == nil {
            let won = Market.price(entries[i].species, weightKg: entries[i].weightKg, on: date)
            entries[i].soldFor = won
            sum += won
        }
        guard sum > 0 else { return }
        log.entries = entries
        earn(sum)
    }

    func buy(_ ware: some Ware, for sim: EgingSimulation) {
        guard !sim.owns(ware), money >= ware.price else { return }
        sim.bought.insert(ware.id)
        store.set(sim.bought.sorted(), forKey: "bought")
        earn(-ware.price)
    }

    /// What was on the rod when the game was last played goes back on it.
    func dress(_ sim: EgingSimulation) {
        sim.bought = Set(store.stringArray(forKey: "bought") ?? [])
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
