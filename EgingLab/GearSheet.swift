import LeeoKit
import SwiftUI

/// Loadout picker. Every item maps to simulation parameters, so swapping gear changes how the game plays and feels.
struct GearSheet: View {
    let sim: EgingSimulation
    let tally: EgiTally
    let purse: Purse
    var hasWatch = false
    @Environment(\.dismiss) private var dismiss
    @State private var opened: GearSlot?
    @State private var looking: GearPicture.Item?
    @AppStorage("tapFreesLine") private var tapFreesLine = false
    @State private var naming = false       // putting the rig on the rod in the box, under a name
    @State private var rigName = ""
    @State private var plans = Plans.shared
    @State private var managing = false
    @State private var selling: Plan.Feature?    // the plans, opened where the box ran out of room

    var body: some View {
        NavigationStack {
            ScrollViewReader { reader in
            List {
                Section {
                    HStack(spacing: 0) {
                        ForEach(GearSlot.allCases) { slot in
                            // Not links: a list opens every link in a row at one touch, each screen over the last.
                            Button { opened = slot } label: { worn(slot.picture(sim), slot.name(sim)) }
                                .buttonStyle(.borderless)
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 14, leading: 8, bottom: 12, trailing: 8))
                    .listRowBackground(LinearGradient(colors: [Color.teal.opacity(0.32), Color.teal.opacity(0.08)],
                                                      startPoint: .top, endPoint: .bottom))
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("누르면 돌려 보고 튜닝할 수 있습니다")
                        Text(sim.sea.summary).foregroundStyle(.teal)
                    }
                }
                .listRowBackground(Board.row)
                rigs
                Section("에기") { lures { $0.kind == .egi } }
                .listRowBackground(Board.row)
                Section("물고기 루어") { lures { $0.kind != .egi } }
                .listRowBackground(Board.row)
                Section("로드") {
                    ForEach(GearCatalog.rods.filter(sim.owns)) { rod in
                        row(title: called(rod, rod.name.localized), detail: rod.specText, note: wear(rod), picture: .rod(rod), selected: sim.rod.id == rod.id) {
                            if !sim.isBroken(rod) { sim.rod = rod }
                        }
                    }
                }
                .listRowBackground(Board.row)
                Section {
                    ForEach(GearCatalog.reels.filter(sim.owns)) { reel in
                        row(title: called(reel, reel.name.localized), detail: reel.specText, note: wear(reel), picture: .reel(reel), selected: sim.reel.id == reel.id) {
                            guard !sim.isBroken(reel) else { return }
                            sim.reel = reel
                            sim.drag = min(sim.drag, reel.maxDrag)
                        }
                    }
                } header: {
                    Text("릴")
                } footer: {
                    if hasWatch { Text("감는 손에 애플워치를 차고 워치에서 박태공을 열면, 손목을 돌려 감을 수 있습니다") }
                }
                .listRowBackground(Board.row)
                Section("라인") {
                    ForEach(GearCatalog.lines.filter(sim.owns)) { line in
                        row(title: called(line, String(format: "%@ %.1f호".localized, line.name.localized, line.pe)),
                            detail: line.specText,
                            note: wear(line),
                            picture: .line(line),
                            selected: sim.line.id == line.id) {
                            sim.line = line
                        }
                    }
                }
                .listRowBackground(Board.row)
                if GearCatalog.kits.contains(where: sim.owns) {
                    Section("소품") {
                        ForEach(GearCatalog.kits.filter(sim.owns)) { kit in
                            row(title: kit.name.localized, detail: kit.effect.localized,
                                note: kit.isUsedUp ? String(format: "%d개 남음".localized, sim.stock[kit.id, default: 0]) : nil,
                                picture: .kit(kit), selected: false) { looking = .kit(kit) }
                        }
                    }
                    .listRowBackground(Board.row)
                }
                Section("설정") {
                    Toggle(isOn: $tapFreesLine) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("톡 쳐서 줄 풀기")
                            Text("낚시 중에 화면을 톡 치면 줄이 풀려 채비가 곧장 가라앉아요").font(.body).foregroundStyle(.secondary)
                        }
                    }
                    .toggleStyle(Lever())
                    .id("settings")
                }
                .listRowBackground(Board.row)
                Group {
                    LeeoPlanSection<ParkTaegongSpec>(tiers: ["Plus", "Pro"], plan: plans.tier.card, tipJar: plans.tipJar) {
                        PlanView()
                    } manage: {
                        if plans.subscription != nil { Button(LeeoLadderText.manageSubscription) { managing = true } }
                    }
                    Section {
                        Button { if plans.tier < .pro { selling = .sync } } label: {
                            LabeledContent {
                                Text(plans.tier < .pro ? "Pro" : CloudSave.shared.isFull ? "기록이 너무 커요" : "켜짐")
                            } label: {
                                Label("기기 사이 동기화", systemImage: "arrow.triangle.2.circlepath.icloud")
                            }
                        }
                    } footer: {
                        Text("같은 Apple 계정의 다른 기기에서 그대로 이어 가요. 나중에 낚시한 기기의 기록이 남아요.")
                            .font(.body)
                    }
                    LeeoSupportSections<ParkTaegongSpec>()
                }
                .listRowBackground(Board.row)
            }
            .leeoDepth(selling != nil)      // 피사계 심도: 요금제가 뜬 동안 가방이 뒤로 물러난다
            #if DEBUG
            // `-scene settings` opens the sheet at its last sections, for their photograph.
            .onAppear { if UserDefaults.standard.string(forKey: "scene") == "settings" { reader.scrollTo("settings", anchor: .top) } }
            #endif
            }
            .navigationDestination(item: $looking) { WareView(item: $0, sim: sim, purse: purse) }
            .navigationDestination(item: $opened) { GearDetailView(sim: sim, tally: tally, slot: $0, purse: purse) }
            .task { await plans.refresh() }
            .manageSubscriptionsSheet(isPresented: $managing)
            .sheet(item: $selling) { PlanView(reason: $0) }
            .tint(.white)
            .background { GearDarkroom().frame(width: 180, height: 124) }
            .board("장비") { dismiss() }
            .alert("채비 담아 두기", isPresented: $naming) {
                TextField("채비 이름", text: $rigName)
                Button("담기") {
                    sim.keepRig(named: rigName, room: Plan.rigRoom(plans.tier))
                    purse.keep(sim)
                }
                Button("취소", role: .cancel) {}
            } message: {
                Text("지금 낚싯대에 달린 채비를 이름을 붙여 담아 둡니다.")
            }
        }
        .preferredColorScheme(.dark)
    }

    /// The rig box: rigs made up beforehand, to tie on whole at one touch. On a boat they are all there is.
    private var rigs: some View {
        Section {
            ForEach(sim.rigs) { rig in
                let ready = rig.isReady(sim), on = rig.tackle?.fits(sim) ?? false
                Button { withAnimation { sim.tie(rig) }; purse.remember(sim) } label: {
                    HStack(spacing: 10) {
                        if let tackle = rig.tackle {
                            ForEach([GearPicture.Item.egi(tackle.egi), .rod(tackle.rod), .reel(tackle.reel)]) { part in
                                GearPicture(item: part).frame(width: 50, height: 36)
                                    .background(Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 8))
                            }
                        }
                        VStack(alignment: .leading, spacing: 2) {
                            Text(rig.name).font(.body.weight(.heavy)).lineLimit(1).minimumScaleFactor(0.7)
                            if !ready { Text("빠지거나 망가진 장비가 있어요").font(.body).foregroundStyle(.orange).lineLimit(1).minimumScaleFactor(0.6) }
                        }
                        Spacer(minLength: 0)
                        if on { Image(systemName: "checkmark.circle.fill").font(.title3).foregroundStyle(.white, .teal) }
                    }
                    .foregroundStyle(.white)
                }
                .disabled(!ready || on)
                .accessibilityLabel(rig.name)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
            .onDelete { gone in
                sim.rigs.remove(atOffsets: gone)
                purse.keep(sim)
            }
            .deleteDisabled(!sim.mayRig)
            if sim.mayRig {
                Button {
                    // 보관함이 찼으면 담는 대신 더 큰 보관함을 보여 준다. 이미 담은 채비는 그대로다.
                    guard plans.hasRoom(forRigs: sim.rigs.count) else { selling = .rigs; return }
                    rigName = ""
                    naming = true
                } label: {
                    Label("지금 채비 담아 두기", systemImage: "plus").font(.body.weight(.heavy)).foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(Chunky(color: Color(red: 0.1, green: 0.5, blue: 0.55)))
                .listRowBackground(Color.clear)
            }
        } header: {
            Text(plans.tier == .pro ? String(format: "내 채비 · %d".localized, sim.rigs.count)
                 : String(format: "내 채비 · %d / %d".localized, sim.rigs.count, Plan.rigRoom(plans.tier)))
                .leeoRolling(sim.rigs.count)
        } footer: {
            Text(sim.mayRig ? "배에는 상점도 장비 가방도 없어요. 배를 타면 여기 담아 둔 채비와 타고 갈 때 달려 있던 채비만 쓸 수 있어요. 밀어서 지웁니다."
                 : "배 위에서는 담아 온 채비로만 바꿀 수 있어요.")
        }
        .listRowBackground(Board.row)
    }

    private func lures(_ which: (Egi) -> Bool) -> some View {
        ForEach(GearCatalog.egis.filter { which($0) && sim.owns($0) }) { egi in
            row(title: called(egi, "\(egi.name.localized) · \(egi.colorLabel.localized)"),
                detail: egi.specText,
                note: GearPicture.Item.egi(egi).state(sim).flatMap { egi.id == GearCatalog.endless ? nil : $0 },
                picture: .egi(egi),
                selected: sim.egi.id == egi.id,
                rate: tally.counts[egi.id]?.rate,
                weary: sim.isWeary(of: egi)) {
                sim.egi = egi
            }
        }
    }

    /// By the name they gave it, with what it is after.
    private func called(_ ware: some Ware, _ title: String) -> String {
        sim.nickname(of: ware).map { "\($0) · \(title)" } ?? title
    }

    /// Said once it shows, and not before.
    private func wear(_ ware: some Ware) -> String? {
        let health = sim.health(of: ware)
        if sim.isBroken(ware) { return "망가졌어요 · 상점에서 고치세요".localized }
        return health > 0.8 ? nil : String(format: "상태 %d%%".localized, Int((health * 100).rounded()))
    }

    /// One piece of what is on the rod now, drawn large.
    private func worn(_ item: GearPicture.Item, _ name: String) -> some View {
        VStack(spacing: 6) {
            GearPicture(item: item)
                .aspectRatio(1.5, contentMode: .fit)
            Text(name)
                .font(.caption2.weight(.semibold))
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 4)
    }

    private func row(title: String, detail: String, note: String? = nil, picture: GearPicture.Item, selected: Bool,
                     rate: Double? = nil, weary: Bool = false, action: @escaping () -> Void) -> some View {
        HStack(spacing: 12) {
            // The picture opens it up close; the rest of the row ties it on.
            Button { looking = picture } label: {
                GearPicture(item: picture)
                    .frame(width: 84, height: 58)
                    .background(Color.white.opacity(selected ? 0.14 : 0.06), in: RoundedRectangle(cornerRadius: 10))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(Color.teal.opacity(selected ? 0.9 : 0), lineWidth: 1.5))
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("크게 보기")
            Button { if sim.mayRig { action() } } label: { HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 3) {
                    Text(title)
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.primary)
                    Text(detail)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    if let note { Text(note).font(.caption.monospacedDigit()).foregroundStyle(.teal) }
                    if weary {
                        Text("다들 질려 함")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.orange)
                    }
                }
                Spacer()
                if let rate {
                    VStack(spacing: 1) {
                        Text(rate, format: .percent.precision(.fractionLength(0)))
                            .font(.subheadline.weight(.semibold).monospacedDigit())
                            .foregroundStyle(.primary)
                        Text("적중률")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                if selected {
                    Image(systemName: "checkmark.circle.fill")
                        .foregroundStyle(.teal)
                }
            }
            .contentShape(Rectangle()) }
            .buttonStyle(.borderless)
            .tint(.primary)
        }
    }
}

