import SwiftUI

/// The fish market: today's prices, the catch to sell at them, and the shop to spend it in.
struct MarketSheet: View {
    let model: GameModel
    @State var shopping = false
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

    @ViewBuilder
    private var shop: some View {
        Section("에기") {
            ForEach(GearCatalog.egis.filter { $0.price > 0 }) { egi in
                ware(egi, "\(egi.name) · \(egi.colorLabel.localized)", egi.specText, .egi(egi), worn: sim.egi.id == egi.id) { sim.egi = egi }
            }
        }
        Section("로드") {
            ForEach(GearCatalog.rods.filter { $0.price > 0 }) { rod in
                ware(rod, rod.name, rod.specText, .rod(rod), worn: sim.rod.id == rod.id) { sim.rod = rod }
            }
        }
        Section("릴") {
            ForEach(GearCatalog.reels.filter { $0.price > 0 }) { reel in
                ware(reel, reel.name, reel.specText, .reel(reel), worn: sim.reel.id == reel.id) {
                    sim.reel = reel
                    sim.drag = min(sim.drag, reel.maxDrag)
                }
            }
        }
        Section("라인") {
            ForEach(GearCatalog.lines.filter { $0.price > 0 }) { line in
                ware(line, line.name, line.specText, .line(line), worn: sim.line.id == line.id) { sim.line = line }
            }
        }
    }

    private func ware(_ item: some Ware, _ title: String, _ spec: String, _ picture: GearPicture.Item, worn: Bool,
                      wear: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            GearPicture(item: picture)
                .frame(width: 72, height: 50)
                .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.subheadline.weight(.semibold))
                Text((GearCatalog.pitch[item.id] ?? "").localized).font(.caption)
                Text(spec).font(.caption2).foregroundStyle(.secondary)
            }
            Spacer(minLength: 4)
            if worn {
                Text("쓰는 중").font(.caption.weight(.semibold)).foregroundStyle(.secondary)
            } else if sim.owns(item) {
                tag("쓰기".localized, action: wear)
            } else {
                tag(item.price.won) { withAnimation { purse.buy(item, for: sim) } }
                    .disabled(purse.money < item.price)
                    .accessibilityLabel(String(format: "%@에 사기".localized, item.price.won))
            }
        }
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
