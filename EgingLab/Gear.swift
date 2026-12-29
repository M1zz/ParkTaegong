import Foundation

extension String {
    /// This text in the player's language. Gear data and the simulation speak Korean; screens translate.
    var localized: String { String(localized: String.LocalizationValue(self)) }
}

// MARK: - Conditions

enum Light: String, CaseIterable, Identifiable {
    case day, dusk, night
    var id: String { rawValue }
    var label: String {
        switch self {
        case .day: return "낮"
        case .dusk: return "해질녘"
        case .night: return "밤"
        }
    }
}

extension Light {
    /// The hour this light stands for, the picture of it, and what comes after.
    var hour: Double { self == .day ? 14 : (self == .dusk ? 18.5 : 23) }
    var clock: String { self == .day ? "14:00" : (self == .dusk ? "18:30" : "23:00") }
    var symbol: String { self == .day ? "sun.max.fill" : (self == .dusk ? "sunset.fill" : "moon.stars.fill") }
}

enum Water: String, CaseIterable, Identifiable {
    case clear, stained
    var id: String { rawValue }
    var label: String {
        switch self {
        case .clear: return "맑은 물"
        case .stained: return "탁한 물"
        }
    }
}

// MARK: - Gear models
// Every name is made up for this game, and every pattern is drawn by `EgiPaint`. Nothing copies a product on sale.

struct RGB: Hashable {
    let r: Double
    let g: Double
    let b: Double
}

/// What is tied to the end of the line. Squid take an egi; each fish has its own taste.
enum Lure: String, CaseIterable {
    case egi, worm, jig, minnow, tairaba
    var label: String {
        switch self {
        case .egi: "에기"
        case .worm: "웜"
        case .jig: "메탈지그"
        case .minnow: "미노우"
        case .tairaba: "타이라바"
        }
    }
}

struct Egi: Identifiable, Equatable {
    var kind = Lure.egi
    var id: String
    var name: String
    var size: Double            // "ho" size, e.g. 3.5: about 3 cm of length for each
    var typeLabel: String       // Normal / Shallow / Deep
    var weight: Double          // grams
    var secondsPerMeter: Double // sink time per meter (higher = slower fall)
    var dart: Double            // 0...1, how wide it darts on a jerk
    var rattle: Bool
    var castFactor: Double      // relative casting distance
    var flash: Double           // 0...1, appeal in bright, clear water
    var silhouette: Double      // 0...1, appeal in low light or stained water
    var glow: Double            // 0...1, appeal at night
    var body: RGB
    var colorLabel: String
    var belly = RGB(r: 0.96, g: 0.94, b: 0.88)
    var pattern = Pattern.bars
    var legs = false            // soft legs under the belly, as shrimp and crab lures wear
    var tune = 0.0              // -1 lighter sinker ... 1 heavier
    var price = 0               // won in the shop; nothing for what everyone has

    enum Pattern { case plain, bars, waves, dots, scales, head, bands, shine }

    /// How hard it hits the water, 1 being forty grams of lead: a worm of three grams only dimples it.
    var splash: Double { min(1.5, max(0.15, pow(weight / 40, 0.8))) }
    /// What a set of shrimp legs costs, to tie under an egi that came without.
    static let legsPrice = 3_000
    /// Whether legs can be bought for it: an egi that has none.
    var takesLegs: Bool { kind == .egi && !(GearCatalog.egis.first { $0.id == id }?.legs ?? legs) }
    /// With legs tied on: they drag in the water, so it falls slower and shows more of itself, and flies a little less far.
    func legged() -> Egi {
        guard !legs else { return self }
        var egi = self
        egi.legs = true
        egi.secondsPerMeter = secondsPerMeter * 1.08
        egi.silhouette = min(1, silhouette + 0.1)
        egi.castFactor = castFactor * 0.98
        return egi
    }

    /// Sinker tuning: lead added falls faster and casts farther but darts less; lead shaved off does the reverse.
    func tuned(_ tune: Double) -> Egi {
        var egi = self
        egi.tune = tune
        egi.weight = weight + 2.5 * tune
        egi.secondsPerMeter = secondsPerMeter * (1 - 0.25 * tune)
        egi.castFactor = castFactor * (1 + 0.04 * tune)
        egi.dart = min(1, dart * (1 - 0.15 * tune))
        return egi
    }

    /// Visual appeal (0...1) of this egi under the given conditions.
    func appeal(light: Light, water: Water) -> Double {
        var value: Double
        switch light {
        case .day: value = flash * 0.7 + silhouette * 0.3
        case .dusk: value = silhouette * 0.7 + flash * 0.3
        case .night: value = max(glow, silhouette * 0.5)
        }
        if water == .stained {
            value = value * 0.6 + silhouette * 0.3 + (rattle ? 0.1 : 0)
        }
        return min(1, max(0, value))
    }

    var specText: String {
        let rattleText = rattle ? " · 래틀".localized : ""
        if kind != .egi { return String(format: "%@ %.0fcm · %.0fg · %.1f초/m%@".localized, kind.label.localized, size * 3, weight, secondsPerMeter, rattleText) }
        return String(format: "%.1f호 %@ · %.0fg · %.1f초/m%@".localized, size, typeLabel.localized, weight, secondsPerMeter, rattleText)
    }
}

enum RodAction: String {
    case fast, regular
    var label: String { (self == .fast ? "패스트" : "레귤러").localized }
}

struct Rod: Identifiable, Equatable {
    var id: String
    var name: String
    var lengthMeters: Double
    var action: RodAction
    var sensitivity: Double // 0...1, how much of the underwater signal reaches the hand
    var jerkPower: Double   // lift per jerk multiplier
    var castFactor: Double
    var finish = RGB(r: 0.08, g: 0.36, b: 0.46)
    var tune = 0.0          // -1 a stouter tip ... 1 a finer one
    var price = 0

    /// How stout it is, as its name ends: UL 0, L 1, ML 2, M 3, MH 4, H 5. A boat rod, marked B, is as stout as an MH.
    var power: Int {
        let mark = String(name.reversed().prefix { $0.isLetter }.reversed())
        return ["UL": 0, "L": 1, "ML": 2, "M": 3, "MH": 4, "H": 5, "B": 4][mark] ?? 3
    }
    /// What it is made for, which shows in how it is built.
    enum Make { case lightGame, shore, surf, boat }
    var make: Make { lengthMeters < 2.1 ? .boat : lengthMeters >= 2.85 ? .surf : power <= 1 ? .lightGame : .shore }
    /// A number of its own out of its name, the same every launch, to draw its trim by.
    var cut: Int { id.unicodeScalars.reduce(7) { ($0 &* 31 &+ Int($1.value)) % 9973 } }

    /// Tip tuning: a finer tip carries more to the hand and moves the egi less; a stouter one the reverse.
    func tuned(_ tune: Double) -> Rod {
        var rod = self
        rod.tune = tune
        rod.sensitivity = min(1, sensitivity + 0.08 * tune)
        rod.jerkPower = jerkPower * (1 - 0.1 * tune)
        return rod
    }

    var specText: String {
        String(format: "%.2fm · %@ · 감도 %.0f".localized, lengthMeters, action.label, sensitivity * 100)
    }

