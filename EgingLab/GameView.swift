import LeeoKit
import SwiftUI

@main
struct EgingLabApp: App {
    @Environment(\.scenePhase) private var scenePhase

    init() {
        LeeoKit.bootstrap(ParkTaegongSpec.self)
        // 다른 기기에서 낚시한 것이 있으면 게임이 저장을 읽기 전에 받아 둔다 (Pro).
        NSUbiquitousKeyValueStore.default.synchronize()
        CloudSave.shared.beforeAdopting = { _ = try? LeeoVault.backupNow() }
        CloudSave.shared.sync(isPro: Plans.shared.tier == .pro)
    }

    var body: some Scene {
        WindowGroup {
            GameView()
                .id(CloudSave.shared.generation)       // 다른 기기의 저장을 받아들이면 처음부터 다시 읽는다
                .leeoCelebrations(appName: ParkTaegongSpec.displayName)
                // 보낸 의견에 답장이 오면 앱을 열 때 알려 준다
                .leeoFeedbackReplyNotice(ParkTaegongSpec.self)
                // 영수증은 켤 때와 앞으로 나올 때마다 다시 읽는다 — 다른 기기에서 산 것, 환불, 구독 만료.
                .task(id: scenePhase) {
                    if scenePhase == .active { await Plans.shared.refresh() }
                    if scenePhase != .inactive { CloudSave.shared.sync(isPro: Plans.shared.tier == .pro) }
                }
                .onReceive(NotificationCenter.default.publisher(for: NSUbiquitousKeyValueStore.didChangeExternallyNotification)) { _ in
                    CloudSave.shared.sync(isPro: Plans.shared.tier == .pro)
                }
        }
    }
}

struct GameView: View {
    @State private var model = GameModel()
    @State private var showGear = false
    #if DEBUG
    @State private var showPlans = false    // `-scene plans` opens the plans, for the review photograph
    #endif
    @State private var showCollection = false
    @State private var showMap = false
    @State private var showClass = false
    @AppStorage("sawClass") private var sawClass = false
    @AppStorage("viewTilt") private var viewTilt = 0.0
    @State private var tiltAtTouch: Double?
    @State private var aimAtTouch: Double?
    @State private var showRadio = false
    @State private var showMenu = UserDefaults.standard.bool(forKey: "menu")
    @State private var showFinder = UserDefaults.standard.bool(forKey: "finder")      // `-finder YES` opens it, for its photograph
    @AppStorage("hour") private var light = Light.dusk
    @AppStorage("place") private var place = Place.breakwater
    @AppStorage("trip") private var boat: Trip?     // which boat, when the place is one a boat goes to
    @State private var showSea = false
    @State private var showMarket = false
    /// A tap on the sea opens the bail. Off unless asked for: winding is easily mistaken for it.
    @AppStorage("tapFreesLine") private var tapFreesLine = false
    @State private var showHapticLab = false
    @State private var showResult = false
    @State private var mountResult = false
    @State private var brag: Brag?
    @Environment(\.scenePhase) private var scenePhase

    private var sim: EgingSimulation { model.sim }
    #if DEBUG
    /// `-scene <name>` at launch stages a moment for an App Store screenshot.
    private var scene: String? { UserDefaults.standard.string(forKey: "scene") }
    #endif

