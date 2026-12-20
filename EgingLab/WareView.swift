import SwiftUI

extension GearPicture.Item: Identifiable {
    var id: String { key }

    var ware: any Ware {
        switch self {
        case .egi(let egi): egi
        case .rod(let rod): rod
        case .reel(let reel): reel
        case .line(let line): line
        }
    }
    var title: String {
        switch self {
        case .egi(let egi): egi.name.localized
        case .rod(let rod): rod.name.localized
        case .reel(let reel): reel.name.localized
        case .line(let line): String(format: "%@ %.1f호".localized, line.name.localized, line.pe)
        }
    }
    /// What sets it apart under its name: an egi's color, and for the rest their numbers.
    var subtitle: String {
        if case .egi(let egi) = self { return egi.colorLabel.localized }
        return spec
    }
    var spec: String {
        switch self {
        case .egi(let egi): egi.specText
        case .rod(let rod): rod.specText
        case .reel(let reel): reel.specText
        case .line(let line): line.specText
        }
    }

    @MainActor func isWorn(_ sim: EgingSimulation) -> Bool {
        switch self {
        case .egi(let egi): sim.egi.id == egi.id
        case .rod(let rod): sim.rod.id == rod.id
        case .reel(let reel): sim.reel.id == reel.id
        case .line(let line): sim.line.id == line.id
        }
    }

    @MainActor func wear(_ sim: EgingSimulation) {
        switch self {
        case .egi(let egi): sim.egi = egi
        case .rod(let rod): sim.rod = rod
        case .reel(let reel):
            sim.reel = reel
            sim.drag = min(sim.drag, reel.maxDrag)
        case .line(let line): sim.line = line
        }
    }

    /// Which kinds would take it in the sea as it is now, out of those that are there. Only an egi and a line are looked at.
    @MainActor func takers(_ sim: EgingSimulation) -> [(species: Species, why: Refusal?)]? {
        switch self {
        case .egi(let egi): sim.sea.kinds.map { ($0, sim.refusal(of: $0, egi: egi, line: GearCatalog.lines[0])) }      // the thinnest line, to judge the egi alone
        case .line(let line): sim.sea.kinds.map { ($0, sim.refusal(of: $0, line: line) == .lineSeen ? .lineSeen : nil) }
        case .rod, .reel: nil
        }
    }

    /// Its strengths, each 0...1 against everything in the catalog.
    var traits: [(name: String, value: Double)] {
        func share(_ value: Double, _ low: Double, _ high: Double) -> Double { min(1, max(0.04, (value - low) / (high - low))) }
        switch self {
        case .egi(let egi):
            return [("비거리", share(egi.castFactor, 0.6, 1.15)), ("가라앉는 속도", share(1 / egi.secondsPerMeter, 0.08, 0.63)),
                    ("튀는 움직임", share(egi.dart, 0.3, 1)), ("반짝임", egi.flash), ("진한 윤곽", egi.silhouette), ("야광", egi.glow)]
        case .rod(let rod):
            return [("비거리", share(rod.castFactor, 0.8, 1.2)), ("감도", share(rod.sensitivity, 0.4, 1)), ("채는 힘", share(rod.jerkPower, 0.6, 1.4))]
        case .reel(let reel):
            return [("감는 속도", share(reel.retrievePerTurn, 0.5, 0.95)), ("드랙 부드러움", share(reel.dragSmoothness, 0.4, 1)),
                    ("버티는 힘", share(reel.maxDrag, 1.5, 8))]
        case .line(let line):
            return [("강도", share(line.strength, 2, 8.6)), ("감도", share(line.sensitivity, 0.6, 1)), ("비거리", share(line.castFactor, 0.85, 1.11)),
                    ("밑걸림 탈출", share(line.snagRecovery, 0, 0.8))]
        }
    }

    /// What is on the rod now in its place.
    @MainActor func rival(_ sim: EgingSimulation) -> GearPicture.Item {
        switch self {
        case .egi: .egi(sim.egi)
        case .rod: .rod(sim.rod)
        case .reel: .reel(sim.reel)
        case .line: .line(sim.line)
        }
    }
}

