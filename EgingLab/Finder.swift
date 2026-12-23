import SwiftUI

/// The water before the angler, opened out as a fan: every strip they can throw into, how far the throw will go,
/// and roughly where the fish are, as a finder shows them: a glow that is brighter where there are more, and the
/// bait wandering across with the way it is heading. Touching a strip turns them to face it.
struct Finder: View {
    let sim: EgingSimulation

    private static let margin = 58.0        // room kept inside the picture, at its right, for the distances written there
    private static let spread = 0.26        // radians of the picture given to each strip, wider than the truth so it can be read

    var body: some View {
        // The bait never stays, so the picture is drawn again as it goes.
        TimelineView(.periodic(from: .now, by: 0.5)) { _ in picture }
    }

    private var picture: some View {
        let shoals = sim.shoals(), lane = sim.lane, reach = min(EgingSimulation.maxDistance - 2, sim.longestCast)
        let sea = sim.sea, wind = sea.headwind(facing: sim.aim)
        let blowing = sea.wind < 2 ? "잔잔함" : wind > 0.35 ? "앞바람" : wind < -0.35 ? "뒷바람" : "옆바람"
        return VStack(spacing: 6) {
            // The wind on a throw that way, and how far it will carry.
            Label(String(format: "%@ · 최대 %dm".localized, blowing.localized, Int(reach)), systemImage: "wind")
                .font(.body.weight(.heavy).monospacedDigit()).foregroundStyle(.white)
            Canvas { context, size in
                let foot = CGPoint(x: (size.width - Self.margin) / 2, y: size.height - 8), far = min(size.height - 26, (size.width - Self.margin) / 2 / sin(2.5 * Self.spread) - 2)
                func point(_ strip: Double, _ out: Double) -> CGPoint {
                    let turn = strip * Self.spread, r = out / EgingSimulation.maxDistance * far
                    return CGPoint(x: foot.x + r * sin(turn), y: foot.y - r * cos(turn))
                }
                func wedge(_ from: Double, _ to: Double, _ out: Double) -> Path {
                    var path = Path()
                    path.move(to: foot)
                    path.addArc(center: foot, radius: out / EgingSimulation.maxDistance * far,
                                startAngle: .radians(from * Self.spread - .pi / 2), endAngle: .radians(to * Self.spread - .pi / 2), clockwise: false)
                    path.closeSubpath()
                    return path
                }
                context.fill(wedge(-2.5, 2.5, EgingSimulation.maxDistance), with: .radialGradient(
                    Gradient(colors: [Color(red: 0.1, green: 0.42, blue: 0.5), Color(red: 0.03, green: 0.14, blue: 0.26)]), center: foot, startRadius: 0, endRadius: far))
                // The strip faced, and how far the throw carries in it.
                context.fill(wedge(Double(lane) - 0.5, Double(lane) + 0.5, EgingSimulation.maxDistance), with: .color(Board.gold.opacity(0.14)))
                context.fill(wedge(Double(lane) - 0.5, Double(lane) + 0.5, reach), with: .color(Board.gold.opacity(0.2)))
                for edge in stride(from: -2.5, through: 2.5, by: 1) {
                    var line = Path()
                    line.move(to: foot)
                    line.addLine(to: point(edge, EgingSimulation.maxDistance))
                    context.stroke(line, with: .color(.white.opacity(0.22)), lineWidth: 1)
                }
                for out in stride(from: 10.0, through: 40, by: 10) {
                    var ring = Path()
                    ring.addArc(center: foot, radius: out / EgingSimulation.maxDistance * far,
                                startAngle: .radians(-2.5 * Self.spread - .pi / 2), endAngle: .radians(2.5 * Self.spread - .pi / 2), clockwise: false)
                    context.stroke(ring, with: .color(.white.opacity(0.22)), style: StrokeStyle(lineWidth: 1, dash: [4, 5]))
                    context.draw(Text("\(Int(out))m").font(.body.weight(.semibold).monospacedDigit()).foregroundStyle(.white.opacity(0.6)),
                                 at: point(2.5, out), anchor: .leading)
                }
                // No fish is shown, only how thick each strip is with them and about how far out: a glow, as a finder gives.
                let most = Double((-2...2).map { strip in shoals.count { $0.lane == strip } }.max() ?? 1)
                context.drawLayer { layer in
                    layer.clip(to: wedge(-2.5, 2.5, EgingSimulation.maxDistance))
                    layer.addFilter(.blur(radius: 7))
                    for strip in -2...2 {
                        let there = shoals.filter { $0.lane == strip }
                        guard !there.isEmpty else { continue }
                        let out = there.map(\.out).reduce(0, +) / Double(there.count), at = point(Double(strip), out)
                        // Against the thickest strip there is, so that a crowded sea does not wash the picture out.
                        let share = Double(there.count) / max(1, most), size = 9 + 9 * share
                        layer.fill(Path(ellipseIn: CGRect(x: at.x - size * 0.6, y: at.y - size, width: size * 1.2, height: size * 2)),
                                   with: .color(Color(red: 0.7, green: 0.95, blue: 1).opacity(0.15 + 0.55 * share * share)))
                    }
                    // The bait itself, wherever it has wandered to.
                    if let bait = sim.shoal {
                        let at = point(bait, 22)
                        layer.fill(Path(ellipseIn: CGRect(x: at.x - 9, y: at.y - 11, width: 18, height: 22)), with: .color(Board.gold.opacity(0.9)))
                    }
                }
                // And which way it is heading.
                if let bait = sim.shoal, let soon = sim.shoal(after: 4), abs(soon - bait) > 0.02 {
                    let at = point(bait, 22), way: CGFloat = soon > bait ? 1 : -1
                    for k in 0..<2 {
                        var arrow = Path()
                        let x = at.x + way * (17 + 8 * CGFloat(k))
                        arrow.move(to: CGPoint(x: x, y: at.y - 6))
                        arrow.addLine(to: CGPoint(x: x + way * 6, y: at.y))
                        arrow.addLine(to: CGPoint(x: x, y: at.y + 6))
                        context.stroke(arrow, with: .color(Board.gold), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                    }
                }
                context.fill(Path(ellipseIn: CGRect(x: foot.x - 6, y: foot.y - 6, width: 12, height: 12)), with: .color(.white))
            }
            .frame(height: 250)
            .overlay {
                GeometryReader { space in
                    // Which strip was touched, by the angle from where the angler stands.
                    Color.clear.contentShape(Rectangle()).gesture(SpatialTapGesture().onEnded { touch in
                        let foot = CGPoint(x: (space.size.width - Self.margin) / 2, y: space.size.height - 8)
                        let turn = atan2(touch.location.x - foot.x, foot.y - touch.location.y) / Self.spread
                        withAnimation(.snappy) { sim.face(max(-2, min(2, turn.rounded())) * EgingSimulation.fan / 2) }
                    })
                }
            }
            Text("밝을수록 물고기가 많아요. 금빛은 먹이 떼예요. 계속 움직이니 따라가며 던지세요.")
                .font(.body.weight(.semibold)).foregroundStyle(.white.opacity(0.85)).multilineTextAlignment(.center)
            Label("어군을 보고 잡으면 기록에 표시돼요", systemImage: "eye.fill").font(.body).foregroundStyle(Board.gold)
        }
        .fontDesign(.rounded)
        .padding(14)
        .background {
            RoundedRectangle(cornerRadius: 22).fill(Board.deep.opacity(0.94))
                .overlay(RoundedRectangle(cornerRadius: 22).strokeBorder(Board.gold.opacity(0.85), lineWidth: 2.5))
        }
        .shadow(color: .black.opacity(0.5), radius: 12, y: 6)
        .padding(.horizontal, 16)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("어군 보기")
        .accessibilityValue((sim.plenty(in: lane) > 0 ? "많음" : sim.plenty(in: lane) < 0 ? "적음" : "보통").localized)
    }
}
