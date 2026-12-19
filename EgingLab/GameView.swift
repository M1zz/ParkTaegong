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
            // Darken the edges so the HUD reads over a bright sky or pale sand.
            LinearGradient(stops: [.init(color: .black.opacity(0.45), location: 0),
                                   .init(color: .clear, location: 0.22),
                                   .init(color: .clear, location: 0.6),
                                   .init(color: .black.opacity(0.6), location: 1)],
                           startPoint: .top, endPoint: .bottom)
                .ignoresSafeArea()
                .allowsHitTesting(false)
            // Few words on screen: the hand tells you what is happening, and the gauge says how close the line is to giving.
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
                if sim.phase == .fight {
                    LineGauge(value: sim.gauge, slackDanger: sim.slackDanger, breakDanger: sim.breakDanger,
                              pulling: sim.reeling || sim.rodLift > 0.12)
                        .padding(.bottom, 14)
                }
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
                NavigationStack { GearDetailView(sim: sim, slot: .egi) }.preferredColorScheme(.dark)
            } else {
                GearSheet(sim: sim, log: model.log, catchesFirst: scene == "log")
            }
            #else
            GearSheet(sim: sim, log: model.log)
            #endif
        }
        .sheet(isPresented: $showHapticLab) {
            HapticLabView(model: model)
        }
        .onAppear {
            sim.setConditions(light: Light(rawValue: hour) ?? .dusk, water: sim.water)
            model.start()
            #if DEBUG
            model.stage(scene)
            showGear = ["gear", "detail", "log"].contains(scene ?? "")
            #endif
        }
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
            ActionButton(systemImage: "figure.fishing", color: .teal, size: 116,
                         ring: sim.phase == .charging ? sim.castPower : 0,
                         onPress: { model.beginCast() },
                         onRelease: { sim.releaseCast() })
                .frame(maxWidth: .infinity)
        case .flying, .inWater, .bite:
            HStack(alignment: .bottom) {
                Spacer()
                ReelCrank(size: 150, lineOut: sim.egiX) { model.crank(turns: $0) }
            }
        case .fight:
            @Bindable var sim = model.sim
            HStack(alignment: .bottom) {
                DragKnob(value: $sim.drag, range: 0.3...sim.reel.maxDrag, size: 104) { model.dragNotch() }
                Spacer()
                ReelCrank(size: 150, lineOut: sim.egiX) { model.crank(turns: $0) }
            }
        case .landed, .lost:
            EmptyView()
        }
    }

    // MARK: Result

    @ViewBuilder
    private var resultOverlay: some View {
        switch sim.phase {
        case .landed(let record):
            ResultCard(weightKg: record.weightKg, reason: nil, tint: .teal) { sim.nextCast() }
        case .lost(let reason):
            ResultCard(weightKg: nil, reason: reason, tint: .red) { sim.nextCast() }
        default:
            EmptyView()
        }
    }
}

/// A round game button. Fires on touch-down and again on release: hold to reel, tap to jerk.
/// `ring` (0...1) draws a power arc around it.
struct ActionButton: View {
    let systemImage: String
    let color: Color
    let size: CGFloat
    let ring: Double
    let onPress: () -> Void
    let onRelease: () -> Void
    @State private var pressed = false
    @State private var rippled = true

    var body: some View {
        ZStack {
            // What the finger covers has to show around it: a glow that swells while the button is held,
            // and a ring thrown outward the moment it goes down.
            Circle()
                .fill(color.opacity(pressed ? 0.45 : 0))
                .blur(radius: 18)
                .scaleEffect(pressed ? 1.9 : 1)
            Circle()
                .stroke(.white, lineWidth: 5)
                .scaleEffect(rippled ? 2.6 : 1)
                .opacity(rippled ? 0 : (pressed ? 0.9 : 0))
            // Power ring, outside the finger.
            Circle()
                .stroke(.black.opacity(0.35), lineWidth: 10)
                .padding(-18)
            Circle()
                .trim(from: 0, to: ring)
                .stroke(AngularGradient(colors: [.yellow, .orange, .red], center: .center),
                        style: StrokeStyle(lineWidth: 10, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .padding(-18)
            // Button face: lit from above, darker rim.
            Circle()
                .fill(RadialGradient(colors: [color.opacity(pressed ? 1 : 0.95), color.opacity(0.55)],
                                     center: UnitPoint(x: 0.5, y: 0.3), startRadius: 2, endRadius: size * 0.6))
                .overlay(Circle().stroke(LinearGradient(colors: [.white.opacity(0.7), .white.opacity(0.05)],
                                                        startPoint: .top, endPoint: .bottom), lineWidth: 2))
                .overlay(Circle().fill(.white.opacity(pressed ? 0.3 : 0)))     // lit while it is held
                .padding(9)
                .shadow(color: color.opacity(pressed ? 1 : 0.35), radius: pressed ? 26 : 8)
            Image(systemName: systemImage)
                .font(.system(size: size * 0.36, weight: .bold))
                .foregroundStyle(.white)
                .shadow(color: .black.opacity(0.4), radius: 2, y: 1)
        }
        .frame(width: size, height: size)
        .scaleEffect(pressed ? 0.86 : 1)
        .animation(.spring(duration: 0.15), value: pressed)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if !pressed {
                        pressed = true
                        onPress()
                        var still = Transaction()
                        still.disablesAnimations = true
                        withTransaction(still) { rippled = false }
                        withAnimation(.easeOut(duration: 0.55)) { rippled = true }
                    }
                }
                .onEnded { _ in
                    pressed = false
                    onRelease()
                }
        )
        // A phase change can swap this button out mid-press; the gesture then never ends,
        // so treat disappearing while held as a release.
        .onDisappear {
            if pressed {
                pressed = false
                onRelease()
            }
        }
    }
}

