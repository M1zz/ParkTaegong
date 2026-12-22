import Foundation

/// What swims here. The raw value is the name of its model and photographs, and what the catch log keeps.
enum Species: String, Codable, CaseIterable, Identifiable {
    case bigfin = "aori"
    case cuttlefish = "kouika"
    case octopus = "madako"
    case swordtip = "hanchi"
    case flying = "surume"
    case webfoot = "iidako"
    case rockfish = "bollak"
    case blackRockfish = "ureok"
    case flounder = "gwangeo"
    case seaBass = "nongeo"
    case scad = "jeongaengi"
    case mackerel = "godeungeo"
    case blackBream = "gamseongdom"
    case redBream = "chamdom"
    case hairtail = "galchi"
    case kingMackerel = "samchi"
    var id: String { rawValue }

    /// Everything here is either squid and their kin, taken on the hooks of an egi by the arms, or fish, hooked by the mouth.
    var isFish: Bool {
        switch self {
        case .bigfin, .cuttlefish, .octopus, .swordtip, .flying, .webfoot: false
        default: true
        }
    }

    var name: String {
        switch self {
        case .bigfin: "무늬오징어"
        case .cuttlefish: "갑오징어"
        case .octopus: "문어"
        case .swordtip: "한치"
        case .flying: "살오징어"
        case .webfoot: "주꾸미"
        case .rockfish: "볼락"
        case .blackRockfish: "우럭"
        case .flounder: "광어"
        case .seaBass: "농어"
        case .scad: "전갱이"
        case .mackerel: "고등어"
        case .blackBream: "감성돔"
        case .redBream: "참돔"
        case .hairtail: "갈치"
        case .kingMackerel: "삼치"
        }
    }

    /// The hours it can be caught at. Some rise from the deep only once the light goes, and some sleep through the night.
    var lights: [Light] {
        switch self {
        case .swordtip, .flying, .rockfish, .hairtail: [.dusk, .night]
        case .webfoot, .flounder, .blackBream, .redBream, .kingMackerel: [.day, .dusk]
        default: Light.allCases
        }
    }

