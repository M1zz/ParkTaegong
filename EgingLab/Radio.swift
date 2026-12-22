import Foundation

/// What plays while the angler waits. Each station keeps to its own kind of music; the first goes round them all.
enum Station: String, CaseIterable, Identifiable {
    case mix, guitar, classical, calm, sea
    var id: String { rawValue }

    var name: String {
        switch self {
        case .mix: "섞어 듣기"
        case .guitar: "기타와 베이스"
        case .classical: "클래식"
        case .calm: "잔잔한 물결"
        case .sea: "바닷소리만"
        }
    }
    var symbol: String {
        switch self {
        case .mix: "radio"
        case .guitar: "guitars"
        case .classical: "pianokeys"
        case .calm: "water.waves"
        case .sea: "speaker.slash"
        }
    }
    /// The tunes it has to play. None, where only the sea is to be heard.
    var tunes: [Int] {
        switch self {
        case .mix: Array(SoundEngine.guitarTunes) + Array(SoundEngine.classicalTunes) + Array(SoundEngine.calmTunes)
        case .guitar: Array(SoundEngine.guitarTunes)
        case .classical: Array(SoundEngine.classicalTunes)
        case .calm: Array(SoundEngine.calmTunes)
        case .sea: []
        }
    }
    /// What comes on after `tune`: another of its own, and never the same one twice running where there is a choice.
    func next(after tune: Int, using rng: inout some RandomNumberGenerator) -> Int {
        tunes.filter { $0 != tune }.randomElement(using: &rng) ?? tunes.first ?? 0
    }
    /// How long a tune is on before the next: twice through for a short one, once for a long.
    static func airtime(of tune: Int) -> Double {
        let once = SoundEngine.seconds(of: tune)
        return once <= 0 ? 0 : once * (120 / once).rounded(.up)
    }
}
