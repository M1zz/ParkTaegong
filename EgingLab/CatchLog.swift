import Foundation
import Observation

/// Every squid landed, kept between launches. Each entry is written by the game the moment the squid
/// comes up; the angler may add a note to it afterwards.
@Observable
final class CatchLog {
    struct Entry: Identifiable, Codable, Equatable {
        var id = UUID()
        var date = Date()
        var weightKg: Double
        var egiName: String
        var fightSeconds: Double
        var hour: String        // the hour in the game's world, as its clock showed it
        var memo = ""
    }

    private static let key = "catchLog"
    /// Off while a staged screenshot fills the log with examples, so they never replace the real one.
    @ObservationIgnored var saves = true

    var entries: [Entry] {
        didSet { if saves { UserDefaults.standard.set(try? JSONEncoder().encode(entries), forKey: Self.key) } }
    }

    init() {
        let saved = UserDefaults.standard.data(forKey: Self.key)
        entries = saved.flatMap { try? JSONDecoder().decode([Entry].self, from: $0) } ?? []
    }

    func add(_ record: CatchRecord, light: Light) {
        entries.insert(Entry(weightKg: record.weightKg, egiName: record.egiName,
                             fightSeconds: record.fightSeconds, hour: light.clock), at: 0)
    }
}
