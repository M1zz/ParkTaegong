import LeeoKit
import SwiftUI

/// The classroom: what a rig is made of and why, how one throw goes from cast to landing, and the other kinds of
/// fishing there are, each with the rig it starts from. Written for someone who has never held a rod, in the words
/// anglers use, so that what is learned here is what is heard on a real quay.
struct Classroom {
    /// One piece of a rig, in the order the line runs through them.
    struct Part: Identifiable {
        let id: Int
        let name: String, symbol: String, text: String
    }
    static let parts = [
        Part(id: 0, name: "로드 (낚싯대)", symbol: "line.diagonal",
             text: "이름의 86M 은 길이 8.6피트에 힘이 M(미디엄)이라는 뜻이에요. UL · L 은 낭창해서 작은 입질이 잘 읽히고, MH · H 는 빳빳해서 큰 놈을 바닥에서 띄워요."),
        Part(id: 1, name: "릴", symbol: "circle.dotted.circle",
             text: "2500 · 3000 은 크기예요. S 는 가는 줄용 얕은 스풀, HG 는 한 바퀴에 많이 감기는 하이기어. 드랙은 줄이 터지기 전에 풀어 주는 안전장치라, 큰 놈이 차고 나가면 찌익 소리가 나요."),
        Part(id: 2, name: "원줄 (합사)", symbol: "scribble",
             text: "여러 가닥을 꼰 PE 줄이에요. 호수가 낮을수록 가늘어서 멀리 날고 감도가 좋지만 약해요. 에깅은 0.6호가 국민 세팅이에요."),
        Part(id: 3, name: "쇼크리더 (목줄)", symbol: "minus",
             text: "합사 끝에 묶는 투명한 줄이에요. 갯바위 쓸림에 강하고 고기 눈에 덜 띄어요. 이 게임에서는 줄을 사면 이미 묶여 있어요."),
        Part(id: 4, name: "스냅", symbol: "link",
             text: "루어를 갈아 끼우는 작은 고리예요. 덕분에 매듭을 다시 묶지 않고 에기를 로테이션할 수 있어요."),
        Part(id: 5, name: "에기 (루어)", symbol: "fish",
             text: "새우를 닮은 가짜 미끼예요. 3.5호가 기본이고, 섈로우는 천천히, 딥은 빨리 가라앉아요. 맑은 낮엔 내추럴, 흐리거나 탁하면 오렌지 · 핑크, 밤엔 야광이 정석이에요."),
    ]

    /// One throw, from the cast to the landing.
    static let steps = [
        ("캐스팅", "폰을 뒤로 젖혔다가 앞으로 휙. 바람을 등지면 더 멀리 날아요."),
        ("폴링 · 바닥 찍기", "에기가 가라앉는 시간이에요. 줄이 툭 느슨해지면 바닥을 찍은 거예요. 입질은 대부분 폴링 중에 와요."),
        ("샤크리 (저킹)", "폰을 짧게 채 올려 에기를 튀게 해요. 죽어 가는 새우처럼 보여서 오징어가 달려들어요."),
        ("입질 · 챔질", "톡톡 건드리는 예신 다음에 쭉 가져가는 본신이 와요. 본신에 폰을 들어 챔질해요."),
        ("파이팅", "차고 나갈 땐 감지 말고 버티고, 쉴 때 감아요. 억지로 당기면 털리거나 줄이 터져요."),
        ("랜딩", "발앞까지 띄워 올리면 끝. 손맛 보셨네요!"),
    ]

    /// A kind of fishing and the rig to start it with. The first is the one everybody is given.
    struct Game: Identifiable {
        let id: String
        let name: String, species: Species, place: String, text: String
        let rod: String, reel: String, line: String, lure: String

