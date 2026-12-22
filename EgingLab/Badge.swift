import Foundation

/// What an angler can be proud of, kept on Game Center as achievements. Each is worked out from the log alone,
/// so one earned without a signal, or before there were badges, is given the next time the log is read.
/// The names here are for the game's own words; what Game Center shows is written in App Store Connect (docs/ACHIEVEMENTS.md).
enum Badge: String, CaseIterable, Identifiable {
    case first, ten, hundred            // how many
    case kilo, monster                  // how big a bigfin
    case blind, night, limit            // how
    case squids, everything, everywhere // how widely
    case merchant                       // what it came to at the market

    var id: String { "com.leeo.EgingLab.badge." + rawValue }

    var name: String {
        switch self {
        case .first: "첫 손맛"
        case .ten: "열 마리"
        case .hundred: "백 마리"
        case .kilo: "키로급"
        case .monster: "대물"
        case .blind: "손끝으로"
        case .night: "밤낚시꾼"
        case .limit: "쿨러 가득"
        case .squids: "다리 달린 것들"
        case .everything: "바다 도감"
        case .everywhere: "발 닿는 데까지"
        case .merchant: "어시장 단골"
        }
    }

    /// Of a thousand between them all, as Game Center has it.
    var points: Int {
        switch self {
        case .first: 20
        case .ten: 40
        case .hundred: 100
        case .kilo: 60
        case .monster: 100
        case .blind: 80
        case .night: 60
        case .limit: 80
        case .squids: 100
        case .everything: 100
        case .everywhere: 80
        case .merchant: 80
        }
    }

    /// How far along it is, 0...1.
    func progress(_ log: [CatchLog.Entry], calendar: Calendar = .current) -> Double {
        func share(_ have: Int, of all: Int) -> Double { min(1, Double(have) / Double(all)) }
        let heaviest = log.filter { $0.species == .bigfin }.map(\.weightKg).max() ?? 0
        switch self {
        case .first: return share(log.count, of: 1)
        case .ten: return share(log.count, of: 10)
        case .hundred: return share(log.count, of: 100)
        case .kilo: return min(1, heaviest / 1.0)
        case .monster: return min(1, heaviest / 1.5)
        case .blind: return share(log.count { $0.blind == true }, of: 10)
        case .night: return share(log.count { $0.hour == Light.night.clock }, of: 10)
        case .limit:
            // The best day there has been.
            let days = Dictionary(grouping: log) { calendar.startOfDay(for: $0.date) }
            return share(days.values.map(\.count).max() ?? 0, of: 10)
        case .squids:
            let kinds = Species.allCases.filter { !$0.isFish }
            return share(Set(log.map(\.species)).intersection(kinds).count, of: kinds.count)
        case .everything: return share(Set(log.map(\.species)).count, of: Species.allCases.count)
        case .everywhere: return share(Set(log.compactMap(\.place)).count, of: Place.allCases.count)
        case .merchant: return share(log.compactMap(\.soldFor).reduce(0, +), of: 1_000_000)
        }
    }
}
