import Foundation

/// What to tie on for one kind of squid in today's sea. Chosen by the same numbers the simulation bites and fights by.
struct Tackle: Equatable {
    let egi: Egi, rod: Rod, reel: Reel, line: Line
    let drag: Double        // kg
    let reasons: [String]   // one for each, in that order

    static func best(for species: Species, in sim: EgingSimulation) -> Tackle {
        let habits = species.habits, sea = sim.sea
        /// The first of these that is owned.
        func first<W: Ware>(_ ids: [String], _ all: [W]) -> W? {
            ids.lazy.compactMap { id in all.first { $0.id == id && sim.owns($0) } }.first
        }
        let heavy = habits.weights.upperBound >= 2.5, tiny = habits.weights.upperBound <= 0.4 && species.isFish
        let weakArms = habits.armStrength < 0.8, hard = sea.wind > 5 || sea.current > 0.6
        let far = sea.ground(of: species) ?? 20
        let line = first(tiny ? ["pe03", "pe04", "pe05"] : heavy ? (sea.place == .offshore ? ["pe15"] : []) + ["pe10x12", "pe10", "pe08clear", "pe06x12", "pe06"] : habits.clings ? ["pe10", "pe08x12", "pe08"] : habits.armStrength < 0.8 && far > 24 ? ["pe04", "pe05"]
            : hard || far > 30 ? ["pe05"] : species == .blackRockfish ? ["pe08x12", "pe08", "pe06"] : habits.weights.upperBound > 1 ? ["pe08clear", "pe06x12", "pe06"] : ["pe06x12", "pe06"], GearCatalog.lines) ?? sim.line
        // One that cannot be thrown as far as they are is no use, however much they like it.
        let rod = first(tiny ? ["grass-74ul", "reedtip-76l", "shoreline-83ml"] : species.isFish && sea.place.isAfloat && !habits.bottomDweller
            ? (habits.takes.contains(.tairaba) ? ["paperboat-67m", "shoreline-83ml"] : ["bowsprit-63b", "stiletto-86m"])
            : species == .seaBass ? ["surf-96ml", "lifelong-88m", "longwind-96m", "phantom-86mls"]
            : species == .blackBream ? ["lifelong-88m", "sandbar-80m", "stiletto-86m"]
            : species == .blackRockfish ? ["stiletto-90mh", "sandbar-80m", "stiletto-86m"]
            : species.isFish && habits.bottomDweller ? ["sandbar-80m", "stiletto-90mh", "stiletto-86m"]
            : weakArms ? (far < 20 ? ["reedtip-76l", "shoreline-83ml"] : ["shoreline-83ml"])
            : habits.clings ? ["wall-80h", "stiletto-90mh", "stiletto-86m"] : far > 28 ? ["longwind-96m", "phantom-90mx", "phantom-86mls"]
            : hard ? ["phantom-90mx", "phantom-86mls"] : ["phantom-90mx", "stiletto-90mh", "stiletto-86m"], GearCatalog.rods) ?? sim.rod
        func worth(_ egi: Egi) -> Double {
            let reach = 34 * rod.castFactor * line.castFactor * egi.castFactor * sea.carry(egi)
            // And the slower it sinks the fewer times a day it is shown to them.
            let sinking = sim.seabedDepth(at: far) * egi.secondsPerMeter / sea.rig
            return sim.worth(egi, on: line, to: species) * min(1, pow(reach / (far + 1), 8)) / (1 + sinking / (habits.bottomDweller ? 60 : 25))
        }
        let egi = GearCatalog.egis.filter(sim.owns).max { worth($0) < worth($1) } ?? sim.egi
        let reel = first(tiny ? ["dew-1000s", "pebble-2000s", "current-2500s"] : heavy && sea.place == .offshore ? ["anchor-5000hg", "breeze-4000", "current-3000hg"]
            : heavy && habits.speed >= 3 ? ["current-4000xg", "breeze-4000", "current-3000hg"] : heavy ? ["breeze-4000", "current-4000xg", "current-3000hg"] : habits.clings ? ["anchor-4000pg", "current-2500s"] : habits.bottomDweller ? ["pebble-2000s", "current-3000hg"] 
            : hard ? ["current-3000sw", "zephyr-3000xg", "current-3000hg"] : ["zephyr-3000xg", "current-3000hg"], GearCatalog.reels) ?? sim.reel
        return Tackle(egi: egi, rod: rod, reel: reel, line: line,
                      drag: weakArms ? 0.8 : habits.clings ? 2.6 : heavy ? 2.4 : 1.5, reasons: [
            species.isFish ? (egi.kind == .worm ? "작은 먹이처럼 흐느적거리는 웜을 좋아해요" : egi.kind == .minnow ? "감으면 작은 물고기처럼 헤엄쳐요"
                              : egi.kind == .tairaba ? "감기만 해도 치마가 흔들려 달려들어요" : "반짝이며 떨어지는 지그에 달려들어요")
                : habits.egiSize < 3 && egi.size <= 3 ? "작은 먹이를 쫓아요. 작은 에기가 잘 먹혀요"
                : egi.typeLabel == "딥" ? "조류가 세요. 무거운 에기가 밀리지 않아요"
                : egi.typeLabel == "섈로우" ? "물이 잔잔해요. 천천히 떨어지는 에기가 좋아요" : "오늘 물색에서 잘 보이는 색이에요",
            tiny ? "입이 약하고 입질이 작아요. 여린 대가 좋아요" : heavy ? "큰 힘을 받아 내면서도 휘어 주는 대예요"
                : weakArms ? "다리가 약해요. 부드러운 대가 충격을 받아 줘요"
                : habits.clings ? "바닥에서 떼어 낼 힘이 있는 대예요"
                : hard ? "바람과 조류 속에서도 입질이 잘 전해져요" : "루어를 힘 있게 채 올려요",
            habits.clings ? "천천히 감겨 바닥을 끌기 좋아요" : "드랙이 매끄러워 갑자기 차도 덜 끊겨요",
            tiny ? "가늘수록 작은 루어가 잘 날고 잘 흔들려요" : heavy ? "큰 물고기가 차고 나가도 버티는 줄이에요" : habits.clings ? "바위에 쓸려도 버티는 굵은 줄이에요"
                : hard ? "가늘어서 바람과 조류를 덜 타요" : far > 30 ? "가늘어서 멀리 날아가요" : "힘과 감도가 고른 줄이에요"])
    }

