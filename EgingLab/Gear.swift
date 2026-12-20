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
// All brands and product names are fictional. Specs follow real-world gear archetypes.

struct RGB: Equatable {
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
    var tune = 0.0              // -1 lighter sinker ... 1 heavier
    var price = 0               // won in the shop; nothing for what everyone has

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
        Egi(id: "tg35n-sardine", name: "Tideglass 3.5 Normal", size: 3.5, typeLabel: "노멀", weight: 20,
            secondsPerMeter: 3.2, dart: 0.6, rattle: false, castFactor: 1.0,
            flash: 0.9, silhouette: 0.35, glow: 0.1,
            body: RGB(r: 0.55, g: 0.75, b: 0.85), colorLabel: "내추럴 정어리"),
        Egi(id: "tg35n-orange", name: "Tideglass 3.5 Normal", size: 3.5, typeLabel: "노멀", weight: 20,
            secondsPerMeter: 3.2, dart: 0.6, rattle: false, castFactor: 1.0,
            flash: 0.55, silhouette: 0.8, glow: 0.2,
            body: RGB(r: 0.98, g: 0.55, b: 0.15), colorLabel: "오렌지 / 금테이프"),
        Egi(id: "tg35s-pink", name: "Tideglass 3.5 Shallow", size: 3.5, typeLabel: "섈로우", weight: 18.5,
            secondsPerMeter: 6.0, dart: 0.55, rattle: false, castFactor: 0.97,
            flash: 0.6, silhouette: 0.75, glow: 0.25,
            body: RGB(r: 0.98, g: 0.45, b: 0.65), colorLabel: "핑크 / 무지개테이프"),
        Egi(id: "tg35d-purple", name: "Tideglass 3.5 Deep", size: 3.5, typeLabel: "딥", weight: 24,
            secondsPerMeter: 2.2, dart: 0.5, rattle: false, castFactor: 1.05,
            flash: 0.4, silhouette: 0.9, glow: 0.3,
            body: RGB(r: 0.5, g: 0.3, b: 0.7), colorLabel: "퍼플 / 홍테이프"),
        Egi(id: "nr35n-glow", name: "Nightreef 3.5 Normal", size: 3.5, typeLabel: "노멀", weight: 20,
            secondsPerMeter: 3.2, dart: 0.55, rattle: false, castFactor: 1.0,
            flash: 0.3, silhouette: 0.5, glow: 0.95,
            body: RGB(r: 0.75, g: 0.95, b: 0.7), colorLabel: "풀 야광"),
        Egi(id: "rj35n-olive", name: "Rattlejack 3.5 Normal", size: 3.5, typeLabel: "노멀", weight: 21,
            secondsPerMeter: 3.0, dart: 0.5, rattle: true, castFactor: 1.0,
            flash: 0.5, silhouette: 0.7, glow: 0.2,
            body: RGB(r: 0.45, g: 0.5, b: 0.25), colorLabel: "올리브 / 홍테이프"),
        Egi(id: "df30n-brown", name: "Dartfin 3.0 Normal", size: 3.0, typeLabel: "노멀", weight: 15,
            secondsPerMeter: 3.5, dart: 0.95, rattle: false, castFactor: 0.88,
            flash: 0.65, silhouette: 0.65, glow: 0.15,
            body: RGB(r: 0.55, g: 0.38, b: 0.22), colorLabel: "브라운 / 금테이프"),
        Egi(id: "tg25s-keimura", name: "Tideglass 2.5 Shallow", size: 2.5, typeLabel: "섈로우", weight: 10,
            secondsPerMeter: 5.5, dart: 0.7, rattle: false, castFactor: 0.75,
            flash: 0.95, silhouette: 0.3, glow: 0.1,
            body: RGB(r: 0.8, g: 0.85, b: 0.95), colorLabel: "클리어 케이무라"),
        // From the shop.
        Egi(id: "nr25s-glow", name: "Nightreef 2.5 Shallow", size: 2.5, typeLabel: "섈로우", weight: 11,
            secondsPerMeter: 5.0, dart: 0.75, rattle: false, castFactor: 0.82,
            flash: 0.4, silhouette: 0.45, glow: 1,
            body: RGB(r: 0.6, g: 0.95, b: 0.9), colorLabel: "블루 야광", price: 14_000),
        Egi(id: "nr30d-glow", name: "Nightreef 3.0 Deep", size: 3.0, typeLabel: "딥", weight: 19,
            secondsPerMeter: 2.4, dart: 0.55, rattle: true, castFactor: 0.97,
            flash: 0.45, silhouette: 0.85, glow: 0.95,
            body: RGB(r: 0.95, g: 0.35, b: 0.3), colorLabel: "레드 야광", price: 18_000),
        Egi(id: "ab35x-black", name: "Abyss 3.5 Super Deep", size: 3.5, typeLabel: "딥", weight: 30,
            secondsPerMeter: 1.6, dart: 0.5, rattle: true, castFactor: 1.12,
            flash: 0.5, silhouette: 1, glow: 0.5,
            body: RGB(r: 0.2, g: 0.18, b: 0.28), colorLabel: "블랙 / 금테이프", price: 22_000),
        Egi(id: "pr35s-aurora", name: "Prism 3.5 Shallow", size: 3.5, typeLabel: "섈로우", weight: 19.5,
            secondsPerMeter: 5.0, dart: 0.95, rattle: false, castFactor: 1.03,
            flash: 1, silhouette: 0.9, glow: 0.4,
            body: RGB(r: 0.75, g: 0.7, b: 0.98), colorLabel: "오로라 홀로그램", price: 38_000)
    ]

    static let rods: [Rod] = [
        Rod(id: "shoreline-83ml", name: "Shoreline 83ML", lengthMeters: 2.52, action: .regular,
            sensitivity: 0.58, jerkPower: 0.85, castFactor: 0.95),
        Rod(id: "stiletto-86m", name: "Stiletto 86M", lengthMeters: 2.59, action: .fast,
            sensitivity: 0.8, jerkPower: 1.0, castFactor: 1.0),
        Rod(id: "phantom-86mls", name: "Phantom Tip 86ML-S", lengthMeters: 2.59, action: .fast,
            sensitivity: 0.97, jerkPower: 0.92, castFactor: 1.03),
        Rod(id: "stiletto-90mh", name: "Stiletto 90MH", lengthMeters: 2.74, action: .fast,
            sensitivity: 0.84, jerkPower: 1.2, castFactor: 1.08, price: 120_000),
        Rod(id: "phantom-90mx", name: "Phantom Tip 90M-X", lengthMeters: 2.74, action: .fast,
            sensitivity: 1, jerkPower: 1.1, castFactor: 1.12, price: 280_000)
    ]

    static let reels: [Reel] = [
        Reel(id: "current-2500s", name: "Current 2500S", gearRatio: 5.1, retrievePerTurn: 0.73,
             dragSmoothness: 0.6, maxDrag: 3.0),
        Reel(id: "current-3000hg", name: "Current 3000S-HG", gearRatio: 6.0, retrievePerTurn: 0.88,
             dragSmoothness: 0.92, maxDrag: 4.5),
        Reel(id: "current-3000sw", name: "Current 3000 SW", gearRatio: 5.6, retrievePerTurn: 0.83,
             dragSmoothness: 0.95, maxDrag: 6.0, price: 110_000),
        Reel(id: "zephyr-3000xg", name: "Zephyr 3000-XG", gearRatio: 6.4, retrievePerTurn: 0.95,
             dragSmoothness: 1, maxDrag: 5.5, price: 260_000)
    ]

    static let lines: [Line] = [
        Line(id: "pe05", name: "Featherbraid X8", pe: 0.5, strength: 4.0, sensitivity: 1.0,
             castFactor: 1.06, sinkFactor: 1.0, snagRecovery: 0.15),
        Line(id: "pe06", name: "Featherbraid X8", pe: 0.6, strength: 5.0, sensitivity: 0.93,
             castFactor: 1.0, sinkFactor: 0.96, snagRecovery: 0.3),
        Line(id: "pe08", name: "Featherbraid X8", pe: 0.8, strength: 6.5, sensitivity: 0.82,
             castFactor: 0.92, sinkFactor: 0.9, snagRecovery: 0.5),
        Line(id: "pe06x12", name: "Silkbraid X12", pe: 0.6, strength: 6.0, sensitivity: 1.0,
             castFactor: 1.05, sinkFactor: 0.98, snagRecovery: 0.35, price: 45_000),
        Line(id: "pe08x12", name: "Silkbraid X12", pe: 0.8, strength: 7.8, sensitivity: 0.92,
             castFactor: 0.99, sinkFactor: 0.94, snagRecovery: 0.6, price: 52_000)
    ]

    /// What the shop says of each.
    static let pitch = [
        "nr25s-glow": "밤에 떠다니는 한치와 살오징어에게",
        "nr30d-glow": "밤 바닥의 갑오징어와 문어에게",
        "ab35x-black": "조류가 센 날과 깊은 바다에",
        "pr35s-aurora": "낮에도 저녁에도 잘 보이고 크게 튑니다",
        "stiletto-90mh": "더 멀리 던지고 더 힘 있게 챕니다",
        "phantom-90mx": "작은 입질까지 손에 전해집니다",
        "current-3000sw": "큰 것이 차고 나가도 꽉 버팁니다",
        "zephyr-3000xg": "가장 매끄럽고 빠르게 감깁니다",
        "pe06x12": "가늘어도 질기고 멀리 날아갑니다",
        "pe08x12": "바위와 대물 앞에서도 든든합니다"
    ]
}
