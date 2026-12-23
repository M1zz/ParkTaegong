import SwiftUI

/// The collection: one place for every size of every kind at every hour. It is read from the catch log and
/// keeps nothing of its own, so squid landed before there was a collection are already in it.
struct SquidCollection {
    struct Place: Hashable {
        let species: Species
        let size: SizeClass
        let light: Light
    }

    /// One look of one kind: the females, the golden ones.
    struct Look: Hashable {
        let species: Species
        let trait: Individual.Trait
    }

    let catches: [Place: [CatchLog.Entry]]      // heaviest first
    let looks: [Look: [CatchLog.Entry]]         // heaviest first
    var filled: Int { catches.count }
    /// Places where at least one was landed by feel alone.
    func golden(_ species: Species) -> Int { catches.count { $0.key.species == species && $0.value.contains { $0.blind == true } } }
    func filled(_ species: Species) -> Int { catches.keys.count { $0.species == species } }
    static func total(_ species: Species) -> Int { species.sizes.count * species.lights.count }

    init(_ entries: [CatchLog.Entry]) {
        catches = Dictionary(grouping: entries.filter { $0.light != nil }) {
            Place(species: $0.species, size: $0.species.size(of: $0.weightKg), light: $0.light ?? .dusk)
        }.mapValues { $0.sorted { $0.weightKg > $1.weightKg } }
        var looks: [Look: [CatchLog.Entry]] = [:]
        for entry in entries.sorted(by: { $0.weightKg > $1.weightKg }) {
            for trait in entry.individual.traits { looks[Look(species: entry.species, trait: trait), default: []].append(entry) }
        }
        self.looks = looks
    }
}

extension CatchLog.Entry {
    var light: Light? { Light.allCases.first { $0.clock == hour } }
}

/// The collection: the angler's notebooks, one for every kind.
struct CollectionSheet: View {
    @Bindable var log: CatchLog
    let contest: Contest
    @State var opened: SquidCollection.Place?
    @State private var looked: SquidCollection.Look?
    @State var reading: Species?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let collection = SquidCollection(log.entries)
        NavigationStack {
            List {
                Section {
                    NotebookShelf(entries: log.entries) { reading = $0 }
                        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 8, trailing: 0))
                        .listRowBackground(Color.clear)
                }
                ContestSection(contest: contest)
            }
            .onAppear { contest.refresh(log) }
            .board("도감") { dismiss() }
            .navigationDestination(item: $reading) { species in
                NotebookPage(species: species, log: log, collection: collection, openPlace: { opened = $0 }, openLook: { looked = $0 })
                    .navigationDestination(item: $opened) { place in
                        CollectionPage(title: "\(place.size.name.localized) · \(place.light.label.localized)", entries: collection.catches[place] ?? [])
                    }
                    .navigationDestination(item: $looked) { look in
                        CollectionPage(title: "\(look.species.name.localized) · \(look.trait.rawValue.localized)", entries: collection.looks[look] ?? [])
                    }
            }
        }
        .tint(.white)
        .preferredColorScheme(.dark)
    }
}

/// One place in the collection, with every one caught there: tap one to turn it by hand. The heaviest comes first.
private struct CollectionPage: View {
    let title: String
    let entries: [CatchLog.Entry]
    @State private var chosen: UUID?
    @State private var brag: Brag?

    private var shown: CatchLog.Entry? { entries.first { $0.id == chosen } ?? entries.first }

