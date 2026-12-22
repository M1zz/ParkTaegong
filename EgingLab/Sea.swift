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
    /// Won for a trip there. The wall and the harbor are within a walk, so there is always somewhere to fish,
    /// and the rocks cost only the climb: whoever comes down from them rests before going out again.
    var fare: Int {
        switch self {
        case .breakwater, .harbor, .rocks: 0
        case .boat: 50_000
        case .offshore: 120_000
        }
    }
    var isAfloat: Bool { self == .boat || self == .offshore }
    /// Seconds of rest after the rocks before they can be gone out to again.
    /// By the game's clock: a day of it, which is two hours of the player's.
    static let rocksRest: TimeInterval = 24 * 3600
    /// Seconds of the game's clock a boat is out before it brings everyone back: a morning's fishing near in, and
    /// dawn to dusk far out. Forty minutes and an hour of the player's.
    var stay: TimeInterval { self == .offshore ? 12 * 3600 : 8 * 3600 }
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

/// Where at a place to fish: which stretch of the shore to stand on, or what a boat goes out for. Each has other water
/// under it and others living in it; each boat is another fare.
enum Trip: String, Codable, CaseIterable, Identifiable {
    case wallFoot, wallEnd                                  // along the breakwater
    case slipway, lampPost                                  // round the harbor
    case cove, point                                        // on the rocks
    case downshot, tipRun, webfootBoat, swordtipBoat        // near boats
    case tairaba, jigging, hairtailBoat, squidLights        // far ones
    var id: String { rawValue }