    /// How well it is made, by what it costs: 0 a first rod, 1 a good one, 2 the best there is. It is not a number
    /// to compare but a different thing in the hand: what it is built of, how its tip settles, how its guides treat the line.
    var grade: Int { price >= 190_000 ? 2 : price >= 110_000 ? 1 : 0 }
    /// What it is built of, as anyone would see picking it up.
    var build: [String] {
        switch grade {
        case 0: ["유리 섞인 굵은 블랭크", "스테인리스 양발 가이드 6개", "통 EVA 손잡이"]
        case 1: ["카본 블랭크", "SiC 가이드 8개", "분리형 코르크 손잡이"]
        default: ["칠하지 않은 고탄성 카본에 X 랩", "티타늄 외발 가이드 10개", "속이 빈 카본 통 손잡이"]
        }
    }
    /// What that does on the water.
    var manner: String {
        switch grade {
        case 0: "채고 나면 초릿대가 한참 출렁여 그동안 입질이 묻혀요. 바람 불면 줄이 가이드에 감겨 덜 날아가요"
        case 1: "초릿대가 금방 멎어요. 줄이 가이드에 감기는 일이 드물어요"
        default: "채는 즉시 초릿대가 멎어 바로 다음 입질이 읽혀요. 줄이 가이드에 감기지 않아요"
        }
    }
    /// Seconds its tip goes on shaking after a jerk, with what is felt through it drowned meanwhile.
    var ringing: Double { [0.8, 0.4, 0.12][grade] }
    /// The chance in a hundred that a throw into a wind wraps the line round a guide.
    var snarl: Int { [14, 4, 0][grade] }
}

/// A handle to put on a reel in place of the one it came with. What is gained one way is paid for another: a long
/// arm is a longer lever and a wider circle, a short one the reverse, and two knobs balance each other.
struct Handle: Identifiable, Hashable {
    var id: String
    var name: String
    var wind = 1.0      // how fast it turns for the same hand
    var power = 1.0     // how much of the hand gets through to a fish that pulls
    var grit = 1.0      // how much of the gears' roughness comes up through it
    var price = 0
    var note: String

    static let stock = Handle(id: "handle-stock", name: "순정 핸들", note: "릴에 달려 나온 그대로예요")
    static let all = [
        stock,
        Handle(id: "handle-long", name: "롱 파워 핸들", wind: 0.88, power: 1.18, price: 32_000,
               note: "긴 팔과 둥근 노브. 큰 놈을 감아 들이는 힘이 세지고, 그만큼 느리게 돌아요"),
        Handle(id: "handle-short", name: "쇼트 라이트 핸들", wind: 1.12, power: 0.9, price: 28_000,
               note: "짧은 팔과 코르크 노브. 빨리 돌아 빠른 고기를 따라가고, 큰 놈에게는 힘이 달려요"),
        Handle(id: "handle-double", name: "카본 더블 핸들", wind: 1.0, power: 1.06, grit: 0.4, price: 54_000,
               note: "노브 둘이 서로 균형을 잡아요. 기어의 걸림이 손에 덜 오고 감는 속도가 고르게 나와요"),
    ]
}

struct Reel: Identifiable, Hashable {
    var id: String
    var name: String
    var gearRatio: Double
    var retrievePerTurn: Double // meters of line per handle turn
    var dragSmoothness: Double  // 0...1, how well the drag absorbs surges
    var maxDrag: Double         // kg
    var finish = RGB(r: 0.1, g: 0.65, b: 0.7)
    var shell = RGB(r: 0.8, g: 0.8, b: 0.8)
    var tune = 0.0              // -1 harder drag washers ... 1 softer
    var price = 0
    var handle = Handle.stock   // what is drawn on it; the game asks the angler's tackle which one is fitted

    /// Its size, as its name says: 1000 the smallest, 5000 the largest.
    var size: Int { Int(name.split(separator: " ").last?.prefix { $0.isNumber } ?? "") ?? 2500 }
    var cut: Int { id.unicodeScalars.reduce(7) { ($0 &* 31 &+ Int($1.value)) % 9973 } }

    /// Drag tuning: soft washers give line smoothly but hold less; hard ones hold more and grab.
    func tuned(_ tune: Double) -> Reel {
        var reel = self
        reel.tune = tune
        reel.dragSmoothness = min(1, max(0, dragSmoothness + 0.1 * tune))
        reel.maxDrag = maxDrag * (1 - 0.15 * tune)
        return reel
    }

    var specText: String {
        String(format: "기어비 %.1f · %.0fcm/회전 · 최대 드랙 %.1fkg".localized, gearRatio, retrievePerTurn * 100, maxDrag)
    }

    /// How well it is made, by what it costs: 0 a first reel, 1 a good one, 2 the best there is.
    var grade: Int { price >= 200_000 ? 2 : price >= 100_000 ? 1 : 0 }
    var build: [String] {
        switch grade {
        case 0: ["나사로 조인 수지 몸체", "주물 기어 · 베어링 3개", "접이식 핸들과 굵은 베일"]
        case 1: ["알루미늄 몸체", "절삭 기어 · 베어링 6개", "알루미늄 핸들"]
        default: ["한 덩이로 깎은 몸체와 나사 없는 옆판", "정밀 절삭 기어 · 베어링 10개", "구멍 뚫은 얕은 스풀 · 가벼운 비대칭 로터"]
        }
    }
    var manner: String {
        switch grade {
        case 0: "감으면 기어가 드르륵 손에 걸려요. 큰 놈이 걸리면 몸체가 휘어 감는 힘이 새요"
        case 1: "매끄럽게 감겨요. 힘을 받아도 덜 휘어요"
        default: "감는 것이 느껴지지 않을 만큼 조용해서 줄 끝의 작은 떨림만 손에 남아요. 큰 놈에도 힘이 새지 않아요"
        }
    }
    /// How much the gears are felt in the handle, drowning what comes up the line.
    var grit: Double { [1, 0.35, 0][grade] }
    /// How much of the hand's winding reaches the spool with a fish on: a body that flexes wastes it.
    var stiffness: Double { [0.82, 0.93, 1][grade] }
}

struct Line: Identifiable, Equatable {
    var id: String
    var name: String
    var pe: Double            // PE "ho" rating
    var strength: Double      // kg
    var sensitivity: Double   // multiplier on rod sensitivity
    var castFactor: Double
    var sinkFactor: Double    // thicker line slows the fall
    var snagRecovery: Double  // chance to pull free from a snag
    var faint = false         // the color of water, so a thick one is not seen either
    var dye = RGB(r: 0.6, g: 0.95, b: 0.3)
    var tune = 0.0            // -1 a finer leader ... 1 a heavier one
    var price = 0

    /// Leader tuning: a heavier leader is stronger and pulls free of snags, but dulls the line and the cast.
    func tuned(_ tune: Double) -> Line {
        var line = self
        line.tune = tune
        line.strength = strength * (1 + 0.15 * tune)
        line.snagRecovery = min(1, max(0, snagRecovery + 0.1 * tune))
        line.sensitivity = sensitivity * (1 - 0.06 * tune)
        line.castFactor = castFactor * (1 - 0.03 * tune)
        return line
    }

