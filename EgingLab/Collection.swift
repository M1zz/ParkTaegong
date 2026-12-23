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

/// The collection, and under it the log of every catch.
struct CollectionSheet: View {
    @Bindable var log: CatchLog
    let contest: Contest
    @State var opened: SquidCollection.Place?
    @State private var looked: SquidCollection.Look?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let collection = SquidCollection(log.entries)
        NavigationStack {
            List {
                Section {
                    CatchMap(entries: log.entries)
                        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 12, trailing: 0))
                        .listRowBackground(Color.clear)
                } header: {
                    Text("조과 지도").textCase(nil)
                }
                ContestSection(contest: contest)
                ForEach(Species.allCases) { page($0, collection) }
                catches
            }
            .onAppear { contest.refresh(log) }
            .board("도감") { dismiss() }
            .navigationDestination(item: $opened) { place in
                CollectionPage(title: "\(place.size.name.localized) · \(place.light.label.localized)", entries: collection.catches[place] ?? [])
            }
            .navigationDestination(item: $looked) { look in
                CollectionPage(title: "\(look.species.name.localized) · \(look.trait.rawValue.localized)", entries: collection.looks[look] ?? [])
            }
        }
        .tint(.white)
        .preferredColorScheme(.dark)
    }

    private func page(_ species: Species, _ collection: SquidCollection) -> some View {
        let filled = collection.filled(species), total = SquidCollection.total(species)
        return Section {
            VStack(spacing: 10) {
                grid(species, collection)
                looks(species, collection)
            }
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                .listRowBackground(Color.clear)
        } header: {
            HStack {
                Text(species.name.localized)
                Spacer()
                Label("\(collection.golden(species))", systemImage: "hand.raised.fingers.spread.fill")
                    .labelStyle(.titleAndIcon)
                    .monospacedDigit()
                    .foregroundStyle(Color.byFeel)
                    .padding(.trailing, 8)
                    .accessibilityLabel(String(format: "손끝으로 채운 칸 %d".localized, collection.golden(species)))
                Text("\(filled) / \(total)")
                    .monospacedDigit()
                    .foregroundStyle(filled == total ? Color.yellow : .secondary)
            }
            .font(.headline)
            .textCase(nil)
        } footer: {
            Text(species.hint.localized)
        }
        .listRowBackground(Board.row)
    }

    /// A stamp for each look: its name stands there from the start, and lights up once one is landed.
    private func looks(_ species: Species, _ collection: SquidCollection) -> some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
            ForEach(Individual.Trait.allCases) { trait in
                let look = SquidCollection.Look(species: species, trait: trait), count = collection.looks[look]?.count ?? 0
                Button { looked = look } label: {
                    VStack(spacing: 2) {
                        Text(trait.rawValue.localized).font(.caption.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.6)
                        Text(count == 0 ? "?" : "×\(count)").font(.caption2.monospacedDigit()).opacity(0.8)
                    }
                    .foregroundStyle(count == 0 ? Color.secondary : trait.color)
                    .frame(maxWidth: .infinity, minHeight: 44)
                    .background(count == 0 ? Color.white.opacity(0.05) : trait.color.opacity(0.18), in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
                .disabled(count == 0)
                .accessibilityLabel(trait.rawValue.localized)
                .accessibilityValue(count == 0 ? "아직 못 잡음".localized : "\(count)")
            }
        }
    }

    private func grid(_ species: Species, _ collection: SquidCollection) -> some View {
        Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            GridRow {
                Color.clear.frame(width: 52, height: 1)
                ForEach(species.lights) { light in
                    HStack(spacing: 4) {
                        Image(systemName: light.symbol)
                        Text(light.label.localized)
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                }
            }
            ForEach(species.sizes) { size in
                GridRow {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(size.name.localized)
                            .font(.subheadline.weight(.semibold))
                        Text(size.range)
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)
                    .frame(width: 52, alignment: .leading)
                    ForEach(species.lights) { light in
                        let place = SquidCollection.Place(species: species, size: size, light: light)
                        Button { opened = place } label: { card(place, collection.catches[place]) }
                            .buttonStyle(.plain)
                            .disabled(collection.catches[place] == nil)
                    }
                }
            }
        }
    }

    /// The photograph once one is landed, with the heaviest so far; until then only its shape.
    private func card(_ place: SquidCollection.Place, _ caught: [CatchLog.Entry]?) -> some View {
        let byFeel = caught?.contains { $0.blind == true } == true
        return VStack(spacing: 4) {
            SquidPicture(species: place.species, size: place.size, found: caught != nil)
                .frame(height: 46)
            Text(caught?.first.map { $0.weightKg.kilos } ?? "?")
                .font(.caption.weight(.semibold).monospacedDigit())
                .foregroundStyle(caught == nil ? Color.secondary : Color(red: 1, green: 0.85, blue: 0.4))
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity)
        .background(place.light.water.opacity(caught == nil ? 0.25 : 1), in: RoundedRectangle(cornerRadius: 12))
        .overlay(alignment: .topTrailing) {
            if let caught, caught.count > 1 {
                Text("×\(caught.count)")
                    .font(.caption2.weight(.bold).monospacedDigit())
                    .foregroundStyle(.white.opacity(0.85))
                    .padding(5)
            }
        }
        // Landed by feel it is framed in gold; only ever landed while looking, an eye says so.
        .overlay { if byFeel { RoundedRectangle(cornerRadius: 12).strokeBorder(Color.byFeel, lineWidth: 2) } }
        .overlay(alignment: .topLeading) {
            if let caught, !byFeel, caught.contains(where: { $0.blind == false }) {
                Image(systemName: "eye.fill")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(5)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(place.species.name.localized), \(place.size.name.localized), \(place.light.label.localized)")
        .accessibilityValue(caught?.first.map { $0.weightKg.kilos } ?? "아직 못 잡음".localized)
    }

    @ViewBuilder
    private var catches: some View {
        if !log.entries.isEmpty {
            // Written by the game as each squid comes up; the note is the angler's.
            Section("조과") {
                ForEach($log.entries) { $entry in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(entry.weightKg.kilos)
                                .font(.headline.monospacedDigit())
                            if let blind = entry.blind {
                                Image(systemName: blind ? "hand.raised.fingers.spread.fill" : "eye.fill")
                                    .font(.caption)
                                    .foregroundStyle(blind ? Color.byFeel : .secondary)
                                    .accessibilityLabel((blind ? "손끝으로 낚음" : "물속을 보고 낚음").localized)
                            }
                            Spacer()
                            Text(entry.date.formatted(date: .abbreviated, time: .shortened))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Text("\(entry.species.name.localized) · \(entry.egiName) · \(entry.place.map { $0.name.localized + " " } ?? "")\(entry.hour)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(entry.individual.summary).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        TraitLine(traits: entry.individual.marks)
                        TextField("메모", text: $entry.memo, axis: .vertical)
                            .font(.subheadline)
                    }
                }
                .onDelete { log.entries.remove(atOffsets: $0) }
            }
            .listRowBackground(Board.row)
        }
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
                        .font(.caption2.weight(.bold))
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