        func rig(_ sim: EgingSimulation) -> [(ware: any Ware, name: String, owned: Bool)] {
            var rig: [(ware: any Ware, name: String, owned: Bool)] = []
            if let made = GearCatalog.rods.first(where: { $0.id == rod }) { rig.append((made, made.name.localized, sim.owns(made))) }
            if let made = GearCatalog.reels.first(where: { $0.id == reel }) { rig.append((made, made.name.localized, sim.owns(made))) }
            if let made = GearCatalog.lines.first(where: { $0.id == line }) {
                rig.append((made, made.name.localized + String(format: " %.1f호".localized, made.pe), sim.owns(made)))
            }
            return rig
        }
        func isReady(_ sim: EgingSimulation) -> Bool { rig(sim).allSatisfy(\.owned) }
        /// Won still to be spent before it can be started.
        func missing(_ sim: EgingSimulation) -> Int { rig(sim).filter { !$0.owned }.reduce(0) { $0 + $1.ware.cost } }
    }
    static let games = [
        Game(id: "eging", name: "에깅", species: .bigfin, place: "방파제 · 갯바위",
             text: "에기로 무늬오징어를 노리는 낚시예요. 채비가 단순하고 워킹으로 어디서든 할 수 있어 입문에 딱이에요.",
             rod: "stiletto-86m", reel: "current-2500s", line: "pe06", lure: "에기 3.5호"),
        Game(id: "webfoot", name: "주꾸미 · 갑오징어 선상", species: .webfoot, place: "선상",
             text: "가을 생활낚시의 대표예요. 바닥에 내려놓고 살살 끌다가 묵직해지면 챔질. 마릿수가 나와서 쿨러 채우는 재미가 있어요.",
             rod: "reedtip-76l", reel: "current-2500s", line: "pe08", lure: "작은 에기 2~2.5호"),
        Game(id: "light", name: "볼락 루어", species: .rockfish, place: "방파제 · 갯바위 밤낚시",
             text: "가는 줄과 작은 웜으로 하는 라이트 게임이에요. 해 지고 가로등 밑이 포인트. 작아도 토독 하는 손맛이 좋아요.",
             rod: "grass-74ul", reel: "dew-1000s", line: "pe03", lure: "웜 · 작은 지그"),
        Game(id: "octopus", name: "문어", species: .octopus, place: "내항 · 방파제",
             text: "바닥에 붙은 놈을 힘으로 떼어 내는 낚시예요. 빳빳한 대와 굵은 줄이 필요하고, 떼는 순간의 묵직함이 일품이에요.",
             rod: "wall-80h", reel: "anchor-4000pg", line: "pe10", lure: "에기 3~3.5호"),
        Game(id: "seabass", name: "농어 루어", species: .seaBass, place: "갯바위 · 방파제",
             text: "파도가 부서지는 곳에 미노우를 멀리 던져 감아요. 걸리면 수면에서 바늘털이를 해서 끝까지 조마조마해요.",
             rod: "surf-96ml", reel: "current-3000hg", line: "pe08", lure: "미노우"),
        Game(id: "tairaba", name: "타이라바", species: .redBream, place: "먼바다",
             text: "참돔을 노리는 선상 낚시예요. 바닥을 찍고 같은 속도로 감기만 하면 돼요. 챔질 없이 계속 감는 게 요령이에요.",
             rod: "paperboat-67m", reel: "breeze-4000", line: "pe10", lure: "타이라바"),
        Game(id: "jigging", name: "지깅", species: .kingMackerel, place: "먼바다",
             text: "지그를 내려 빠르게 감아올려 삼치 같은 회유어를 노려요. 쾅 하고 가져가는 입질과 질주가 압권이에요.",
             rod: "bowsprit-63b", reel: "current-4000xg", line: "pe10x12", lure: "메탈 지그"),
    ]
}

