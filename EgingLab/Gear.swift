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

struct Egi: Identifiable, Equatable {
    var id: String
    var name: String
    var size: Double            // "ho" size, e.g. 3.5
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
    var tune = 0.0              // -1 lighter sinker ... 1 heavier
    var price = 0               // won in the shop; nothing for what everyone has

    enum Pattern { case plain, bars, waves, dots, scales, head, bands, shine }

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

// MARK: - Catalog

enum GearCatalog {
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
            belly: RGB(r: 1, g: 0.94, b: 0.89), pattern: .bands, price: 9_000),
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
            belly: RGB(r: 0.95, g: 0.89, b: 0.75), pattern: .scales, price: 16_000),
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
            belly: RGB(r: 0.96, g: 0.85, b: 0.66), pattern: .dots, price: 20_000),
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
            belly: RGB(r: 1, g: 0.9, b: 0.97), pattern: .shine, price: 38_000)
    ]

    static let rods: [Rod] = [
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
            sensitivity: 1, jerkPower: 1.1, castFactor: 1.12, finish: RGB(r: 0.55, g: 0.31, b: 0.71), price: 280_000)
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
             dragSmoothness: 1, maxDrag: 5.5, finish: RGB(r: 0.73, g: 0.55, b: 0.92), shell: RGB(r: 0.95, g: 0.93, b: 0.97), price: 260_000)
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
             castFactor: 0.98, sinkFactor: 0.95, snagRecovery: 0.5, faint: true, dye: RGB(r: 0.73, g: 0.81, b: 0.84), price: 64_000)
    ]

    /// What the shop says of each.
    static let pitch = [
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
        "pe08clear": "물빛이라 굵어도 들키지 않습니다"
    ]
}
