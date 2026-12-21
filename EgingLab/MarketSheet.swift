import SwiftUI

/// The fish market: today's prices, the catch to sell at them, and the shop to spend it in.
struct MarketSheet: View {
    let model: GameModel
    @State var shopping = false
    #if DEBUG
    // `-shelf 소품` opens the shop at another shelf.
    @State private var kind = UserDefaults.standard.string(forKey: "shelf").flatMap(Shelf.init) ?? .egi
    #else
    @State private var kind = Shelf.egi
    #endif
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
        .onChange(of: purse.money) { before, now in model.ring(spent: now < before) }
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
                            Text(entry.weightKg.kilos + " · " + entry.individual.summary).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            TraitLine(traits: entry.individual.marks)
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

    private func worth(_ entry: CatchLog.Entry) -> Int { Market.price(entry.species, weightKg: entry.weightKg, on: .now, freshness: sim.freshness, individual: entry.individual) }
    private func sell(_ entries: [CatchLog.Entry]) {
        withAnimation { purse.sell(Set(entries.map(\.id)), of: model.log, on: .now, freshness: sim.freshness) }
    }

    // MARK: The shop

    private enum Shelf: String, CaseIterable, Identifiable {
        case egi = "에기", lure = "루어", rod = "로드", reel = "릴", line = "라인", kit = "소품"
        var id: String { rawValue }
    }

    private var shelf: [GearPicture.Item] {
        switch kind {
        case .egi: GearCatalog.egis.filter { $0.kind == .egi && $0.id != GearCatalog.endless }.map(GearPicture.Item.egi)
        case .lure: GearCatalog.egis.filter { $0.kind != .egi }.map(GearPicture.Item.egi)
        case .rod: GearCatalog.rods.map(GearPicture.Item.rod)
        case .reel: GearCatalog.reels.map(GearPicture.Item.reel)
        case .line: GearCatalog.lines.map(GearPicture.Item.line)
        case .kit: GearCatalog.kits.map(GearPicture.Item.kit)
        }
    }