/// Angle of a touch around the middle of a round control, in turns (clockwise on screen is positive).
private func turns(at location: CGPoint, size: CGFloat) -> Double {
    atan2(location.y - size / 2, location.x - size / 2) / (2 * .pi)
}

/// The shortest way from one angle to another, in turns (-0.5...0.5).
private func turnDelta(from: Double, to: Double) -> Double {
    var delta = to - from
    delta -= delta.rounded()
    return delta
}

/// The reel handle. Circle a finger clockwise to wind; it does not turn backward, like a real reel
/// with its anti-reverse on.
struct ReelCrank: View {
    let size: CGFloat
    /// Meters of line off the spool. Shown the way a reel shows it: a counter window, and a spool
    /// that thins as line leaves it.
    let lineOut: Double
    let onTurn: (Double) -> Void
    @State private var angle = 0.0          // where the handle is, in turns
    @State private var lastTouch: Double?

    var body: some View {
        VStack(spacing: 4) {
            // Line counter window
            HStack(spacing: 2) {
                Text(String(format: "%03.0f", max(0, lineOut)))
                    .font(.system(size: size * 0.13, weight: .bold, design: .monospaced))
                    .foregroundStyle(Color(red: 1, green: 0.85, blue: 0.4))
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).stroke(.white.opacity(0.3), lineWidth: 1))
            reel
        }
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
                .rotationEffect(.degrees(angle * 360))
            Image(systemName: "arrow.clockwise")
                .font(.system(size: size * 0.12, weight: .bold))
                .foregroundStyle(.white.opacity(0.35))
                .offset(y: size * 0.24)
            // Handle arm and knob
            Capsule()
                .fill(LinearGradient(colors: [Color(white: 0.85), Color(white: 0.5)], startPoint: .top, endPoint: .bottom))
                .frame(width: size * 0.36, height: size * 0.09)
                .offset(x: size * 0.18)
                .rotationEffect(.degrees(angle * 360))
            Circle()
                .fill(RadialGradient(colors: [.cyan, .blue], center: UnitPoint(x: 0.4, y: 0.3), startRadius: 1, endRadius: size * 0.14))
                .overlay(Circle().stroke(.white.opacity(0.7), lineWidth: 1.5))
                .frame(width: size * 0.24, height: size * 0.24)
                .shadow(color: .cyan.opacity(lastTouch == nil ? 0.3 : 0.9), radius: lastTouch == nil ? 4 : 12)
                .offset(x: size * 0.34)
                .rotationEffect(.degrees(angle * 360))
            Circle()
                .fill(Color(white: 0.7))
                .frame(width: size * 0.1, height: size * 0.1)
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    let touch = turns(at: value.location, size: size)
                    if let lastTouch {
                        let delta = turnDelta(from: lastTouch, to: touch)
                        if delta > 0 {
                            angle += delta
                            onTurn(delta)
                        }
                    }
                    lastTouch = touch
                }
                .onEnded { _ in lastTouch = nil }
        )
        .accessibilityLabel("릴 핸들")
    }
}

/// How hard the line is pulled. Keep the marker in the green: left of it the squid slips off, right of it
/// something breaks. The end it is heading for lights up as the time to act runs out.
struct LineGauge: View {
    let value: Double       // 0...1
    let slackDanger: Double // 0...1, how close the squid is to slipping off
    let breakDanger: Double // 0...1, how close something is to breaking
    let pulling: Bool

    private var slack: Bool { value < EgingSimulation.slackMark }
    private var tight: Bool { value > EgingSimulation.breakMark }

    private var advice: String {
        // Wear stays on a line that is still being wound, so the warning stays up with it.
        if pulling, tight || breakDanger > 0.3 { return "멈추세요" }
        if tight { return "드랙을 푸세요" }
        if slack { return "감으세요" }
        return " "
    }