    var specText: String {
        String(format: "PE %.1f호 · %.1fkg".localized, pe, strength)
    }
}

// MARK: - The rest of the bag

/// What is not on the rod but helps all the same. Once owned it is always along; what is thrown in the sea is used up.
struct Extra: Identifiable, Equatable {
    var id: String
    var name: String
    var effect: String
    var isUsedUp = false
    var tint = RGB(r: 0.2, g: 0.6, b: 0.7)
    var price = 0
}

// MARK: - Catalog

enum GearCatalog {
    /// The one lure that never runs out, so that nobody is left without.
    static let endless = "tg35n-orange"
    /// The rod that is not sold: it is given for what the notebooks hold.
    static let prize = "taegong-88m"
    /// The charm that puts the one that got away back on the line.
    static let rematch = "rematch"

    static let kits: [Extra] = [
        Extra(id: "net-short", name: "작은 뜰채", effect: "발밑 3.5m에서 건져 올립니다", tint: RGB(r: 0.2, g: 0.6, b: 0.7), price: 35_000),
        Extra(id: "net-long", name: "긴 뜰채", effect: "발밑 5m에서 건져 올립니다", tint: RGB(r: 0.85, g: 0.35, b: 0.2), price: 98_000),
        Extra(id: "lamp", name: "집어등", effect: "밤에 먹이가 가까이 모이고, 어떤 색이든 보입니다", tint: RGB(r: 0.3, g: 0.95, b: 0.75), price: 78_000),
        Extra(id: "box-small", name: "아이스박스", effect: "싱싱해서 5% 더 받습니다", tint: RGB(r: 0.25, g: 0.5, b: 0.8), price: 42_000),
        Extra(id: "box-large", name: "큰 아이스박스", effect: "얼음이 넉넉해 12% 더 받습니다", tint: RGB(r: 0.92, g: 0.93, b: 0.95), price: 130_000),
        Extra(id: "chum", name: "밑밥", effect: "뿌리면 먹이가 가까이 모이고 경계가 풀립니다", isUsedUp: true, tint: RGB(r: 0.62, g: 0.42, b: 0.28), price: 5_000),
        Extra(id: rematch, name: "재도전 부적", effect: "놓친 순간 같은 녀석과 한 번 더 겨룹니다", isUsedUp: true, tint: RGB(r: 0.86, g: 0.2, b: 0.24), price: 15_000)
    ]