    func fits(_ sim: EgingSimulation) -> Bool {
        sim.egi.id == egi.id && sim.rod.id == rod.id && sim.reel.id == reel.id && sim.line.id == line.id && abs(sim.drag - drag) < 0.05
    }

    /// Ties it on. What is already in use keeps its tuning.
    func put(on sim: EgingSimulation) {
        if sim.egi.id != egi.id { sim.egi = egi }
        if sim.rod.id != rod.id { sim.rod = rod }
        if sim.reel.id != reel.id { sim.reel = reel }
        if sim.line.id != line.id { sim.line = line }
        sim.drag = min(drag, sim.reel.maxDrag)
    }
}

/// A rig of the angler's own, made up ashore and kept in the box under a name. On a boat there is no shop and no
/// time: only what was made up beforehand, and what was on the rod going aboard, can be fished with.
struct Rig: Codable, Identifiable, Equatable {
    var id = UUID()
    var name: String
    var egi: String, rod: String, reel: String, line: String
    var drag: Double

    /// How many the box holds without a plan. Plus and Pro hold more (`Plan.rigRoom`).
    static let room = 5

    /// The rig that is on the rod now.
    init(name: String, from sim: EgingSimulation) {
        self.name = String(name.trimmingCharacters(in: .whitespacesAndNewlines).prefix(16))
        (egi, rod, reel, line, drag) = (sim.egi.id, sim.rod.id, sim.reel.id, sim.line.id, sim.drag)
    }

    /// Its parts, if they are all still made.
    var tackle: Tackle? {
        guard let egi = GearCatalog.egis.first(where: { $0.id == egi }), let rod = GearCatalog.rods.first(where: { $0.id == rod }),
              let reel = GearCatalog.reels.first(where: { $0.id == reel }), let line = GearCatalog.lines.first(where: { $0.id == line }) else { return nil }
        return Tackle(egi: egi, rod: rod, reel: reel, line: line, drag: drag, reasons: [])
    }
    /// Whether it can be fished with as it stands: every part of it in the box, and neither rod nor reel broken.
    func isReady(_ sim: EgingSimulation) -> Bool {
        guard let tackle else { return false }
        return sim.owns(tackle.egi) && sim.owns(tackle.rod) && sim.owns(tackle.reel) && sim.owns(tackle.line) && !sim.isBroken(tackle.rod) && !sim.isBroken(tackle.reel)
    }
}

