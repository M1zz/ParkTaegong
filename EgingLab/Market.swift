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

    /// What is left of the price of the day's marked-down thing.
    static let markdown = 0.8
    /// How much dearer each mending is than the one before it, as a share of the first.
    static let dearer = 0.4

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

extension GearCatalog {
    /// What is sold on the same shelf as this: what has a price, and every lure but the one everybody has.
    static func shelf(of ware: any Ware) -> [any Ware] {
        switch ware {
        case let egi as Egi: egis.filter { ($0.kind == .egi) == (egi.kind == .egi) && $0.id != endless }
        case is Rod: rods.filter { $0.price > 0 && $0.id != prize }
        case is Reel: reels.filter { $0.price > 0 }
        case is Line: lines.filter { $0.price > 0 }
        default: kits.filter { $0.price > 0 }
        }
    }
}

extension EgingSimulation {
    func owns(_ ware: any Ware) -> Bool {
        if let egi = ware as? Egi { return left(egi) > 0 }
        if let kit = ware as? Extra, kit.isUsedUp { return stock[kit.id, default: 0] > 0 }
        return ware.price == 0 || bought.contains(ware.id)
    }
    /// Won to make it as good as new: the worse it is, the more, and more again for every time it was mended before.
    /// Mended often enough, it costs more than a new one. Nothing while it hardly shows. A lure is not mended.
    func mending(_ ware: some Ware) -> Int? {
        let worn = 1 - health(of: ware), again = 1 + Market.dearer * Double(mends[ware.id, default: 0])
        return worn < 0.05 || ware is Egi ? nil : max(1_000, Int((0.45 * worn * again * Double(ware.cost) / 500).rounded()) * 500)
    }
    /// What the angler calls it, if they gave it a name.
    func nickname(of ware: some Identifiable<String>) -> String? { nicknames[ware.id] }
    func call(_ ware: some Identifiable<String>, _ name: String) {
        let name = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(16))
        nicknames[ware.id] = name.isEmpty ? nil : name
    }
    /// What it costs in the shop today: less for the one thing marked down.
    func cost(of ware: some Ware, on date: Date = .now, calendar: Calendar = .current) -> Int {
        guard bargain(beside: ware, on: date, calendar: calendar) == ware.id else { return ware.cost }
        return Int((Double(ware.cost) * Market.markdown / 100).rounded()) * 100
    }
    /// The one thing marked down on a shelf today. It is drawn by the day alone, so it stays the whole day whatever
    /// the sea does, out of what can still be bought: what is kept for good and already owned is passed over.
    func bargain(beside ware: some Ware, on date: Date = .now, calendar: Calendar = .current) -> String? {
        let shelf = GearCatalog.shelf(of: ware)
        var chance = Sea.DayChance(state: UInt64(bitPattern: Int64(Sea.day(of: date, calendar: calendar) * 211 + shelf.count * 17 + 3)))
        let drawn = shelf.map { ($0, chance.next()) }.sorted { $0.1 < $1.1 }.map(\.0)
        return drawn.first { ware in
            ware is Egi || (ware as? Extra)?.isUsedUp == true || !owns(ware)
        }?.id
    }
    /// How much more the market gives for what comes in on ice.
    var freshness: Double { bought.contains("box-large") ? 1.12 : bought.contains("box-small") ? 1.05 : 1 }
}

/// The angler's money, what it bought, and the tackle last in use, kept between launches.
@Observable
final class Purse {
    private(set) var money: Int
    /// The seat booked on a boat, until that boat is back.
    private(set) var booking: Booking?
    /// When the rocks can be gone out to again.
    private(set) var rocksOpen: Date
    @ObservationIgnored private let store: UserDefaults

    init(store: UserDefaults = .standard) {
        self.store = store
        rocksOpen = Date(timeIntervalSince1970: store.double(forKey: "rocksOpen"))
        if let trip = store.string(forKey: "bookedTrip").flatMap(Trip.init) {
            booking = Booking(trip: trip, leaves: Date(timeIntervalSince1970: store.double(forKey: "bookedFor")))
        }
        money = store.integer(forKey: "money")
    }

