import SwiftUI

/// The collection: one place for every size of every kind at every hour. It is read from the catch log and
/// keeps nothing of its own, so squid landed before there was a collection are already in it.
struct SquidCollection {
    struct Place: Hashable {
        let species: Species
        let size: SizeClass
        let light: Light
    }

    let catches: [Place: [CatchLog.Entry]]      // heaviest first
    var filled: Int { catches.count }
    /// Places where at least one was landed by feel alone.
    func golden(_ species: Species) -> Int { catches.count { $0.key.species == species && $0.value.contains { $0.blind == true } } }
    func filled(_ species: Species) -> Int { catches.keys.count { $0.species == species } }
    static func total(_ species: Species) -> Int { species.sizes.count * species.lights.count }

    init(_ entries: [CatchLog.Entry]) {
        catches = Dictionary(grouping: entries.filter { $0.light != nil }) {
            Place(species: $0.species, size: $0.species.size(of: $0.weightKg), light: $0.light ?? .dusk)
        }.mapValues { $0.sorted { $0.weightKg > $1.weightKg } }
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
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let collection = SquidCollection(log.entries)
        NavigationStack {
            List {
                ContestSection(contest: contest)
                ForEach(Species.allCases) { page($0, collection) }
                catches
            }
            .onAppear { contest.refresh(log) }
            .navigationTitle("도감")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("완료") { dismiss() }
                }
            }
            .navigationDestination(item: $opened) { place in
                CollectionPage(place: place, entries: collection.catches[place] ?? [])
            }
        }
        .tint(.white)
        .preferredColorScheme(.dark)
    }

    private func page(_ species: Species, _ collection: SquidCollection) -> some View {
        let filled = collection.filled(species), total = SquidCollection.total(species)
        return Section {
            grid(species, collection)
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
            Text(caught?.first.map { String(format: "%.2f kg", $0.weightKg) } ?? "?")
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
        .accessibilityValue(caught?.first.map { String(format: "%.2f kg", $0.weightKg) } ?? "아직 못 잡음".localized)
    }

    @ViewBuilder
    private var catches: some View {
        if !log.entries.isEmpty {
            // Written by the game as each squid comes up; the note is the angler's.
            Section("조과") {
                ForEach($log.entries) { $entry in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(alignment: .firstTextBaseline) {
                            Text(String(format: "%.2f kg", entry.weightKg))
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
                        TextField("메모", text: $entry.memo, axis: .vertical)
                            .font(.subheadline)
                    }
                }
                .onDelete { log.entries.remove(atOffsets: $0) }
            }
        }
    }
}

/// One place in the collection: its heaviest squid to turn by hand, and how it was caught.
private struct CollectionPage: View {
    let place: SquidCollection.Place
    let entries: [CatchLog.Entry]
    @State private var brag: Brag?

    var body: some View {
        List {
            if let best = entries.first {
                Section {
                    SquidModelView(species: place.species, weightKg: best.weightKg)
                        .frame(height: 280)
                        .listRowInsets(EdgeInsets())
                }
                Section {
                    LabeledContent("가장 무거운 것", value: String(format: "%.2f kg", best.weightKg))
                    LabeledContent("에기", value: best.egiName)
                    LabeledContent("잡은 날", value: best.date.formatted(date: .abbreviated, time: .shortened))
                    LabeledContent("잡은 수", value: "\(entries.count)")
                    LabeledContent("손끝으로 낚은 수", value: "\(entries.count { $0.blind == true })")
                }
            }
        }
        .navigationTitle("\(place.size.name.localized) · \(place.light.label.localized)")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            if let best = entries.first {
                Button("자랑하기", systemImage: "square.and.arrow.up") { brag = Brag(entry: best) }
            }
        }
        .bragging($brag)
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
