import LeeoKit
import SwiftUI

extension GearPicture.Item: Identifiable {
    var id: String { key }

    var ware: any Ware {
        switch self {
        case .egi(let egi): egi
        case .rod(let rod): rod
        case .reel(let reel): reel
        case .line(let line): line
        case .kit(let kit): kit
        }
    }
    var title: String {
        switch self {
        case .egi(let egi): egi.name.localized
        case .rod(let rod): rod.name.localized
        case .reel(let reel): reel.name.localized
        case .line(let line): String(format: "%@ %.1f호".localized, line.name.localized, line.pe)
        case .kit(let kit): kit.name.localized
        }
    }
    /// What sets it apart under its name: an egi's color, and for the rest their numbers.
    var subtitle: String {
        if case .egi(let egi) = self { return egi.colorLabel.localized }
        return spec
    }
    /// How a rod or a reel is made, and what that is like to fish with.
    var made: (grade: String, build: [String], manner: String)? {
        let names = ["입문급", "중급", "고급"]
        switch self {
        case .rod(let rod): return (names[rod.grade], rod.build, rod.manner)
        case .reel(let reel): return (names[reel.grade], reel.build, reel.manner)
        default: return nil
        }
    }
    var spec: String {
        switch self {
        case .egi(let egi): egi.specText
        case .rod(let rod): rod.specText
        case .reel(let reel): reel.specText
        case .line(let line): line.specText
        case .kit(let kit): kit.effect.localized
        }
    }

    @MainActor func isWorn(_ sim: EgingSimulation) -> Bool {
        switch self {
        case .egi(let egi): sim.egi.id == egi.id
        case .rod(let rod): sim.rod.id == rod.id
        case .reel(let reel): sim.reel.id == reel.id
        case .line(let line): sim.line.id == line.id
        case .kit(let kit): !kit.isUsedUp && sim.owns(kit)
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
        case .kit: break
        }
    }

    /// Which kinds would take it in the sea as it is now, out of those that are there. Only an egi and a line are looked at.
    @MainActor func takers(_ sim: EgingSimulation) -> [(species: Species, why: Refusal?)]? {
        switch self {
        case .egi(let egi): sim.sea.kinds.map { ($0, sim.refusal(of: $0, egi: egi, line: GearCatalog.lines[0])) }      // the thinnest line, to judge the egi alone
        case .line(let line): sim.sea.kinds.map { ($0, sim.refusal(of: $0, line: line) == .lineSeen ? .lineSeen : nil) }
        case .rod, .reel, .kit: nil
        }
    }

    /// How many are left of what runs out, and how good the rest still is.
    @MainActor func state(_ sim: EgingSimulation) -> String? {
        switch self {
        case .egi(let egi):
            let health = Int((sim.health(of: egi) * 100).rounded())
            return egi.id == GearCatalog.endless ? "기본 루어라 떨어지지 않아요".localized
                : !sim.owns(egi) ? nil
                : String(format: "%d개 남음".localized, sim.left(egi)) + (health < 95 ? " · " + String(format: "상태 %d%%".localized, health) : "")
        case .kit(let kit): return kit.isUsedUp && sim.owns(kit) ? String(format: "%d개 남음".localized, sim.stock[kit.id, default: 0]) : nil
        case .rod where sim.isBroken(ware): return "부러졌어요. 고치기 전에는 쓸 수 없어요".localized
        case .reel where sim.isBroken(ware): return "고장 났어요. 고치기 전에는 쓸 수 없어요".localized
        case .rod, .reel, .line: return sim.owns(ware) ? String(format: "상태 %d%%".localized, Int((sim.health(of: ware) * 100).rounded())) : nil
        }
    }