    static let egis: [Egi] = [
        Egi(id: "tg35n-sardine", name: "물비늘 3.5", size: 3.5, typeLabel: "노멀", weight: 20,
            secondsPerMeter: 3.2, dart: 0.6, rattle: false, castFactor: 1.0,
            flash: 0.9, silhouette: 0.35, glow: 0.1,
            body: RGB(r: 0.4, g: 0.66, b: 0.82), colorLabel: "내추럴 정어리",
            belly: RGB(r: 0.95, g: 0.96, b: 0.97), pattern: .waves),
        Egi(id: "tg35n-orange", name: "물비늘 3.5", size: 3.5, typeLabel: "노멀", weight: 20,
            secondsPerMeter: 3.2, dart: 0.6, rattle: false, castFactor: 1.0,
            flash: 0.55, silhouette: 0.8, glow: 0.2,
            body: RGB(r: 0.98, g: 0.5, b: 0.12), colorLabel: "오렌지 / 금테이프",
            belly: RGB(r: 1, g: 0.84, b: 0.48), pattern: .bars),
        Egi(id: "tg35s-pink", name: "물비늘 3.5 섈로우", size: 3.5, typeLabel: "섈로우", weight: 18.5,
            secondsPerMeter: 6.0, dart: 0.55, rattle: false, castFactor: 0.97,
            flash: 0.6, silhouette: 0.75, glow: 0.25,
            body: RGB(r: 0.98, g: 0.4, b: 0.62), colorLabel: "핑크 / 무지개테이프",
            belly: RGB(r: 1, g: 0.89, b: 0.94), pattern: .bars),
        Egi(id: "tg35d-purple", name: "물비늘 3.5 딥", size: 3.5, typeLabel: "딥", weight: 24,
            secondsPerMeter: 2.2, dart: 0.5, rattle: false, castFactor: 1.05,
            flash: 0.4, silhouette: 0.9, glow: 0.3,
            body: RGB(r: 0.45, g: 0.24, b: 0.68), colorLabel: "퍼플 / 홍테이프",
            belly: RGB(r: 0.88, g: 0.35, b: 0.42), pattern: .bars),
        Egi(id: "nr35n-glow", name: "밤여울 3.5", size: 3.5, typeLabel: "노멀", weight: 20,
            secondsPerMeter: 3.2, dart: 0.55, rattle: false, castFactor: 1.0,
            flash: 0.3, silhouette: 0.5, glow: 0.95,
            body: RGB(r: 0.72, g: 0.95, b: 0.68), colorLabel: "풀 야광",
            belly: RGB(r: 0.95, g: 1, b: 0.91), pattern: .plain),
        Egi(id: "rj35n-olive", name: "달그락 3.5", size: 3.5, typeLabel: "노멀", weight: 21,
            secondsPerMeter: 3.0, dart: 0.5, rattle: true, castFactor: 1.0,
            flash: 0.5, silhouette: 0.7, glow: 0.2,
            body: RGB(r: 0.42, g: 0.47, b: 0.2), colorLabel: "올리브 / 홍테이프",
            belly: RGB(r: 0.85, g: 0.41, b: 0.35), pattern: .dots),
        Egi(id: "df30n-brown", name: "쏜살 3.0", size: 3.0, typeLabel: "노멀", weight: 15,
            secondsPerMeter: 3.5, dart: 0.95, rattle: false, castFactor: 0.88,
            flash: 0.65, silhouette: 0.65, glow: 0.15,
            body: RGB(r: 0.5, g: 0.32, b: 0.17), colorLabel: "브라운 / 금테이프",
            belly: RGB(r: 0.92, g: 0.76, b: 0.42), pattern: .bars),
        Egi(id: "tg25s-keimura", name: "물비늘 2.5 섈로우", size: 2.5, typeLabel: "섈로우", weight: 10,
            secondsPerMeter: 5.5, dart: 0.7, rattle: false, castFactor: 0.75,
            flash: 0.95, silhouette: 0.3, glow: 0.1,
            body: RGB(r: 0.78, g: 0.84, b: 0.96), colorLabel: "클리어 케이무라",
            belly: RGB(r: 1, g: 1, b: 1), pattern: .scales),
        // From the shop.
        Egi(id: "sp20s-shrimp", name: "꼬마새우 2.0", size: 2.0, typeLabel: "섈로우", weight: 6.5,
            secondsPerMeter: 6.0, dart: 0.75, rattle: false, castFactor: 0.7,
            flash: 0.75, silhouette: 0.55, glow: 0.35,
            body: RGB(r: 0.95, g: 0.65, b: 0.55), colorLabel: "새우살색",
            belly: RGB(r: 1, g: 0.94, b: 0.89), pattern: .bands, legs: true, price: 9_000),
        Egi(id: "ml25n-silver", name: "은멸치 2.5", size: 2.5, typeLabel: "노멀", weight: 11.5,
            secondsPerMeter: 3.8, dart: 0.8, rattle: false, castFactor: 0.84,
            flash: 1.0, silhouette: 0.5, glow: 0.15,
            body: RGB(r: 0.44, g: 0.56, b: 0.65), colorLabel: "은빛 멸치",
            belly: RGB(r: 1, g: 1, b: 1), pattern: .shine, price: 12_000),
        Egi(id: "nr25s-glow", name: "밤여울 2.5 섈로우", size: 2.5, typeLabel: "섈로우", weight: 11,
            secondsPerMeter: 5.0, dart: 0.75, rattle: false, castFactor: 0.82,
            flash: 0.4, silhouette: 0.45, glow: 1,
            body: RGB(r: 0.56, g: 0.94, b: 0.89), colorLabel: "블루 야광",
            belly: RGB(r: 0.91, g: 1, b: 0.99), pattern: .plain, price: 14_000),
        Egi(id: "rh30n-white", name: "붉은머리 3.0", size: 3.0, typeLabel: "노멀", weight: 15.5,
            secondsPerMeter: 3.3, dart: 0.7, rattle: false, castFactor: 0.92,
            flash: 0.6, silhouette: 0.85, glow: 0.3,
            body: RGB(r: 0.96, g: 0.95, b: 0.92), colorLabel: "흰 몸 / 붉은 머리",
            belly: RGB(r: 1, g: 1, b: 1), pattern: .head, price: 14_000),
        Egi(id: "nr25n-ember", name: "불씨 2.5", size: 2.5, typeLabel: "노멀", weight: 13,
            secondsPerMeter: 3.0, dart: 0.85, rattle: false, castFactor: 0.9,
            flash: 0.35, silhouette: 0.6, glow: 0.95,
            body: RGB(r: 1, g: 0.42, b: 0.24), colorLabel: "불씨 야광",
            belly: RGB(r: 1, g: 0.85, b: 0.63), pattern: .dots, price: 16_000),
        Egi(id: "sw30d-sand", name: "모래걸음 3.0", size: 3.0, typeLabel: "딥", weight: 19,
            secondsPerMeter: 2.5, dart: 0.5, rattle: false, castFactor: 0.97,
            flash: 0.8, silhouette: 0.85, glow: 0.2,
            body: RGB(r: 0.72, g: 0.58, b: 0.35), colorLabel: "모래무늬",
            belly: RGB(r: 0.95, g: 0.89, b: 0.75), pattern: .scales, legs: true, price: 16_000),
        Egi(id: "nr30d-glow", name: "밤여울 3.0 딥", size: 3.0, typeLabel: "딥", weight: 19,
            secondsPerMeter: 2.4, dart: 0.55, rattle: true, castFactor: 0.97,
            flash: 0.45, silhouette: 0.85, glow: 0.95,
            body: RGB(r: 0.95, g: 0.35, b: 0.3), colorLabel: "레드 야광",
            belly: RGB(r: 1, g: 0.82, b: 0.75), pattern: .bands, price: 18_000),
        Egi(id: "mw35d-mud", name: "흙탕물 3.5", size: 3.5, typeLabel: "딥", weight: 25,
            secondsPerMeter: 2.1, dart: 0.5, rattle: true, castFactor: 1.06,
            flash: 0.35, silhouette: 1, glow: 0.35,
            body: RGB(r: 0.23, g: 0.16, b: 0.37), colorLabel: "검보라 / 홍테이프",
            belly: RGB(r: 0.85, g: 0.2, b: 0.29), pattern: .bars, price: 18_000),
        Egi(id: "sb30s-drift", name: "느린숨 3.0", size: 3.0, typeLabel: "섈로우", weight: 14.5,
            secondsPerMeter: 6.8, dart: 0.8, rattle: false, castFactor: 0.9,
            flash: 0.75, silhouette: 0.8, glow: 0.3,
            body: RGB(r: 0.55, g: 0.79, b: 0.63), colorLabel: "연두 / 은테이프",
            belly: RGB(r: 0.96, g: 1, b: 0.91), pattern: .waves, price: 19_000),
        Egi(id: "cw35d-crab", name: "게걸음 3.5", size: 3.5, typeLabel: "딥", weight: 27,
            secondsPerMeter: 1.9, dart: 0.45, rattle: true, castFactor: 1.02,
            flash: 0.75, silhouette: 0.95, glow: 0.4,
            body: RGB(r: 0.78, g: 0.31, b: 0.16), colorLabel: "꽃게무늬",
            belly: RGB(r: 0.96, g: 0.85, b: 0.66), pattern: .dots, legs: true, price: 20_000),
        Egi(id: "jk35n-scad", name: "전갱이결 3.5", size: 3.5, typeLabel: "노멀", weight: 20.5,
            secondsPerMeter: 3.1, dart: 0.75, rattle: false, castFactor: 1.03,
            flash: 1, silhouette: 0.6, glow: 0.15,
            body: RGB(r: 0.36, g: 0.5, b: 0.29), colorLabel: "전갱이 등무늬",
            belly: RGB(r: 0.97, g: 0.91, b: 0.66), pattern: .shine, price: 21_000),
        Egi(id: "ab35x-black", name: "깊은골 3.5", size: 3.5, typeLabel: "딥", weight: 30,
            secondsPerMeter: 1.6, dart: 0.5, rattle: true, castFactor: 1.12,
            flash: 0.5, silhouette: 1, glow: 0.5,
            body: RGB(r: 0.2, g: 0.19, b: 0.25), colorLabel: "블랙 / 금테이프",
            belly: RGB(r: 0.89, g: 0.71, b: 0.3), pattern: .bars, price: 22_000),
        Egi(id: "bw40n-mackerel", name: "큰물 4.0", size: 4.0, typeLabel: "노멀", weight: 27,
            secondsPerMeter: 2.9, dart: 0.65, rattle: false, castFactor: 1.13,
            flash: 0.95, silhouette: 0.85, glow: 0.25,
            body: RGB(r: 0.18, g: 0.44, b: 0.63), colorLabel: "고등어 물결",
            belly: RGB(r: 0.95, g: 0.97, b: 0.98), pattern: .waves, price: 26_000),
        Egi(id: "pr35s-aurora", name: "무지개결 3.5", size: 3.5, typeLabel: "섈로우", weight: 19.5,
            secondsPerMeter: 5.0, dart: 0.95, rattle: false, castFactor: 1.03,
            flash: 1, silhouette: 0.9, glow: 0.4,
            body: RGB(r: 0.72, g: 0.65, b: 0.96), colorLabel: "오로라 홀로그램",
            belly: RGB(r: 1, g: 0.9, b: 0.97), pattern: .shine, price: 38_000),
        Egi(id: "bb18d-bulb", name: "알전구 1.8", size: 1.8, typeLabel: "딥", weight: 12,
            secondsPerMeter: 2.4, dart: 0.4, rattle: false, castFactor: 0.82,
            flash: 0.95, silhouette: 0.85, glow: 0.5,
            body: RGB(r: 0.98, g: 0.82, b: 0.2), colorLabel: "노랑 / 빨간 점",
            belly: RGB(r: 1, g: 0.95, b: 0.7), pattern: .dots, price: 7_000),
        Egi(id: "wm30n-melon", name: "한여름 3.0", size: 3.0, typeLabel: "노멀", weight: 16,
            secondsPerMeter: 3.4, dart: 0.85, rattle: false, castFactor: 0.94,
            flash: 0.9, silhouette: 0.85, glow: 0.2,
            body: RGB(r: 0.2, g: 0.55, b: 0.25), colorLabel: "수박 줄무늬",
            belly: RGB(r: 0.98, g: 0.35, b: 0.35), pattern: .bands, price: 17_000),
        Egi(id: "ss35s-sunset", name: "노을 3.5 섈로우", size: 3.5, typeLabel: "섈로우", weight: 19,
            secondsPerMeter: 6.5, dart: 0.75, rattle: false, castFactor: 0.99,
            flash: 0.65, silhouette: 0.95, glow: 0.3,
            body: RGB(r: 0.95, g: 0.35, b: 0.25), colorLabel: "노을빛 / 금테이프",
            belly: RGB(r: 1, g: 0.75, b: 0.4), pattern: .waves, price: 24_000),
        Egi(id: "dp40x-abyss", name: "깊은골 4.0", size: 4.0, typeLabel: "딥", weight: 40,
            secondsPerMeter: 1.4, dart: 0.55, rattle: true, castFactor: 1.15,
            flash: 0.9, silhouette: 0.95, glow: 0.6,
            body: RGB(r: 0.5, g: 0.12, b: 0.2), colorLabel: "검붉은 새우",
            belly: RGB(r: 0.95, g: 0.6, b: 0.4), pattern: .bands, price: 29_000),
        // For fish. Two worms and a jig come with the game.
        Egi(kind: .worm, id: "wr15-shrimp", name: "잔새우 웜", size: 1.7, typeLabel: "섈로우", weight: 3,
            secondsPerMeter: 4.6, dart: 0.5, rattle: false, castFactor: 0.78,
            flash: 0.7, silhouette: 0.55, glow: 0.7,
            body: RGB(r: 0.98, g: 0.75, b: 0.6), colorLabel: "새우살색", belly: RGB(r: 1, g: 0.92, b: 0.85), pattern: .plain),
        Egi(kind: .worm, id: "wr30-curl", name: "꼬리춤 웜", size: 3.0, typeLabel: "딥", weight: 14,
            secondsPerMeter: 2.4, dart: 0.5, rattle: false, castFactor: 0.95,
            flash: 0.7, silhouette: 0.75, glow: 0.4,
            body: RGB(r: 0.75, g: 0.3, b: 0.2), colorLabel: "붉은 갯지렁이", belly: RGB(r: 0.95, g: 0.6, b: 0.45), pattern: .plain),
        Egi(kind: .jig, id: "jg20-silver", name: "은쪽 지그 20g", size: 2.1, typeLabel: "딥", weight: 20,
            secondsPerMeter: 1.5, dart: 0.7, rattle: false, castFactor: 1.05,
            flash: 1, silhouette: 0.5, glow: 0.35,
            body: RGB(r: 0.55, g: 0.7, b: 0.82), colorLabel: "은빛 / 파란 등", belly: RGB(r: 0.95, g: 0.97, b: 1), pattern: .shine),
        Egi(kind: .worm, id: "wr17-glow", name: "밤톨 웜", size: 1.7, typeLabel: "섈로우", weight: 2.5,
            secondsPerMeter: 5.4, dart: 0.65, rattle: false, castFactor: 0.76,
            flash: 0.5, silhouette: 0.6, glow: 1,
            body: RGB(r: 0.75, g: 0.98, b: 0.7), colorLabel: "풀 야광", belly: RGB(r: 0.95, g: 1, b: 0.9), pattern: .plain, price: 4_000),
        Egi(kind: .worm, id: "wr25-nereis", name: "갯지렁이 웜", size: 2.6, typeLabel: "딥", weight: 10,
            secondsPerMeter: 2.8, dart: 0.6, rattle: false, castFactor: 0.94,
            flash: 0.85, silhouette: 0.9, glow: 0.5,
            body: RGB(r: 0.42, g: 0.2, b: 0.16), colorLabel: "진한 갈색", belly: RGB(r: 0.7, g: 0.4, b: 0.3), pattern: .bands, price: 5_000),
        Egi(kind: .worm, id: "wr40-shad", name: "큰꼬리 웜", size: 3.8, typeLabel: "딥", weight: 24,
            secondsPerMeter: 2.0, dart: 0.6, rattle: false, castFactor: 1.04,
            flash: 0.95, silhouette: 0.9, glow: 0.4,
            body: RGB(r: 0.95, g: 0.95, b: 0.98), colorLabel: "멸치 은빛", belly: RGB(r: 1, g: 1, b: 1), pattern: .shine, price: 7_000),
        Egi(kind: .jig, id: "jg25-dawn", name: "새벽 지그 25g", size: 2.0, typeLabel: "딥", weight: 25,
            secondsPerMeter: 1.4, dart: 0.9, rattle: false, castFactor: 1.1,
            flash: 0.95, silhouette: 0.85, glow: 0.8,
            body: RGB(r: 0.98, g: 0.5, b: 0.65), colorLabel: "핑크 / 은빛 배", belly: RGB(r: 1, g: 0.95, b: 0.97), pattern: .shine, price: 9_000),
        Egi(kind: .jig, id: "jg40-blue", name: "파란등 지그 40g", size: 2.9, typeLabel: "딥", weight: 40,
            secondsPerMeter: 1.2, dart: 0.8, rattle: false, castFactor: 1.15,
            flash: 1, silhouette: 0.85, glow: 0.4,
            body: RGB(r: 0.12, g: 0.35, b: 0.8), colorLabel: "파란 등 / 거울 배", belly: RGB(r: 0.92, g: 0.96, b: 1), pattern: .shine, price: 13_000),
        Egi(kind: .jig, id: "jg80-blade", name: "밤칼 지그 80g", size: 3.4, typeLabel: "딥", weight: 80,
            secondsPerMeter: 0.9, dart: 0.85, rattle: false, castFactor: 1.1,
            flash: 0.6, silhouette: 0.85, glow: 1,
            body: RGB(r: 0.8, g: 0.9, b: 0.98), colorLabel: "야광 줄무늬", belly: RGB(r: 0.75, g: 1, b: 0.85), pattern: .bands, price: 17_000),
        Egi(kind: .minnow, id: "mn90-sardine", name: "물살 미노우 9", size: 3.0, typeLabel: "섈로우", weight: 14,
            secondsPerMeter: 4.5, dart: 0.7, rattle: true, castFactor: 0.98,
            flash: 1, silhouette: 0.75, glow: 0.3,
            body: RGB(r: 0.25, g: 0.5, b: 0.45), colorLabel: "정어리 등", belly: RGB(r: 0.97, g: 0.98, b: 0.95), pattern: .shine, price: 19_000),
        Egi(kind: .minnow, id: "mn120-red", name: "물살 미노우 12", size: 3.9, typeLabel: "섈로우", weight: 22,
            secondsPerMeter: 4.0, dart: 0.75, rattle: true, castFactor: 1.08,
            flash: 0.85, silhouette: 0.95, glow: 0.6,
            body: RGB(r: 0.96, g: 0.95, b: 0.92), colorLabel: "흰 몸 / 붉은 머리", belly: RGB(r: 1, g: 1, b: 1), pattern: .head, price: 26_000),
        Egi(kind: .minnow, id: "mn120-night", name: "밤물살 미노우 12", size: 3.9, typeLabel: "섈로우", weight: 23,
            secondsPerMeter: 3.8, dart: 0.75, rattle: true, castFactor: 1.1,
            flash: 0.5, silhouette: 0.95, glow: 1,
            body: RGB(r: 0.15, g: 0.16, b: 0.22), colorLabel: "검정 / 야광 배", belly: RGB(r: 0.75, g: 1, b: 0.8), pattern: .waves, price: 28_000),
        Egi(kind: .tairaba, id: "tr60-red", name: "붉은치마 60g", size: 3.2, typeLabel: "딥", weight: 60,
            secondsPerMeter: 1.1, dart: 0.4, rattle: false, castFactor: 0.95,
            flash: 0.75, silhouette: 0.9, glow: 0.4,
            body: RGB(r: 0.9, g: 0.25, b: 0.18), colorLabel: "빨강 / 주황 치마", belly: RGB(r: 1, g: 0.55, b: 0.25), pattern: .plain, price: 15_000),
        Egi(kind: .tairaba, id: "tr90-gold", name: "금빛치마 90g", size: 3.4, typeLabel: "딥", weight: 90,
            secondsPerMeter: 0.9, dart: 0.4, rattle: true, castFactor: 1.0,
            flash: 0.95, silhouette: 0.95, glow: 0.6,
            body: RGB(r: 0.95, g: 0.75, b: 0.2), colorLabel: "금색 / 검은 치마", belly: RGB(r: 0.2, g: 0.18, b: 0.2), pattern: .plain, price: 22_000),
        // What the best-selling egis of the day are sold on: a fin that keeps the fall straight, a bright line down
        // the side, cloth that warms in the light, and a fall slow enough for water a metre deep.
        Egi(id: "fn35n-redtape", name: "곧은날개 3.5", size: 3.5, typeLabel: "노멀", weight: 20.5,
            secondsPerMeter: 3.1, dart: 0.5, rattle: false, castFactor: 1.06,
            flash: 0.6, silhouette: 0.85, glow: 0.15,
            body: RGB(r: 0.5, g: 0.3, b: 0.16), colorLabel: "브라운 / 빨강테이프",
            belly: RGB(r: 0.86, g: 0.2, b: 0.16), pattern: .scales, price: 9_000),
        Egi(id: "ln35n-holo", name: "빛줄기 3.5", size: 3.5, typeLabel: "노멀", weight: 20,
            secondsPerMeter: 3.2, dart: 0.62, rattle: false, castFactor: 1.0,
            flash: 1.0, silhouette: 0.45, glow: 0.15,
            body: RGB(r: 0.2, g: 0.45, b: 0.85), colorLabel: "블루 / 홀로그램",
            belly: RGB(r: 0.88, g: 0.93, b: 0.98), pattern: .shine, price: 9_500),
        Egi(id: "wm30n-marble", name: "따스미 3.0", size: 3.0, typeLabel: "노멀", weight: 15,
            secondsPerMeter: 3.5, dart: 0.55, rattle: false, castFactor: 0.94,
            flash: 0.4, silhouette: 0.95, glow: 0.35,
            body: RGB(r: 0.55, g: 0.3, b: 0.7), colorLabel: "퍼플 / 마블테이프",
            belly: RGB(r: 0.95, g: 0.6, b: 0.75), pattern: .dots, price: 10_000),
        Egi(id: "tg35ss-olive", name: "물비늘 3.5 슈퍼섈로우", size: 3.5, typeLabel: "섈로우", weight: 17,
            secondsPerMeter: 8.5, dart: 0.5, rattle: false, castFactor: 0.94,
            flash: 0.65, silhouette: 0.7, glow: 0.15,
            body: RGB(r: 0.45, g: 0.55, b: 0.2), colorLabel: "올리브 / 금테이프",
            belly: RGB(r: 1, g: 0.84, b: 0.48), pattern: .bars, price: 9_000),
    ]

