import Foundation

/// Where to fish. Each has its own depth, its own bottom and its own animals.
enum Place: String, Codable, CaseIterable, Identifiable {
    case breakwater, harbor, rocks, boat, offshore
    var id: String { rawValue }

    var name: String {
        switch self {
        case .breakwater: "방파제"
        case .harbor: "내항"
        case .rocks: "갯바위"
        case .boat: "선상"
        case .offshore: "먼바다"
        }
    }
    var symbol: String {
        switch self {
        case .breakwater: "water.waves"
        case .harbor: "light.beacon.max"
        case .rocks: "mountain.2"
        case .boat: "sailboat"
        case .offshore: "ferry"
        }
    }
    /// Won for a trip there. The wall and the harbor are within a walk, so there is always somewhere to fish.
    var fare: Int {
        switch self {
        case .breakwater, .harbor: 0
        case .rocks: 20_000
        case .boat: 50_000
        case .offshore: 120_000
        }
    }
    var isAfloat: Bool { self == .boat || self == .offshore }
    /// What it is like to fish there, in a line.
    var character: String {
        switch self {
        case .breakwater: "멀리 던질수록 깊어집니다. 무늬오징어가 주인이고, 저녁이면 볼락과 전갱이가 붙습니다."
        case .harbor: "얕고 잔잔합니다. 주꾸미와 갑오징어, 문어가 바닥에 붙어 삽니다."
        case .rocks: "파도가 부서지는 곳입니다. 농어와 감성돔, 굵은 무늬오징어가 있습니다."
        case .boat: "깊습니다. 광어와 우럭, 큰 무늬가 있고 밤에는 한치와 갈치가 떠오릅니다."
        case .offshore: "가장 깊고 가장 큽니다. 참돔과 삼치, 밤에는 네 지 갈치가 뭅니다."
        }
    }

    /// Keeps each place's days its own, whatever order they are listed in.
    var seed: UInt64 {
        switch self {
        case .breakwater: 0
        case .harbor: 1
        case .boat: 2
        case .rocks: 3
        case .offshore: 4
        }
    }

    func depth(at x: Double) -> Double {
        switch self {
        case .breakwater: min(11, 1.2 + 0.27 * max(0, x))
        case .harbor: min(5, 2.4 + 0.1 * max(0, x))
        case .rocks: min(15, 3 + 0.5 * max(0, x))
        case .boat: 20 + 0.1 * max(0, x)
        case .offshore: 32 + 0.1 * max(0, x)
        }
    }
    var maxDepth: Double { depth(at: 45) }
    /// How near and how far from the angler the squid here gather, in meters.
    var reach: ClosedRange<Double> {
        switch self {
        case .breakwater: 11...33
        case .harbor: 9...20
        case .rocks: 9...28
        case .boat: 7...20
        case .offshore: 6...18
        }
    }
    /// How much faster the rig falls: from a boat a sinker is added to the egi's nose.
    var rig: Double { self == .offshore ? 3.4 : self == .boat ? 2.6 : 1 }
    /// How much of the tide's run is left here.
    var exposure: Double { self == .harbor ? 0.3 : 1 }
    /// How far the rare big ones are thinned out or added to.
    var rarity: Double { self == .harbor ? 1.8 : self == .rocks ? 0.75 : self == .boat ? 0.7 : self == .offshore ? 0.45 : 1 }

    /// Who lives here and can be met at this hour.
    func residents(_ light: Light) -> [Species] { squid(light) + fish.filter { $0.lights.contains(light) } }

    private var fish: [Species] {
        switch self {
        case .breakwater: [.rockfish, .rockfish, .scad, .scad, .mackerel, .blackRockfish, .seaBass]
        case .harbor: [.webfoot, .webfoot, .rockfish, .scad, .flounder]
        case .rocks: [.blackBream, .blackBream, .seaBass, .seaBass, .rockfish, .blackRockfish]
        case .boat: [.flounder, .flounder, .blackRockfish, .blackRockfish, .webfoot, .redBream, .mackerel, .hairtail, .hairtail]
        case .offshore: [.redBream, .redBream, .redBream, .kingMackerel, .kingMackerel, .mackerel, .flounder, .hairtail, .hairtail, .hairtail]
        }
    }