    var body: some View {
        ZStack {
            FishingSceneView(sim: sim, blind: model.blindMode, handle: model.handle, dangle: model.dangle, tilt: viewTilt, covered: showGear || showCollection || showMap || showClass || showHapticLab || showSea || showMarket, onTrophy: { model.trophyPhoto = $0 })
                .ignoresSafeArea()
                // Drag the sea down to see more sky and the horizon, up to see more water.
                .gesture(DragGesture(minimumDistance: 12)
                    .onChanged { drag in
                        guard sim.phase == .ready else { return }   // once the lure is out, the view stays put
                        let from = tiltAtTouch ?? viewTilt
                        tiltAtTouch = from
                        viewTilt = max(-1, min(1, from + drag.translation.height / 300))
                        // And drag it sideways to turn and throw another way: the sea goes with the finger.
                        let facing = aimAtTouch ?? sim.aim
                        aimAtTouch = facing
                        sim.face(facing - drag.translation.width / 280)
                    }
                    .onEnded { _ in (tiltAtTouch, aimAtTouch) = (nil, nil) })
                // For whoever cannot swing the phone, two taps on the sea throw too.
                .onTapGesture(count: 2) { model.cast(power: 0.7) }
                .accessibilityElement()
                .accessibilityLabel("바다")
                .accessibilityAction(named: Text("던지기")) { model.cast(power: 0.7) }
            if sim.sea.raining, model.blindMode || !isLineOut {
                RainView(slant: sim.sea.headwind * sim.sea.wind, bolt: sim.sea.sky == .storm ? model.bolt : nil).ignoresSafeArea().allowsHitTesting(false)
            }
            // Darken the edges so the HUD reads over a bright sky or pale sand.
            LinearGradient(stops: [.init(color: .black.opacity(0.45), location: 0),
                                   .init(color: .clear, location: 0.22),
                                   .init(color: .clear, location: 0.6),
                                   .init(color: .black.opacity(0.6), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
                .allowsHitTesting(false)
            if isLineOut {
                WindingSurface(onTurn: { model.crank(turns: $0) }, onTap: tapFreesLine ? { model.loosen() } : nil)
                    .ignoresSafeArea()
            }
            // Few words on screen: the rod, the line, the reel, and your hand tell you what is happening.
            VStack(spacing: 10) {
                topBar
                if let notice = model.notice {
                    Text(notice.localized)
                        .font(.subheadline.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white)
                        .padding(.horizontal, 18)
                        .padding(.vertical, 12)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
                        .transition(.opacity)
                }
                Spacer(minLength: 0)
                controls
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 8)
            .animation(.easeOut(duration: 0.25), value: model.notice)
        }
        #if DEBUG
        .overlay { if model.isCurtained { Color.black.ignoresSafeArea() } }
        #endif
        .overlay(alignment: .top) {
            if showRadio, sim.phase == .ready {
                ZStack(alignment: .top) {
                    // A touch anywhere else puts the set away.
                    Color.black.opacity(0.001).ignoresSafeArea().onTapGesture { withAnimation(.snappy) { showRadio = false } }
                    radioSet.padding(.top, 86)
                }
                .transition(.scale(scale: 0.85, anchor: .top).combined(with: .opacity))
            }
        }
        .overlay(alignment: .top) {
            if showFinder, sim.phase == .ready {
                ZStack(alignment: .top) {
                    Color.black.opacity(0.001).ignoresSafeArea().onTapGesture { withAnimation(.snappy) { showFinder = false } }
                    Finder(sim: sim).padding(.top, 86)
                }
                .transition(.scale(scale: 0.85, anchor: .top).combined(with: .opacity))
            }
        }
        .preferredColorScheme(.dark)
        // The controls sit at the bottom edge, where the system would otherwise hold a touch back to see if it is a swipe home.
        .defersSystemGestures(on: .bottom)
        // The card is built a moment before it shows, so the squid on it is there when it appears.
        .overlay { if mountResult { resultOverlay.opacity(showResult ? 1 : 0).allowsHitTesting(showResult) } }
        .onChange(of: sim.phase) { _, phase in
            switch phase {
            case .landed:
                // Let the squid come out of the water before anything covers it.
                showResult = false
                Task {
                    try? await Task.sleep(for: .seconds(1.2))
                    if case .landed = sim.phase { mountResult = true }
                    // The hand takes it and the lure comes out first.
                    try? await Task.sleep(for: .seconds(Feel.Landing.end - 0.6 - 1.2))
                    if case .landed = sim.phase { withAnimation(.easeOut(duration: 0.4)) { showResult = true } }
                }
            case .lost: mountResult = true; showResult = true
            default: mountResult = false; showResult = false
            }
        }
        #if DEBUG
        .sheet(isPresented: $showPlans) { PlanView() }
        #endif
        .fullScreenCover(isPresented: $showGear) {
            #if DEBUG
            if scene == "detail" {
                NavigationStack { GearDetailView(sim: sim, tally: model.tally, slot: UserDefaults.standard.string(forKey: "slot").flatMap(GearSlot.init) ?? .egi, purse: model.purse) }.preferredColorScheme(.dark)
            } else {
                GearSheet(sim: sim, tally: model.tally, purse: model.purse, hasWatch: model.watch.hasWatch)
            }
            #else
            GearSheet(sim: sim, tally: model.tally, purse: model.purse, hasWatch: model.watch.hasWatch)
            #endif
        }
        .fullScreenCover(isPresented: $showSea) {
            SeaSheet(sim: sim, purse: model.purse, place: $place, trip: $boat, light: $light, skies: { sea(at: $0).sky }) {
                // One sheet has to be gone before the next can come up.
                Task {
                    try? await Task.sleep(for: .seconds(0.5))
                    showGear = true
                }
            }
        }
        .fullScreenCover(isPresented: $showMarket) {
            MarketSheet(model: model, shopping: stagedShop)
        }
        .fullScreenCover(isPresented: $showCollection) {
            CollectionSheet(log: model.log, contest: model.contest, opened: stagedPage, reading: stagedPage?.species ?? stagedBook)
        }
        .fullScreenCover(isPresented: $showMap) { MapSheet(log: model.log) }
        .fullScreenCover(isPresented: $showClass) { ClassroomSheet(sim: sim, log: model.log) }
        .bragging($brag)
        .sheet(isPresented: $showHapticLab) {
            HapticLabView(model: model)
        }
        .onAppear {
            comeHome()
            sim.go(to: today)
            model.start()
            model.contest.start(model.log)
            #if DEBUG
            model.stage(scene)
            showSea = scene == "sea"
            showMarket = ["market", "shop"].contains(scene ?? "")
            showGear = ["gear", "detail", "settings"].contains(scene ?? "")
            showPlans = scene == "plans"
            showCollection = ["log", "page", "book"].contains(scene ?? "")
            showMap = scene == "map"
            // Someone who has never fished here is shown the classroom first, once.
            showClass = scene == "class" || (scene == nil && !sawClass && model.log.entries.isEmpty)
            sawClass = true
            #if DEBUG
            // `-rod wall-80h` puts that rod in the hand, to look at it.
            if let rod = UserDefaults.standard.string(forKey: "rod").flatMap({ id in GearCatalog.rods.first { $0.id == id } }) { sim.rod = rod }
            #endif
            #endif
        }
        .onChange(of: showGear || showCollection || showMap || showClass || showHapticLab || showSea || showMarket) { _, covered in
            model.mayCast = !covered
            if !covered { model.purse.remember(sim) }
        }
        .onChange(of: light) { sim.go(to: today) }
        .onChange(of: place) { sim.go(to: today) }
        .onChange(of: boat) { sim.go(to: today) }
        .onDisappear { model.stop() }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                model.start()
                comeHome()
                if today.tide != sim.sea.tide { sim.go(to: today) }     // a new day
            } else {
                model.stop()
            }
        }
    }

    private var today: Sea { sea(at: light) }

    /// A boat is out only so long. When it comes in, they are back on the wall.
    private func comeHome() {
        #if DEBUG
        if scene != nil { return }
        #endif
        if place.isAfloat, model.purse.booking.map({ $0.trip == boat && $0.isOut(at: GameClock.time()) }) != true {
            place = .breakwater
            boat = nil
        }
        model.purse.settle()
    }

    /// How long the boat is still out, for whoever is on it.
    @ViewBuilder
    private var timeAfloat: some View {
        if place.isAfloat, let seat = model.purse.booking {
            TimelineView(.periodic(from: .now, by: 1)) { clock in
                let left = GameClock.wait(max(0, seat.returns.timeIntervalSince(GameClock.time(at: clock.date))))
                Label(Duration.seconds(left).formatted(.time(pattern: .minuteSecond)), systemImage: "sailboat.fill")
                    .font(.subheadline.weight(.bold).monospacedDigit())
                    .foregroundStyle(left < 300 ? .orange : .white)
                    .padding(.horizontal, 12).padding(.vertical, 6)
                    .background(.black.opacity(0.45), in: Capsule())
                    .accessibilityLabel(Text("배가 돌아가기까지"))
                    .accessibilityValue(Text(Duration.seconds(left).formatted(.units(allowed: [.minutes, .seconds], width: .wide))))
                    // The boat does not turn for home with something on the line.
                    .onChange(of: left == 0 && sim.phase == .ready) { _, over in if over { comeHome() } }
            }
        }
    }

    private func sea(at light: Light) -> Sea {
        #if DEBUG
        // `-days 3` is the sea three days on, to see other weather.
        var sea = Sea.on(Date.now.addingTimeInterval(86_400 * UserDefaults.standard.double(forKey: "days")), at: place, light, trip: boat)
        // `-sky fog` puts that weather over it.
        if let sky = UserDefaults.standard.string(forKey: "sky").flatMap(Sea.Sky.init) { sea.sky = sky }
        return sea
        #else
        return Sea.on(.now, at: place, light, trip: boat)
        #endif
    }

    private var stagedShop: Bool {
        #if DEBUG
        scene == "shop"
        #else
        false
        #endif
    }

    /// The page of the collection a staged screenshot opens on.
    /// `-scene book` opens the collection at the bigfin's notebook.
    private var stagedBook: Species? { UserDefaults.standard.string(forKey: "scene") == "book" ? .bigfin : nil }

    private var stagedPage: SquidCollection.Place? {
        #if DEBUG
        if UserDefaults.standard.string(forKey: "scene") == "page" {
            return .init(species: .cuttlefish, size: Species.cuttlefish.sizes[2], light: .day)
        }
        #endif
        return nil
    }

    // MARK: Top bar


    /// Little on the screen while fishing: on the left what is used with a line to throw, the finder and the look
    /// under water, both dark until they are switched on. On the right one button, which drops everything else down.
    private var topBar: some View {
        let idle = sim.phase == .ready
        return HStack(alignment: .top, spacing: 0) {
            VStack(alignment: .leading, spacing: 8) {
                timeAfloat
                if idle { finder }
                if idle || isLineOut { look }
            }
            Spacer(minLength: 0)
            if idle {
                VStack(spacing: 8) {
                    Button { withAnimation(.snappy) { showMenu.toggle() } } label: { chip("메뉴", systemImage: showMenu ? "xmark" : "square.grid.2x2.fill") }
                        .accessibilityLabel("메뉴")
                    if showMenu {
                        Group { trip; shelves; radio }
                            .transition(.move(edge: .top).combined(with: .opacity))
                            .simultaneousGesture(TapGesture().onEnded { withAnimation(.snappy) { showMenu = false } })
                    }
                }
            }
        }
        .transition(.opacity)
        .animation(.easeOut(duration: 0.25), value: sim.phase)
    }

    /// The finder: the fan of water before them, with a dot for every fish in it.
    private var finder: some View {
        Button {
            model.scout()
            withAnimation(.snappy) { showFinder.toggle() }
        } label: { chip("어군", systemImage: "dot.radiowaves.left.and.right", active: showFinder) }
            .accessibilityLabel("어군 보기")
    }

    /// Going somewhere: a boat, whatever the place and the hour are. Those are read out, and shown on the sheet it opens.
    private var trip: some View {
        Button { showSea = true } label: { chip("출조", systemImage: "sailboat.fill") }
        .accessibilityLabel([sim.sea.spot?.name ?? place.name, light.label, sim.sea.skyLabel].map(\.localized).joined(separator: ", "))
        .accessibilityHint("장소와 시간을 고르고 오늘의 바다를 봅니다")
    }

    /// Practice: look under the water.
    private var look: some View {
        Button { model.blindMode.toggle() } label: { chip("물속", systemImage: model.blindMode ? "eye.slash" : "eye", active: !model.blindMode) }
            .accessibilityLabel("물속 보기")
    }

    /// The radio: which station plays while they wait. It opens its own little set, with what is on written across it.
    private var radio: some View {
        Button { withAnimation(.snappy) { showRadio.toggle() } } label: {
            chip("라디오", systemImage: model.station == .sea ? "speaker.slash" : "radio", active: model.station != .sea)
        }
        .accessibilityLabel("라디오")
        .accessibilityValue(model.station.name.localized)
    }

    /// The set: a lit dial saying what is playing, and a button for every station.
    private var radioSet: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "music.note")
                Text(model.song > 0 ? SoundEngine.name(of: model.song).localized : Station.sea.name.localized).lineLimit(1).minimumScaleFactor(0.7)
            }
            .font(.body.weight(.bold))
            .foregroundStyle(Color(red: 0.2, green: 0.11, blue: 0.02))
            .frame(maxWidth: .infinity).padding(.vertical, 8)
            .background(LinearGradient(colors: [Board.gold, Board.brass], startPoint: .top, endPoint: .bottom), in: RoundedRectangle(cornerRadius: 10))
            .accessibilityElement(children: .combine)
            .accessibilityLabel(Text("지금 나오는 곡"))
            .accessibilityValue(Text(SoundEngine.name(of: model.song).localized))
            ForEach(Station.allCases) { station in
                let on = model.station == station
                Button { model.station = station } label: {
                    Label(station.name.localized, systemImage: station.symbol)
                        .font(.body.weight(.heavy)).foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 44)
                }
                .buttonStyle(Chunky(color: on ? Color(red: 0.1, green: 0.5, blue: 0.55) : Color(red: 0.2, green: 0.26, blue: 0.34)))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .fontDesign(.rounded)
        .padding(14)
        .frame(maxWidth: 300)
        .background {
            RoundedRectangle(cornerRadius: 22).fill(Board.deep.opacity(0.96))
                .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Board.gold.opacity(0.8), lineWidth: 2))
        }
        .shadow(color: .black.opacity(0.5), radius: 12, y: 6)
    }

    @ViewBuilder
    private var shelves: some View {
        Button { showMarket = true } label: { chip("어시장", systemImage: "storefront") }
            .accessibilityLabel("어시장")
        Button { showClass = true } label: { chip("교실", systemImage: "graduationcap.fill") }
            .accessibilityLabel("낚시 교실")
        Button { showMap = true } label: { chip("지도", systemImage: "map") }
            .accessibilityLabel("조과 지도")
        Button { showCollection = true } label: { chip("도감", systemImage: "book.closed") }
            .accessibilityLabel("도감")
        // Tackle box. Hold it for the hidden haptic tuning screen.
        chip("장비", systemImage: "latch.2.case.fill")
            .onTapGesture { showGear = true }
            .onLongPressGesture(minimumDuration: 1.5) { showHapticLab = true }
            .accessibilityLabel("장비")
            .accessibilityAddTraits(.isButton)
    }

    /// A button of the bar with its name under it, as a game writes them.
    private func chip(_ name: String, systemImage: String, active: Bool = true) -> some View {
        VStack(spacing: 2) {
            chip(systemImage: systemImage, active: active)
            Text(name.localized).font(.body.weight(.heavy)).fontDesign(.rounded).foregroundStyle(.white)
                .shadow(color: .black.opacity(0.9), radius: 2, y: 1).lineLimit(1).fixedSize()
        }
        .frame(minWidth: 52)
    }

    private func chip(systemImage: String, active: Bool) -> some View {
        // A brass-rimmed button of the game's own, with a lip under it, and not a pane of the system's glass.
        let face = active ? Color(red: 0.1, green: 0.42, blue: 0.5) : Color(red: 0.2, green: 0.24, blue: 0.3)
        return Image(systemName: systemImage)
            .font(.system(size: 19, weight: .heavy))
            .frame(width: 46, height: 46)
            .foregroundStyle(active ? Color.white : Color.white.opacity(0.6))
            .background {
                RoundedRectangle(cornerRadius: 14).fill(LinearGradient(colors: [face.mix(with: .white, by: 0.25), face], startPoint: .top, endPoint: .bottom))
                    .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(active ? Board.gold.opacity(0.9) : Color.white.opacity(0.2), lineWidth: 1.5))
                    .background { RoundedRectangle(cornerRadius: 14).fill(face.mix(with: .black, by: 0.6)).offset(y: 3) }
            }
            .shadow(color: .black.opacity(0.35), radius: 3, y: 2)
    }

    // MARK: Controls

    @ViewBuilder
    private var controls: some View {
        switch sim.phase {
        case .ready, .charging:
            // No button: the phone is the rod. Only someone who has never thrown is told how.
            if !model.hasSnapped { hint("폰을 뒤로 젖혔다가 앞으로 휙") }
        case .flying, .inWater, .bite, .fight:
            VStack(spacing: 14) {
                if !model.hasWound {
                    hint("아무 데나 문질러 릴을 감으세요")
                } else if tapFreesLine, !model.hasLoosed, sim.phase == .inWater, !sim.bailOpen, !sim.onBottom {
                    hint("톡 치면 줄이 풀려 곧장 가라앉아요")
                }
                // In the corner the rod and reel leave free.
                LineCounter(meters: sim.phase == .flying ? sim.egiX : sim.lineOut, byWrist: model.isWristWinding)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .allowsHitTesting(false)
        case .landed, .lost:
            EmptyView()
        }
    }

    private func hint(_ text: LocalizedStringKey) -> some View {
        Text(text)
            .font(.system(size: 20, weight: .bold, design: .rounded))
            .foregroundStyle(.white)
            .shadow(color: .black.opacity(0.7), radius: 3)
            .padding(.bottom, sim.phase == .ready || sim.phase == .charging ? 60 : 0)
    }

    private var isLineOut: Bool { [.flying, .inWater, .bite, .fight].contains(sim.phase) }

    // MARK: Result

    /// The egi on the line and how it has been doing.
    private var egiLine: String { "\(sim.egi.name.localized)\n\(model.tally.summary(of: sim.egi))" }

    @ViewBuilder
    private var resultOverlay: some View {
        switch sim.phase {
        case .landed(let record):
            ResultCard(record: record, reason: nil, tint: .teal, isNew: model.isNewInCollection, newTraits: model.newTraits, prize: model.prize,
                       blind: model.log.entries.first?.blind, egi: egiLine, freshness: sim.freshness,
                       share: { brag = model.log.entries.first.map { Brag(entry: $0, photo: model.trophyPhoto) } }) { sim.nextCast() }
        case .lost(let reason):
            ResultCard(record: nil, reason: reason, tint: .red, egi: egiLine, lost: lostLine,
                       rematch: model.rematchOffer.map { offer in
                           (offer.charms > 0 ? String(format: "다시 겨루기 · 부적 %d개".localized, offer.charms)
                            : String(format: "부적 사서 다시 겨루기 · %@".localized, offer.price.won), { model.rematch() })
                       }) { sim.nextCast() }
        default:
            EmptyView()
        }
    }

    /// What the line took with it, and how many are left.
    private var lostLine: String? {
        guard let lure = sim.lostLure, lure.id != GearCatalog.endless else { return nil }
        let left = sim.left(lure)
        if sim.isRagged {
            return left > 0 ? String(format: "%@ 하나가 너덜너덜해져 버렸어요 · %d개 남음".localized, lure.name.localized, left)
                : String(format: "마지막 %@도 너덜너덜해졌어요. 기본 에기로 바꿨어요".localized, lure.name.localized)
        }
        return left > 0 ? String(format: "%@ 하나를 잃었어요 · %d개 남음".localized, lure.name.localized, left)
            : String(format: "마지막 %@마저 잃었어요. 기본 에기로 바꿨어요".localized, lure.name.localized)
    }
}