    static let rods: [Rod] = [
        Rod(id: prize, name: "박태공 88M", lengthMeters: 2.64, action: .fast,
            sensitivity: 0.98, jerkPower: 1.15, castFactor: 1.14, finish: RGB(r: 0.72, g: 0.56, b: 0.16), price: 260_000),
        Rod(id: "shoreline-83ml", name: "첫바다 83ML", lengthMeters: 2.52, action: .regular,
            sensitivity: 0.58, jerkPower: 0.85, castFactor: 0.95, finish: RGB(r: 0.18, g: 0.35, b: 0.42)),
        Rod(id: "stiletto-86m", name: "곧은결 86M", lengthMeters: 2.59, action: .fast,
            sensitivity: 0.8, jerkPower: 1.0, castFactor: 1.0, finish: RGB(r: 0.12, g: 0.44, b: 0.54)),
        Rod(id: "phantom-86mls", name: "귓속말 86ML", lengthMeters: 2.59, action: .fast,
            sensitivity: 0.97, jerkPower: 0.92, castFactor: 1.03, finish: RGB(r: 0.29, g: 0.66, b: 0.72)),
        Rod(id: "reedtip-76l", name: "갈대끝 76L", lengthMeters: 2.29, action: .regular,
            sensitivity: 0.9, jerkPower: 0.78, castFactor: 0.88, finish: RGB(r: 0.5, g: 0.65, b: 0.35), price: 65_000),
        Rod(id: "wall-80h", name: "돌담 80H", lengthMeters: 2.44, action: .fast,
            sensitivity: 0.66, jerkPower: 1.38, castFactor: 0.98, finish: RGB(r: 0.63, g: 0.25, b: 0.18), price: 95_000),
        Rod(id: "stiletto-90mh", name: "곧은결 90MH", lengthMeters: 2.74, action: .fast,
            sensitivity: 0.84, jerkPower: 1.2, castFactor: 1.08, finish: RGB(r: 0.15, g: 0.25, b: 0.55), price: 120_000),
        Rod(id: "longwind-96m", name: "먼바람 96M", lengthMeters: 2.9, action: .fast,
            sensitivity: 0.88, jerkPower: 1.05, castFactor: 1.2, finish: RGB(r: 0.79, g: 0.64, b: 0.23), price: 190_000),
        Rod(id: "phantom-90mx", name: "귓속말 90M", lengthMeters: 2.74, action: .fast,
            sensitivity: 1, jerkPower: 1.1, castFactor: 1.12, finish: RGB(r: 0.55, g: 0.31, b: 0.71), price: 280_000),
        Rod(id: "grass-74ul", name: "풀잎 74UL", lengthMeters: 2.24, action: .regular,
            sensitivity: 0.95, jerkPower: 0.62, castFactor: 0.94, finish: RGB(r: 0.36, g: 0.62, b: 0.4), price: 72_000),
        Rod(id: "sandbar-80m", name: "모래톱 80M", lengthMeters: 2.44, action: .fast,
            sensitivity: 0.86, jerkPower: 1.1, castFactor: 1.04, finish: RGB(r: 0.74, g: 0.6, b: 0.4), price: 88_000),
        Rod(id: "bowsprit-63b", name: "뱃머리 63B", lengthMeters: 1.91, action: .fast,
            sensitivity: 0.82, jerkPower: 1.5, castFactor: 0.86, finish: RGB(r: 0.16, g: 0.2, b: 0.26), price: 135_000),
        Rod(id: "paperboat-67m", name: "종이배 67M", lengthMeters: 2.01, action: .regular,
            sensitivity: 0.93, jerkPower: 0.8, castFactor: 0.88, finish: RGB(r: 0.8, g: 0.36, b: 0.3), price: 145_000),
        Rod(id: "surf-96ml", name: "갯바람 96ML", lengthMeters: 2.9, action: .regular,
            sensitivity: 0.87, jerkPower: 0.95, castFactor: 1.22, finish: RGB(r: 0.2, g: 0.52, b: 0.62), price: 165_000),
        Rod(id: "lifelong-88m", name: "한평생 88M", lengthMeters: 2.69, action: .regular,
            sensitivity: 1, jerkPower: 1.2, castFactor: 1.18, finish: RGB(r: 0.12, g: 0.1, b: 0.1), price: 480_000)
    ]

