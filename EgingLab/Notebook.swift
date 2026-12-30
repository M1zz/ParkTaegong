import LeeoKit
import SwiftUI

/// The angler's notebook on one kind: what they have found out about it, a leaf at a time, by landing it.
/// It is read from the catch log and keeps nothing of its own.
struct Notebook {
    /// What gets written down, in the order it is found out.
    enum Leaf: Int, CaseIterable, Identifiable {
        case met, bite, way, secret
        var id: Int { rawValue }
        /// How many have to be landed before it is written.
        var needs: Int { [1, 3, 6, 10][rawValue] }
        var title: String { ["만남", "입질", "꼬시는 법", "나의 비결"][rawValue] }
        var symbol: String { ["eye.fill", "waveform.path.ecg", "figure.fishing", "star.fill"][rawValue] }
        /// Won paid when it is written.
        var prize: Int { [2_000, 5_000, 12_000, 30_000][rawValue] }
    }

    /// What a catch earned from the notebook.
    struct Prize: Equatable {
        var leaf: Leaf?         // the last leaf it wrote
        var money = 0
        var lures = 0           // more of the lure that did it, with the last leaf of a kind
        var rod = false         // the rod that is not sold
    }
    /// Lures given with the last leaf of a kind, and the leaves over all kinds that the rod is given for.
    static let lures = 3
    static var rodAt: Int { allLeaves * 3 / 10 }

    let species: Species
    let entries: [CatchLog.Entry]       // of this kind, newest first

    init(_ species: Species, in entries: [CatchLog.Entry]) {
        self.species = species
        self.entries = entries.filter { $0.species == species }
    }

    var count: Int { entries.count }
    var leaves: Int { Leaf.allCases.count { knows($0) } }
    func knows(_ leaf: Leaf) -> Bool { count >= leaf.needs }
    /// The leaf being worked towards, and how many more it takes.
    var next: Leaf? { Leaf.allCases.first { !knows($0) } }
    var toGo: Int { next.map { $0.needs - count } ?? 0 }
    /// How far along the way to the next leaf, from the one before it.
    var progress: Double {
        guard let next else { return 1 }
        let from = next.rawValue == 0 ? 0 : Leaf.allCases[next.rawValue - 1].needs
        return Double(count - from) / Double(next.needs - from)
    }
    /// How well they know it.
    var rank: String { ["아직 못 만남", "처음 본 사이", "낯익은 사이", "손에 익음", "박사"][leaves] }
    var heaviest: CatchLog.Entry? { entries.max { $0.weightKg < $1.weightKg } }

    /// Where it lives: every stretch of shore and every boat that has it.
    var haunts: [Trip] { Trip.allCases.filter { trip in trip.hours.contains { trip.residents($0).contains(species) } } }

    // Their own secret, out of their own log: where, when and on what it has come up most.
    var bestSpot: Trip? { commonest(entries.map(\.home)) }
    var bestHour: Light? { commonest(entries.compactMap(\.light)) }
    var bestLure: String? { commonest(entries.map(\.egiName)) }

    /// The one that comes up most, the earlier in the list where two tie.
    private func commonest<T: Hashable>(_ all: [T]) -> T? {
        var counts: [T: Int] = [:], order: [T] = []
        for one in all {
            if counts[one] == nil { order.append(one) }
            counts[one, default: 0] += 1
        }
        return order.max { counts[$0]! < counts[$1]! || (counts[$0]! == counts[$1]! && order.firstIndex(of: $0)! > order.firstIndex(of: $1)!) }
    }

    /// Every leaf written so far, over all kinds, and what that makes of the angler.
    static func leaves(in entries: [CatchLog.Entry]) -> Int { Species.allCases.reduce(0) { $0 + Notebook($1, in: entries).leaves } }
    static var allLeaves: Int { Species.allCases.count * Leaf.allCases.count }
    static func title(for leaves: Int) -> String {
        let share = Double(leaves) / Double(allLeaves)
        return share >= 1 ? "바다의 박태공" : share >= 0.6 ? "바다 박사" : share >= 0.3 ? "방파제 터줏대감" : share >= 0.1 ? "동네 낚시꾼" : "초보 낚시꾼"
    }
}

/// The front of the collection: who the angler has become, and a card for every kind's notebook.
struct NotebookShelf: View {
    let entries: [CatchLog.Entry]
    let open: (Species) -> Void

