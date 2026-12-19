import SwiftUI

@main
struct EgingLabApp: App {
    var body: some Scene {
        WindowGroup {
            GameView()
        }
    }
}

struct GameView: View {
    @State private var model = GameModel()
    @State private var showGear = false
    @State private var showCollection = false
    @AppStorage("viewTilt") private var viewTilt = 0.0
    @State private var tiltAtTouch: Double?
    @AppStorage("hour") private var hour = Light.dusk.rawValue
    @State private var showHapticLab = false
    @State private var showResult = false
    @State private var mountResult = false
    @Environment(\.scenePhase) private var scenePhase

    private var sim: EgingSimulation { model.sim }
    #if DEBUG
    /// `-scene <name>` at launch stages a moment for an App Store screenshot.
    private var scene: String? { UserDefaults.standard.string(forKey: "scene") }
    #endif

    var body: some View {
        ZStack {
            FishingSceneView(sim: sim, blind: model.blindMode, tilt: viewTilt)
                .ignoresSafeArea()
                // Drag the sea down to see more sky and the horizon, up to see more water.
                .gesture(DragGesture(minimumDistance: 12)
                    .onChanged { drag in
                        guard sim.phase == .ready else { return }   // once the lure is out, the view stays put
                        let from = tiltAtTouch ?? viewTilt
                        tiltAtTouch = from
                        viewTilt = max(-1, min(1, from + drag.translation.height / 300))
                    }
                    .onEnded { _ in tiltAtTouch = nil })
                // For whoever cannot swing the phone, two taps on the sea throw too.
                .onTapGesture(count: 2) { model.cast(power: 0.7) }
                .accessibilityElement()
                .accessibilityLabel("바다")
                .accessibilityAction(named: Text("던지기")) { model.cast(power: 0.7) }
            // Darken the edges so the HUD reads over a bright sky or pale sand.
            LinearGradient(stops: [.init(color: .black.opacity(0.45), location: 0),
                                   .init(color: .clear, location: 0.22),
                                   .init(color: .clear, location: 0.6),
                                   .init(color: .black.opacity(0.6), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
                .allowsHitTesting(false)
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
        .sheet(isPresented: $showGear) {
            #if DEBUG
            if scene == "detail" {
                NavigationStack { GearDetailView(sim: sim, tally: model.tally, slot: .egi) }.preferredColorScheme(.dark)
            } else {
                GearSheet(sim: sim, tally: model.tally, hasWatch: model.watch.hasWatch)
            }
            #else
            GearSheet(sim: sim, tally: model.tally, hasWatch: model.watch.hasWatch)
            #endif
        }
        .sheet(isPresented: $showCollection) {
            CollectionSheet(log: model.log, opened: stagedPage)
        }
        .sheet(isPresented: $showHapticLab) {
            HapticLabView(model: model)
        }
        .onAppear {
            sim.setConditions(light: Light(rawValue: hour) ?? .dusk, water: sim.water)
            model.start()
            #if DEBUG
            model.stage(scene)
            showGear = ["gear", "detail"].contains(scene ?? "")
            showCollection = ["log", "page"].contains(scene ?? "")
            #endif
        }
        .onChange(of: showGear || showCollection || showHapticLab) { _, covered in model.mayCast = !covered }
        .onChange(of: hour) { _, hour in
            sim.setConditions(light: Light(rawValue: hour) ?? .dusk, water: sim.water)
        }
        .onDisappear { model.stop() }
        .onChange(of: scenePhase) { _, newPhase in
            if newPhase == .active {
                model.start()
            } else {
                model.stop()
            }
        }
    }

    /// The page of the collection a staged screenshot opens on.
    private var stagedPage: SquidCollection.Place? {
        #if DEBUG
        if UserDefaults.standard.string(forKey: "scene") == "page" {
            return .init(species: .cuttlefish, size: Species.cuttlefish.sizes[2], light: .day)
        }
        #endif
        return nil
    }

    // MARK: Top bar

    /// Time of day and water color are not chosen here: they will come with the fishing spot (map).
    private var topBar: some View {
        HStack(spacing: 8) {
            // The hour: tap to move from afternoon to dusk to night. The sky, the light, and the squid follow.
            Button {
                hour = (Light(rawValue: hour) ?? .dusk).next.rawValue
            } label: {
                let light = Light(rawValue: hour) ?? .dusk
                HStack(spacing: 6) {
                    Image(systemName: light.symbol)
                        .font(.system(size: 17, weight: .semibold))
                    Text(light.clock)
                        .font(.system(size: 15, weight: .semibold, design: .rounded).monospacedDigit())
                }
                .foregroundStyle(.white)
                .padding(.horizontal, 12)
                .frame(height: 44)
                .background(.ultraThinMaterial, in: Capsule())
                .overlay(Capsule().stroke(Color.white.opacity(0.15), lineWidth: 1.2))
            }
            .disabled(sim.phase != .ready)
            .opacity(sim.phase == .ready ? 1 : 0.4)
            // Practice: look under the water.
            Button {
                model.blindMode.toggle()
            } label: {
                chip(systemImage: model.blindMode ? "eye.slash" : "eye", active: !model.blindMode)
            }
            Spacer()
            Button { showCollection = true } label: { chip(systemImage: "book.closed", active: true) }
                .accessibilityLabel("도감")
                .disabled(sim.phase != .ready)
                .opacity(sim.phase == .ready ? 1 : 0.4)
            // Tackle box. Hold it for the hidden haptic tuning screen.
            chip(systemImage: "backpack", active: true)
                .onTapGesture { if sim.phase == .ready { showGear = true } }
                .onLongPressGesture(minimumDuration: 1.5) { showHapticLab = true }
                .opacity(sim.phase == .ready ? 1 : 0.4)
        }
    }

    private func chip(systemImage: String, active: Bool) -> some View {
        Image(systemName: systemImage)
            .font(.system(size: 17, weight: .semibold))
            .frame(width: 44, height: 44)
            .foregroundStyle(active ? Color.white : Color.white.opacity(0.6))
            .background(.ultraThinMaterial, in: Circle())
            .overlay(Circle().stroke(active ? Color.cyan.opacity(0.9) : Color.white.opacity(0.15), lineWidth: 1.2))
    }

    // MARK: Controls

    @ViewBuilder
    private var controls: some View {
        switch sim.phase {
        case .ready, .charging:
            // No button: the phone is the rod. Only someone who has never thrown is told how.
            if !model.hasSnapped {
                Text("폰을 뒤로 젖혔다가 앞으로 휙")
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.7), radius: 3)
                    .padding(.bottom, 60)
            }
        case .flying, .inWater, .bite, .fight:
            ReelCrank(size: 150, lineOut: sim.egiX, handle: model.handle, isLearned: model.hasWound,
                      byWrist: model.isWristWinding) { model.crank(turns: $0) }
        case .landed, .lost:
            EmptyView()
        }
    }

    // MARK: Result

    /// The egi on the line and how it has been doing.
    private var egiLine: String { "\(sim.egi.name)\n\(model.tally.summary(of: sim.egi))" }

    @ViewBuilder
    private var resultOverlay: some View {
        switch sim.phase {
        case .landed(let record):
            ResultCard(record: record, reason: nil, tint: .teal, isNew: model.isNewInCollection,
                       blind: model.log.entries.first?.blind, egi: egiLine) { sim.nextCast() }
        case .lost(let reason):
            ResultCard(record: nil, reason: reason, tint: .red, egi: egiLine) { sim.nextCast() }
        default:
            EmptyView()
        }
    }
}

/// The reel. Circle a thumb clockwise anywhere on the lower part of the screen to wind; the handle on screen
/// follows as far as the weight on the line lets it. It does not turn backward, like a real reel with its
/// anti-reverse on.
struct ReelCrank: View {
    let size: CGFloat
    /// Meters of line off the spool. Shown the way a reel shows it: a counter window, and a spool
    /// that thins as line leaves it.
    let lineOut: Double
    let handle: Double      // where the handle is, in turns
    /// Nobody looks at a reel while winding: once the hand knows it, it fades and leaves the eyes to the rod tip and the line.
    let isLearned: Bool
    let byWrist: Bool       // a watch is winding
    let onTurn: (Double) -> Void
    @State private var tracker: TurnTracker?    // only while a thumb is down

    var body: some View {
        VStack(spacing: 4) {
            // Line counter window
            HStack(spacing: 4) {
                if byWrist {
                    Image(systemName: "applewatch.radiowaves.left.and.right")
                        .font(.system(size: size * 0.1))
                        .foregroundStyle(.cyan)
                }
                Text(String(format: "%03.0f", max(0, lineOut)))
                    .font(.system(size: size * 0.13, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color(red: 1, green: 0.85, blue: 0.4))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(.white.opacity(0.3), lineWidth: 1))
            reel
                .opacity(!isLearned ? 1 : tracker != nil || byWrist ? 0 : 0.25)
                .animation(.easeOut(duration: 0.4), value: tracker != nil || byWrist)
        }
        .frame(maxWidth: .infinity, minHeight: 320, alignment: .bottomTrailing)
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    var thumb = tracker ?? TurnTracker()
                    let turned = thumb.move(to: value.location)
                    tracker = thumb
                    if turned > 0 { onTurn(turned) }
                }
                .onEnded { _ in tracker = nil }
        )
        .accessibilityLabel("릴 핸들")
    }

    private var reel: some View {
        // A full spool holds about 75 m; the band of line narrows as it pays out.
        let fill = max(0, min(1, 1 - lineOut / 75))
        let band = size * (0.03 + 0.11 * fill)
        return ZStack {
            // Reel body
            Circle()
                .fill(RadialGradient(colors: [Color(white: 0.35), Color(white: 0.12)],
                                     center: UnitPoint(x: 0.4, y: 0.3), startRadius: 2, endRadius: size * 0.6))
                .overlay(Circle().stroke(LinearGradient(colors: [.white.opacity(0.6), .white.opacity(0.05)],
                                                        startPoint: .top, endPoint: .bottom), lineWidth: 2))
                .shadow(color: .black.opacity(0.5), radius: 8, y: 3)
            // Spool of braided line, wound around the hub
            Circle()
                .strokeBorder(AngularGradient(colors: [Color(red: 0.75, green: 0.95, blue: 0.3), Color(red: 0.5, green: 0.75, blue: 0.2),
                                                       Color(red: 0.75, green: 0.95, blue: 0.3)], center: .center),
                              lineWidth: band)
                .frame(width: size * 0.3 + band * 2, height: size * 0.3 + band * 2)
                .rotationEffect(.degrees(handle * 360))
            Image(systemName: "arrow.clockwise")
                .font(.system(size: size * 0.12, weight: .bold))
                .foregroundStyle(.white.opacity(0.35))
                .offset(y: size * 0.24)
            // Handle arm and knob
            Capsule()
                .fill(LinearGradient(colors: [Color(white: 0.85), Color(white: 0.5)], startPoint: .top, endPoint: .bottom))
                .frame(width: size * 0.36, height: size * 0.09)
                .offset(x: size * 0.18)
                .rotationEffect(.degrees(handle * 360))
            Circle()
                .fill(RadialGradient(colors: [.cyan, .blue], center: UnitPoint(x: 0.4, y: 0.3), startRadius: 1, endRadius: size * 0.14))
                .overlay(Circle().stroke(.white.opacity(0.7), lineWidth: 1.5))
                .frame(width: size * 0.24, height: size * 0.24)
                .shadow(color: .cyan.opacity(tracker == nil ? 0.3 : 0.9), radius: tracker == nil ? 4 : 12)
                .offset(x: size * 0.34)
                .rotationEffect(.degrees(handle * 360))
            Circle()
                .fill(Color(white: 0.7))
                .frame(width: size * 0.1, height: size * 0.1)
        }
        .frame(width: size, height: size)
    }
}

/// After a catch: the squid to turn in your hands, and its weight as a scale would show it.
/// After a loss: the one line that says why, since that is how you learn.
struct ResultCard: View {
    let record: CatchRecord?
    let reason: String?
    let tint: Color
    var isNew = false       // the first of its size at this hour
    var blind: Bool?        // landed by feel, or while looking under the water
    let egi: String
    let action: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing: 14) {
                if let record {
                    SquidModelView(species: record.species, weightKg: record.weightKg)
                        .frame(height: 260)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    Text(record.species.name.localized)
                        .font(.headline)
                        .foregroundStyle(.white)
                    // Digital scale readout
                    Text(String(format: "%.2f kg", record.weightKg))
                        .font(.system(size: 34, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color(red: 1, green: 0.85, blue: 0.4))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                        .background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(.white.opacity(0.3), lineWidth: 1))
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
                if let reason {
                    Text(reason.localized)
                        .font(.subheadline.weight(.medium))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white.opacity(0.9))
                }
                Text(egi)
                    .font(.caption.monospacedDigit())
                    .multilineTextAlignment(.center)
                    .foregroundStyle(.white.opacity(0.7))
                Button(action: action) {
                    Image(systemName: "figure.fishing")
                        .font(.system(size: 24, weight: .bold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity, minHeight: 54)
                        .background(LinearGradient(colors: [tint, tint.opacity(0.6)], startPoint: .top, endPoint: .bottom),
                                    in: Capsule())
                        .overlay(Capsule().stroke(.white.opacity(0.4), lineWidth: 1))
                }
            }
            .padding(24)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 26))
            .overlay(RoundedRectangle(cornerRadius: 26).stroke(.white.opacity(0.25), lineWidth: 1))
            .padding(28)
        }
    }
}