    static let reels: [Reel] = [
        Reel(id: "current-2500s", name: "여울 2500S", gearRatio: 5.1, retrievePerTurn: 0.73,
             dragSmoothness: 0.6, maxDrag: 3.0, finish: RGB(r: 0.1, g: 0.65, b: 0.7), shell: RGB(r: 0.8, g: 0.8, b: 0.8)),
        Reel(id: "current-3000hg", name: "여울 3000HG", gearRatio: 6.0, retrievePerTurn: 0.88,
             dragSmoothness: 0.92, maxDrag: 4.5, finish: RGB(r: 0.95, g: 0.76, b: 0.3), shell: RGB(r: 0.8, g: 0.8, b: 0.8)),
        Reel(id: "pebble-2000s", name: "조약돌 2000S", gearRatio: 4.7, retrievePerTurn: 0.62,
             dragSmoothness: 0.9, maxDrag: 3.2, finish: RGB(r: 0.9, g: 0.54, b: 0.35), shell: RGB(r: 0.56, g: 0.63, b: 0.66), price: 48_000),
        Reel(id: "current-3000sw", name: "여울 3000SW", gearRatio: 5.6, retrievePerTurn: 0.83,
             dragSmoothness: 0.95, maxDrag: 6.0, finish: RGB(r: 0.18, g: 0.38, b: 0.79), shell: RGB(r: 0.9, g: 0.92, b: 0.94), price: 110_000),
        Reel(id: "anchor-4000pg", name: "닻돌 4000PG", gearRatio: 4.4, retrievePerTurn: 0.72,
             dragSmoothness: 0.92, maxDrag: 8.0, finish: RGB(r: 0.76, g: 0.23, b: 0.2), shell: RGB(r: 0.29, g: 0.31, b: 0.34), price: 150_000),
        Reel(id: "zephyr-3000xg", name: "바람결 3000XG", gearRatio: 6.4, retrievePerTurn: 0.95,
             dragSmoothness: 1, maxDrag: 5.5, finish: RGB(r: 0.73, g: 0.55, b: 0.92), shell: RGB(r: 0.95, g: 0.93, b: 0.97), price: 260_000),
        Reel(id: "dew-1000s", name: "이슬 1000S", gearRatio: 5.0, retrievePerTurn: 0.55,
             dragSmoothness: 0.96, maxDrag: 2.0, finish: RGB(r: 0.45, g: 0.8, b: 0.6), shell: RGB(r: 0.92, g: 0.95, b: 0.93), price: 56_000),
        Reel(id: "current-4000xg", name: "여울 4000XG", gearRatio: 6.2, retrievePerTurn: 1.01,
             dragSmoothness: 0.94, maxDrag: 7.5, finish: RGB(r: 0.85, g: 0.45, b: 0.2), shell: RGB(r: 0.75, g: 0.77, b: 0.8), price: 170_000),
        Reel(id: "anchor-5000hg", name: "닻돌 5000HG", gearRatio: 5.7, retrievePerTurn: 0.99,
             dragSmoothness: 0.95, maxDrag: 11.0, finish: RGB(r: 0.7, g: 0.58, b: 0.25), shell: RGB(r: 0.2, g: 0.21, b: 0.24), price: 240_000),
        Reel(id: "breeze-4000", name: "바람결 4000", gearRatio: 5.8, retrievePerTurn: 0.97,
             dragSmoothness: 1, maxDrag: 9.0, finish: RGB(r: 0.35, g: 0.75, b: 0.85), shell: RGB(r: 0.12, g: 0.13, b: 0.16), price: 390_000)
    ]