/// A small drawing of one piece of gear, made from its own numbers:
/// the egi's color and size, how the rod bends, the reel's size, the line's thickness.
struct GearPicture: View {
    enum Item {
        case egi(Egi), rod(Rod), reel(Reel), line(Line), kit(Extra)
    }
    let item: Item

    var body: some View {
        // The photograph of the 3D model once it is taken; until then, a quick sketch.
        if let photo = GearThumbnails.shared.images[item.key] {
            Color.clear
                .overlay(Image(uiImage: photo).resizable().scaledToFill())
                .clipShape(RoundedRectangle(cornerRadius: 10))
        } else {
            sketch
        }
    }

    private var sketch: some View {
        Canvas { context, size in
            let w = size.width, h = size.height
            func at(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * w, y: y * h) }
            switch item {
            case .egi(let egi):
                // Head to the left, hooks to the right. Bigger sizes fill more of the frame.
                let length = min(w * 0.86, h * 2.6) * (0.55 + 0.45 * egi.size / 3.5)
                let nose = CGPoint(x: (w - length) / 2, y: h * 0.52), tail = CGPoint(x: nose.x + length * 0.88, y: h * 0.44)
                func along(_ u: Double, _ v: Double) -> CGPoint { CGPoint(x: nose.x + u * length, y: nose.y + v * length) }
                var body = Path()
                body.move(to: nose)
                body.addQuadCurve(to: tail, control: along(0.3, -0.3))
                body.addQuadCurve(to: nose, control: along(0.35, 0.2))
                if egi.glow > 0.5 { context.addFilter(.shadow(color: egi.body.color, radius: 7)) }
                var sinker = Path()
                sinker.move(to: along(0.1, 0.05))
                sinker.addLine(to: along(0.16, 0.2))
                sinker.addLine(to: along(0.26, 0.2))
                sinker.addLine(to: along(0.3, 0.07))
                context.fill(sinker, with: .color(Color(white: 0.62)))
                var hooks = Path()
                for angle in [-0.9, -0.3, 0.3, 0.9] {
                    hooks.move(to: tail)
                    hooks.addQuadCurve(to: CGPoint(x: tail.x + length * 0.1 * cos(angle), y: tail.y + length * 0.12 * sin(angle)),
                                       control: CGPoint(x: tail.x + length * 0.14, y: tail.y + length * 0.03 * sin(angle)))
                }
                context.stroke(hooks, with: .color(Color(white: 0.85)), lineWidth: 1.2)
                context.fill(body, with: .linearGradient(Gradient(colors: [egi.body.color, egi.body.color, .white.opacity(0.9)]),
                                                         startPoint: along(0.3, -0.16), endPoint: along(0.3, 0.14)))
                context.stroke(body, with: .color(.black.opacity(0.35)), lineWidth: 0.8)
                let eye = along(0.15, -0.045), r = length * 0.035
                context.fill(Path(ellipseIn: CGRect(x: eye.x - r, y: eye.y - r, width: 2 * r, height: 2 * r)), with: .color(.white))
                context.fill(Path(ellipseIn: CGRect(x: eye.x - r / 2, y: eye.y - r / 2, width: r, height: r)), with: .color(.black))
            case .rod(let rod):
                // Under load: a fast rod bends only at the tip, a regular one all the way down.
                let fast = rod.action == .fast
                let grip = at(0.08, 0.86), tip = at(0.94, fast ? 0.34 : 0.5)
                let c1 = fast ? at(0.5, 0.48) : at(0.34, 0.62), c2 = fast ? at(0.84, 0.18) : at(0.8, 0.14)
                var blank = Path()
                blank.move(to: grip)
                blank.addCurve(to: tip, control1: c1, control2: c2)
                // The livelier the rod, the brighter its tip.
                context.stroke(blank, with: .linearGradient(Gradient(colors: [Color(white: 0.75), .teal.opacity(0.4 + 0.6 * rod.sensitivity)]),
                                                            startPoint: grip, endPoint: tip),
                               style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
                context.stroke(blank.trimmedPath(from: 0, to: 0.2), with: .color(Color(red: 0.72, green: 0.55, blue: 0.36)),
                               style: StrokeStyle(lineWidth: 5.5, lineCap: .round))
                for u in [0.38, 0.56, 0.72, 0.86, 0.97] {
                    guard let p = blank.trimmedPath(from: 0, to: u).currentPoint else { continue }
                    context.stroke(Path(ellipseIn: CGRect(x: p.x - 2, y: p.y, width: 4, height: 4)), with: .color(.white.opacity(0.85)), lineWidth: 1)
                }
            case .reel(let reel):
                // A spinning reel from the side; a longer retrieve is a bigger reel.
                let r = min(w, h) * 0.24 * (0.8 + 0.3 * reel.retrievePerTurn), center = at(0.46, 0.58)
                let metal = Color(white: 0.78), accent = reel.dragSmoothness > 0.8 ? Color(red: 0.95, green: 0.76, blue: 0.3) : Color.teal
                var foot = Path()
                foot.move(to: CGPoint(x: center.x, y: center.y - r))
                foot.addLine(to: CGPoint(x: center.x, y: h * 0.14))
                foot.move(to: CGPoint(x: center.x - r * 1.3, y: h * 0.14))
                foot.addLine(to: CGPoint(x: center.x + r * 1.3, y: h * 0.14))
                context.stroke(foot, with: .color(metal), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                context.fill(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: 2 * r, height: 2 * r)), with: .color(metal))
                let spool = CGRect(x: center.x + r * 0.9, y: center.y - r * 0.85, width: r * 0.95, height: r * 1.7)
                context.fill(Path(roundedRect: spool, cornerRadius: 3), with: .color(accent))
                context.fill(Path(roundedRect: spool.insetBy(dx: r * 0.2, dy: 0), cornerRadius: 1), with: .color(.white.opacity(0.75)))
                let knob = CGPoint(x: center.x - r * 1.25, y: center.y + r * 1.05)
                var handle = Path()
                handle.move(to: center)
                handle.addLine(to: knob)
                context.stroke(handle, with: .color(Color(white: 0.4)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
                context.fill(Path(ellipseIn: CGRect(x: knob.x - 4, y: knob.y - 4, width: 8, height: 8)), with: .color(accent))
                context.fill(Path(ellipseIn: CGRect(x: center.x - 3, y: center.y - 3, width: 6, height: 6)), with: .color(Color(white: 0.4)))
            case .line(let line):
                // A spool of braid: the heavier the line, the thicker the band wound on it.
                let r = min(w, h) * 0.4, center = at(0.5, 0.5), band = r * (0.25 + 0.5 * line.pe)
                func ring(_ radius: Double) -> Path {
                    Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: 2 * radius, height: 2 * radius))
                }
                context.fill(ring(r), with: .color(Color(white: 0.3)))
                context.stroke(ring(r * 0.3 + band / 2), with: .color(Color(red: 0.6, green: 0.95, blue: 0.3)), lineWidth: band)
                context.stroke(ring(r), with: .color(Color(white: 0.8)), lineWidth: 1.5)
                context.fill(ring(r * 0.14), with: .color(.black))
            case .kit(let kit):
                context.fill(Path(ellipseIn: CGRect(x: w / 2 - h * 0.2, y: h * 0.3, width: h * 0.4, height: h * 0.4)), with: .color(kit.tint.color))
            }
        }
    }
}

extension RGB {
    var color: Color { Color(red: r, green: g, blue: b) }
}
