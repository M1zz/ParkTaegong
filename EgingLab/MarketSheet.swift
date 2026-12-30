import LeeoKit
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
    /// `-ware phantom-90mx` opens on that rod or reel, for its photograph.
    private static let staged: GearPicture.Item? = UserDefaults.standard.string(forKey: "ware").flatMap { id in
        GearCatalog.rods.first { $0.id == id }.map(GearPicture.Item.rod) ?? GearCatalog.reels.first { $0.id == id }.map(GearPicture.Item.reel)
    }
    /// What is under the hammer: the bids climbing to what it will fetch, then the stamp.
    @State private var auction: (lots: [CatchLog.Entry], bid: Int, sold: Bool)?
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
                        // Two fronts on the same quay: step under one awning or the other.
                        HStack(spacing: 12) {
                            front("어시장", "잡은 것 팔기", "fish.fill", Color(red: 0.25, green: 0.6, blue: 0.9), open: !shopping) { shopping = false }
                            front("낚시점", "채비 장만", "bag.fill", Color(red: 0.92, green: 0.3, blue: 0.25), open: shopping) { shopping = true }
                        }
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.horizontal, 3).padding(.bottom, 8)     // room for the ring and the glow of the open front, which the row would cut at its edge
                    .listRowInsets(EdgeInsets())
                    .listRowBackground(Color.clear)
                }
                .listRowBackground(Board.row)
                if shopping { shop } else { board; catches; prices }
            }
            // The photographs of what is for sale are taken here if the tackle box was never opened.
            .background { GearDarkroom().frame(width: 180, height: 124) }
            .overlay { if let auction { hammer(auction) } }
            .navigationDestination(item: $opened) { WareView(item: $0, sim: sim, purse: purse) }
            .task {
                guard let staged = Self.staged else { return }
                try? await Task.sleep(for: .seconds(1.5))
                opened = staged
            }
            .board("어시장") { dismiss() }
        }
        .sensoryFeedback(.success, trigger: purse.money)
        .onChange(of: purse.money) { before, now in model.ring(spent: now < before) }
        .preferredColorScheme(.dark)
    }

    /// A shopfront: a striped awning that stirs in the wind, and a signboard lit when they are inside.
    private func front(_ name: String, _ line: String, _ symbol: String, _ color: Color, open: Bool, enter: @escaping () -> Void) -> some View {
        Button { withAnimation(.spring(duration: 0.35, bounce: 0.3)) { enter() } } label: {
            VStack(spacing: 0) {
                TimelineView(.animation(minimumInterval: 1 / 20)) { timeline in
                    Canvas { context, size in
                        let time = timeline.date.timeIntervalSinceReferenceDate, stripes = 8, w = size.width / Double(stripes)
                        for i in 0..<stripes {
                            // Each stripe ends in a scallop that lifts as the wind goes along it.
                            let x = Double(i) * w, lift = 2.5 * sin(time * 2.4 + Double(i) * 0.9)
                            var stripe = Path()
                            stripe.move(to: CGPoint(x: x, y: 0))
                            stripe.addLine(to: CGPoint(x: x + w, y: 0))
                            stripe.addLine(to: CGPoint(x: x + w, y: size.height - 10))
                            stripe.addQuadCurve(to: CGPoint(x: x, y: size.height - 10), control: CGPoint(x: x + w / 2, y: size.height + 6 + lift))
                            stripe.closeSubpath()
                            context.fill(stripe, with: .color(i % 2 == 0 ? color : Color(white: 0.95)))
                        }
                        context.fill(Path(CGRect(x: 0, y: 0, width: size.width, height: size.height)), with: .linearGradient(
                            Gradient(colors: [.black.opacity(0.35), .clear]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
                    }
                }
                .frame(height: 30)
                .opacity(open ? 1 : 0.55)
                VStack(spacing: 3) {
                    Image(systemName: symbol).font(.system(size: 20, weight: .bold))
                    Text(name.localized).font(.title3.weight(.black))
                    Text(line.localized).font(.caption2.weight(.semibold)).opacity(0.75)
                }
                .foregroundStyle(open ? Color(red: 1, green: 0.9, blue: 0.6) : .white.opacity(0.5))
                .shadow(color: open ? Color(red: 1, green: 0.7, blue: 0.2).opacity(0.9) : .clear, radius: 8)
                .padding(.top, 2).padding(.bottom, 10)
                .frame(maxWidth: .infinity)
                .background(Color(red: 0.12, green: 0.09, blue: 0.07))
            }
            .clipShape(RoundedRectangle(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).strokeBorder(open ? Color(red: 1, green: 0.82, blue: 0.3) : Color.white.opacity(0.12), lineWidth: open ? 2 : 1))
            .scaleEffect(open ? 1 : 0.94)
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(open ? [.isButton, .isSelected] : .isButton)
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
        .listRowBackground(Board.row)
    }

    /// The board over the auction floor: every price of the day running by in lamps, and the string of bulbs it hangs under.
    private var board: some View {
        let quotes = Species.allCases.map { species -> (String, Int, Int) in
            let today = Market.perKilo(species, on: .now)
            return (species.name.localized, today, today - Market.perKilo(species, on: .now.addingTimeInterval(-86_400)))
        }
        return Section {
            VStack(spacing: 0) {
                TimelineView(.animation) { timeline in
                    Canvas { context, size in
                        let time = timeline.date.timeIntervalSinceReferenceDate
                        // A wire sagging from end to end, and bulbs along it that sway and flicker.
                        var wire = Path()
                        wire.move(to: CGPoint(x: 0, y: 4))
                        wire.addQuadCurve(to: CGPoint(x: size.width, y: 4), control: CGPoint(x: size.width / 2, y: 26))
                        context.stroke(wire, with: .color(.white.opacity(0.25)), lineWidth: 1)
                        for i in 0..<9 {
                            let u = (Double(i) + 0.5) / 9, sway = 1.5 * sin(time * 1.3 + Double(i))
                            let at = CGPoint(x: u * size.width + sway, y: 4 + 22 * 2 * u * (1 - u) * 2 + 7)
                            let bright = 0.75 + 0.25 * sin(time * 7 + Double(i) * 2.1) * sin(time * 1.7 + Double(i))
                            context.fill(Path(ellipseIn: CGRect(x: at.x - 13, y: at.y - 13, width: 26, height: 26)),
                                         with: .radialGradient(Gradient(colors: [Color(red: 1, green: 0.8, blue: 0.4).opacity(0.5 * bright), .clear]), center: at, startRadius: 0, endRadius: 13))
                            context.fill(Path(ellipseIn: CGRect(x: at.x - 4, y: at.y - 4, width: 8, height: 8)), with: .color(Color(red: 1, green: 0.93, blue: 0.7).opacity(bright)))
                        }
                    }
                }
                .frame(height: 44)
                TimelineView(.animation) { timeline in
                    Canvas { context, size in
                        // Each quote in lamps: amber, with what rose in red and what fell in blue.
                        var x = 0.0, drawn: [(GraphicsContext.ResolvedText, Double)] = []
                        for (name, price, change) in quotes {
                            let mark = change > 0 ? "▲" : change < 0 ? "▼" : "–"
                            let color: Color = change > 0 ? Color(red: 1, green: 0.35, blue: 0.3) : change < 0 ? Color(red: 0.4, green: 0.7, blue: 1) : Color(red: 1, green: 0.75, blue: 0.25)
                            let text = context.resolve(Text("\(name) ").foregroundStyle(Color(red: 1, green: 0.75, blue: 0.25))
                                + Text("\(price.formatted()) \(mark)\(abs(change).formatted())").foregroundStyle(color))
                            drawn.append((text, x))
                            x += text.measure(in: CGSize(width: 2000, height: size.height)).width + 34
                        }
                        let run = max(1, x), shift = (timeline.date.timeIntervalSinceReferenceDate * 42).truncatingRemainder(dividingBy: run)
                        for lap in [0.0, run, 2 * run] where lap - shift < size.width {
                            for (text, at) in drawn { context.draw(text, at: CGPoint(x: at + lap - shift, y: size.height / 2), anchor: .leading) }
                        }
                    }
                }
                .font(.system(size: 15, weight: .bold, design: .monospaced))
                .frame(height: 34)
                .background(Color.black, in: RoundedRectangle(cornerRadius: 8))
                .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(Color(red: 1, green: 0.75, blue: 0.25).opacity(0.35), lineWidth: 1))
                .accessibilityHidden(true)      // the same prices are in the list below
            }
            .listRowInsets(EdgeInsets())
            .listRowBackground(Color.clear)
            .listRowSeparator(.hidden)
        }
        .listRowBackground(Board.row)
    }

    @ViewBuilder
    private var catches: some View {
        let fresh = model.log.entries.filter { $0.soldFor == nil }
        let sum = fresh.reduce(0) { $0 + worth($1) }
        Section {
            if fresh.isEmpty {
                Text("팔 것이 없어요. 한 마리 낚아 오세요").font(.subheadline).foregroundStyle(.secondary)
            } else {
                Button { bid(for: fresh) } label: {
                    HStack {
                        Image(systemName: "bell.fill")
                        Text(String(format: "%d마리 모두 경매에".localized, fresh.count)).leeoRolling(fresh.count)
                        Spacer()
                        Text(sum.won).leeoRolling(sum)
                    }
                    .font(.headline)
                    .foregroundStyle(.black)
                }
                .listRowBackground(Color(red: 1, green: 0.82, blue: 0.3))
                // Each one laid out on ice in its box, with its price chalked on a card.
                ForEach(Array(fresh.enumerated()), id: \.element.id) { n, entry in
                    Button { bid(for: [entry]) } label: {
                        HStack(spacing: 12) {
                            SquidPicture(species: entry.species, size: entry.species.size(of: entry.weightKg), found: true)
                                .frame(width: 76, height: 38)
                                // The freshest still twitch.
                                .phaseAnimator([false, true]) { fish, up in
                                    fish.rotationEffect(.degrees(n % 3 == 0 ? (up ? 4 : -3) : 0), anchor: .leading)
                                } animation: { _ in .easeInOut(duration: 0.28 + 0.07 * Double(n % 4)).delay(up(n)) }
                                .shadow(color: .black.opacity(0.35), radius: 3, y: 3)
                            VStack(alignment: .leading, spacing: 1) {
                                Text("\(entry.species.name.localized) · \(entry.species.size(of: entry.weightKg).name.localized)")
                                    .font(.subheadline.weight(.heavy))
                                Text(entry.weightKg.kilos + " · " + entry.individual.summary).font(.caption.monospacedDigit()).opacity(0.7)
                                TraitLine(traits: entry.individual.marks)
                            }
                            Spacer()
                            Text(worth(entry).won)
                                .font(.subheadline.weight(.heavy).monospacedDigit())
                                .foregroundStyle(.black.opacity(0.85))
                                .padding(.horizontal, 8).padding(.vertical, 5)
                                .background(Color(red: 0.93, green: 0.85, blue: 0.68), in: RoundedRectangle(cornerRadius: 3))
                                .rotationEffect(.degrees(n % 2 == 0 ? -4 : 3))
                                .accessibilityLabel(String(format: "%@에 팔기".localized, worth(entry).won))
                        }
                        .foregroundStyle(Color(red: 0.05, green: 0.15, blue: 0.22))
                    }
                    .listRowBackground(Ice(seed: n))
                }
            }
        } header: {
            Text("내가 잡은 것").textCase(nil)
        } footer: {
            Text("팔아도 조과 기록과 도감은 그대로 남습니다.")
        }
        .listRowBackground(Board.row)
    }

    /// How long each waits before it twitches again, so they do not all go together.
    private func up(_ n: Int) -> Double { 0.6 + 0.9 * Double((n * 7) % 5) }

    private func worth(_ entry: CatchLog.Entry) -> Int { Market.price(entry.species, weightKg: entry.weightKg, on: .now, freshness: sim.freshness, individual: entry.individual) }
    private func sell(_ entries: [CatchLog.Entry]) {
        withAnimation { purse.sell(Set(entries.map(\.id)), of: model.log, on: .now, freshness: sim.freshness) }
    }

    /// Puts them under the hammer: the bids are called up to today's price, the bell goes, and the money is theirs.
    /// The price is the market's and no other; the calling is only how a market gets there.
    private func bid(for lots: [CatchLog.Entry]) {
        guard auction == nil, !lots.isEmpty else { return }
        let sum = lots.reduce(0) { $0 + worth($1) }
        auction = (lots, 0, false)
        Task { @MainActor in
            let calls = 16
            for call in 1...calls {
                // Fast at first, then the last bids come one at a time.
                try? await Task.sleep(for: .milliseconds(40 + 9 * call))
                let share = 1 - pow(1 - Double(call) / Double(calls), 2)
                withAnimation(.snappy(duration: 0.1)) { auction?.bid = call == calls ? sum : Int(Double(sum) * share / 100) * 100 }
                model.call(Double(call) / Double(calls))
            }
            withAnimation(.spring(duration: 0.3, bounce: 0.5)) { auction?.sold = true }
            sell(lots)
            try? await Task.sleep(for: .milliseconds(1100))
            withAnimation { auction = nil }
        }
    }

    private func hammer(_ auction: (lots: [CatchLog.Entry], bid: Int, sold: Bool)) -> some View {
        ZStack {
            LeeoScrim(dim: 0.6)
            VStack(spacing: 14) {
                Text((auction.sold ? "낙찰!" : "경매 중").localized)
                    .font(.system(size: auction.sold ? 44 : 20, weight: .black))
                    .foregroundStyle(auction.sold ? Color(red: 1, green: 0.3, blue: 0.25) : Color(red: 1, green: 0.82, blue: 0.3))
                    .rotationEffect(.degrees(auction.sold ? -8 : 0))
                    .padding(.horizontal, 18).padding(.vertical, 4)
                    .overlay { if auction.sold { RoundedRectangle(cornerRadius: 8).strokeBorder(Color(red: 1, green: 0.3, blue: 0.25), lineWidth: 4).rotationEffect(.degrees(-8)) } }
                HStack(spacing: -14) {
                    ForEach(auction.lots.prefix(5)) { lot in
                        SquidPicture(species: lot.species, size: lot.species.size(of: lot.weightKg), found: true).frame(width: 90, height: 46)
                    }
                }
                Text(auction.bid.won)
                    .font(.system(size: 46, weight: .black, design: .rounded).monospacedDigit())
                    .contentTransition(.numericText(value: Double(auction.bid)))
                    .foregroundStyle(.white)
            }
            .padding(28)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }

    // MARK: The shop

    private enum Shelf: String, CaseIterable, Identifiable {
        case egi = "에기", lure = "루어", rod = "로드", reel = "릴", line = "라인", kit = "소품"
        var id: String { rawValue }
    }

    private var shelf: [GearPicture.Item] {
        switch kind {
        case .egi: GearCatalog.egis.filter { $0.kind == .egi }.map(GearPicture.Item.egi)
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
            .leeoPan(Shelf.allCases.firstIndex(of: kind) ?? 0)      // 옆으로 돌리기: 고른 선반이 있는 쪽에서 들어온다
            .padding(.vertical, 14)
            .background { Pegboard().padding(.horizontal, -20) }
            .listRowInsets(EdgeInsets(top: 14, leading: 0, bottom: 0, trailing: 0))
        }
        .listRowBackground(Board.row)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
    }

    /// The one thing in the window: what is marked down on this shelf today.
    private func showpiece(of wares: [GearPicture.Item]) -> GearPicture.Item? {
        guard let first = wares.first, let id = sim.bargain(beside: first.ware) else { return nil }
        return wares.first { $0.ware.id == id }
    }

    /// Today's price on a tag, with the usual one struck through beside it when it is marked down.
    private func tags(_ ware: any Ware) -> some View {
        let cost = sim.cost(of: ware), short = purse.money < cost
        return HStack(spacing: 8) {
            if cost < ware.cost {
                Text(ware.cost.won).font(.body.monospacedDigit()).strikethrough().foregroundStyle(.secondary)
            }
            priceTag(cost.won, short: short)
        }
        .accessibilityElement(children: .combine)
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
                Text("오늘의 할인 · 20%")
                    .font(.body.weight(.heavy)).tracking(2)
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
                tags(item.ware).padding(.top, 4)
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
        let given = item.ware.id == GearCatalog.endless      // came with the game, and is not sold
        let runsOut = !given && (item.ware is Egi || (item.ware as? Extra)?.isUsedUp == true)
        let price = runsOut || !owned ? sim.cost(of: item.ware) : mending, short = price.map { purse.money < $0 } ?? false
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
                            if given { sticker("기본 지급", .white) }
                            if egi.glow > 0.8 { sticker("야광", Color(red: 0.6, green: 1, blue: 0.55)) }
                            if egi.rattle { sticker("래틀", Color(red: 1, green: 0.82, blue: 0.3)) }
                            if egi.legs || sim.hasLegs(egi) { sticker("새우 다리", Color(red: 1, green: 0.6, blue: 0.75)) }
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
                    if runsOut, let state = item.state(sim) { Text(state).font(.caption.monospacedDigit()).foregroundStyle(.teal).leeoRolling(state) }
                    if given {
                        Text((worn ? "쓰는 중" : "팔지 않아요").localized).font(.body.weight(.bold)).foregroundStyle(.secondary)
                    } else if price != nil, mending == nil {
                        tags(item.ware).padding(.top, 2)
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

/// Crushed ice in a box, for a catch to lie on.
private struct Ice: View {
    let seed: Int

    var body: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                Gradient(colors: [Color(red: 0.86, green: 0.94, blue: 0.98), Color(red: 0.66, green: 0.82, blue: 0.92)]), startPoint: .zero, endPoint: CGPoint(x: 0, y: size.height)))
            // Chips of it, each catching the light on one side.
            for i in 0..<70 {
                let k = Double(i * 37 + seed * 101), x = (k * 0.618034).truncatingRemainder(dividingBy: 1) * size.width
                let y = (k * 0.754878).truncatingRemainder(dividingBy: 1) * size.height, r = 3 + (k * 0.31).truncatingRemainder(dividingBy: 1) * 7
                var chip = Path()
                chip.move(to: CGPoint(x: x, y: y - r * 0.6))
                chip.addLine(to: CGPoint(x: x + r, y: y))
                chip.addLine(to: CGPoint(x: x + r * 0.2, y: y + r * 0.7))
                chip.addLine(to: CGPoint(x: x - r * 0.8, y: y + r * 0.2))
                chip.closeSubpath()
                context.fill(chip, with: .color(.white.opacity(i % 2 == 0 ? 0.55 : 0.25)))
            }
        }
    }
}
