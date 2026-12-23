import SwiftUI

extension CatchLog.Entry {
    /// The stretch of shore or the boat it came up at. What was logged before that was kept came from the first of
    /// its place, and what was logged before there were places, from the wall.
    var home: Trip { spot ?? (place ?? .breakwater).trips.first ?? .wallFoot }
}

extension Trip {
    /// Where it lies on the chart, in points of a coast 1100 wide and 380 high. The harbor is to the west, the wall
    /// runs out from it, the rocks go on east to the cape, and the boats work the open water beyond.
    var charted: CGPoint {
        switch self {
        case .slipway: CGPoint(x: 110, y: 262)
        case .lampPost: CGPoint(x: 232, y: 228)
        case .wallFoot: CGPoint(x: 352, y: 232)
        case .wallEnd: CGPoint(x: 452, y: 150)
        case .cove: CGPoint(x: 612, y: 268)
        case .point: CGPoint(x: 742, y: 214)
        case .webfootBoat: CGPoint(x: 170, y: 112)
        case .downshot: CGPoint(x: 322, y: 66)
        case .tipRun: CGPoint(x: 590, y: 112)
        case .swordtipBoat: CGPoint(x: 730, y: 62)
        case .tairaba: CGPoint(x: 892, y: 122)
        case .jigging: CGPoint(x: 1010, y: 62)
        case .hairtailBoat: CGPoint(x: 900, y: 262)
        case .squidLights: CGPoint(x: 1016, y: 196)
        }
    }
}

/// A chart of the whole coast, wider than the screen and pushed along with a finger. Everywhere that can be fished
/// is on it, with how many came up there; touched, a place spills out everything that was ever landed at it.
struct CatchMap: View {
    let entries: [CatchLog.Entry]
    @State private var chosen: Trip?

    private static let size = CGSize(width: 1100, height: 380)