/// The whole sea is the reel: put a thumb down anywhere and move it, in any shape, to wind. A tap flips the bail open.
/// The reel on the rod turns with it (`HandReel`).
struct WindingSurface: View {
    let onTurn: (Double) -> Void
    let onTap: (() -> Void)?
    @State private var winder: DragWinder?      // only while a thumb is down
    @State private var began: Date?

    var body: some View {
        Color.clear
            .contentShape(Rectangle())
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { drag in
                        if began == nil { began = drag.time }
                        var thumb = winder ?? DragWinder()
                        let turns = thumb.move(to: drag.location)
                        winder = thumb
                        if turns > 0 { onTurn(turns) }
                    }
                    .onEnded { drag in
                        winder = nil
                        if began.map({ drag.time.timeIntervalSince($0) < 0.3 }) ?? false, hypot(drag.translation.width, drag.translation.height) < 10 { onTap?() }
                        began = nil
                    }
            )
            .accessibilityLabel("릴")
            .accessibilityActions { if let onTap { Button("줄 풀기", action: onTap) } }
    }
}

/// Meters of line still out, the way a reel with a counter shows it.
struct LineCounter: View {
    let meters: Double
    let byWrist: Bool       // a watch is winding

    var body: some View {
        HStack(spacing: 4) {
            if byWrist {
                Image(systemName: "applewatch.radiowaves.left.and.right")
                    .font(.system(size: 15))
                    .foregroundStyle(.cyan)
            }
            Text(String(format: "%03.0f", max(0, meters)))
                .font(.system(size: 20, weight: .bold, design: .monospaced))
                .foregroundStyle(Color(red: 1, green: 0.85, blue: 0.4))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 2)
        .background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 5))
        .overlay(RoundedRectangle(cornerRadius: 5).stroke(.white.opacity(0.3), lineWidth: 1))
    }
}