    var body: some View {
        let written = Notebook.leaves(in: entries), all = Notebook.allLeaves
        VStack(spacing: 14) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Label(Notebook.title(for: written).localized, systemImage: "medal.fill")
                        .font(.title2.weight(.black)).foregroundStyle(Board.gold)
                    Spacer()
                    Text("\(written) / \(all)").font(.title3.weight(.heavy).monospacedDigit()).foregroundStyle(.white)
                }
                Bar(share: Double(written) / Double(all))
                Text("잡을수록 수첩이 적히고, 한 장 적을 때마다 상금을 받아요. 한 어종을 다 적으면 박사 뱃지와 루어 3개를 받아요.")
                    .font(.body).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                Label(written >= Notebook.rodAt ? "박태공 88M 낚싯대를 받았어요".localized
                      : String(format: "%d장을 더 적으면 박태공 88M 낚싯대를 받아요".localized, Notebook.rodAt - written), systemImage: "gift.fill")
                    .font(.body.weight(.heavy).monospacedDigit()).foregroundStyle(Board.gold).fixedSize(horizontal: false, vertical: true)
            }
            .padding(16)
            .background(Board.row, in: RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Board.gold.opacity(0.5), lineWidth: 1.5))
            .accessibilityElement(children: .combine)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                ForEach(Species.allCases) { species in
                    Button { open(species) } label: { card(Notebook(species, in: entries)) }
                        .buttonStyle(Chunky(color: Color(red: 0.09, green: 0.2, blue: 0.3)))
                }
            }
        }
        .fontDesign(.rounded)
    }

    private func card(_ book: Notebook) -> some View {
        let done = book.next == nil
        return VStack(spacing: 6) {
            SquidPicture(species: book.species, size: book.species.sizes.last ?? book.species.sizes[0], found: book.count > 0)
                .frame(height: 64)
            Text(book.species.name.localized).font(.title3.weight(.heavy)).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.6)
            HStack(spacing: 5) {
                ForEach(Notebook.Leaf.allCases) { leaf in
                    Image(systemName: leaf.symbol).font(.system(size: 13, weight: .black))
                        .foregroundStyle(book.knows(leaf) ? Board.gold : Color.white.opacity(0.18))
                }
            }
            Text(done ? "다 적었어요".localized : String(format: "%@까지 %d마리".localized, (book.next?.title ?? "").localized, book.toGo))
                .font(.body.weight(.semibold).monospacedDigit()).foregroundStyle(done ? Board.gold : Color.white.opacity(0.7))
                .lineLimit(1).minimumScaleFactor(0.6)
            Bar(share: book.progress).frame(height: 8)
        }
        .padding(.horizontal, 12).padding(.vertical, 12)
        .frame(maxWidth: .infinity)
        .overlay { if done { RoundedRectangle(cornerRadius: 14).strokeBorder(Board.gold, lineWidth: 2) } }
        .overlay(alignment: .topTrailing) {
            // The badge of one who has written all there is of it.
            if done { Image(systemName: "rosette").font(.system(size: 24, weight: .black)).foregroundStyle(Board.gold).padding(8) }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(book.species.name.localized)
        .accessibilityValue("\(book.rank.localized), \(book.leaves) / \(Notebook.Leaf.allCases.count)")
    }
}

/// A lit bar: how much of something is done.
private struct Bar: View {
    let share: Double
    var body: some View {
        GeometryReader { space in
            ZStack(alignment: .leading) {
                Capsule().fill(Color.black.opacity(0.45))
                Capsule().fill(LinearGradient(colors: [Board.gold, Board.brass], startPoint: .top, endPoint: .bottom))
                    .frame(width: share <= 0 ? 0 : max(10, space.size.width * min(1, share)))
            }
        }
        .frame(height: 12)
        .accessibilityHidden(true)
    }
}

/// One kind's notebook: its leaves, written or still to be earned, and under them every size and look of it and every one landed.
struct NotebookPage: View {
    let species: Species
    @Bindable var log: CatchLog
    let collection: SquidCollection
    let openPlace: (SquidCollection.Place) -> Void
    let openLook: (SquidCollection.Look) -> Void