    private var shop: some View {
        Section {
            // The shelves, each under its own sign.
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(Shelf.allCases) { shelf in
                        Button { withAnimation(.snappy) { kind = shelf } } label: {
                            Text(shelf.rawValue.localized)
                                .font(.subheadline.weight(.bold))
                                .foregroundStyle(kind == shelf ? .black : .white)
                                .padding(.horizontal, 16).frame(height: 36)
                                .background(kind == shelf ? AnyShapeStyle(Color(red: 1, green: 0.82, blue: 0.3)) : AnyShapeStyle(Color.white.opacity(0.1)), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(kind == shelf ? .isSelected : [])
                    }
                }
            }
            .listRowInsets(EdgeInsets())
            let wares = shelf.filter { $0.ware.price > 0 || $0.ware is Egi || sim.mending($0.ware) != nil }
            if let star = showpiece(of: wares) { window(star) }
            // Packs hung on the wall: pressed anywhere, one comes down to be looked over.
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 148), spacing: 12)], spacing: 14) {
                ForEach(wares) { card($0) }
            }
            .padding(.vertical, 14)
            .background { Pegboard().padding(.horizontal, -20) }
            .listRowInsets(EdgeInsets(top: 14, leading: 0, bottom: 0, trailing: 0))
        }
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    /// The one thing in the window: what would be taken in today's sea and is not in the box yet, or failing that
    /// the finest thing on the shelf that is still to be had.
    private func showpiece(of wares: [GearPicture.Item]) -> GearPicture.Item? {
        let wanted = wares.filter { !sim.owns($0.ware) }
        func bites(_ item: GearPicture.Item) -> Int { item.takers(sim)?.count { $0.why == nil } ?? 0 }
        return wanted.max { (bites($0), $0.ware.cost) < (bites($1), $1.ware.cost) }
    }

    /// The color a thing is lit and backed with: a lure's own, and brass for the rest.
    private func glow(_ item: GearPicture.Item) -> Color {
        if case .egi(let egi) = item { return egi.body.color }
        return Color(red: 1, green: 0.78, blue: 0.3)
    }

    /// The shop window: one thing under a lamp, turning a little, with a reason to want it today.
    private func window(_ item: GearPicture.Item) -> some View {
        let biting = item.takers(sim)?.filter { $0.why == nil }.map(\.species) ?? [], light = glow(item)
        return Button { opened = item } label: {
            VStack(spacing: 6) {
                Text((biting.isEmpty ? "언젠가는 이걸" : "오늘 이 바다의 한 수").localized)
                    .font(.caption.weight(.heavy)).tracking(2)
                    .foregroundStyle(Color(red: 1, green: 0.82, blue: 0.3))
                GearPicture(item: item)
                    .frame(height: 150)
                    .frame(maxWidth: .infinity)
                    .phaseAnimator([false, true]) { picture, up in
                        picture.offset(y: up ? -5 : 5).rotationEffect(.degrees(up ? -2 : 2)).scaleEffect(up ? 1.04 : 1)
                    } animation: { _ in .easeInOut(duration: 2.2) }
                    .shadow(color: light.opacity(0.9), radius: 26)
                Text(item.title).font(.title3.weight(.heavy))
                Text(item.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                if !biting.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(biting.prefix(5)) { SquidPicture(species: $0, size: $0.sizes[$0.sizes.count - 1], found: true).frame(width: 34, height: 18) }
                    }
                }
                priceTag(item.ware.cost.won, short: purse.money < item.ware.cost).padding(.top, 4)
            }
            .padding(.vertical, 18).padding(.horizontal, 14)
            .frame(maxWidth: .infinity)
            .background {
                ZStack {
                    RoundedRectangle(cornerRadius: 24).fill(Color(red: 0.07, green: 0.08, blue: 0.11))
                    // The lamp over it.
                    RadialGradient(colors: [light.opacity(0.55), light.opacity(0.12), .clear], center: UnitPoint(x: 0.5, y: 0.38), startRadius: 4, endRadius: 190)
                        .phaseAnimator([false, true]) { lamp, bright in lamp.opacity(bright ? 1 : 0.6) } animation: { _ in .easeInOut(duration: 1.6) }
                }
                .clipShape(RoundedRectangle(cornerRadius: 24))
            }
            .overlay(RoundedRectangle(cornerRadius: 24).strokeBorder(
                LinearGradient(colors: [Color(red: 1, green: 0.82, blue: 0.3), light.opacity(0.4), Color(red: 1, green: 0.82, blue: 0.3).opacity(0.5)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1.5))
            .foregroundStyle(.white)
        }
        .buttonStyle(.borderless)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .listRowInsets(EdgeInsets(top: 14, leading: 0, bottom: 0, trailing: 0))
    }

    /// A paper tag with the price on it, as it hangs from a thing in a shop.
    private func priceTag(_ text: String, short: Bool) -> some View {
        Text(text)
            .font(.subheadline.weight(.heavy).monospacedDigit())
            .foregroundStyle(.black.opacity(short ? 0.45 : 0.9))
            .padding(.horizontal, 10).padding(.vertical, 4)
            .background(Color(red: 1, green: 0.86, blue: 0.36).opacity(short ? 0.55 : 1), in: RoundedRectangle(cornerRadius: 5))
            .rotationEffect(.degrees(-3))
    }

    /// A sticker on the pack for what a lure does that the others do not.
    private func sticker(_ text: String, _ color: Color) -> some View {
        Text(text.localized).font(.system(size: 10, weight: .heavy)).foregroundStyle(.black)
            .padding(.horizontal, 6).padding(.vertical, 2)
            .background(color, in: Capsule())
    }

    /// One pack on the wall: a card in the lure's own color with a slot to hang it by, the thing itself, and its tag.
    private func card(_ item: GearPicture.Item) -> some View {
        let owned = sim.owns(item.ware), worn = item.isWorn(sim), mending = owned ? sim.mending(item.ware) : nil
        let runsOut = item.ware is Egi || (item.ware as? Extra)?.isUsedUp == true
        let price = runsOut || !owned ? item.ware.cost : mending, short = price.map { purse.money < $0 } ?? false
        let light = glow(item)
        return Button { opened = item } label: {
            VStack(alignment: .leading, spacing: 8) {
                ZStack(alignment: .top) {
                    LinearGradient(colors: [light.opacity(0.5), light.opacity(0.12)], startPoint: .top, endPoint: .bottom)
                    GearPicture(item: item)
                        .frame(height: 104)
                        .frame(maxWidth: .infinity)
                        .shadow(color: light.opacity(0.7), radius: 10)
                        .padding(.top, 18)
                    // The slot it hangs by.
                    Capsule().fill(Color.black.opacity(0.75)).frame(width: 34, height: 9).padding(.top, 7)
                }
                .frame(height: 128)
                .overlay(alignment: .topLeading) {
                    if case .egi(let egi) = item {
                        VStack(alignment: .leading, spacing: 3) {
                            if !owned { sticker("NEW", Color(red: 1, green: 0.35, blue: 0.3)) }
                            if egi.glow > 0.8 { sticker("야광", Color(red: 0.6, green: 1, blue: 0.55)) }
                            if egi.rattle { sticker("래틀", Color(red: 1, green: 0.82, blue: 0.3)) }
                            if egi.legs || sim.hasLegs(egi) { sticker("다리", Color(red: 1, green: 0.6, blue: 0.75)) }
                        }
                        .padding(8)
                    }
                }
                .overlay(alignment: .topTrailing) {
                    if owned {
                        Image(systemName: "checkmark.circle.fill").foregroundStyle(.white, .teal).font(.system(size: 18)).padding(8)
                    }
                }
                VStack(alignment: .leading, spacing: 3) {
                    Text(item.title).font(.subheadline.weight(.bold)).lineLimit(1).minimumScaleFactor(0.7)
                    Text(item.subtitle).font(.caption).foregroundStyle(.secondary).lineLimit(2, reservesSpace: kind == .reel || kind == .kit)
                    if case .egi = item, let takers = item.takers(sim) {
                        // Who would take it today.
                        HStack(spacing: 4) {
                            let biting = takers.filter { $0.why == nil }.map(\.species)
                            if biting.isEmpty { Text("오늘 여기선 안 물어요").font(.caption2).foregroundStyle(.secondary) }
                            ForEach(biting.prefix(4)) { SquidPicture(species: $0, size: $0.sizes[$0.sizes.count - 1], found: true).frame(width: 26, height: 15) }
                        }
                        .frame(height: 19)
                    }
                    if runsOut, let state = item.state(sim) { Text(state).font(.caption.monospacedDigit()).foregroundStyle(.teal) }
                    if let price, mending == nil {
                        priceTag(price.won, short: short).padding(.top, 2)
                    } else {
                        Text(mending.map { String(format: "손보기 · %@".localized, $0.won) } ?? (worn ? "쓰는 중" : "가지고 있음").localized)
                            .font(.subheadline.weight(.bold).monospacedDigit())
                            .foregroundStyle(short || mending == nil ? AnyShapeStyle(.secondary) : AnyShapeStyle(.teal))
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 12)
            }
            .multilineTextAlignment(.leading)
            .foregroundStyle(.white)
            .background(Color(red: 0.1, green: 0.11, blue: 0.14), in: RoundedRectangle(cornerRadius: 14))
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(worn ? Color.teal.opacity(0.9) : Color.white.opacity(0.12), lineWidth: worn ? 1.5 : 1))
            .shadow(color: .black.opacity(0.5), radius: 5, y: 4)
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

/// The wall the packs hang on: board with a peg hole every so often.
private struct Pegboard: View {
    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                Gradient(colors: [Color(red: 0.2, green: 0.15, blue: 0.11), Color(red: 0.12, green: 0.09, blue: 0.07)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            var holes = Path()
            for y in stride(from: 13.0, to: size.height, by: 26) {
                for x in stride(from: 13.0, to: size.width, by: 26) { holes.addEllipse(in: CGRect(x: x - 2.5, y: y - 2.5, width: 5, height: 5)) }
            }
            context.fill(holes, with: .color(.black.opacity(0.45)))
        }
        .accessibilityHidden(true)
    }
}