/// After a catch: the squid to turn in your hands, and its weight as a scale would show it.
/// After a loss: the one line that says why, since that is how you learn.
struct ResultCard: View {
    let record: CatchRecord?
    let reason: String?
    let tint: Color
    var isNew = false       // the first of its size at this hour
    var newTraits: [Individual.Trait] = []
    var prize: Notebook.Prize?      // what the notebook paid for this one
    var blind: Bool?        // landed by feel, or while looking under the water
    let egi: String
    var freshness = 1.0
    var lost: String?       // what went with the line
    var rematch: (title: String, go: () -> Void)?       // a charm would put the one that got away back on
    var share: (() -> Void)?
    let action: () -> Void

    var body: some View {
        ZStack {
            LeeoScrim(dim: 0.45)
            VStack(spacing: 14) {
                if let record {
                    SquidModelView(species: record.species, weightKg: record.weightKg)
                        .frame(height: 260)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    Text(record.species.name.localized)
                        .font(.headline)
                        .foregroundStyle(.white)
                    // Digital scale readout
                    Text(record.weightKg.kilos)
                        .font(.system(size: 34, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color(red: 1, green: 0.85, blue: 0.4))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                        .background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(.white.opacity(0.3), lineWidth: 1))
                    let individual = Individual(record.species, weightKg: record.weightKg)
                    Text(individual.summary).font(.headline.monospacedDigit()).foregroundStyle(.white)
                    TraitLine(traits: individual.marks)
                }
                if let record {
                    Label(String(format: "오늘 시세로 %@".localized, Market.price(record.species, weightKg: record.weightKg, on: .now, freshness: freshness,
                                                                             individual: Individual(record.species, weightKg: record.weightKg)).won),
                          systemImage: "storefront")
                        .font(.subheadline.weight(.semibold).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.85))
                }
                if record != nil, let blind {
                    Label((blind ? "손끝으로 낚음" : "물속을 보고 낚음").localized,
                          systemImage: blind ? "hand.raised.fingers.spread.fill" : "eye.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(blind ? Color.byFeel : .white.opacity(0.65))
                }
                if isNew, let record {
                    Label(String(format: "도감에 새로 담음 · %@".localized, record.species.size(of: record.weightKg).name.localized),
                          systemImage: "book.closed.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                }
                if let prize {
                    VStack(spacing: 4) {
                        if let leaf = prize.leaf {
                            Label(String(format: "수첩에 새로 적음 · %@".localized, leaf.title.localized), systemImage: "pencil.line")
                            Label(String(format: "상금 %@".localized, prize.money.won), systemImage: "wonsign.circle.fill")
                        }
                        if prize.lures > 0 {
                            Label(String(format: "박사 뱃지 · %@ %d개".localized, egi, prize.lures), systemImage: "rosette")
                        }
                        if prize.rod { Label("박태공 88M 낚싯대를 받았어요", systemImage: "gift.fill") }
                    }
                    .font(.title3.weight(.heavy).monospacedDigit())
                    .foregroundStyle(Board.gold)
                    .multilineTextAlignment(.center)
                }
                if !newTraits.isEmpty {
                    Label(String(format: "처음 만난 생김새 · %@".localized, newTraits.map { $0.rawValue.localized }.joined(separator: ", ")), systemImage: "sparkles")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Color(red: 1, green: 0.85, blue: 0.4))
                }
                if let reason {
                    Text(reason.localized)
                        .font(.subheadline.weight(.medium))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white.opacity(0.9))
                }
                if let lost {
                    Label(lost, systemImage: "minus.circle.fill")
                        .font(.subheadline.weight(.semibold))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.orange)
                }
                Text(egi)
                    .font(.caption.monospacedDigit())
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white.opacity(0.7))
                if let share {
                    Button(action: share) {
                        Label("자랑하기", systemImage: "square.and.arrow.up")
                            .font(.headline)
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .buttonStyle(Chunky(color: Color(red: 0.2, green: 0.26, blue: 0.34)))
                }
                if let rematch {
                    Text("다시 겨뤄보겠습니까?")
                        .font(.title2.weight(.heavy))
                        .foregroundStyle(Board.gold)
                        .padding(.top, 6)
                    Button(action: rematch.go) {
                        Label(rematch.title, systemImage: "arrow.counterclockwise")
                            .font(.title3.weight(.heavy).monospacedDigit())
                            .foregroundStyle(.black)
                            .frame(maxWidth: .infinity, minHeight: 54)
                    }
                    .buttonStyle(Chunky(color: Board.gold))
                }
                Button(action: action) {
                    Label("다시 던지기", systemImage: "figure.fishing")
                        .font(.title3.weight(.heavy))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 54)
                }
                .buttonStyle(Chunky(color: tint == .red ? Color(red: 0.75, green: 0.25, blue: 0.2) : Color(red: 0.1, green: 0.5, blue: 0.55)))
            }
            .fontDesign(.rounded)
            .padding(24)
            // A board of the game's own, brass round the edge, and not a pane of the system's glass.
            .background {
                RoundedRectangle(cornerRadius: 26).fill(LinearGradient(colors: [Color(red: 0.07, green: 0.18, blue: 0.27), Board.deep], startPoint: .top, endPoint: .bottom).opacity(0.94))
                    .overlay(RoundedRectangle(cornerRadius: 26).strokeBorder(Board.gold.opacity(0.85), lineWidth: 2.5))
            }
            .shadow(color: .black.opacity(0.5), radius: 14, y: 8)
            .padding(28)
        }
    }
}