    var body: some View {
        List {
            if let shown {
                Section {
                    SquidModelView(species: shown.species, weightKg: shown.weightKg)
                        .id(shown.id)
                        .frame(height: 280)
                        .listRowInsets(EdgeInsets())
                }
                .listRowBackground(Board.row)
                Section {
                    LabeledContent("무게", value: shown.weightKg.kilos)
                    if let length = shown.individual.length { LabeledContent("길이", value: String(format: "%.1fcm", length)) }
                    LabeledContent("생김새", value: shown.individual.traits.map { $0.rawValue.localized }.joined(separator: ", "))
                    LabeledContent("루어", value: shown.egiName)
                    LabeledContent("잡은 날", value: shown.date.formatted(date: .abbreviated, time: .shortened))
                }
                .listRowBackground(Board.row)
                if entries.count > 1 {
                    Section(String(format: "%d마리".localized, entries.count)) {
                        ForEach(entries) { entry in
                            Button { chosen = entry.id } label: {
                                HStack(spacing: 10) {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(entry.weightKg.kilos).font(.subheadline.weight(.semibold).monospacedDigit())
                                        Text(entry.individual.summary).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    TraitLine(traits: entry.individual.marks)
                                    if entry.blind == true { Image(systemName: "hand.raised.fingers.spread.fill").font(.caption).foregroundStyle(Color.byFeel) }
                                    Image(systemName: "checkmark").font(.caption.weight(.bold)).opacity(entry.id == shown.id ? 1 : 0)
                                }
                                .contentShape(.rect)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .listRowBackground(Board.row)
                }
            }
        }
        .page(title) {
            if let shown {
                Button { brag = Brag(entry: shown) } label: {
                    Image(systemName: "square.and.arrow.up").font(.system(size: 17, weight: .black)).foregroundStyle(.white).frame(width: 44, height: 44)
                }
                .buttonStyle(Chunky(color: Color(red: 0.75, green: 0.5, blue: 0.1), isRound: true))
                .accessibilityLabel("자랑하기")
            }
        }
        .bragging($brag)
    }
}

/// What is special about one, in small words. Nothing for one with nothing special.
struct TraitLine: View {
    let traits: [Individual.Trait]

    var body: some View {
        if !traits.isEmpty {
            HStack(spacing: 5) {
                ForEach(traits) { trait in
                    Text(trait.rawValue.localized)
                        .font(.body.weight(.bold))
                        .foregroundStyle(trait.color)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(trait.color.opacity(0.18), in: Capsule())
                }
            }
        }
    }
}

extension Individual.Trait {
    var color: Color {
        switch self {
        case .female: Color(red: 1, green: 0.6, blue: 0.7)
        case .male: Color(red: 0.5, green: 0.75, blue: 1)
        case .roe: Color(red: 1, green: 0.66, blue: 0.35)
        case .plump: Color(red: 0.55, green: 0.85, blue: 0.55)
        case .slim: Color(red: 0.5, green: 0.85, blue: 0.85)
        case .dark: Color(red: 0.75, green: 0.62, blue: 0.95)
        case .pale: Color(white: 0.9)
        case .golden: Color(red: 1, green: 0.82, blue: 0.3)
        }
    }
}

/// The squid from above, as large as its class is beside the others.
struct SquidPicture: View {
    let species: Species
    let size: SizeClass
    let found: Bool
    private static let photos = Dictionary(uniqueKeysWithValues: Species.allCases.compactMap { species in
        GameAssets.url("\(species.isFish ? "fish" : "squid")_\(species.rawValue)_cutout.png").flatMap { UIImage(contentsOfFile: $0.path) }.map { (species, $0) }
    })

    var body: some View {
        if let photo = Self.photos[species] {
            Image(uiImage: photo)
                .renderingMode(found ? .original : .template)
                .resizable()
                .scaledToFit()
                .foregroundStyle(.white.opacity(0.22))
                .scaleEffect(0.5 + 0.5 * Double(size.id) / Double(species.sizes.count - 1))
        }
    }
}

extension Color {
    /// What was caught without looking under the water.
    static let byFeel = Color(red: 1, green: 0.8, blue: 0.3)
}

extension Light {
    /// The color of the sea at this hour, behind the squid.
    var water: LinearGradient {
        let (top, bottom): (Color, Color) = switch self {
        case .day: (Color(red: 0.2, green: 0.5, blue: 0.75), Color(red: 0.06, green: 0.24, blue: 0.42))
        case .dusk: (Color(red: 0.75, green: 0.38, blue: 0.28), Color(red: 0.24, green: 0.14, blue: 0.3))
        case .night: (Color(red: 0.12, green: 0.2, blue: 0.38), Color(red: 0.03, green: 0.06, blue: 0.14))
        }
        return LinearGradient(colors: [top, bottom], startPoint: .top, endPoint: .bottom)
    }
}