    var body: some View {
        let book = Notebook(species, in: log.entries)
        List {
            Section {
                VStack(spacing: 8) {
                    if let heaviest = book.heaviest {
                        SquidModelView(species: species, weightKg: heaviest.weightKg).frame(height: 220)
                    } else {
                        SquidPicture(species: species, size: species.sizes.last ?? species.sizes[0], found: false).frame(height: 140).padding(.vertical, 20)
                    }
                    Text(book.rank.localized).font(.title2.weight(.black)).foregroundStyle(Board.gold)
                    Text(book.count == 0 ? "아직 한 마리도 못 잡았어요".localized
                         : String(format: "%d마리 · 가장 큰 놈 %@".localized, book.count, (book.heaviest?.weightKg ?? 0).kilos))
                        .font(.body.weight(.semibold).monospacedDigit()).foregroundStyle(.white.opacity(0.8))
                }
                .frame(maxWidth: .infinity)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
            Section {
                ForEach(Notebook.Leaf.allCases) { leaf(book, $0) }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets(top: 5, leading: 0, bottom: 5, trailing: 0))
                    .listRowSeparator(.hidden)
            }
            Section {
                VStack(spacing: 10) {
                    grid
                    looks
                }
                .listRowInsets(EdgeInsets(top: 4, leading: 0, bottom: 4, trailing: 0))
                .listRowBackground(Color.clear)
            } header: {
                HStack {
                    Text("크기와 시간")
                    Spacer()
                    Text("\(collection.filled(species)) / \(SquidCollection.total(species))").monospacedDigit()
                        .foregroundStyle(collection.filled(species) == SquidCollection.total(species) ? Board.gold : .secondary)
                }
                .font(.title3.weight(.heavy)).textCase(nil)
            }
            catches
        }
        .leeoWarmth(book.next == nil)       // 조명 변화: 다 적은 수첩에는 따뜻한 빛이 든다
        .page(species.name.localized)
    }