    static let lines: [Line] = [
        Line(id: "pe05", name: "깃털줄 X8", pe: 0.5, strength: 4.0, sensitivity: 1.0,
             castFactor: 1.06, sinkFactor: 1.0, snagRecovery: 0.15, dye: RGB(r: 0.6, g: 0.95, b: 0.3)),
        Line(id: "pe06", name: "깃털줄 X8", pe: 0.6, strength: 5.0, sensitivity: 0.93,
             castFactor: 1.0, sinkFactor: 0.96, snagRecovery: 0.3, dye: RGB(r: 0.6, g: 0.95, b: 0.3)),
        Line(id: "pe08", name: "깃털줄 X8", pe: 0.8, strength: 6.5, sensitivity: 0.82,
             castFactor: 0.92, sinkFactor: 0.9, snagRecovery: 0.5, dye: RGB(r: 0.6, g: 0.95, b: 0.3)),
        Line(id: "pe04", name: "거미결 X8", pe: 0.4, strength: 3.4, sensitivity: 1.0,
             castFactor: 1.11, sinkFactor: 1.02, snagRecovery: 0.1, dye: RGB(r: 1, g: 0.62, b: 0.81), price: 28_000),
        Line(id: "pe10", name: "밧줄 X8", pe: 1.0, strength: 8.6, sensitivity: 0.8,
             castFactor: 0.9, sinkFactor: 0.88, snagRecovery: 0.75, dye: RGB(r: 1, g: 0.54, b: 0.24), price: 32_000),
        Line(id: "pe06x12", name: "비단줄 X12", pe: 0.6, strength: 6.0, sensitivity: 1.0,
             castFactor: 1.05, sinkFactor: 0.98, snagRecovery: 0.35, dye: RGB(r: 0.35, g: 0.82, b: 0.95), price: 45_000),
        Line(id: "pe08x12", name: "비단줄 X12", pe: 0.8, strength: 7.8, sensitivity: 0.92,
             castFactor: 0.99, sinkFactor: 0.94, snagRecovery: 0.6, dye: RGB(r: 0.35, g: 0.82, b: 0.95), price: 52_000),
        Line(id: "pe08clear", name: "숨은결 X9", pe: 0.8, strength: 7.2, sensitivity: 0.94,
             castFactor: 0.98, sinkFactor: 0.95, snagRecovery: 0.5, faint: true, dye: RGB(r: 0.73, g: 0.81, b: 0.84), price: 64_000),
        Line(id: "pe03", name: "거미결 X8", pe: 0.3, strength: 2.7, sensitivity: 1.05,
             castFactor: 1.14, sinkFactor: 1.04, snagRecovery: 0.08, dye: RGB(r: 0.98, g: 0.95, b: 0.5), price: 26_000),
        Line(id: "pe10x12", name: "비단줄 X12", pe: 1.0, strength: 10.5, sensitivity: 0.9,
             castFactor: 0.97, sinkFactor: 0.92, snagRecovery: 0.75, faint: true, dye: RGB(r: 0.3, g: 0.6, b: 0.8), price: 72_000),
        Line(id: "pe15", name: "밧줄 X8", pe: 1.5, strength: 13.0, sensitivity: 0.74,
             castFactor: 0.84, sinkFactor: 0.82, snagRecovery: 0.9, dye: RGB(r: 0.95, g: 0.35, b: 0.25), price: 38_000)
    ]