    var body: some View {
        VStack(spacing: 6) {
            Text(advice.localized)
                .font(.system(size: 22, weight: .heavy, design: .rounded))
                .foregroundStyle(slack ? Color.yellow : .red)
                .shadow(color: .black.opacity(0.7), radius: 3)
            GeometryReader { proxy in
                let width = proxy.size.width
                let slackWidth = width * EgingSimulation.slackMark, breakWidth = width * (1 - EgingSimulation.breakMark)
                ZStack(alignment: .leading) {
                    HStack(spacing: 2) {
                        Color.yellow.opacity(0.35 + 0.65 * slackDanger).frame(width: slackWidth - 1)
                        Color.green.opacity(slack || tight ? 0.3 : 0.75)
                        Color.red.opacity(0.35 + 0.65 * breakDanger).frame(width: breakWidth - 1)
                    }
                    .frame(height: 16)
                    .clipShape(Capsule())
                    Capsule()
                        .fill(.white)
                        .frame(width: 8, height: 30)
                        .shadow(color: .black.opacity(0.6), radius: 3)
                        .offset(x: (width - 8) * max(0, min(1, value)))
                }
            }
            .frame(height: 30)
            HStack {
                Text("빠짐")
                Spacer()
                Text("끊어짐")
            }
            .font(.caption.weight(.semibold))
            .foregroundStyle(.white.opacity(0.85))
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("줄 당김")
        .accessibilityValue("\(Int(value * 100))%")
    }
}

/// The drag knob on top of the spool. Turn clockwise to tighten; it clicks at every 0.1 kg.
struct DragKnob: View {
    @Binding var value: Double
    let range: ClosedRange<Double>
    let size: CGFloat
    let onNotch: () -> Void
    @State private var lastTouch: Double?

    private let kgPerTurn = 1.5

    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(colors: [Color.orange.opacity(0.95), Color(red: 0.45, green: 0.22, blue: 0.05)],
                                     center: UnitPoint(x: 0.4, y: 0.3), startRadius: 2, endRadius: size * 0.6))
                .overlay(Circle().stroke(LinearGradient(colors: [.white.opacity(0.7), .white.opacity(0.05)],
                                                        startPoint: .top, endPoint: .bottom), lineWidth: 2))
                .shadow(color: .black.opacity(0.5), radius: 6, y: 3)
            // Grip ridges turn with the knob.
            ForEach(0..<12, id: \.self) { index in
                Capsule()
                    .fill(.black.opacity(0.3))
                    .frame(width: 3, height: size * 0.14)
                    .offset(y: -size * 0.38)
                    .rotationEffect(.degrees(Double(index) * 30 + value / kgPerTurn * 360))
            }
            // How tight it is: an arc that fills as you tighten, like the power ring.
            Circle()
                .trim(from: 0, to: 0.75)
                .stroke(.black.opacity(0.4), style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(135))
                .padding(-7)
            Circle()
                .trim(from: 0, to: 0.75 * (value - range.lowerBound) / (range.upperBound - range.lowerBound))
                .stroke(AngularGradient(colors: [.green, .yellow, .red], center: .center, startAngle: .degrees(0), endAngle: .degrees(270)),
                        style: StrokeStyle(lineWidth: 5, lineCap: .round))
                .rotationEffect(.degrees(135))
                .padding(-7)
            Image(systemName: "star.fill")   // the star-shaped drag knob of a spinning reel
                .font(.system(size: size * 0.42, weight: .bold))
                .foregroundStyle(.white.opacity(0.85))
                .rotationEffect(.degrees(value / kgPerTurn * 360))
                .shadow(color: .black.opacity(0.4), radius: 2, y: 1)
        }
        .frame(width: size, height: size)
        .contentShape(Circle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { gesture in
                    let touch = turns(at: gesture.location, size: size)
                    if let lastTouch {
                        let next = min(range.upperBound, max(range.lowerBound,
                                                             value + turnDelta(from: lastTouch, to: touch) * kgPerTurn))
                        if (next * 10).rounded(.down) != (value * 10).rounded(.down) { onNotch() }
                        value = next
                    }
                    lastTouch = touch
                }
                .onEnded { _ in lastTouch = nil }
        )
        .accessibilityLabel("드랙 노브")
    }
}

/// After a catch: the squid to turn in your hands, and its weight as a scale would show it.
/// After a loss: the one line that says why, since that is how you learn.
struct ResultCard: View {
    let weightKg: Double?
    let reason: String?
    let tint: Color
    let action: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(spacing: 14) {
                if let weightKg {
                    SquidModelView(weightKg: weightKg)
                        .frame(height: 260)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    // Digital scale readout
                    Text(String(format: "%.2f kg", weightKg))
                        .font(.system(size: 34, weight: .bold, design: .monospaced))
                        .foregroundStyle(Color(red: 1, green: 0.85, blue: 0.4))
                        .padding(.horizontal, 16)
                        .padding(.vertical, 6)
                        .background(.black.opacity(0.75), in: RoundedRectangle(cornerRadius: 8))
                        .overlay(RoundedRectangle(cornerRadius: 8).stroke(.white.opacity(0.3), lineWidth: 1))
                }
                if let reason {
                    Text(reason.localized)
                        .font(.subheadline.weight(.medium))
                        .multilineTextAlignment(.center)
                        .foregroundStyle(.white.opacity(0.9))
                }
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