extension EgingSimulation {
    /// Whether tackle may be changed piece by piece: ashore, where the whole box is at hand.
    var mayRig: Bool { !sea.place.isAfloat }
    /// Keeps the rig on the rod under a name, where there is room for one more. `room` is what the angler's plan holds.
    @discardableResult func keepRig(named name: String, room: Int = Rig.room) -> Bool {
        let rig = Rig(name: name, from: self)
        guard mayRig, rigs.count < room, !rig.name.isEmpty else { return false }
        rigs.append(rig)
        return true
    }
    /// Ties a kept rig on, afloat or ashore.
    func tie(_ rig: Rig) {
        guard phase == .ready, rig.isReady(self), let tackle = rig.tackle else { return }
        tackle.put(on: self)
    }
}

extension Species {
    /// How it is fished for, in a line.
    var method: String {
        switch self {
        case .bigfin: "바닥까지 내린 뒤 채 올리고, 가라앉을 때 기다리세요"
        case .cuttlefish: "바닥에 닿으면 채지 말고 아주 천천히 감아 끄세요"
        case .octopus: "가까이 던져 벽 아래 바닥을 천천히 끄세요. 채 올리면 달아나요"
        case .swordtip: "바닥까지 내리지 말고, 가라앉는 중간에 채 보세요"
        case .flying: "바닥 위로 띄워 쉬지 않고 빠르게 채 보세요"
        case .webfoot: "바닥에 내려놓고 아주 천천히 끄세요. 채 올리면 달아나요"
        case .rockfish: "중간쯤 가라앉힌 뒤 천천히 감으세요. 빨리 감으면 따라오지 않아요"
        case .blackRockfish: "바닥을 톡톡 튀기세요. 물면 돌 틈으로 들기 전에 띄우세요"
        case .flounder: "바닥에 붙여 천천히 끌다가 가끔 튀기세요"
        case .seaBass: "멀리 던져 쉬지 않고 감으세요. 너무 느리면 먹이로 보지 않아요"
        case .scad: "바닥에서 조금 띄워 감다가 톡톡 채세요"
        case .mackerel: "가라앉는 중간에 채고 빠르게 감으세요. 느리게 감으면 따라오지 않아요"
        case .blackBream: "바닥을 아주 천천히 끄세요. 채 올리면 달아나요"
        case .redBream: "바닥에 닿으면 같은 속도로 천천히 감아올리세요. 채거나 빨리 감으면 돌아서요"
        case .hairtail: "중간에서 크게 채고 가라앉히기를 되풀이하세요"
        case .kingMackerel: "중간까지 내린 뒤 있는 힘껏 빨리 감으세요. 느리면 쳐다보지도 않아요"
        }
    }
}

extension Refusal {
    /// Told on the water, the moment one turns away.
    var advice: String {
        switch self {
        case .wrongLure: "이 채비는 먹이로 보지 않아요"
        case .tooBig: "보기만 하고 돌아갔어요\n너무 커요. 더 작은 것으로 바꿔 보세요"
        case .tooSmall: "보기만 하고 돌아갔어요\n너무 작아요. 더 큰 것으로 바꿔 보세요"
        case .unseen: "보기만 하고 돌아갔어요\n어두워서 이 색이 안 보여요. 야광이나 진한 색으로"
        case .lineSeen: "보기만 하고 돌아갔어요\n맑은 낮이라 굵은 줄이 보여요. 가는 줄로 바꿔 보세요"
        }
    }
    /// The same in a word or two, beside its name.
    var short: String {
        switch self {
        case .wrongLure: "이 채비는 안 물어요"
        case .tooBig: "커서 안 물어요"
        case .tooSmall: "작아서 안 물어요"
        case .unseen: "색이 안 보여서 안 물어요"
        case .lineSeen: "줄이 보여서 안 물어요"
        }
    }
}