    /// Its strengths, each 0...1 against everything in the catalog.
    var traits: [(name: String, value: Double)] {
        func share(_ value: Double, _ low: Double, _ high: Double) -> Double { min(1, max(0.04, (value - low) / (high - low))) }
        switch self {
        case .egi(let egi):
            return [("비거리", share(egi.castFactor, 0.6, 1.18)), ("가라앉는 속도", share(1 / egi.secondsPerMeter, 0.08, 1.15)),
                    ("튀는 움직임", share(egi.dart, 0.3, 1)), ("반짝임", egi.flash), ("진한 윤곽", egi.silhouette), ("야광", egi.glow)]
        case .rod(let rod):
            return [("비거리", share(rod.castFactor, 0.8, 1.22)), ("감도", share(rod.sensitivity, 0.4, 1)), ("채는 힘", share(rod.jerkPower, 0.55, 1.5))]
        case .reel(let reel):
            return [("감는 속도", share(reel.retrievePerTurn, 0.5, 1.01)), ("드랙 부드러움", share(reel.dragSmoothness, 0.4, 1)),
                    ("버티는 힘", share(reel.maxDrag, 1.5, 11))]
        case .line(let line):
            return [("강도", share(line.strength, 2, 13)), ("감도", share(line.sensitivity, 0.6, 1.05)), ("비거리", share(line.castFactor, 0.8, 1.14)),
                    ("밑걸림 탈출", share(line.snagRecovery, 0, 0.9))]
        case .kit: return []
        }
    }

    /// What is on the rod now in its place.
    @MainActor func rival(_ sim: EgingSimulation) -> GearPicture.Item {
        switch self {
        case .egi: .egi(sim.egi)
        case .rod: .rod(sim.rod)
        case .reel: .reel(sim.reel)
        case .line: .line(sim.line)
        case .kit: self
        }
    }
}

/// One piece of gear to look over before buying or tying it on: turn it with a finger, see what it is good at
/// next to what is on the rod, and who would take it today.
struct WareView: View {
    let item: GearPicture.Item
    let sim: EgingSimulation
    var purse: Purse?           // only in the shop
    @State private var withLegs = false     // the option ticked, to be bought along with it
    @State private var naming = false       // giving it a name of their own
    @State private var name = ""

    /// Whether it is theirs to name: what they own and keep, and not what is thrown in the sea.
    private var canBeNamed: Bool { if case .kit = item { false } else { sim.owns(item.ware) } }