/// One piece of gear to look over before buying or tying it on: turn it with a finger, see what it is good at
/// next to what is on the rod, and who would take it today.
struct WareView: View {
    let item: GearPicture.Item
    let sim: EgingSimulation
    var purse: Purse?           // only in the shop

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                GearModelView(item: item)
                    .frame(height: 280)
                    .clipShape(RoundedRectangle(cornerRadius: 22))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    Text(item.title).font(.title2.weight(.bold))
                    if case .egi = item { Text(item.subtitle).font(.subheadline.weight(.semibold)).foregroundStyle(.teal) }
                    if let pitch = GearCatalog.pitch[item.ware.id] { Text(pitch.localized).font(.body) }
                    Text(item.spec).font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                }
                if let takers = item.takers(sim) { who(takers) }
                traits
            }
            .padding(16)
        }
        .navigationBarTitleDisplayMode(.inline)
        .safeAreaInset(edge: .bottom) { action.padding(.horizontal, 16).padding(.vertical, 10).background(.bar) }
        .sensoryFeedback(.success, trigger: purse?.money)
        .preferredColorScheme(.dark)
    }

    private func who(_ takers: [(species: Species, why: Refusal?)]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("지금 바다에서").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            ForEach(takers, id: \.species) { taker in
                HStack(spacing: 12) {
                    SquidPicture(species: taker.species, size: taker.species.sizes[taker.species.sizes.count - 1], found: taker.why == nil)
                        .frame(width: 54, height: 26)
                    Text(taker.species.name.localized).font(.subheadline.weight(.semibold))
                    Spacer(minLength: 8)
                    Text((taker.why?.short ?? "물어요").localized)
                        .font(.subheadline)
                        .foregroundStyle(taker.why == nil ? .teal : .orange)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(16)
        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 18))
    }

    private var traits: some View {
        let worn = item.isWorn(sim), rival = item.rival(sim).traits
        return VStack(alignment: .leading, spacing: 12) {
            ForEach(Array(item.traits.enumerated()), id: \.offset) { i, trait in
                VStack(alignment: .leading, spacing: 5) {
                    Text(trait.name.localized).font(.subheadline)
                    GeometryReader { space in
                        Capsule().fill(Color.white.opacity(0.1))
                        Capsule().fill(Color.teal).frame(width: space.size.width * trait.value)
                        if !worn {      // where the one in use stands
                            Capsule().fill(.white).frame(width: 3, height: 14)
                                .offset(x: (space.size.width - 3) * rival[i].value, y: -3)
                        }
                    }
                    .frame(height: 8)
                }
                .accessibilityElement(children: .combine)
                .accessibilityValue(Text(trait.value, format: .percent.precision(.fractionLength(0))))
            }
            if !worn { Text("흰 선은 지금 쓰는 것이에요").font(.caption).foregroundStyle(.secondary) }
        }
        .padding(16)
        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 18))
    }

    @ViewBuilder
    private var action: some View {
        if item.isWorn(sim) {
            Label("쓰는 중", systemImage: "checkmark").font(.headline).foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 50)
        } else if sim.owns(item.ware) {
            big("쓰기".localized) { item.wear(sim) }
        } else if let purse {
            let short = item.ware.price - purse.money
            big(short > 0 ? String(format: "%@ 더 모으면 살 수 있어요".localized, short.won) : String(format: "%@에 사기".localized, item.ware.price.won)) {
                purse.buy(item.ware, for: sim)
            }
            .disabled(short > 0)
        }
    }

    private func big(_ text: String, action: @escaping () -> Void) -> some View {
        Button { withAnimation { action() } } label: {
            Text(text).font(.headline.monospacedDigit()).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, minHeight: 34)
        }
        .buttonStyle(.borderedProminent)
        .buttonBorderShape(.capsule)
        .tint(.teal)
    }
}
