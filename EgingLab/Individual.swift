import Foundation

/// What sets one animal apart from the next of its kind. All of it follows from its exact weight and the day it was caught,
/// so nothing more is kept in the log, the animal in the water and the one in the collection are the same, and those landed
/// before this was here have theirs too. Changing the numbers below would change what people have already caught.
struct Individual: Equatable {
    enum Trait: String, CaseIterable, Identifiable {
        case female = "암컷", male = "수컷", roe = "알배기", plump = "살 오름", slim = "날씬함", dark = "짙은 빛", pale = "옅은 빛", golden = "금빛"
        var id: String { rawValue }
    }

    let traits: [Trait]
    let girth: Double       // how thick it is for its length: 1 is usual
    let shade: Double       // -1 pale ... 1 dark
    let length: Double?     // cm, the way it is measured for its kind; nothing for those that are only weighed

    var isFemale: Bool { traits.contains(.female) }

    init(_ species: Species, weightKg: Double, on date: Date = .now, calendar: Calendar = .current) {
        let kind = UInt64(Species.allCases.firstIndex(of: species) ?? 0)
        var chance = Sea.DayChance(state: weightKg.bitPattern ^ (kind &* 0x9E37_79B9_7F4A_7C15))
        _ = chance.next()
        let most = species.habits.weights.upperBound, grown = min(1, weightKg / most)
        let isFemale = chance.next() < min(0.95, max(0.05, 0.5 + species.femaleLean * (grown - 0.35)))
        // Some carry roe all year, and many do in their season. The small ones never.
        let inSeason = species.spawning.contains(calendar.component(.month, from: date))
        let hasRoe = chance.next() < (inSeason ? 0.45 : 0.08) && isFemale && grown > 0.2
        // Two chances together, so that most are about as thick as they should be.
        var girth = 1 + 0.2 * (chance.next() + chance.next() - 1)
        if hasRoe { girth = max(girth, 1.05) + 0.06 }
        let isGolden = chance.next() < 1.0 / 80
        let shade = isGolden ? 0 : chance.next() + chance.next() - 1

        var traits: [Trait] = [isFemale ? .female : .male]
        if hasRoe { traits.append(.roe) }
        if girth > 1.1, !hasRoe { traits.append(.plump) }
        if girth < 0.9 { traits.append(.slim) }
        if shade > 0.5 { traits.append(.dark) }
        if shade < -0.5 { traits.append(.pale) }
        if isGolden { traits.append(.golden) }
        self.traits = traits
        self.girth = girth
        self.shade = shade
        length = species.measure.map { $0.cm * pow(weightKg / ($0.kg * girth * girth), 1.0 / 3) }
    }

    /// What the market adds or takes off.
    var worth: Double {
        traits.reduce(1) { $0 * ($1 == .golden ? 3 : $1 == .roe ? 1.15 : $1 == .plump ? 1.08 : $1 == .slim ? 0.92 : 1) }
    }

    /// "수컷 · 34.2cm"
    var summary: String {
        let sex = (isFemale ? Trait.female : .male).rawValue.localized
        return length.map { sex + " · " + String(format: "%.1fcm", $0) } ?? sex
    }
    /// The rest of what there is to say of it.
    var marks: [Trait] { traits.filter { $0 != .female && $0 != .male } }
}

extension Species {
    /// A usual one: squid by the mantle, fish from nose to tail. Octopuses are only weighed.
    var measure: (cm: Double, kg: Double)? {
        switch self {
        case .bigfin: (30, 1)
        case .cuttlefish: (16, 0.5)
        case .octopus, .webfoot: nil
        case .swordtip: (30, 0.45)
        case .flying: (25, 0.35)
        case .rockfish: (21, 0.13)
        case .blackRockfish: (33, 0.55)
        case .flounder: (47, 1)
        case .seaBass: (65, 2.2)
        case .scad: (25, 0.15)
        case .mackerel: (36, 0.45)
        case .blackBream: (41, 1.1)
        case .redBream: (45, 1.4)
        case .hairtail: (100, 0.45)
        case .kingMackerel: (68, 1.8)
        }
    }

    /// Whether the big ones are mostly females (above 0) or males. Black seabream begin as males and turn female as they grow.
    var femaleLean: Double {
        switch self {
        case .blackBream: 1.1
        case .flounder, .hairtail, .seaBass, .kingMackerel, .flying: 0.7
        case .bigfin, .swordtip: -0.6
        default: 0
        }
    }

    /// The months many of them are full of roe, or of young.
    var spawning: Set<Int> {
        switch self {
        case .bigfin: [5, 6, 7, 8]
        case .cuttlefish: [4, 5, 6]
        case .octopus: [5, 6, 7, 8]
        case .webfoot: [2, 3, 4, 5]
        case .swordtip: [5, 6, 7, 8]
        case .flying: [9, 10, 11, 12]
        case .rockfish, .seaBass: [11, 12, 1]
        case .blackRockfish: [3, 4, 5]
        case .flounder: [2, 3, 4, 5]
        case .scad: [4, 5, 6, 7]
        case .mackerel: [3, 4, 5, 6]
        case .blackBream, .redBream, .kingMackerel: [4, 5, 6]
        case .hairtail: [6, 7, 8, 9]
        }
    }
}

extension CatchLog.Entry {
    var individual: Individual { Individual(species, weightKg: weightKg, on: date) }
}

extension Double {
    /// To the gram, as no two weigh the same.
    /// Under a kilo it is read in grams, as it is off the scale at the quay.
    var kilos: String { self < 1 ? String(format: "%.0f g", self * 1000) : String(format: "%.3f kg", self) }
}