    var place: Place {
        switch self {
        case .wallFoot, .wallEnd: .breakwater
        case .slipway, .lampPost: .harbor
        case .cove, .point: .rocks
        case .downshot, .tipRun, .webfootBoat, .swordtipBoat: .boat
        case .tairaba, .jigging, .hairtailBoat, .squidLights: .offshore
        }
    }
    var name: String {
        switch self {
        case .wallFoot: "방파제 초입"
        case .wallEnd: "등대 끝"
        case .slipway: "선착장"
        case .lampPost: "가로등 밑"
        case .cove: "홈통"
        case .point: "곶부리"
        case .downshot: "광어 · 우럭 다운샷"
        case .tipRun: "무늬오징어 팁런"
        case .webfootBoat: "주꾸미 · 갑오징어 배"
        case .swordtipBoat: "한치 밤배"
        case .tairaba: "참돔 타이라바"
        case .jigging: "삼치 지깅"
        case .hairtailBoat: "갈치 밤배"
        case .squidLights: "한치 · 살오징어 집어등 배"
        }
    }
    /// Won to get there. A walk along the shore costs what the shore did.
    var fare: Int {
        switch self {
        case .wallFoot, .wallEnd, .slipway, .lampPost, .cove, .point: place.fare
        case .webfootBoat: 40_000
        case .downshot: 50_000
        case .tipRun: 60_000
        case .swordtipBoat: 70_000
        case .tairaba: 120_000
        case .jigging: 130_000
        case .squidLights: 140_000
        case .hairtailBoat: 150_000
        }
    }
    /// When it is worth being there. The night boats leave as the sun goes down.
    var hours: [Light] {
        switch self {
        case .tipRun, .webfootBoat, .jigging: [.day, .dusk]
        case .lampPost, .swordtipBoat, .hairtailBoat, .squidLights: [.dusk, .night]
        default: Light.allCases
        }
    }
    /// Whether lamps are hung out over the water to bring up what lives in the dark.
    var isLit: Bool { self == .swordtipBoat || self == .hairtailBoat || self == .squidLights }
    var character: String {
        switch self {
        case .wallFoot: "얕고 돌이 많습니다. 갑오징어와 문어, 볼락이 발밑에 붙어 있습니다."
        case .wallEnd: "조류가 닿는 깊은 끝입니다. 굵은 무늬오징어와 농어, 고등어가 지나갑니다."
        case .slipway: "뻘과 모래가 섞인 바닥입니다. 주꾸미와 갑오징어, 광어가 깔려 있습니다."
        case .lampPost: "불빛에 먹이가 모입니다. 해가 지면 볼락과 전갱이, 한치가 들어옵니다."
        case .cove: "파도가 죽는 안쪽입니다. 감성돔과 무늬오징어가 숨어 있습니다."
        case .point: "물살이 부딪히는 끝입니다. 깊고 거칠며 농어와 우럭이 큽니다."
        case .downshot: "바닥을 톡톡 두드리는 낚시입니다. 광어와 우럭이 바닥에 붙어 있습니다."
        case .tipRun: "배를 흘리며 깊은 곳의 굵은 무늬오징어만 노립니다."
        case .webfootBoat: "마릿수 낚시입니다. 주꾸미와 갑오징어가 바닥에 깔려 있습니다."
        case .swordtipBoat: "집어등을 켜면 한치가 떠오릅니다. 해가 져야 떠납니다."
        case .tairaba: "깊은 바닥에서 천천히 감아 올립니다. 큰 참돔이 주인입니다."
        case .jigging: "빠르게 감는 메탈지그에 삼치와 고등어가 달려듭니다."
        case .hairtailBoat: "밤바다에 은빛 갈치가 떼로 떠오릅니다. 해가 져야 떠납니다."
        case .squidLights: "먼바다 집어등 아래 한치와 살오징어가 모입니다. 해가 져야 떠납니다."
        }
    }
    /// How deep it is there, `x` meters out. The shore keeps its own slope, shallower or deeper; under each boat is its own ground.
    func depth(at x: Double) -> Double {
        switch self {
        case .wallFoot: 0.7 * place.depth(at: x)
        case .wallEnd: 1.3 * place.depth(at: x) + 1
        case .slipway: 0.85 * place.depth(at: x)
        case .lampPost: place.depth(at: x) + 1
        case .cove: 0.75 * place.depth(at: x)
        case .point: 1.35 * place.depth(at: x) + 1
        case .webfootBoat: 9 + 0.05 * max(0, x)
        case .downshot: 22 + 0.1 * max(0, x)
        case .tipRun: 26 + 0.1 * max(0, x)
        case .swordtipBoat: 28 + 0.1 * max(0, x)
        case .jigging: 38 + 0.1 * max(0, x)
        case .hairtailBoat: 40 + 0.1 * max(0, x)
        case .squidLights: 42 + 0.1 * max(0, x)
        case .tairaba: 46 + 0.1 * max(0, x)
        }
    }
    private var crowd: [Species] {
        switch self {
        case .wallFoot: [.cuttlefish, .cuttlefish, .cuttlefish, .octopus, .octopus, .rockfish, .rockfish, .blackRockfish, .bigfin]
        case .wallEnd: [.bigfin, .bigfin, .bigfin, .bigfin, .mackerel, .mackerel, .scad, .seaBass, .seaBass, .swordtip]
        case .slipway: [.webfoot, .webfoot, .webfoot, .cuttlefish, .cuttlefish, .cuttlefish, .octopus, .flounder, .flounder]
        case .lampPost: [.rockfish, .rockfish, .rockfish, .scad, .scad, .scad, .bigfin, .bigfin, .swordtip]
        case .cove: [.bigfin, .bigfin, .bigfin, .bigfin, .blackBream, .blackBream, .blackBream, .octopus, .rockfish]
        case .point: [.seaBass, .seaBass, .seaBass, .bigfin, .bigfin, .blackRockfish, .blackRockfish, .blackBream, .mackerel]
        case .downshot: [.flounder, .flounder, .flounder, .flounder, .blackRockfish, .blackRockfish, .blackRockfish, .blackRockfish, .redBream]
        case .tipRun: [.bigfin, .bigfin, .bigfin, .bigfin, .bigfin, .bigfin, .cuttlefish, .cuttlefish]
        case .webfootBoat: [.webfoot, .webfoot, .webfoot, .webfoot, .webfoot, .cuttlefish, .cuttlefish, .cuttlefish, .octopus]
        case .swordtipBoat: [.swordtip, .swordtip, .swordtip, .swordtip, .swordtip, .swordtip, .flying, .flying, .hairtail]
        case .tairaba: [.redBream, .redBream, .redBream, .redBream, .redBream, .redBream, .flounder, .flounder, .blackRockfish]
        case .jigging: [.kingMackerel, .kingMackerel, .kingMackerel, .kingMackerel, .kingMackerel, .mackerel, .mackerel, .mackerel, .redBream]
        case .hairtailBoat: [.hairtail, .hairtail, .hairtail, .hairtail, .hairtail, .hairtail, .hairtail, .swordtip, .flying]
        case .squidLights: [.swordtip, .swordtip, .swordtip, .swordtip, .flying, .flying, .flying, .flying, .hairtail]
        }
    }
    /// Who is there at this hour.
    func residents(_ light: Light) -> [Species] { crowd.filter { $0.lights.contains(light) } }
}

extension Trip {
    /// The hours of the clock a boat leaves at. It waits for nobody.
    var sailings: [Int] { (hours.contains(.day) ? [6, 10, 14] : []) + (hours.contains(.night) ? [19, 22] : [17]) }
    /// The days of the week a far boat goes out on, 1 being Sunday. The near ones go every day.
    var weekdays: [Int]? {
        switch self {
        case .tairaba: [7]
        case .jigging: [1]
        case .hairtailBoat: [4, 7]
        case .squidLights: [6, 1]
        default: nil
        }
    }
    /// What light it is out in, leaving at this hour of the clock.
    func light(leavingAt hour: Int) -> Light {
        let wanted: Light = hour < 16 ? .day : hour < 19 ? .dusk : .night
        return hours.contains(wanted) ? wanted : hours[0]
    }
    /// The next times it leaves, soonest first.
    func departures(after date: Date, count: Int = 3, calendar: Calendar = .current) -> [Date] {
        var found: [Date] = []
        for day in 0..<8 where found.count < count {
            guard let morning = calendar.date(byAdding: .day, value: day, to: calendar.startOfDay(for: date)) else { continue }
            if let weekdays, !weekdays.contains(calendar.component(.weekday, from: morning)) { continue }
            found += sailings.compactMap { calendar.date(bySettingHour: $0, minute: 0, second: 0, of: morning) }.filter { $0 > date }
        }
        return Array(found.prefix(count))
    }
}