struct ClassroomSheet: View {
    let sim: EgingSimulation
    let log: CatchLog
    @State private var opened: Int? = 0
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    section("채비는 이렇게 이어져요", "손에서 미끼까지, 줄이 지나가는 순서예요. 눌러서 하나씩 알아보세요.") { rig }
                    section("한 번 던져서 올리기까지", "낚시꾼들이 쓰는 말 그대로예요.") { throwing }
                    section("이런 낚시도 있어요", "에깅 채비는 처음부터 가방에 있어요. 다른 낚시는 채비를 갖추면 시작할 수 있어요.") { games }
                }
                .padding(16)
            }
            .board("낚시 교실") { dismiss() }
        }
        .fontDesign(.rounded)
        .preferredColorScheme(.dark)
    }

    private func section(_ title: String, _ note: String, @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title.localized).font(.title2.weight(.black)).foregroundStyle(Board.gold)
            Text(note.localized).font(.body).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            content()
        }
    }

    /// The parts in a row, joined by the line, and under them what the chosen one is.
    private var rig: some View {
        VStack(spacing: 10) {
            HStack(spacing: 0) {
                ForEach(Classroom.parts) { part in
                    Button { withAnimation(.snappy) { opened = part.id } } label: {
                        VStack(spacing: 4) {
                            Image(systemName: part.symbol).font(.system(size: 20, weight: .heavy))
                                .frame(width: 44, height: 44)
                                .foregroundStyle(opened == part.id ? Color(red: 0.2, green: 0.11, blue: 0.02) : .white)
                                .background(opened == part.id ? AnyShapeStyle(Board.gold) : AnyShapeStyle(Color(red: 0.1, green: 0.42, blue: 0.5)), in: Circle())
                                .overlay(Circle().strokeBorder(.white.opacity(0.4), lineWidth: 1.5))
                            Text("\(part.id + 1)").font(.body.weight(.heavy).monospacedDigit()).foregroundStyle(opened == part.id ? Board.gold : .secondary)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(part.name.localized)
                    if part.id < Classroom.parts.count - 1 {
                        Rectangle().fill(Board.gold.opacity(0.6)).frame(height: 2).frame(maxWidth: .infinity).padding(.bottom, 26)
                    }
                }
            }
            if let part = Classroom.parts.first(where: { $0.id == opened }) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(part.name.localized).font(.title3.weight(.heavy)).foregroundStyle(.white)
                    Text(part.text.localized).font(.body).foregroundStyle(.white.opacity(0.9)).fixedSize(horizontal: false, vertical: true)
                    if let mine = mine(part.id) {
                        Label(String(format: "지금 내 채비 · %@".localized, mine), systemImage: "checkmark.seal.fill")
                            .font(.body.weight(.heavy)).foregroundStyle(Board.gold).padding(.top, 2)
                    }
                }
                .padding(14)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Board.row, in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Board.gold.opacity(0.5), lineWidth: 1.5))
                .leeoPan(part.id)       // 옆으로 돌리기: 줄을 따라 옆 부품으로 넘어간다
            }
        }
    }

    private func mine(_ part: Int) -> String? {
        switch part {
        case 0: sim.rod.name.localized
        case 1: sim.reel.name.localized
        case 2: sim.line.name.localized + String(format: " %.1f호".localized, sim.line.pe)
        case 5: sim.egi.name.localized
        default: nil
        }
    }

    private var throwing: some View {
        VStack(spacing: 8) {
            ForEach(Array(Classroom.steps.enumerated()), id: \.offset) { index, step in
                HStack(alignment: .top, spacing: 12) {
                    Text("\(index + 1)").font(.title3.weight(.black).monospacedDigit()).foregroundStyle(Color(red: 0.2, green: 0.11, blue: 0.02))
                        .frame(width: 34, height: 34).background(Board.gold, in: Circle())
                    VStack(alignment: .leading, spacing: 3) {
                        Text(step.0.localized).font(.title3.weight(.heavy)).foregroundStyle(.white)
                        Text(step.1.localized).font(.body).foregroundStyle(.white.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .padding(12)
                .background(Board.row, in: RoundedRectangle(cornerRadius: 14))
                .accessibilityElement(children: .combine)
            }
        }
    }

    /// Every kind of fishing: what it is, the rig it starts from, and how much of that is already in the bag.
    private var games: some View {
        VStack(spacing: 12) {
            ForEach(Classroom.games) { game in
                let ready = game.isReady(sim), book = Notebook(game.species, in: log.entries)
                VStack(alignment: .leading, spacing: 8) {
                    HStack(spacing: 12) {
                        SquidPicture(species: game.species, size: game.species.sizes.last ?? game.species.sizes[0], found: true).frame(width: 84, height: 54)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(game.name.localized).font(.title3.weight(.heavy)).foregroundStyle(.white)
                            Text("\(game.species.name.localized) · \(game.place.localized)").font(.body).foregroundStyle(.secondary)
                        }
                        Spacer(minLength: 0)
                    }
                    Text(game.text.localized).font(.body).foregroundStyle(.white.opacity(0.9)).fixedSize(horizontal: false, vertical: true)
                    VStack(alignment: .leading, spacing: 4) {
                        ForEach(Array(game.rig(sim).enumerated()), id: \.offset) { _, piece in
                            HStack {
                                Image(systemName: piece.owned ? "checkmark.circle.fill" : "circle").foregroundStyle(piece.owned ? Board.gold : .secondary)
                                Text(piece.name).foregroundStyle(.white)
                                Spacer()
                                if !piece.owned { Text(piece.ware.cost.won).monospacedDigit().foregroundStyle(.secondary) }
                            }
                        }
                        HStack {
                            Image(systemName: "fish.fill").foregroundStyle(.secondary)
                            Text(game.lure.localized).foregroundStyle(.white)
                        }
                    }
                    .font(.body)
                    Label(ready ? (book.count > 0 ? String(format: "채비 완료 · %d마리 잡았어요".localized, book.count) : "채비 완료 · 지금 바로 갈 수 있어요".localized)
                          : String(format: "%@ 모으면 시작할 수 있어요".localized, game.missing(sim).won),
                          systemImage: ready ? "checkmark.seal.fill" : "flag.checkered")
                        .font(.body.weight(.heavy).monospacedDigit()).foregroundStyle(ready ? Board.gold : .white)
                        .padding(.horizontal, 12).padding(.vertical, 8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(ready ? Board.gold.opacity(0.14) : Color.white.opacity(0.07), in: RoundedRectangle(cornerRadius: 10))
                }
                .padding(14)
                .background(Board.row, in: RoundedRectangle(cornerRadius: 18))
                .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(ready ? Board.gold.opacity(0.7) : Color.white.opacity(0.12), lineWidth: 1.5))
            }
        }
    }
}
