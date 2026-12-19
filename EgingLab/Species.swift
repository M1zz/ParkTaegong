import Foundation

/// What swims here. The raw value is the name of its model and photographs, and what the catch log keeps.
enum Species: String, Codable, CaseIterable, Identifiable {
    case bigfin = "aori"
    case cuttlefish = "kouika"
    case octopus = "madako"
    case swordtip = "hanchi"
    case flying = "surume"
    var id: String { rawValue }

    var name: String {
        switch self {
        case .bigfin: "무늬오징어"
        case .cuttlefish: "갑오징어"
        case .octopus: "문어"
        case .swordtip: "한치"
        case .flying: "살오징어"
        }
    }

    /// The hours it can be caught at. Two of them rise from the deep only once the light goes.
    var lights: [Light] { self == .swordtip || self == .flying ? [.dusk, .night] : Light.allCases }

    /// How to catch it, in a line. Shown in the collection, where the angler looks it up.
    var hint: String {
        switch self {
        case .bigfin: "에기를 채 올렸다가 가라앉힐 때 뭅니다. 먼저 톡톡 건드려 봅니다."
        case .cuttlefish: "바닥에 붙어 삽니다. 채지 말고 릴을 아주 천천히 감아 바닥을 끌어 보세요."
        case .octopus: "내항과 방파제 바닥에 삽니다. 천천히 끌다 묵직해지면 채고, 바닥에서 떨어질 때까지 폰을 세워 버티세요."
        case .swordtip: "밤에 선상에서 가장 잘 나옵니다. 바닥보다 한참 위에 떠 있으니 다 가라앉기 전에 채 보세요."
        case .flying: "밤바다를 떼로 돌아다닙니다. 빠른 움직임에 덤비고, 작아도 힘껏 차고 나갑니다."
        }
    }

    /// What anglers call it by its weight, lightest first.
    var sizes: [SizeClass] {
        switch self {
        case .bigfin: SizeClass.ladder([("감자", 0), ("고구마", 0.35), ("중치", 0.6), ("키로급", 1.0), ("대물", 1.5)])
        case .cuttlefish: SizeClass.ladder([("잔챙이", 0), ("중간", 0.2), ("왕갑", 0.4)])
        case .octopus: SizeClass.ladder([("잔문어", 0), ("중간", 0.6), ("왕문어", 1.3)])
        case .swordtip: SizeClass.ladder([("잔챙이", 0), ("중간", 0.2), ("대포한치", 0.45)])
        case .flying: SizeClass.ladder([("총알오징어", 0), ("중간", 0.2), ("대짜", 0.4)])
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
                   jerkAppeal: 0.4, dragAppeal: 0.17, bottomDweller: true, punches: false,
                   heft: 0.5, kick: 0.5, rest: 1.4, armStrength: 0.7, rise: 0.12, egiSize: 3)
        case .octopus:
            Habits(weights: 0.25...2.2, rarity: 1.8, wariness: 0.2, height: 0.1...0.2, speed: 0.6,
                   jerkAppeal: 0.15, dragAppeal: 0.13, bottomDweller: true, punches: false, clings: true,
                   heft: 0.42, kick: 0.15, rest: 1.5, armStrength: 1.6, rise: 0.2)
        case .swordtip:
            Habits(weights: 0.1...0.8, rarity: 2, wariness: 0.18, height: 3...13, speed: 1.8, jerkAppeal: 0.9,
                   heft: 0.2, kick: 0.7, rest: 0.8, armStrength: 0.75, rise: 0.3, egiSize: 2.5)
        case .flying:
            Habits(weights: 0.1...0.6, rarity: 1.6, wariness: 0.1, height: 2...9, speed: 2.4, jerkAppeal: 1.2,
                   punches: false, kick: 1.3, rest: 0.65, rise: 0.3, egiSize: 2.5)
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
    var clings = false              // holds on to the bottom once hooked, until it is leaned on long enough
    var heft = 0.25                 // the steady part of its pull, against its weight
    var kick = 1.0                  // how hard its jets are
    var rest = 1.0                  // how long it waits between them
    var armStrength = 1.0           // how much pull its arms stand
    var rise = 0.25                 // m/s it comes up in the fight
    var egiSize = 3.5               // the size it takes most readily

    func liking(_ egi: Egi) -> Double { 1 - 0.28 * abs(egi.size - egiSize) }
}
