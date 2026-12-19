import SwiftUI

/// What anglers call a squid by its weight.
enum SquidClass: Int, CaseIterable, Identifiable {
    case potato, sweetPotato, middling, kilo, trophy
    var id: Int { rawValue }

    /// The lightest of the class, in kg.
    var from: Double { [0, 0.35, 0.6, 1.0, 1.5][rawValue] }

    init(weightKg: Double) {
        self = Self.allCases.last { weightKg >= $0.from } ?? .potato
    }

    var name: String {
        switch self {
        case .potato: "감자"
        case .sweetPotato: "고구마"
        case .middling: "중치"
        case .kilo: "키로급"
        case .trophy: "대물"
        }
    }

    var range: String {
        guard let next = Self(rawValue: rawValue + 1) else { return String(format: "%.1fkg~", from) }
        return String(format: from == 0 ? "~%2$gkg" : "%1$g~%2$gkg", from, next.from)
    }
}

/// The collection: one place for every size of squid at every hour. It is read from the catch log and
/// keeps nothing of its own, so squid landed before there was a collection are already in it.
struct SquidCollection {
    struct Place: Hashable {
        let size: SquidClass
        let light: Light
    }

    let catches: [Place: [CatchLog.Entry]]      // heaviest first
    static let total = SquidClass.allCases.count * Light.allCases.count
    var filled: Int { catches.count }

    init(_ entries: [CatchLog.Entry]) {
        catches = Dictionary(grouping: entries.filter { $0.light != nil }) {
            Place(size: SquidClass(weightKg: $0.weightKg), light: $0.light ?? .dusk)
        }.mapValues { $0.sorted { $0.weightKg > $1.weightKg } }
    }
}

extension CatchLog.Entry {
    var light: Light? { Light.allCases.first { $0.clock == hour } }
}

/// The collection, and under it the log of every catch.
struct CollectionSheet: View {
    @Bindable var log: CatchLog
    @State private var opened: SquidCollection.Place?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let collection = SquidCollection(log.entries)
        NavigationStack {
            List {
                Section {
                    grid(collection)
                        .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                        .listRowBackground(Color.clear)
                } header: {
                    HStack {
                        Text("무늬오징어")
                        Spacer()
                        Text("\(collection.filled) / \(SquidCollection.total)")
                            .monospacedDigit()
                            .foregroundStyle(collection.filled == SquidCollection.total ? Color.yellow : .secondary)
                    }
                    .font(.headline)
                    .textCase(nil)
                }
                catches
            }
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

    private func grid(_ collection: SquidCollection) -> some View {
        Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            GridRow {
                Color.clear.frame(width: 52, height: 1)
                ForEach(Light.allCases) { light in
                    HStack(spacing: 4) {
                        Image(systemName: light.symbol)
                        Text(light.label.localized)
                    }
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                }
            }
            ForEach(SquidClass.allCases) { size in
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
                    ForEach(Light.allCases) { light in
                        let place = SquidCollection.Place(size: size, light: light)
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
        VStack(spacing: 4) {
            SquidPicture(size: place.size, found: caught != nil)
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
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(place.size.name.localized), \(place.light.label.localized)")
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
                            Spacer()
                            Text(entry.date.formatted(date: .abbreviated, time: .shortened))
                                .font(.caption)
                                .foregroundStyle(.secondary)
                        }
                        Text("\(entry.egiName) · \(entry.hour)")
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

    var body: some View {
        List {
            if let best = entries.first {
                Section {
                    SquidModelView(weightKg: best.weightKg)
                        .frame(height: 280)
                        .listRowInsets(EdgeInsets())
                }
                Section {
                    LabeledContent("가장 무거운 것", value: String(format: "%.2f kg", best.weightKg))
                    LabeledContent("에기", value: best.egiName)
                    LabeledContent("잡은 날", value: best.date.formatted(date: .abbreviated, time: .shortened))
                    LabeledContent("잡은 수", value: "\(entries.count)")
                }
            }
        }
        .navigationTitle("\(place.size.name.localized) · \(place.light.label.localized)")
        .navigationBarTitleDisplayMode(.inline)
    }
}

/// The squid from above, as large as its class is beside the others.
struct SquidPicture: View {
    let size: SquidClass
    let found: Bool
    private static let photo = GameAssets.url("squid_aori_cutout.png").flatMap { UIImage(contentsOfFile: $0.path) }

    var body: some View {
        if let photo = Self.photo {
            Image(uiImage: photo)
                .renderingMode(found ? .original : .template)
                .resizable()
                .scaledToFit()
                .foregroundStyle(.white.opacity(0.22))
                .scaleEffect(0.5 + 0.125 * Double(size.rawValue))
        }
    }
}

private extension Light {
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
