import Foundation
import Observation

/// Every squid landed, kept between launches. Each entry is written by the game the moment the squid
/// comes up; the angler may add a note to it afterwards.
@Observable
final class CatchLog {
    struct Entry: Identifiable, Codable, Equatable {
        var id = UUID()
        var date = Date()
        var species = Species.bigfin
        var weightKg: Double
        var egiName: String
        var fightSeconds: Double
        var hour: String        // the hour in the game's world, as its clock showed it
        /// Caught by feel alone, never looking under the water. Nothing for those logged before this was kept.
        var blind: Bool?
        var place: Place?       // nothing for those logged when there was only one
        var spot: Trip?         // which stretch of the shore, or which boat; nothing for those logged before it was kept
        var memo = ""
        var soldFor: Int?       // won, once it went to the market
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

    func add(_ record: CatchRecord, sea: Sea, blind: Bool) {
        entries.insert(Entry(species: record.species, weightKg: record.weightKg, egiName: record.egiName,
                             fightSeconds: record.fightSeconds, hour: sea.light.clock, blind: blind, place: sea.place, spot: sea.spot), at: 0)
    }
}

extension CatchLog.Entry {
    /// Squid logged before there was a second kind say nothing of theirs: they are bigfin.
    init(from decoder: Decoder) throws {
        let values = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try values.decode(UUID.self, forKey: .id),
                  date: try values.decode(Date.self, forKey: .date),
                  species: try values.decodeIfPresent(Species.self, forKey: .species) ?? .bigfin,
                  weightKg: try values.decode(Double.self, forKey: .weightKg),
                  egiName: try values.decode(String.self, forKey: .egiName),
                  fightSeconds: try values.decode(Double.self, forKey: .fightSeconds),
                  hour: try values.decode(String.self, forKey: .hour),
                  blind: try values.decodeIfPresent(Bool.self, forKey: .blind),
                  place: try values.decodeIfPresent(Place.self, forKey: .place),
                  spot: try values.decodeIfPresent(Trip.self, forKey: .spot),
                  memo: try values.decode(String.self, forKey: .memo),
                  soldFor: try values.decodeIfPresent(Int.self, forKey: .soldFor))
    }
}
