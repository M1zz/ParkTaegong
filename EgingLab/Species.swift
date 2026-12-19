import Foundation

/// What swims here. The raw value is the name of its model and photographs, and what the catch log keeps.
enum Species: String, Codable, CaseIterable, Identifiable {
    case bigfin = "aori"
    case cuttlefish = "kouika"
    var id: String { rawValue }

    var name: String { self == .bigfin ? "무늬오징어" : "갑오징어" }

    /// How to catch it, in a line. Shown in the collection, where the angler looks it up.
    var hint: String {
        switch self {
        case .bigfin: "에기를 채 올렸다가 가라앉힐 때 뭅니다. 먼저 톡톡 건드려 봅니다."
        case .cuttlefish: "바닥에 붙어 삽니다. 채지 말고 릴을 아주 천천히 감아 바닥을 끌어 보세요."
        }
    }

    /// What anglers call it by its weight, lightest first.
    var sizes: [SizeClass] {
        switch self {
        case .bigfin: SizeClass.ladder([("감자", 0), ("고구마", 0.35), ("중치", 0.6), ("키로급", 1.0), ("대물", 1.5)])
        case .cuttlefish: SizeClass.ladder([("잔챙이", 0), ("중간", 0.2), ("왕갑", 0.4)])
        }
    }

    func size(of weightKg: Double) -> SizeClass {
        sizes.last { weightKg >= $0.from } ?? sizes[0]
    }

    var habits: Habits {
        switch self {
        case .bigfin: Habits()
        case .cuttlefish:
            Habits(weights: 0.1...0.6, rarity: 1.8, wariness: 0.2, height: 0.1...0.3, speed: 0.9,
                   jerkAppeal: 0.4, dragAppeal: 0.12, bottomDweller: true, punches: false,
                   heft: 0.5, kick: 0.5, rest: 1.4, armStrength: 0.7, rise: 0.12)
        }
    }
}

struct SizeClass: Hashable, Identifiable {
    let id: Int         // 0 is the smallest
    let name: String
    let from: Double    // kg
    let to: Double?     // the largest has no end

    static func ladder(_ steps: [(name: String, from: Double)]) -> [SizeClass] {
        steps.indices.map { SizeClass(id: $0, name: steps[$0].name, from: steps[$0].from,
                                      to: $0 + 1 < steps.count ? steps[$0 + 1].from : nil) }
    }

    var range: String {
        guard let to else { return String(format: "%.1fkg~", from) }
        return String(format: from == 0 ? "~%2$gkg" : "%1$g~%2$gkg", from, to)
    }
}

/// How one kind lives, takes the egi and fights. The defaults are the bigfin reef squid.
struct Habits {
    var weights = 0.2...2.0         // kg
    var rarity = 2.2                // how much rarer the big ones are
    var wariness = 0.25             // of the smallest
    var height = 0.4...2.5          // meters over the seabed
    var speed = 1.5                 // m/s, closing in on the egi
    var jerkAppeal = 1.0            // how far an egi darting up draws it
    var dragAppeal = 0.0            // interest per second, in an egi crawling along the bottom
    var bottomDweller = false       // never rises after the egi; takes it where it lies
    var punches = true              // tests the egi with its long arms before it takes hold
    var heft = 0.25                 // the steady part of its pull, against its weight
    var kick = 1.0                  // how hard its jets are
    var rest = 1.0                  // how long it waits between them
    var armStrength = 1.0           // how much pull its arms stand
    var rise = 0.25                 // m/s it comes up in the fight
}