    /// How to catch it, in a line. Shown in the collection, where the angler looks it up.
    var hint: String {
        switch self {
        case .bigfin: "에기를 채 올렸다가 가라앉힐 때 뭅니다. 먼저 톡톡 건드려 봅니다."
        case .cuttlefish: "바닥에 붙어 삽니다. 채지 말고 릴을 아주 천천히 감아 바닥을 끌어 보세요."
        case .octopus: "내항과 방파제 바닥에 삽니다. 천천히 끌다 묵직해지면 채고, 바닥에서 떨어질 때까지 폰을 세워 버티세요."
        case .swordtip: "밤에 선상에서 가장 잘 나옵니다. 바닥보다 한참 위에 떠 있으니 다 가라앉기 전에 채 보세요."
        case .flying: "밤바다를 떼로 돌아다닙니다. 빠른 움직임에 덤비고, 작아도 힘껏 차고 나갑니다."
        case .webfoot: "모래바닥에 앉아 삽니다. 2호 안팎의 작은 에기를 바닥에 두고 아주 천천히 끌어 보세요."
        case .rockfish: "해가 지면 테트라포드와 갯바위 틈에서 나옵니다. 작은 웜을 던져 천천히 감으면 따라와 뭅니다."
        case .blackRockfish: "돌 틈 바닥에 숨어 삽니다. 웜이나 지그를 바닥에 톡톡 튀기다가, 물면 바로 띄우세요."
        case .flounder: "모래바닥에 납작 엎드려 기다립니다. 큰 웜을 바닥에 붙여 천천히 끌다가 튀겨 보세요."
        case .seaBass: "파도가 부서지는 곳에서 작은 물고기를 쫓습니다. 미노우를 멀리 던져 쉬지 않고 감으세요."
        case .scad: "떼로 몰려다닙니다. 작은 웜이나 지그를 띄워 감다가 톡톡 채 보세요. 입이 약하니 살살 감으세요."
        case .mackerel: "떼로 다니며 빠른 것에 덤빕니다. 작은 지그를 채면서 감으세요. 작아도 몸을 떨며 힘을 씁니다."
        case .blackBream: "눈이 좋고 의심이 많습니다. 가는 줄에 웜을 달아 바닥을 천천히 끄세요. 파도 있는 날이 좋습니다."
        case .redBream: "깊은 바다 바닥에서 삽니다. 타이라바를 바닥까지 내린 뒤 같은 속도로 감아올리세요."
        case .hairtail: "낮에는 깊은 곳에 있다가 밤에 떠오릅니다. 빛나는 지그를 중간에서 채고 가라앉히세요."
        case .kingMackerel: "물살을 가르며 먹이를 쫓습니다. 지그나 미노우를 있는 힘껏 빨리 감으세요."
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
        case .webfoot: SizeClass.ladder([("잔챙이", 0), ("중간", 0.12), ("왕주꾸미", 0.22)])
        case .rockfish: SizeClass.ladder([("젓볼락", 0), ("중간", 0.12), ("왕사미", 0.25)])
        case .blackRockfish: SizeClass.ladder([("애럭", 0), ("중간", 0.5), ("개우럭", 1.2)])
        case .flounder: SizeClass.ladder([("깻잎", 0), ("중간", 1.0), ("대광어", 2.2)])
        case .seaBass: SizeClass.ladder([("깔다구", 0), ("중간", 1.4), ("따오기", 3.0)])
        case .scad: SizeClass.ladder([("메가리", 0), ("중간", 0.12), ("왕전갱이", 0.25)])
        case .mackerel: SizeClass.ladder([("고도리", 0), ("중간", 0.3), ("왕고등어", 0.6)])
        case .blackBream: SizeClass.ladder([("살감성돔", 0), ("중간", 0.8), ("오짜", 1.8)])
        case .redBream: SizeClass.ladder([("상사리", 0), ("중간", 1.5), ("대물", 3.0)])
        case .hairtail: SizeClass.ladder([("풀치", 0), ("세 지", 0.35), ("네 지", 0.7)])
        case .kingMackerel: SizeClass.ladder([("고시", 0), ("중간", 1.3), ("대삼치", 2.5)])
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
                   heft: 0.42, kick: 0.15, rest: 1.5, armStrength: 1.6, rise: 0.2, jerkShy: true)
        case .swordtip:
            Habits(weights: 0.1...0.8, rarity: 2, wariness: 0.18, height: 3...13, speed: 1.8, jerkAppeal: 0.9,
                   heft: 0.2, kick: 0.7, rest: 0.8, armStrength: 0.75, rise: 0.3, egiSize: 2.5)
        case .flying:
            Habits(weights: 0.1...0.6, rarity: 1.6, wariness: 0.1, height: 2...9, speed: 2.4, jerkAppeal: 1.2,
                   punches: false, kick: 1.3, rest: 0.65, rise: 0.3, egiSize: 2.5)
        case .webfoot:
            Habits(weights: 0.06...0.35, rarity: 1.6, wariness: 0.1, height: 0.1...0.2, speed: 0.6,
                   jerkAppeal: 0.3, dragAppeal: 0.18, bottomDweller: true, punches: false,
                   heft: 0.6, kick: 0.15, rest: 1.5, armStrength: 1.2, rise: 0.2, egiSize: 2, jerkShy: true)
        case .rockfish:
            Habits(weights: 0.05...0.4, rarity: 1.7, wariness: 0.14, height: 0.8...3, speed: 1.5, jerkAppeal: 0.6, swimAppeal: 0.16,
                   punches: false, kick: 0.9, rest: 0.8, armStrength: 0.75, egiSize: 1.7, takes: [.worm], pace: 0.4...1.8)
        case .blackRockfish:
            Habits(weights: 0.2...2, rarity: 2, wariness: 0.16, height: 0.1...0.5, speed: 1.2, jerkAppeal: 0.8, dragAppeal: 0.15,
                   bottomDweller: true, punches: false, heft: 0.3, kick: 0.55, armStrength: 1.2, egiSize: 2.6, takes: [.worm, .jig])
        case .flounder:
            Habits(weights: 0.4...4, rarity: 2.2, wariness: 0.15, height: 0.1...0.2, speed: 1.6, jerkAppeal: 0.7, dragAppeal: 0.24,
                   bottomDweller: true, punches: false, heft: 0.24, kick: 0.36, rest: 1.35, rise: 0.2, egiSize: 3.7, takes: [.worm])
        case .seaBass:
            Habits(weights: 0.5...5, rarity: 2.2, wariness: 0.24, height: 1...3.5, speed: 3, jerkAppeal: 0.3, swimAppeal: 0.17,
                   punches: false, heft: 0.16, kick: 0.46, rest: 0.8, rise: 0.4, egiSize: 3.7, takes: [.minnow], pace: 1.2...3.2)
        case .scad:
            Habits(weights: 0.05...0.4, rarity: 1.7, wariness: 0.1, height: 1.2...5, speed: 2.2, jerkAppeal: 0.85, swimAppeal: 0.135,
                   punches: false, kick: 1.1, rest: 0.6, armStrength: 0.7, rise: 0.3, egiSize: 1.8, takes: [.worm, .jig], pace: 0.4...2.3)
        case .mackerel:
            Habits(weights: 0.15...0.9, rarity: 1.7, wariness: 0.1, height: 2...7, speed: 3, jerkAppeal: 0.9, swimAppeal: 0.145,
                   punches: false, kick: 1.3, rest: 0.5, rise: 0.3, egiSize: 2.1, takes: [.jig], pace: 1.9...4)
        case .blackBream:
            Habits(weights: 0.3...2.8, rarity: 2.1, wariness: 0.27, height: 0.1...0.6, speed: 1.4, jerkAppeal: 0.35, dragAppeal: 0.22,
                   bottomDweller: true, punches: false, heft: 0.24, kick: 0.66, rest: 0.9, egiSize: 2.6, takes: [.worm], jerkShy: true)
        case .redBream:
            Habits(weights: 0.4...5, rarity: 2, wariness: 0.26, height: 0.5...4, speed: 2, jerkAppeal: 0.4, swimAppeal: 0.17,
                   punches: false, heft: 0.2, kick: 0.48, rest: 0.9, rise: 0.4, egiSize: 3.3, takes: [.tairaba, .jig], pace: 0.5...1.9, jerkShy: true)
        case .hairtail:
            Habits(weights: 0.15...1.2, rarity: 1.9, wariness: 0.18, height: 5...15, speed: 2, jerkAppeal: 0.9, swimAppeal: 0.12,
                   punches: false, heft: 0.3, kick: 0.6, armStrength: 0.9, rise: 0.35, egiSize: 3.3, takes: [.jig], pace: 0.4...2.6)
        case .kingMackerel:
            Habits(weights: 0.5...4, rarity: 2, wariness: 0.16, height: 4...13, speed: 4.5, jerkAppeal: 0.6, swimAppeal: 0.2,
                   punches: false, heft: 0.16, kick: 0.52, rest: 0.6, rise: 0.45, egiSize: 2.9, takes: [.jig, .minnow], pace: 2.7...4)
        }
    }
}