    /// A leaf: what is written on it, or what it takes to have it written.
    private func leaf(_ book: Notebook, _ leaf: Notebook.Leaf) -> some View {
        let known = book.knows(leaf)
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(leaf.title.localized, systemImage: known ? leaf.symbol : "lock.fill")
                    .font(.title3.weight(.heavy)).foregroundStyle(known ? Board.gold : Color.white.opacity(0.45))
                Spacer()
                if !known {
                    Text(String(format: "%d마리 더 · %@".localized, leaf.needs - book.count, leaf.prize.won))
                        .font(.body.weight(.heavy).monospacedDigit()).foregroundStyle(.white.opacity(0.7))
                }
            }
            if known {
                ForEach(lines(book, leaf), id: \.self) { line in
                    Text(line).font(.body).foregroundStyle(.white).fixedSize(horizontal: false, vertical: true)
                }
            } else {
                Text(String(format: "%d마리를 잡으면 적혀요".localized, leaf.needs)).font(.body).foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(known ? Board.row : Color.white.opacity(0.04), in: RoundedRectangle(cornerRadius: 16))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(known ? Board.gold.opacity(0.55) : Color.white.opacity(0.12), style: StrokeStyle(lineWidth: 1.5, dash: known ? [] : [6, 5])))
        .accessibilityElement(children: .combine)
    }

    private func lines(_ book: Notebook, _ leaf: Notebook.Leaf) -> [String] {
        switch leaf {
        case .met:
            [species.hint.localized,
             String(format: "사는 곳 · %@".localized, book.haunts.map { $0.name.localized }.joined(separator: ", ")),
             String(format: "나오는 때 · %@".localized, species.lights.map { $0.label.localized }.joined(separator: ", "))]
        case .bite: [species.take.sign.localized]
        case .way: [species.method.localized]
        case .secret:
            [book.bestSpot.map { String(format: "가장 많이 잡은 곳 · %@".localized, $0.name.localized) },
             book.bestHour.map { String(format: "가장 많이 잡은 때 · %@".localized, $0.label.localized) },
             book.bestLure.map { String(format: "가장 잘 먹힌 루어 · %@".localized, $0) }].compactMap { $0 }
        }
    }

    /// A stamp for each look: its name stands there from the start, and lights up once one is landed.
    private var looks: some View {
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: 4), spacing: 8) {
            ForEach(Individual.Trait.allCases) { trait in
                let look = SquidCollection.Look(species: species, trait: trait), count = collection.looks[look]?.count ?? 0
                Button { openLook(look) } label: {
                    VStack(spacing: 2) {
                        Text(trait.rawValue.localized).font(.body.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.6)
                        Text(count == 0 ? "?" : "×\(count)").font(.body.monospacedDigit()).opacity(0.8)
                    }
                    .foregroundStyle(count == 0 ? Color.secondary : trait.color)
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(count == 0 ? Color.white.opacity(0.05) : trait.color.opacity(0.18), in: RoundedRectangle(cornerRadius: 10))
                }
                .buttonStyle(.plain)
                .disabled(count == 0)
                .accessibilityLabel(trait.rawValue.localized)
                .accessibilityValue(count == 0 ? "아직 못 잡음".localized : "\(count)")
            }
        }
    }

    private var grid: some View {
        Grid(horizontalSpacing: 8, verticalSpacing: 8) {
            GridRow {
                Color.clear.frame(width: 60, height: 1)
                ForEach(species.lights) { light in
                    HStack(spacing: 4) {
                        Image(systemName: light.symbol)
                        Text(light.label.localized)
                    }
                    .font(.body.weight(.semibold))
                    .foregroundStyle(.secondary)
                }
            }
            ForEach(species.sizes) { size in
                GridRow {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(size.name.localized).font(.body.weight(.semibold))
                        Text(size.range).font(.body.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .frame(width: 60, alignment: .leading)
                    ForEach(species.lights) { light in
                        let place = SquidCollection.Place(species: species, size: size, light: light)
                        Button { openPlace(place) } label: { card(place, collection.catches[place]) }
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
                .font(.body.weight(.semibold).monospacedDigit())
                .foregroundStyle(caught == nil ? Color.secondary : Color(red: 1, green: 0.85, blue: 0.4))
        }
        .padding(.vertical, 8)
        .padding(.horizontal, 6)
        .frame(maxWidth: .infinity)
        .background(place.light.water.opacity(caught == nil ? 0.25 : 1), in: RoundedRectangle(cornerRadius: 12))
        .overlay(alignment: .topTrailing) {
            if let caught, caught.count > 1 {
                Text("×\(caught.count)").font(.body.weight(.bold).monospacedDigit()).foregroundStyle(.white.opacity(0.85)).padding(5)
            }
        }
        // Landed by feel it is framed in gold; only ever landed while looking, an eye says so.
        .overlay { if byFeel { RoundedRectangle(cornerRadius: 12).strokeBorder(Color.byFeel, lineWidth: 2) } }
        .overlay(alignment: .topLeading) {
            if let caught, !byFeel, caught.contains(where: { $0.blind == false }) {
                Image(systemName: "eye.fill").font(.body).foregroundStyle(.white.opacity(0.7)).padding(5)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(place.species.name.localized), \(place.size.name.localized), \(place.light.label.localized)")
        .accessibilityValue(caught?.first.map { $0.weightKg.kilos } ?? "아직 못 잡음".localized)
    }

    /// Every one of this kind landed, written by the game as it came up; the note is the angler's.
    @ViewBuilder
    private var catches: some View {
        if log.entries.contains(where: { $0.species == species }) {
            Section {
                ForEach($log.entries) { $entry in
                    if entry.species == species {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(alignment: .firstTextBaseline) {
                                Text(entry.weightKg.kilos).font(.title3.weight(.heavy).monospacedDigit())
                                if let blind = entry.blind {
                                    Image(systemName: blind ? "hand.raised.fingers.spread.fill" : "eye.fill")
                                        .font(.body)
                                        .foregroundStyle(blind ? Color.byFeel : .secondary)
                                        .accessibilityLabel((blind ? "손끝으로 낚음" : "물속을 보고 낚음").localized)
                                }
                                Spacer()
                                Text(entry.date.formatted(date: .abbreviated, time: .omitted)).font(.body).foregroundStyle(.secondary)
                            }
                            Text("\(entry.egiName) · \(entry.home.name.localized) · \(entry.hour)").font(.body).foregroundStyle(.secondary)
                            Text(entry.individual.summary).font(.body.monospacedDigit()).foregroundStyle(.secondary)
                            TraitLine(traits: entry.individual.marks)
                            TextField("메모", text: $entry.memo, axis: .vertical).font(.body)
                        }
                        .swipeActions {
                            Button("지우기", role: .destructive) { log.entries.removeAll { $0.id == entry.id } }
                        }
                    }
                }
            } header: {
                Text("조과").font(.title3.weight(.heavy)).textCase(nil)
            }
            .listRowBackground(Board.row)
        }
    }
}
