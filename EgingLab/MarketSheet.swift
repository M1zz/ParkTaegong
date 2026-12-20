import SwiftUI

/// The fish market: today's prices, the catch to sell at them, and the shop to spend it in.
struct MarketSheet: View {
    let model: GameModel
    @State var shopping = false
    @State private var kind = GearSlot.egi
    @State private var opened: GearPicture.Item?
    @Environment(\.dismiss) private var dismiss

    private var sim: EgingSimulation { model.sim }
    private var purse: Purse { model.purse }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(spacing: 14) {
                        Text(purse.money.won)
                            .font(.system(size: 36, weight: .bold, design: .rounded).monospacedDigit())
                            .contentTransition(.numericText())
                            .accessibilityLabel(String(format: "가진 돈 %@".localized, purse.money.won))
                        Picker("어시장", selection: $shopping) {
                            Text("팔기").tag(false)
                            Text("상점").tag(true)
                        }
                        .pickerStyle(.segmented)
                    }
                    .frame(maxWidth: .infinity)
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
                if shopping { shop } else { prices; catches }
            }
            // The photographs of what is for sale are taken here if the tackle box was never opened.
            .background { GearDarkroom().frame(width: 180, height: 124) }
            .navigationDestination(item: $opened) { WareView(item: $0, sim: sim, purse: purse) }
            .navigationTitle("어시장")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("완료") { dismiss() } }
            }
        }
        .sensoryFeedback(.success, trigger: purse.money)
        .preferredColorScheme(.dark)
    }

    // MARK: Selling

    private var prices: some View {
        Section {
            ForEach(Species.allCases) { species in
                let days = (0..<10).reversed().map { Market.perKilo(species, on: .now.addingTimeInterval(-86_400 * Double($0))) }
                let today = days[days.count - 1], change = today - days[days.count - 2]
                let color: Color = change > 0 ? .red : change < 0 ? .blue : .secondary
                HStack(spacing: 12) {
                    SquidPicture(species: species, size: species.sizes[species.sizes.count - 1], found: true)
                        .frame(width: 56, height: 28)
                    Text(species.name.localized).font(.subheadline.weight(.semibold)).lineLimit(1).minimumScaleFactor(0.7)
                    Spacer(minLength: 4)
                    Trend(values: days).stroke(color, style: StrokeStyle(lineWidth: 1.5, lineJoin: .round)).frame(width: 48, height: 20)
                        .accessibilityHidden(true)
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(today.won).font(.subheadline.weight(.semibold).monospacedDigit())
                        Text(change == 0 ? "–" : "\(change > 0 ? "▲" : "▼") \(abs(change).formatted())")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(color)
                    }
                }
                .accessibilityElement(children: .combine)
            }
        } header: {
            HStack {
                Text("오늘의 시세")
                Spacer()
                Text("1kg · 어제보다").fontWeight(.regular)
            }
            .textCase(nil)
        } footer: {
            Text("클수록 더 쳐 줍니다. 비가 와서 배가 못 뜨는 날은 값이 오릅니다.")
        }
    }

    @ViewBuilder
    private var catches: some View {
        let fresh = model.log.entries.filter { $0.soldFor == nil }
        let sum = fresh.reduce(0) { $0 + worth($1) }
        Section {
            if fresh.isEmpty {
                Text("팔 것이 없어요. 한 마리 낚아 오세요").font(.subheadline).foregroundStyle(.secondary)
            } else {
                Button { sell(fresh) } label: {
                    HStack {
                        Text(String(format: "%d마리 모두 팔기".localized, fresh.count))
                        Spacer()
                        Text(sum.won).monospacedDigit()
                    }
                    .font(.headline)
                    .foregroundStyle(.white)
                }
                .listRowBackground(Color.teal.opacity(0.75))
                ForEach(fresh) { entry in
                    HStack(spacing: 12) {
                        SquidPicture(species: entry.species, size: entry.species.size(of: entry.weightKg), found: true)
                            .frame(width: 56, height: 28)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("\(entry.species.name.localized) · \(entry.species.size(of: entry.weightKg).name.localized)")
                                .font(.subheadline.weight(.semibold))
                            Text(String(format: "%.2f kg", entry.weightKg)).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                        }
                        Spacer()
                        tag(worth(entry).won) { sell([entry]) }
                            .accessibilityLabel(String(format: "%@에 팔기".localized, worth(entry).won))
                    }
                }
            }
        } header: {
            Text("내가 잡은 것").textCase(nil)
        } footer: {
            Text("팔아도 조과 기록과 도감은 그대로 남습니다.")
        }
    }

    private func worth(_ entry: CatchLog.Entry) -> Int { Market.price(entry.species, weightKg: entry.weightKg, on: .now) }
    private func sell(_ entries: [CatchLog.Entry]) {
        withAnimation { purse.sell(Set(entries.map(\.id)), of: model.log, on: .now) }
    }

    // MARK: The shop

    private var shelf: [GearPicture.Item] {
        switch kind {
        case .egi: GearCatalog.egis.map(GearPicture.Item.egi)
        case .rod: GearCatalog.rods.map(GearPicture.Item.rod)
        case .reel: GearCatalog.reels.map(GearPicture.Item.reel)
        case .line: GearCatalog.lines.map(GearPicture.Item.line)
        }
    }

    private var shop: some View {
        Section {
            Picker("종류", selection: $kind) {
                ForEach(GearSlot.allCases) { Text($0.label.localized).tag($0) }
            }
            .pickerStyle(.segmented)
            .listRowInsets(EdgeInsets())
            // A plain grid in one row: pressed anywhere, a card opens.
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 148), spacing: 12)], spacing: 12) {
                ForEach(shelf.filter { $0.ware.price > 0 }) { card($0) }
            }
            .listRowInsets(EdgeInsets(top: 14, leading: 0, bottom: 0, trailing: 0))
        }
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    private func card(_ item: GearPicture.Item) -> some View {
        let owned = sim.owns(item.ware), worn = item.isWorn(sim), short = !owned && purse.money < item.ware.price
        return Button { opened = item } label: {
            VStack(alignment: .leading, spacing: 8) {
                GearPicture(item: item)
                    .frame(height: 104)
                    .frame(maxWidth: .infinity)
                    .overlay(alignment: .topTrailing) {
                        if owned {
                            Image(systemName: "checkmark.circle.fill").foregroundStyle(.white, .teal).font(.system(size: 18)).padding(8)
                        }
                    }
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.title).font(.subheadline.weight(.bold)).lineLimit(1).minimumScaleFactor(0.7)
                    Text(item.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(2, reservesSpace: kind == .reel)
                    if case .egi = item, let takers = item.takers(sim) {
                        // Who would take it today; the others stand as shadows.
                        HStack(spacing: 4) {
                            ForEach(takers, id: \.species) { taker in
                                SquidPicture(species: taker.species, size: taker.species.sizes[taker.species.sizes.count - 1], found: taker.why == nil)
                                    .frame(width: 26, height: 15)
                            }
                        }
                        .padding(.vertical, 2)
                    }
                    Text(worn ? "쓰는 중".localized : owned ? "가지고 있음".localized : item.ware.price.won)
                        .font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(short || worn ? AnyShapeStyle(.secondary) : AnyShapeStyle(.teal))
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
            }
            .multilineTextAlignment(.leading)
            .foregroundStyle(.white)
            .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 18))
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Color.teal.opacity(worn ? 0.9 : 0), lineWidth: 1.5))
        }
        .buttonStyle(.borderless)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
    }

    private func tag(_ text: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(text).font(.caption.weight(.bold).monospacedDigit()).lineLimit(1).fixedSize().padding(.horizontal, 2)
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .tint(.teal)
    }
}

/// The last days' prices as a small line.
private struct Trend: Shape {
    let values: [Int]

    func path(in rect: CGRect) -> Path {
        let low = Double(values.min() ?? 0), span = max(1, Double(values.max() ?? 1) - low)
        return Path { path in
            path.addLines(values.indices.map { i in
                CGPoint(x: rect.minX + rect.width * Double(i) / Double(values.count - 1),
                        y: rect.maxY - rect.height * (Double(values[i]) - low) / span)
            })
        }
    }
}