    /// The egi if it is one that legs can be bought for.
    private var bare: Egi? { if case .egi(let egi) = item, egi.takesLegs { egi } else { nil } }
    /// What stands on the turntable: with its legs once they are bought, or while they are being thought about.
    private var shown: GearPicture.Item {
        if let bare, withLegs || sim.hasLegs(bare) { .egi(bare.legged()) } else { item }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                GearModelView(item: shown)
                    .id(shown.key)
                    .frame(height: 280)
                    .clipShape(RoundedRectangle(cornerRadius: 22))
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 5) {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(sim.nickname(of: item.ware) ?? item.title).font(.title2.weight(.bold))
                        if canBeNamed {
                            Button {
                                name = sim.nickname(of: item.ware) ?? ""
                                naming = true
                            } label: {
                                Image(systemName: "pencil").font(.body.weight(.heavy)).foregroundStyle(.white).frame(width: 36, height: 36)
                            }
                            .buttonStyle(Chunky(color: Board.brass, isRound: true))
                            .accessibilityLabel("이름 붙이기")
                        }
                    }
                    if sim.nickname(of: item.ware) != nil { Text(item.title).font(.body.weight(.semibold)).foregroundStyle(.secondary) }
                    if case .egi = item { Text(item.subtitle).font(.subheadline.weight(.semibold)).foregroundStyle(.teal) }
                    if let pitch = GearCatalog.pitch[item.ware.id] { Text(pitch.localized).font(.body) }
                    Text(item.spec).font(.body.monospacedDigit()).foregroundStyle(.secondary)
                    // What it is made of and what that does in the hand: the difference money buys, beyond the numbers.
                    if let made = item.made {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(made.grade.localized).font(.body.weight(.black)).foregroundStyle(Board.gold)
                            ForEach(made.build, id: \.self) { Label($0.localized, systemImage: "checkmark.seal.fill").font(.body) }
                            Text(made.manner.localized).font(.body).foregroundStyle(.white.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                        .background(Board.row, in: RoundedRectangle(cornerRadius: 12))
                    }
                    if let state = item.state(sim) { Text(state).font(.subheadline.weight(.semibold).monospacedDigit()).leeoRolling(state) }
                }
                if item.ware.id == GearCatalog.prize {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("얻는 방법").font(.body.weight(.semibold)).foregroundStyle(.secondary)
                        Text(String(format: "상점에서는 팔지 않아요. 도감의 수첩을 %d장 적으면 받아요.".localized, Notebook.rodAt)).font(.body)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 18))
                }
                if item.ware.id == GearCatalog.endless {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("얻는 방법").font(.body.weight(.semibold)).foregroundStyle(.secondary)
                        Text("낚시를 시작할 때부터 가방에 들어 있어요. 상점에서는 팔지 않고, 잃어버려도 다시 채워져요.").font(.body)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 18))
                }
                if let bare { options(bare) }
                if let takers = item.takers(sim) { who(takers) }
                if !item.traits.isEmpty { traits }
            }
            .padding(16)
        }
        .page("살펴보기".localized)
        .safeAreaInset(edge: .bottom) { action.padding(.horizontal, 16).padding(.vertical, 10).background(Board.deep.opacity(0.9)) }
        .alert("이름 붙이기", isPresented: $naming) {
            TextField(item.title, text: $name)
            Button("붙이기") {
                sim.call(item.ware, name)
                purse?.keep(sim)
            }
            Button("취소", role: .cancel) {}
        } message: {
            Text("내 장비를 부를 이름이나 별명을 적으세요. 비워 두면 원래 이름으로 돌아가요.")
        }
        .sensoryFeedback(.success, trigger: purse?.money)
        .preferredColorScheme(.dark)
    }

    /// What can be added to it: bought with it, or afterwards by itself.
    private func options(_ egi: Egi) -> some View {
        let fitted = sim.hasLegs(egi), short = Egi.legsPrice - (purse?.money ?? 0)
        return VStack(alignment: .leading, spacing: 10) {
            Text("옵션").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            Button { withAnimation { withLegs.toggle() } } label: {
                HStack(spacing: 12) {
                    Image(systemName: fitted ? "checkmark.seal.fill" : withLegs ? "checkmark.circle.fill" : "circle")
                        .font(.system(size: 22)).foregroundStyle(fitted || withLegs ? .teal : .secondary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("새우 다리").font(.subheadline.weight(.semibold))
                        Text("천천히 가라앉고 윤곽이 진해져요. 한 번 사면 이 에기에 계속 달아 써요.").font(.caption).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 8)
                    Text(fitted ? "달려 있어요".localized : "+" + Egi.legsPrice.won).font(.subheadline.weight(.bold).monospacedDigit())
                        .foregroundStyle(fitted ? AnyShapeStyle(.secondary) : AnyShapeStyle(.teal))
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(fitted || purse == nil)
            // Already in the box without them: the legs can be bought alone.
            if let purse, !fitted, sim.owns(egi) {
                Button { withAnimation { purse.fit(egi, for: sim); withLegs = false } } label: {
                    Text(short > 0 ? String(format: "%@ 더 모으면 살 수 있어요".localized, short.won) : String(format: "새우 다리만 달기 · %@".localized, Egi.legsPrice.won))
                        .font(.body.weight(.heavy).monospacedDigit()).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, minHeight: 42)
                }
                .buttonStyle(Chunky(color: Color(red: 0.22, green: 0.3, blue: 0.4)))
                .disabled(short > 0)
                .opacity(short > 0 ? 0.55 : 1)
            }
        }
        .padding(16)
        .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 18))
    }

    private func who(_ takers: [(species: Species, why: Refusal?)]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("지금 바다에서").font(.subheadline.weight(.semibold)).foregroundStyle(.secondary)
            let mine = takers.filter { $0.why != .wrongLure }       // the rest do not eat such a thing at all
            if mine.isEmpty { Text("오늘 여기선 안 물어요").font(.subheadline).foregroundStyle(.secondary) }
            ForEach(mine, id: \.species) { taker in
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
        VStack(spacing: 8) {
            wearing
            if let purse {
                if runsOut {
                    // With the option ticked, the legs are paid for along with it.
                    let adding = bare.map { withLegs && !sim.hasLegs($0) } ?? false
                    let cost = sim.cost(of: item.ware) + (adding ? Egi.legsPrice : 0), short = cost - purse.money
                    big(short > 0 ? String(format: "%@ 더 모으면 살 수 있어요".localized, short.won)
                        : String(format: (adding ? "새우 다리 달고 사기 · %@" : "하나 사기 · %@").localized, cost.won)) {
                        purse.buy(item.ware, for: sim)
                        if adding, let bare { purse.fit(bare, for: sim) }
                        withLegs = false
                    }
                    .disabled(short > 0)
                } else if sim.owns(item.ware), let cost = sim.mending(item.ware) {
                    let short = cost - purse.money, times = sim.mends[item.ware.id, default: 0], new = sim.cost(of: item.ware)
                    if !isLine, times > 0 {
                        // Why it costs what it does now.
                        Text(cost >= new ? String(format: "%d번 고쳤어요. 이제 고치는 값이 새것보다 비싸요.".localized, times)
                             : String(format: "%d번 고쳤어요. 고칠수록 수리비가 올라요.".localized, times))
                            .font(.body).foregroundStyle(.orange).frame(maxWidth: .infinity, alignment: .leading)
                    }
                    big(short > 0 ? String(format: "손보려면 %@ 더 모으세요".localized, short.won) : String(format: isLine ? "새 줄로 감기 · %@".localized : "손보기 · %@".localized, cost.won)) { purse.mend(item.ware, for: sim) }
                        .disabled(short > 0)
                    if !isLine {
                        big(String(format: "새것으로 바꾸기 · %@".localized, new.won)) { purse.renew(item.ware, for: sim) }
                            .disabled(new > purse.money)
                    }
                }
            }
        }
    }

    private var isLine: Bool { if case .line = item { true } else { false } }
    /// Lost in the sea or thrown in it, so one more can always be bought.
    private var runsOut: Bool {
        switch item {
        case .egi(let egi): egi.id != GearCatalog.endless
        case .kit(let kit): kit.isUsedUp
        default: false
        }
    }

    @ViewBuilder
    private var wearing: some View {
        if item.ware.id == GearCatalog.prize, !sim.owns(item.ware) {
            Label("수첩을 적어야 받아요", systemImage: "gift.fill").font(.title3.weight(.heavy)).foregroundStyle(Board.gold).frame(maxWidth: .infinity, minHeight: 50)
        } else if case .kit = item, item.isWorn(sim) {
            Label("늘 챙겨 다녀요", systemImage: "checkmark").font(.headline).foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 50)
        } else if case .kit = item, runsOut {
            EmptyView()
        } else if sim.isBroken(item.ware) {
            Label("고쳐야 쓸 수 있어요", systemImage: "wrench.adjustable").font(.headline).foregroundStyle(.orange).frame(maxWidth: .infinity, minHeight: 50)
        } else if item.isWorn(sim) {
            Label("쓰는 중", systemImage: "checkmark").font(.headline).foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 50)
        } else if sim.owns(item.ware) {
            if sim.mayRig {
                big("쓰기".localized) { item.wear(sim) }
            } else {
                Label("배 위에서는 담아 온 채비만 쓸 수 있어요", systemImage: "shippingbox").font(.headline).foregroundStyle(.secondary).frame(maxWidth: .infinity, minHeight: 50)
            }
        } else if let purse, !runsOut {
            let cost = sim.cost(of: item.ware), short = cost - purse.money
            big(short > 0 ? String(format: "%@ 더 모으면 살 수 있어요".localized, short.won) : String(format: "%@에 사기".localized, cost.won)) {
                purse.buy(item.ware, for: sim)
            }
            .disabled(short > 0)
        }
    }

    private func big(_ text: String, action: @escaping () -> Void) -> some View {
        Button { withAnimation { action() } } label: {
            Text(text).font(.title3.weight(.heavy).monospacedDigit()).foregroundStyle(.white).lineLimit(1).minimumScaleFactor(0.7).frame(maxWidth: .infinity, minHeight: 50)
        }
        .buttonStyle(Chunky(color: Color(red: 0.1, green: 0.5, blue: 0.55)))
    }
}