/// How a bite comes up the line. Each kind takes a lure in its own way, and is hooked in its own.
enum Take: CaseIterable {
    case hold       // squid: no knock, only weight sliding onto the line
    case sit        // cuttlefish, webfoot, octopus: it sits down on it, and the line slowly grows heavy
    case peck       // flounder, black rockfish: it pecks first and then takes it; struck on the pecks it is gone
    case rattle     // scad, rockfish, mackerel: a quick rattle, soon over
    case slam       // sea bass, king mackerel: one blow, the rod pulled down
    case tug        // black bream: a knock, a wait, and then it goes off with it
    case wind       // red bream: taps on a lure being wound; wound on, it hooks itself, and struck it is gone
    case slack      // hairtail: it takes it going down and swims up, and the line goes light

    /// Seconds it only touches the lure before it has it. A strike then pulls the lure away from it.
    var prelude: Double { self == .peck ? 0.9 : self == .tug ? 0.55 : 0 }
    /// How long it holds on, against a squid.
    var patience: Double {
        switch self {
        case .hold, .peck: 1
        case .sit: 1.5
        case .rattle: 0.55
        case .slam: 0.7
        case .tug: 0.9
        case .wind: 1.3
        case .slack: 0.65
        }
    }
    /// What it feels like and what to do, in a line.
    var sign: String {
        switch self {
        case .hold: "입질: 톡 하는 느낌 없이 묵직해져요. 바로 채세요"
        case .sit: "입질: 올라타서 천천히 무거워져요. 느긋하게 크게 채세요"
        case .peck: "입질: 토독토독 쪼다가 쭉 가져가요. 쪼는 동안은 참고, 가져갈 때 채세요"
        case .rattle: "입질: 토도독 짧게 떨어요. 금방 뱉으니 바로 채세요"
        case .slam: "입질: 쾅 하고 한 번에 가져가요. 곧바로 채세요"
        case .tug: "입질: 툭 건드리고 잠깐 뒤에 끌고 가요. 끌고 갈 때 채세요"
        case .wind: "입질: 감는 중에 톡톡 쳐요. 채지 말고 같은 속도로 계속 감으세요"
        case .slack: "입질: 가라앉다가 줄이 갑자기 가벼워져요. 그때 바로 채세요"
        }
    }
}

extension Species {
    var take: Take {
        switch self {
        case .bigfin, .swordtip, .flying: .hold
        case .cuttlefish, .webfoot, .octopus: .sit
        case .flounder, .blackRockfish: .peck
        case .rockfish, .scad, .mackerel: .rattle
        case .seaBass, .kingMackerel: .slam
        case .blackBream: .tug
        case .redBream: .wind
        case .hairtail: .slack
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
    var swimAppeal = 0.0            // interest per second, in a lure wound through open water; it takes it on the move
    var bottomDweller = false       // never rises after the egi; takes it where it lies
    var punches = true              // tests the egi with its long arms before it takes hold
    var clings = false              // holds on to the bottom once hooked, until it is leaned on long enough
    var heft = 0.25                 // the steady part of its pull, against its weight
    var kick = 1.0                  // how hard its jets are
    var rest = 1.0                  // how long it waits between them
    var armStrength = 1.0           // how much pull its arms stand
    var rise = 0.25                 // m/s it comes up in the fight
    var egiSize = 3.5               // the size it takes most readily
    var takes: Set<Lure> = [.egi]
    var pace: ClosedRange<Double>? = nil    // turns of the handle a second it will chase a wound lure at; any, if nothing
    var jerkShy = false             // a lure snatched away near it puts it off: it wants it crawling or wound, and steady

    func liking(_ egi: Egi) -> Double { 1 - 0.28 * abs(egi.size - egiSize) }
}