    var body: some View {
        let landed = Dictionary(grouping: entries, by: \.home)
        let spot = chosen ?? landed.max { $0.value.count < $1.value.count }?.key ?? .wallFoot
        VStack(alignment: .leading, spacing: 14) {
            ScrollViewReader { chart in
                ScrollView(.horizontal, showsIndicators: false) {
                    ZStack(alignment: .topLeading) {
                        coast
                        ForEach(Trip.allCases) { there in
                            pin(there, count: landed[there]?.count ?? 0, chosen: there == spot)
                                .position(there.charted)
                                .id(there)
                        }
                    }
                    .frame(width: Self.size.width, height: Self.size.height)
                }
                .onAppear { chart.scrollTo(spot, anchor: .center) }
            }
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Board.gold.opacity(0.7), lineWidth: 2))
            memories(of: spot, (landed[spot] ?? []).sorted { $0.date > $1.date })
        }
        .fontDesign(.rounded)
    }

    /// The coast, drawn: land along the south, the harbor in its bay, the wall running out to its light, the rocks
    /// and the cape, and the water going darker as it deepens northward and east.
    private var coast: some View {
        Canvas { context, size in
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                Gradient(colors: [Color(red: 0.08, green: 0.36, blue: 0.48), Color(red: 0.03, green: 0.12, blue: 0.26)]),
                startPoint: CGPoint(x: 0, y: size.height), endPoint: CGPoint(x: size.width, y: 0)))
            // Lines of equal depth, following the shore.
            for depth in 1...4 {
                let off = Double(depth) * 52
                var line = Path()
                line.move(to: CGPoint(x: 0, y: 250 - off))
                line.addCurve(to: CGPoint(x: 560, y: 262 - off), control1: CGPoint(x: 200, y: 180 - off), control2: CGPoint(x: 400, y: 250 - off))
                line.addCurve(to: CGPoint(x: 880 + off * 0.9, y: 380), control1: CGPoint(x: 720, y: 190 - off), control2: CGPoint(x: 860 + off * 0.9, y: 220 - off * 0.4))
                context.stroke(line, with: .color(.white.opacity(0.1)), style: StrokeStyle(lineWidth: 1, dash: [5, 6]))
            }
            // The land.
            var land = Path()
            land.move(to: CGPoint(x: 0, y: 300))
            land.addCurve(to: CGPoint(x: 150, y: 296), control1: CGPoint(x: 40, y: 270), control2: CGPoint(x: 100, y: 300))     // the harbor's bay
            land.addCurve(to: CGPoint(x: 330, y: 256), control1: CGPoint(x: 200, y: 290), control2: CGPoint(x: 250, y: 236))
            land.addCurve(to: CGPoint(x: 560, y: 300), control1: CGPoint(x: 420, y: 280), control2: CGPoint(x: 500, y: 312))
            land.addCurve(to: CGPoint(x: 650, y: 300), control1: CGPoint(x: 590, y: 280), control2: CGPoint(x: 625, y: 322))     // the cove
            land.addCurve(to: CGPoint(x: 770, y: 232), control1: CGPoint(x: 700, y: 290), control2: CGPoint(x: 720, y: 232))     // out to the cape
            land.addCurve(to: CGPoint(x: 800, y: 380), control1: CGPoint(x: 810, y: 270), control2: CGPoint(x: 780, y: 330))
            land.addLine(to: CGPoint(x: 0, y: 380))
            land.closeSubpath()
            context.fill(land, with: .linearGradient(Gradient(colors: [Color(red: 0.72, green: 0.64, blue: 0.42), Color(red: 0.42, green: 0.5, blue: 0.3)]),
                                                     startPoint: CGPoint(x: 0, y: 250), endPoint: CGPoint(x: 0, y: 380)))
            context.stroke(land, with: .color(Color(red: 0.95, green: 0.9, blue: 0.7).opacity(0.8)), lineWidth: 2)
            // The wall, out to its light, and the little one that shuts the harbor.
            for (from, to) in [(CGPoint(x: 322, y: 256), CGPoint(x: 470, y: 132)), (CGPoint(x: 60, y: 282), CGPoint(x: 150, y: 232))] {
                var wall = Path()
                wall.move(to: from)
                wall.addLine(to: to)
                context.stroke(wall, with: .color(Color(white: 0.78)), style: StrokeStyle(lineWidth: 8, lineCap: .round))
                context.fill(Path(ellipseIn: CGRect(x: to.x - 6, y: to.y - 6, width: 12, height: 12)), with: .color(to.x > 300 ? .red : .white))
            }
            // Rocks off the cove and the cape.
            for (x, y, r) in [(596.0, 244.0, 9.0), (640, 250, 6), (700, 212, 7), (776, 204, 10), (800, 226, 6), (760, 186, 5)] {
                context.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r * 0.8, width: 2 * r, height: 1.6 * r)), with: .color(Color(red: 0.32, green: 0.31, blue: 0.3)))
            }
            // North, for whoever reads charts.
            var needle = Path()
            needle.move(to: CGPoint(x: 1066, y: 350))
            needle.addLine(to: CGPoint(x: 1066, y: 306))
            needle.move(to: CGPoint(x: 1056, y: 320))
            needle.addLine(to: CGPoint(x: 1066, y: 306))
            needle.addLine(to: CGPoint(x: 1076, y: 320))
            context.stroke(needle, with: .color(.white.opacity(0.6)), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }

    /// One place on the chart: the sign of its kind, its name, and how many came up there.
    private func pin(_ spot: Trip, count: Int, chosen: Bool) -> some View {
        Button { withAnimation(.snappy) { self.chosen = spot } } label: {
            VStack(spacing: 3) {
                Image(systemName: spot.place.symbol)
                    .font(.system(size: 18, weight: .heavy)).foregroundStyle(.white)
                    .frame(width: 46, height: 46)
                    .overlay(alignment: .topTrailing) {
                        if count > 0 {
                            Text("\(count)").font(.body.weight(.black).monospacedDigit()).foregroundStyle(Color(red: 0.2, green: 0.11, blue: 0.02))
                                .padding(.horizontal, 6).frame(minWidth: 26, minHeight: 26)
                                .background(Board.gold, in: Capsule())
                                .offset(x: 12, y: -10)
                        }
                    }
                Text(spot.name.localized).font(.body.weight(.heavy)).foregroundStyle(.white).shadow(color: .black, radius: 3)
                    .lineLimit(1).fixedSize()
            }
        }
        .buttonStyle(Pin(lit: chosen, empty: count == 0))
        .accessibilityLabel(spot.name.localized)
        .accessibilityValue(String(format: "%d마리".localized, count))
        .accessibilityAddTraits(chosen ? .isSelected : [])
    }

    /// The round of a pin behind its sign only, so that the name under it stands on the water.
    private struct Pin: ButtonStyle {
        let lit: Bool, empty: Bool
        func makeBody(configuration: Configuration) -> some View {
            let face = lit ? Color(red: 0.1, green: 0.5, blue: 0.55) : empty ? Color(red: 0.2, green: 0.24, blue: 0.3) : Color(red: 0.12, green: 0.3, blue: 0.42)
            configuration.label
                .background(alignment: .top) {
                    Circle().fill(LinearGradient(colors: [face.mix(with: .white, by: 0.25), face], startPoint: .top, endPoint: .bottom))
                        .overlay(Circle().strokeBorder(lit ? Board.gold : .white.opacity(0.35), lineWidth: lit ? 3 : 1.5))
                        .background { Circle().fill(face.mix(with: .black, by: 0.6)).offset(y: 3) }
                        .frame(width: 46, height: 46)
                }
                .scaleEffect(configuration.isPressed ? 0.93 : lit ? 1.1 : 1)
        }
    }

    /// Everything that came up at the chosen place, newest first, spilled out a card at a time.
    private func memories(of spot: Trip, _ landed: [CatchLog.Entry]) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(spot.name.localized).font(.title3.weight(.black))
                Text(spot.place.name.localized).font(.body.weight(.semibold)).foregroundStyle(.secondary)
                Spacer()
                if let best = landed.map(\.weightKg).max() {
                    Text(String(format: "%d마리 · 최대 %@".localized, landed.count, best.kilos)).font(.body.weight(.semibold).monospacedDigit()).foregroundStyle(Board.gold)
                }
            }
            if landed.isEmpty {
                Text("아직 여기서 잡은 것이 없어요.").font(.body.weight(.semibold))
                Text(spot.character.localized).font(.body).foregroundStyle(.secondary)
            } else {
                LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible())], spacing: 10) {
                    ForEach(Array(landed.prefix(Self.most).enumerated()), id: \.element.id) { order, entry in Memory(entry: entry, order: order) }
                }
                .id(spot)       // another place, another spill
                if landed.count > Self.most {
                    Text(String(format: "그리고 %d마리 더".localized, landed.count - Self.most)).font(.body).foregroundStyle(.secondary)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
    private static let most = 24

    /// One catch remembered: what it was, how heavy, and the day. It drops into its place a moment after the one before.
    private struct Memory: View {
        let entry: CatchLog.Entry, order: Int
        @State private var landed = false

        var body: some View {
            let lean = order.isMultiple(of: 2) ? -1.0 : 1.0
            VStack(spacing: 4) {
                SquidPicture(species: entry.species, size: entry.species.size(of: entry.weightKg), found: true).frame(height: 54)
                Text(entry.species.name.localized).font(.body.weight(.heavy)).lineLimit(1).minimumScaleFactor(0.7)
                Text(entry.weightKg.kilos).font(.body.weight(.heavy).monospacedDigit()).foregroundStyle(Board.gold)
                HStack(spacing: 5) {
                    if let blind = entry.blind {
                        Image(systemName: blind ? "hand.raised.fingers.spread.fill" : "eye.fill").foregroundStyle(blind ? Color.byFeel : .secondary)
                            .accessibilityLabel((blind ? "손끝으로 낚음" : "물속을 보고 낚음").localized)
                    }
                    Text(entry.date.formatted(.dateTime.month().day())).foregroundStyle(.secondary)
                }
                .font(.body)
            }
            .frame(maxWidth: .infinity)
            .padding(10)
            .background(Board.row, in: RoundedRectangle(cornerRadius: 14))
            .overlay(RoundedRectangle(cornerRadius: 14).strokeBorder(.white.opacity(0.18), lineWidth: 1))
            .rotationEffect(.degrees(landed ? 1.2 * lean : 24 * lean))
            .offset(x: landed ? 0 : 40 * lean, y: landed ? 0 : -220)
            .opacity(landed ? 1 : 0)
            .onAppear { withAnimation(.spring(response: 0.42, dampingFraction: 0.6).delay(0.055 * Double(min(order, 14)))) { landed = true } }
            .accessibilityElement(children: .combine)
        }
    }
}

/// The chart on a board of its own, filling the screen.
struct MapSheet: View {
    let log: CatchLog
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                CatchMap(entries: log.entries).padding(.horizontal, 16).padding(.bottom, 24)
            }
            .board("조과 지도") { dismiss() }
        }
        .preferredColorScheme(.dark)
    }
}
