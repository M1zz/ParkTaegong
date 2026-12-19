import Foundation
import Observation

/// How each egi has done: of the casts made with it, how many drew a bite. Kept between launches.
@Observable
final class EgiTally {
    struct Count: Codable, Equatable {
        var casts = 0
        var bitten = 0
        /// 0...1, or nothing before the first cast.
        var rate: Double? { casts > 0 ? Double(bitten) / Double(casts) : nil }
    }

    private static let key = "egiTally"
    /// Off while a staged screenshot shows examples.
    @ObservationIgnored var saves = true
    @ObservationIgnored private var bittenThisCast = false

    private(set) var counts: [String: Count] {
        didSet { if saves { UserDefaults.standard.set(try? JSONEncoder().encode(counts), forKey: Self.key) } }
    }

    init(counts: [String: Count]? = nil) {
        let saved = UserDefaults.standard.data(forKey: Self.key)
        self.counts = counts ?? saved.flatMap { try? JSONDecoder().decode([String: Count].self, from: $0) } ?? [:]
    }

    func cast(_ egi: Egi) {
        bittenThisCast = false
        counts[egi.id, default: Count()].casts += 1
    }

    /// A second bite on the same cast is the same success.
    func bite(_ egi: Egi) {
        guard !bittenThisCast, counts[egi.id] != nil else { return }
        bittenThisCast = true
        counts[egi.id]?.bitten += 1
    }

    #if DEBUG
    func stage(_ examples: [String: Count]) {
        saves = false
        counts = examples
    }
    #endif
}

extension EgiTally {
    /// "적중률 70% · 23번 중 16번"
    func summary(of egi: Egi) -> String {
        guard let count = counts[egi.id], let rate = count.rate else { return "적중률은 던져 보면 나옵니다".localized }
        return String(format: "적중률 %1$d%% · %2$d번 중 %3$d번".localized, Int((rate * 100).rounded()), count.casts, count.bitten)
    }
}