    /// Pays what a catch has earned from the notebook: the prize of each leaf it wrote, lures with the last leaf of a
    /// kind, and the rod once enough is written over all. A leaf is paid once, whatever is struck from the log after.
    func reward(_ species: Species, in entries: [CatchLog.Entry], for sim: EgingSimulation) -> Notebook.Prize? {
        var paid = store.dictionary(forKey: "leavesPaid") as? [String: Int] ?? [:]
        let book = Notebook(species, in: entries), before = paid[species.rawValue, default: 0]
        var prize = Notebook.Prize()
        if book.leaves > before {
            prize.leaf = Notebook.Leaf(rawValue: book.leaves - 1)
            prize.money = Notebook.Leaf.allCases[before..<book.leaves].reduce(0) { $0 + $1.prize }
            if book.next == nil, sim.egi.id != GearCatalog.endless {
                prize.lures = Notebook.lures
                sim.stock[sim.egi.id] = sim.left(sim.egi) + Notebook.lures
            }
            paid[species.rawValue] = book.leaves
            store.set(paid, forKey: "leavesPaid")
        }
        if Notebook.leaves(in: entries) >= Notebook.rodAt, !sim.bought.contains(GearCatalog.prize) {
            prize.rod = true
            sim.bought.insert(GearCatalog.prize)
        }
        guard prize.leaf != nil || prize.rod else { return nil }
        keep(sim)
        if prize.money > 0 { earn(prize.money) }
        return prize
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

    func buy(_ ware: some Ware, for sim: EgingSimulation, on date: Date = .now) {
        let runsOut = ware is Egi || (ware as? Extra)?.isUsedUp == true, cost = sim.cost(of: ware, on: date)
        guard runsOut || !sim.owns(ware), money >= cost, ware.id != GearCatalog.prize else { return }
        if let egi = ware as? Egi {
            sim.stock[egi.id] = sim.left(egi) + 1
        } else if runsOut {
            sim.stock[ware.id, default: 0] += 1
        }
        if ware.price > 0 { sim.bought.insert(ware.id) }
        keep(sim)
        earn(-cost)
    }

    /// Puts a handle on the reel in use. It is paid for once, and after that goes on any reel.
    func fit(_ handle: Handle, for sim: EgingSimulation) {
        let owned = handle.price == 0 || sim.bought.contains(handle.id)
        guard owned || money >= handle.price else { return }
        if !owned { sim.bought.insert(handle.id) }
        sim.handles[sim.reel.id] = handle.id == Handle.stock.id ? nil : handle.id
        keep(sim)
        if !owned { earn(-handle.price) }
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
        // A line is not mended but wound on new, so there is nothing of the old one to count against it.
        if ware is Line { sim.renew(ware) } else { sim.mend(ware) }
        keep(sim)
        earn(-cost)
    }

    /// Buys a new one in place of one that is worn or broken: it has never been mended, so mending it is cheap again.
    func renew(_ ware: some Ware, for sim: EgingSimulation, on date: Date = .now) {
        let cost = sim.cost(of: ware, on: date)
        guard sim.owns(ware), sim.mending(ware) != nil, money >= cost else { return }
        sim.renew(ware)
        keep(sim)
        earn(-cost)
    }

    /// Books a seat on a boat that has not left yet, and pays its fare. One seat at a time.
    func book(_ trip: Trip, leaving: Date, on date: Date = GameClock.time()) -> Bool {
        guard booking == nil, trip.place.isAfloat, leaving > date, money >= trip.fare else { return false }
        earn(-trip.fare)
        hold(Booking(trip: trip, leaves: leaving))
        return true
    }
    /// Gives the seat back. The fare is returned only while the boat is still at the quay.
    func cancel(on date: Date = GameClock.time()) {
        guard let booking else { return }
        if booking.leaves > date { earn(booking.trip.fare) }
        hold(nil)
    }
    /// Forgets a booking whose boat has come back.
    func settle(on date: Date = GameClock.time()) {
        if let booking, booking.returns <= date { hold(nil) }
    }
    private func hold(_ seat: Booking?) {
        booking = seat
        store.set(seat?.trip.rawValue, forKey: "bookedTrip")
        store.set(seat?.leaves.timeIntervalSince1970 ?? 0, forKey: "bookedFor")
    }
    /// Coming down from the rocks: they are rested from before going out again.
    func leaveRocks(on date: Date = GameClock.time()) {
        rocksOpen = date.addingTimeInterval(Place.rocksRest)
        store.set(rocksOpen.timeIntervalSince1970, forKey: "rocksOpen")
    }

    /// What is left in the box, and how worn it all is.
    func keep(_ sim: EgingSimulation) {
        store.set(sim.bought.sorted(), forKey: "bought")
        store.set(sim.stock, forKey: "stock")
        store.set(sim.health, forKey: "health")
        store.set(sim.mends, forKey: "mends")
        store.set(sim.nicknames, forKey: "nicknames")
        store.set(sim.handles, forKey: "handles")
        store.set(try? JSONEncoder().encode(sim.rigs), forKey: "rigs")
    }

    /// What was on the rod when the game was last played goes back on it.
    func dress(_ sim: EgingSimulation) {
        sim.bought = Set(store.stringArray(forKey: "bought") ?? [])
        sim.stock = store.dictionary(forKey: "stock") as? [String: Int] ?? [:]
        sim.setHealth(store.dictionary(forKey: "health") as? [String: Double] ?? [:])
        sim.mends = store.dictionary(forKey: "mends") as? [String: Int] ?? [:]
        sim.nicknames = store.dictionary(forKey: "nicknames") as? [String: String] ?? [:]
        sim.handles = store.dictionary(forKey: "handles") as? [String: String] ?? [:]
        sim.rigs = store.data(forKey: "rigs").flatMap { try? JSONDecoder().decode([Rig].self, from: $0) } ?? []
        guard let worn = store.dictionary(forKey: "worn") as? [String: String] else { return }
        let tune = store.dictionary(forKey: "tunes") as? [String: Double] ?? [:]
        func last<W: Ware>(_ slot: String, _ all: [W]) -> W? { all.first { $0.id == worn[slot] && sim.owns($0) && !sim.isBroken($0) } }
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