/// The clock of the game. Boats leave by it, and the rocks are rested from by it. It runs twelve times as fast as
/// the one on the wall, so that an hour of it is five minutes and nobody waits half a day for the afternoon boat.
/// It is told from the real time alone and kept nowhere, so it goes on while the game is shut.
enum GameClock {
    static let pace = 12.0
    private static let began = Date(timeIntervalSince1970: 1_798_000_000)
    /// What time it is in the game.
    static func time(at real: Date = .now) -> Date { began.addingTimeInterval(real.timeIntervalSince(began) * pace) }
    /// How long so much of the game's time is to whoever is waiting for it.
    static func wait(_ span: TimeInterval) -> TimeInterval { span / pace }
}

/// A seat on a boat, paid for ahead. The boat leaves at its hour, with them or without, and is out only so long.
struct Booking: Equatable {
    var trip: Trip
    var leaves: Date
    var returns: Date { leaves.addingTimeInterval(trip.place.stay) }
    func isOut(at date: Date) -> Bool { leaves <= date && date < returns }
}

extension Place {
    /// The spots along it, or the boats that go there.
    var trips: [Trip] { Trip.allCases.filter { $0.place == self } }
}

/// The sea at one place and hour. Its water, tide and where the squid are follow the date, so each day is a day of its own.
struct Sea: Equatable {
    var place = Place.breakwater
    var trip: Trip?         // the boat they are on, if they chose one
    var light = Light.dusk
    var water = Water.clear
    var tide = 0.0          // -1 low water ... 1 high
    var rising = true
    var current = 0.0       // 0 slack ... 1 running hard
    /// Meters out to where the bait, and the squid after it, have gathered. Nothing if they are spread about evenly.
    var school: Double?
    var sky = Sky.fair
    var wind = 0.0          // m/s
    var headwind = 0.0      // -1 from behind the angler ... 1 in the face, looking straight out
    var windSide = 1.0      // 1 when what there is of it across comes from the right, -1 from the left
    var run: Int?           // the strip of the fan the bait is running in today, -2 the far left ... 2 the far right
    var wave = 0.0          // meters

    /// The spot or the boat, if it is one of this place.
    var spot: Trip? { trip?.place == place ? trip : nil }
    /// Who can be met here now: those of the spot or of what the boat went out for, or whoever lives at the place.
    var residents: [Species] {
        let there = spot?.residents(light) ?? []
        return there.isEmpty ? place.residents(light) : there
    }
    func depth(at x: Double) -> Double { spot?.depth(at: x) ?? place.depth(at: x) }
    /// How much faster the rig falls. Over deeper ground a boat ties on more lead, so the bottom is as long away as ever.
    var rig: Double { place.rig * (place.isAfloat ? depth(at: 0) / place.depth(at: 0) : 1) }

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
    func carry(_ egi: Egi, facing aim: Double = 0) -> Double { 1 - 0.028 * wind * headwind(facing: aim) * min(1.6, 20 / egi.weight) }
    /// How much of the wind is in the face of one turned `aim` radians to the right. Turning from a side wind puts
    /// it behind the throw, and turning into it shortens the throw.
    func headwind(facing aim: Double) -> Double { cos(windSide * acos(max(-1, min(1, headwind))) - aim) }
    /// How many are to be found one way, against how many straight water holds: most where the bait runs, and
    /// fewer the further from it.
    func plenty(in lane: Int) -> Int {
        guard let run else { return 0 }
        return abs(lane - run) == 0 ? 1 : abs(lane - run) == 1 ? 0 : -1
    }
    /// How much of what happens down there the wind leaves in the line, bellying it out. A thin line catches less of it.
    func quiet(_ line: Line) -> Double { 1 - min(0.4, 0.045 * max(0, wind - 2) * line.pe / 0.6) }

    /// The sea of a given day. High water brings the squid in to feed in the shallows, low water sends them out to
    /// the deep, and at dusk they come closer. The tide turns about twice a day, and runs hardest between its turns.
    static func on(_ date: Date, at place: Place, _ light: Light, trip: Trip? = nil, calendar: Calendar = .current) -> Sea {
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
        return Sea(place: place, trip: trip, light: light, water: stained ? .stained : .clear, tide: tide, rising: sin(turn) < 0,
                   current: abs(sin(turn)) * range * place.exposure, school: min(reach.upperBound, max(reach.lowerBound, school - inshore)),
                   sky: sky, wind: wind * (place == .harbor ? 0.6 : 1), headwind: headwind,
                   windSide: Int(blow * 64) % 2 == 0 ? 1 : -1, run: (Int(blow * 1000) + Int(place.seed % 5)) % 5 - 2, wave: wave)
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