    private func squid(_ light: Light) -> [Species] {
        switch self {
        case .breakwater:
            [.bigfin, .bigfin, .bigfin, .bigfin, .cuttlefish, .octopus] + (light == .night ? [.swordtip] : [.cuttlefish])
        case .harbor:
            [.bigfin, .bigfin, .cuttlefish, .cuttlefish, .octopus, .octopus]
        case .rocks:
            [.bigfin, .bigfin, .bigfin, .octopus] + (light == .night ? [.swordtip] : [.cuttlefish])
        case .offshore:
            switch light {
            case .day: [.bigfin, .bigfin, .cuttlefish]
            case .dusk: [.bigfin, .swordtip, .swordtip, .flying]
            case .night: [.swordtip, .swordtip, .swordtip, .flying, .flying]
            }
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
    var sky = Sky.fair
    var wind = 0.0          // m/s
    var headwind = 0.0      // -1 from behind the angler ... 1 in the face
    var wave = 0.0          // meters

    enum Sky: String { case fair, overcast, fog, rain, storm }
    var raining: Bool { sky == .rain || sky == .storm }
    /// The wind at a moment, in m/s: it comes in gusts.
    func gust(_ time: Double) -> Double { wind * (0.7 + 0.2 * sin(0.9 * time) + 0.1 * sin(2.3 * time + 1)) }

    /// Where each kind keeps, in meters out. The bigfin hunt the bait itself; cuttlefish lie on the sand inside of it and
    /// octopus along the foot of the wall; those of the open water pass farther out.
    func ground(of species: Species) -> Double? {
        guard let school else { return nil }
        let off: Double = switch species {
        case .bigfin: 0
        case .cuttlefish: -4
        case .octopus: -7
        case .swordtip: place == .breakwater ? -2 : 3       // from the shore, drawn in by the lamps
        case .flying, .mackerel, .kingMackerel: 6
        case .webfoot, .flounder: -3
        case .rockfish, .blackRockfish: -6          // among the stones at the foot of the wall
        case .blackBream: -4
        case .seaBass: 2
        case .scad, .redBream: 0
        case .hairtail: 3
        }
        return min(place.reach.upperBound + 4, max(6, school + off))
    }

    /// How far a cast of this egi gets in this wind, against one in still air. The lighter the egi, the more it matters.
    func carry(_ egi: Egi) -> Double { 1 - 0.028 * wind * headwind * min(1.6, 20 / egi.weight) }
    /// How much of what happens down there the wind leaves in the line, bellying it out. A thin line catches less of it.
    func quiet(_ line: Line) -> Double { 1 - min(0.4, 0.045 * max(0, wind - 2) * line.pe / 0.6) }

    /// The sea of a given day. High water brings the squid in to feed in the shallows, low water sends them out to
    /// the deep, and at dusk they come closer. The tide turns about twice a day, and runs hardest between its turns.
    static func on(_ date: Date, at place: Place, _ light: Light, calendar: Calendar = .current) -> Sea {
        let day = day(of: date, calendar: calendar)
        let turn = (Double(day) * 24 + light.hour) / 12.42 * 2 * .pi
        let range = 0.7 + 0.3 * cos(Double(day) / 14.77 * 2 * .pi)      // spring tides and neaps
        var chance = DayChance(state: UInt64(bitPattern: Int64(day)) &* 31 &+ place.seed)
        let murk = chance.next()
        let tide = cos(turn) * range
        let near = min(1, (tide + 1) / 2 + (light == .dusk ? 0.2 : 0))
        let reach = place.reach
        let school = reach.upperBound - (reach.upperBound - reach.lowerBound) * near + (chance.next() - 0.5) * 6
        // The weather is the same wherever they go, and turns over the day: rain at noon may clear by night.
        var weather = DayChance(state: UInt64(bitPattern: Int64(day * Light.allCases.count + (Light.allCases.firstIndex(of: light) ?? 0))) &* 7919)
        let front = weather.next()
        let sky: Sky = front < 0.05 ? .storm : front < 0.17 ? .rain : front < 0.25 ? .fog : front < 0.46 ? .overcast : .fair
        let blow = weather.next(), headwind = 2 * weather.next() - 1
        let wet = sky == .rain || sky == .storm
        // Fog only lies on still air.
        let wind = sky == .fog ? 0.5 + blow : (1 + 5 * blow + (wet ? 4 : sky == .overcast ? 1.5 : 0)) * (light == .day ? 1.1 : light == .dusk ? 0.9 : 0.75)
        let inshore = 0.75 * max(0, wind * headwind)      // a wind off the sea pushes the bait in with it
        let wave = (0.15 + 0.11 * wind * (0.8 + 0.4 * headwind)) * (place == .harbor ? 0.2 : place == .boat ? 1.3 : place == .offshore ? 1.5 : 1)
        let stained = murk < (place == .harbor ? 0.4 : 0.2) + (wet ? 0.4 : 0) + 0.12 * wave
        return Sea(place: place, light: light, water: stained ? .stained : .clear, tide: tide, rising: sin(turn) < 0,
                   current: abs(sin(turn)) * range * place.exposure, school: min(reach.upperBound, max(reach.lowerBound, school - inshore)),
                   sky: sky, wind: wind * (place == .harbor ? 0.6 : 1), headwind: headwind, wave: wave)
    }

    /// Days counted from a fixed one, for what changes once a day.
    static func day(of date: Date, calendar: Calendar) -> Int {
        calendar.dateComponents([.day], from: Date(timeIntervalSince1970: 0), to: calendar.startOfDay(for: date)).day ?? 0
    }

    struct DayChance {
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