    /// What the shop says of each.
    static let pitch = [
        prize: "수첩을 적은 낚시꾼에게만 주는 낚싯대입니다",
        "fn35n-redtape": "꼬리 날개가 폴링을 곧게 잡아 줍니다. 바람에도 멀리 날아갑니다",
        "ln35n-holo": "옆줄이 번쩍여 맑은 낮에 멀리서도 보입니다",
        "wm30n-marble": "빛을 받으면 따뜻해지는 천. 흐린 날과 해질녘에 진하게 보입니다",
        "tg35ss-olive": "아주 천천히 가라앉아 얕은 잘피밭 위를 오래 보여 줍니다",
        "sp20s-shrimp": "한치와 살오징어가 새우인 줄 압니다",
        "ml25n-silver": "해질녘 떠오른 한치에게 반짝입니다",
        "nr25s-glow": "밤에 떠다니는 한치와 살오징어에게",
        "rh30n-white": "흐린 물에서도 흰 몸이 도드라집니다",
        "nr25n-ember": "깊은 밤, 배 밑으로 빨리 내립니다",
        "sw30d-sand": "바닥을 끌면 갑오징어가 따라옵니다",
        "nr30d-glow": "밤 바닥의 갑오징어와 문어에게",
        "mw35d-mud": "물이 뒤집힌 날 가장 진하게 보입니다",
        "sb30s-drift": "잔잔한 날 아주 천천히 떨어집니다",
        "cw35d-crab": "문어가 좋아하는 게를 닮았습니다",
        "jk35n-scad": "맑은 낮, 진짜 물고기처럼 보입니다",
        "ab35x-black": "조류가 센 날과 깊은 바다에",
        "bw40n-mackerel": "큰 무늬오징어를 멀리서 노립니다",
        "pr35s-aurora": "낮에도 저녁에도 잘 보이고 크게 튑니다",
        "reedtip-76l": "여린 다리를 부드럽게 받아 줍니다",
        "wall-80h": "문어를 바닥에서 뜯어 올립니다",
        "stiletto-90mh": "더 멀리 던지고 더 힘 있게 챕니다",
        "longwind-96m": "바람을 뚫고 가장 멀리 날립니다",
        "phantom-90mx": "작은 입질까지 손에 전해집니다",
        "pebble-2000s": "천천히 감겨 바닥을 끌기 쉽습니다",
        "current-3000sw": "큰 것이 차고 나가도 꽉 버팁니다",
        "anchor-4000pg": "바닥에 붙은 문어와 힘을 겨룹니다",
        "zephyr-3000xg": "가장 매끄럽고 빠르게 감깁니다",
        "pe04": "가장 가늘어 바람과 조류를 덜 탑니다",
        "pe10": "밑걸림도 문어도 힘으로 떼어 냅니다",
        "pe06x12": "가늘어도 질기고 멀리 날아갑니다",
        "pe08x12": "바위와 대물 앞에서도 든든합니다",
        "pe08clear": "물빛이라 굵어도 들키지 않습니다",
        "bb18d-bulb": "바닥에 앉은 주꾸미가 올라탑니다",
        "wm30n-melon": "맑은 날에도 흐린 날에도 또렷합니다",
        "ss35s-sunset": "해질녘 잔잔한 바다에 천천히",
        "dp40x-abyss": "먼바다 대물 앞까지 곧장 내려갑니다",
        "wr17-glow": "밤 볼락과 전갱이가 줄지어 따라옵니다",
        "wr25-nereis": "감성돔과 우럭이 갯지렁이로 압니다",
        "wr40-shad": "모래에 엎드린 광어가 벌떡 일어납니다",
        "jg25-dawn": "이른 저녁 고등어와 전갱이 떼에게",
        "jg40-blue": "삼치가 물살을 가르며 쫓아옵니다",
        "jg80-blade": "깊은 밤바다의 갈치에게 빛납니다",
        "mn90-sardine": "쫓기는 정어리처럼 헤엄칩니다",
        "mn120-red": "파도 속 농어가 놓치지 않습니다",
        "mn120-night": "어두운 갯바위에서 농어를 부릅니다",
        "tr60-red": "감기만 해도 치마가 참돔을 홀립니다",
        "tr90-gold": "깊고 물살 센 바다의 큰 참돔에게",
        "grass-74ul": "볼락의 숨소리까지 전해집니다",
        "sandbar-80m": "광어와 우럭을 바닥에서 띄웁니다",
        "bowsprit-63b": "배 위에서 무거운 지그를 힘껏 챕니다",
        "paperboat-67m": "부드럽게 휘어 참돔을 놓치지 않습니다",
        "surf-96ml": "파도 너머 농어에게 미노우를 보냅니다",
        "lifelong-88m": "무엇이든 가장 잘하는 한 자루",
        "dew-1000s": "작고 가벼워 잔 손맛이 살아납니다",
        "current-4000xg": "한 바퀴에 1m, 빠른 물고기를 따라잡습니다",
        "anchor-5000hg": "먼바다 대물을 버텨 내는 힘입니다",
        "breeze-4000": "힘과 매끄러움을 모두 가졌습니다",
        "pe03": "볼락과 전갱이의 톡 하는 입질까지",
        "pe10x12": "굵고 질긴데 물빛이라 안 보입니다",
        "pe15": "바위에 쓸려도 좀처럼 안 끊어집니다",
        "net-short": "발앞에서 털려 놓치는 일이 줄어듭니다",
        "net-long": "마지막으로 차고 나가기 전에 담습니다",
        "lamp": "밤바다에 나만의 불빛을 켭니다",
        "box-small": "얼음을 채워 싱싱하게 가져갑니다",
        "box-large": "하루 종일 잡아도 넉넉합니다",
        "chum": "한 자리에서 오래 승부할 때",
        "rematch": "다 잡은 대물을 눈앞에서 놓쳤을 때"
    ]
}
