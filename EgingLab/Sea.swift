import Foundation

/// Where to fish. Each has its own depth, its own bottom and its own animals.
enum Place: String, Codable, CaseIterable, Identifiable {
    case breakwater, harbor, boat
    var id: String { rawValue }

    var name: String {
        switch self {
        case .breakwater: "방파제"
        case .harbor: "내항"
        case .boat: "선상"
        }
    }
    var symbol: String {
        switch self {
        case .breakwater: "water.waves"
        case .harbor: "light.beacon.max"
        case .boat: "sailboat"
        }
    }
    /// What it is like to fish there, in a line.
    var character: String {
        switch self {
        case .breakwater: "멀리 던질수록 깊어집니다. 무늬오징어가 주인입니다."
        case .harbor: "얕고 잔잔합니다. 잔 무늬와 갑오징어, 문어가 바닥에 붙어 삽니다."
        case .boat: "깊습니다. 큰 무늬가 있고, 밤에는 한치와 살오징어가 떠오릅니다."
        }
    }

    func depth(at x: Double) -> Double {
        switch self {
        case .breakwater: min(11, 1.2 + 0.27 * max(0, x))
        case .harbor: min(5, 2.4 + 0.1 * max(0, x))
        case .boat: 20 + 0.1 * max(0, x)
        }
    }
    var maxDepth: Double { depth(at: 45) }
    /// How near and how far from the angler the squid here gather, in meters.
    var reach: ClosedRange<Double> {
        switch self {
        case .breakwater: 11...33
        case .harbor: 9...20
        case .boat: 7...20
        }
    }
    /// How much faster the rig falls: from a boat a sinker is added to the egi's nose.
    var rig: Double { self == .boat ? 2.6 : 1 }
    /// How much of the tide's run is left here.
    var exposure: Double { self == .harbor ? 0.3 : 1 }
    /// How far the rare big ones are thinned out or added to.
    var rarity: Double { self == .harbor ? 1.8 : self == .boat ? 0.7 : 1 }

    func residents(_ light: Light) -> [Species] {
        switch self {
        case .breakwater:
            [.bigfin, .bigfin, .bigfin, .bigfin, .cuttlefish, .octopus] + (light == .night ? [.swordtip] : [.cuttlefish])
        case .harbor:
            [.bigfin, .bigfin, .cuttlefish, .cuttlefish, .octopus, .octopus]
        case .boat:
            switch light {
            case .day: [.bigfin, .bigfin, .bigfin, .bigfin, .cuttlefish, .cuttlefish]
            case .dusk: [.bigfin, .bigfin, .bigfin, .cuttlefish, .swordtip, .swordtip, .flying]
            case .night: [.bigfin, .swordtip, .swordtip, .swordtip, .flying, .flying, .flying]
            }
        }
    }
}

/// The sea at one place and hour. Its water, tide and where the squid are follow the date, so each day is a day of its own.
struct Sea: Equatable {
    var place = Place.breakwater
    var light = Light.dusk
    var water = Water.clear
    var tide = 0.0          // -1 low water ... 1 high
    var rising = true
    var current = 0.0       // 0 slack ... 1 running hard
    /// Meters out to where the bait, and the squid after it, have gathered. Nothing if they are spread about evenly.
    var school: Double?

    /// The sea of a given day. High water brings the squid in to feed in the shallows, low water sends them out to
    /// the deep, and at dusk they come closer. The tide turns about twice a day, and runs hardest between its turns.
    static func on(_ date: Date, at place: Place, _ light: Light, calendar: Calendar = .current) -> Sea {
        let day = calendar.dateComponents([.day], from: Date(timeIntervalSince1970: 0), to: calendar.startOfDay(for: date)).day ?? 0
        let turn = (Double(day) * 24 + light.hour) / 12.42 * 2 * .pi
        let range = 0.7 + 0.3 * cos(Double(day) / 14.77 * 2 * .pi)      // spring tides and neaps
        var chance = DayChance(state: UInt64(bitPattern: Int64(day)) &* 31 &+ UInt64(Place.allCases.firstIndex(of: place) ?? 0))
        let stained = chance.next() < (place == .harbor ? 0.5 : 0.3)
        let tide = cos(turn) * range
        let near = min(1, (tide + 1) / 2 + (light == .dusk ? 0.2 : 0))
        let reach = place.reach
        let school = reach.upperBound - (reach.upperBound - reach.lowerBound) * near + (chance.next() - 0.5) * 6
        return Sea(place: place, light: light, water: stained ? .stained : .clear, tide: tide, rising: sin(turn) < 0,
                   current: abs(sin(turn)) * range * place.exposure, school: min(reach.upperBound, max(reach.lowerBound, school)))
    }

    private struct DayChance {
        var state: UInt64
        mutating func next() -> Double {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return Double((z ^ (z >> 31)) >> 11) / Double(1 << 53)
        }
    }
}
