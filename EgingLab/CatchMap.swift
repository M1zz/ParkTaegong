import SwiftUI

/// What was landed at one place, counted up for the chart.
struct Haul: Equatable {
    struct Kind: Identifiable, Equatable {
        var species: Species
        var count: Int
        var best: Double        // kg
        var id: Species { species }
    }
    var kinds: [Kind] = []      // the most landed first
    var spots: [(trip: Trip, count: Int)] = []
    var count: Int { kinds.reduce(0) { $0 + $1.count } }
    var best: Kind? { kinds.max { $0.best < $1.best } }

    static func == (a: Haul, b: Haul) -> Bool { a.kinds == b.kinds && a.spots.map(\.trip) == b.spots.map(\.trip) && a.spots.map(\.count) == b.spots.map(\.count) }

    /// Everything in the log, by where it came up. What was logged before there was a second place came from the wall.
    static func byPlace(_ entries: [CatchLog.Entry]) -> [Place: Haul] {
        Dictionary(grouping: entries) { $0.place ?? .breakwater }.mapValues { landed in
            let kinds = Dictionary(grouping: landed, by: \.species).map { Kind(species: $0, count: $1.count, best: $1.map(\.weightKg).max() ?? 0) }
            let spots = Dictionary(grouping: landed.compactMap(\.spot)) { $0 }.map { (trip: $0, count: $1.count) }
            return Haul(kinds: kinds.sorted { ($0.count, $0.best) > ($1.count, $1.best) }, spots: spots.sorted { $0.count > $1.count })
        }
    }
}

/// A chart of the coast with every place on it: how many came up where, and under it who they were.
struct CatchMap: View {
    let entries: [CatchLog.Entry]
    @State private var chosen: Place?

    /// Where each place lies on the chart, as shares of its width and height.
    private static let spots: [Place: UnitPoint] = [
        .harbor: UnitPoint(x: 0.17, y: 0.6), .breakwater: UnitPoint(x: 0.5, y: 0.4), .rocks: UnitPoint(x: 0.4, y: 0.86),
        .boat: UnitPoint(x: 0.76, y: 0.66), .offshore: UnitPoint(x: 0.82, y: 0.2)]

    var body: some View {
        let hauls = Haul.byPlace(entries)
        let place = chosen ?? hauls.max { $0.value.count < $1.value.count }?.key ?? .breakwater
        VStack(alignment: .leading, spacing: 14) {
            GeometryReader { space in
                ZStack {
                    chart
                    ForEach(Place.allCases) { there in
                        let at = Self.spots[there] ?? .center
                        pin(there, count: hauls[there]?.count ?? 0, chosen: there == place)
                            .position(x: at.x * space.size.width, y: at.y * space.size.height)
                    }
                }
            }
            .frame(height: 330)
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).strokeBorder(Board.gold.opacity(0.7), lineWidth: 2))
            landed(at: place, hauls[place] ?? Haul())
        }
        .fontDesign(.rounded)
    }

    /// The coast, drawn: land to the west and south, the wall running out to its light, rocks off the cape, and the
    /// water going darker as it deepens.
    private var chart: some View {
        Canvas { context, size in
            func point(_ x: Double, _ y: Double) -> CGPoint { CGPoint(x: x * size.width, y: y * size.height) }
            context.fill(Path(CGRect(origin: .zero, size: size)), with: .linearGradient(
                Gradient(colors: [Color(red: 0.03, green: 0.12, blue: 0.24), Color(red: 0.08, green: 0.36, blue: 0.48)]),
                startPoint: point(1, 0), endPoint: point(0.1, 0.9)))
            // Lines of equal depth, following the shore.
            for depth in 1...4 {
                let out = 0.13 * Double(depth)
                var line = Path()
                line.move(to: point(0.2 + out, 0))
                line.addCurve(to: point(0.62 + out * 0.9, 1), control1: point(0.5 + out, 0.35), control2: point(0.42 + out * 1.3, 0.7))
                context.stroke(line, with: .color(.white.opacity(0.1)), style: StrokeStyle(lineWidth: 1, dash: [5, 6]))
            }
            // The land.
            var land = Path()
            land.move(to: point(0, 0.26))
            land.addCurve(to: point(0.3, 0.46), control1: point(0.14, 0.24), control2: point(0.3, 0.32))
            land.addCurve(to: point(0.12, 0.74), control1: point(0.3, 0.6), control2: point(0.04, 0.58))
            land.addCurve(to: point(0.46, 1), control1: point(0.2, 0.86), control2: point(0.36, 0.84))
            land.addLine(to: point(0, 1))
            land.closeSubpath()
            context.fill(land, with: .linearGradient(Gradient(colors: [Color(red: 0.45, green: 0.5, blue: 0.3), Color(red: 0.72, green: 0.64, blue: 0.42)]),
                                                     startPoint: point(0, 0.3), endPoint: point(0.4, 1)))
            context.stroke(land, with: .color(Color(red: 0.95, green: 0.9, blue: 0.7).opacity(0.8)), lineWidth: 2)
            // The wall, out to its light.
            var wall = Path()
            wall.move(to: point(0.29, 0.5))
            wall.addLine(to: point(0.6, 0.33))
            context.stroke(wall, with: .color(Color(white: 0.78)), style: StrokeStyle(lineWidth: 7, lineCap: .round))
            context.fill(Path(ellipseIn: CGRect(x: 0.6 * size.width - 6, y: 0.33 * size.height - 6, width: 12, height: 12)), with: .color(.red))
            // Rocks off the cape.
            for (x, y, r) in [(0.5, 0.9, 9.0), (0.55, 0.83, 6), (0.47, 0.8, 5), (0.58, 0.93, 7)] {
                context.fill(Path(ellipseIn: CGRect(x: x * size.width - r, y: y * size.height - r * 0.8, width: 2 * r, height: 1.6 * r)),
                             with: .color(Color(red: 0.32, green: 0.31, blue: 0.3)))
            }
            // North, for whoever reads charts.
            var needle = Path()
            needle.move(to: point(0.93, 0.9))
            needle.addLine(to: point(0.93, 0.76))
            needle.move(to: point(0.905, 0.81))
            needle.addLine(to: point(0.93, 0.76))
            needle.addLine(to: point(0.955, 0.81))
            context.stroke(needle, with: .color(.white.opacity(0.6)), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
        }
        .accessibilityHidden(true)
    }

    /// One place on the chart: its sign, its name, and how many came up there.
    private func pin(_ place: Place, count: Int, chosen: Bool) -> some View {
        Button { withAnimation(.snappy) { self.chosen = place } } label: {
            VStack(spacing: 3) {
                Image(systemName: place.symbol)
                    .font(.system(size: 20, weight: .heavy)).foregroundStyle(.white)
                    .frame(width: 50, height: 50)
                    .overlay(alignment: .topTrailing) {
                        if count > 0 {
                            Text("\(count)").font(.body.weight(.black).monospacedDigit()).foregroundStyle(Color(red: 0.2, green: 0.11, blue: 0.02))
                                .padding(.horizontal, 6).frame(minWidth: 26, minHeight: 26)
                                .background(Board.gold, in: Capsule())
                                .offset(x: 12, y: -10)
                        }
                    }
                Text(place.name.localized).font(.body.weight(.heavy)).foregroundStyle(.white).shadow(color: .black, radius: 3)
            }
        }
        .buttonStyle(Pin(lit: chosen, empty: count == 0))
        .accessibilityLabel(place.name.localized)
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
                        .frame(width: 50, height: 50)
                }
                .scaleEffect(configuration.isPressed ? 0.93 : lit ? 1.08 : 1)
        }
    }

    /// Who came up at the chosen place: each kind with how many and the heaviest of them.
    private func landed(at place: Place, _ haul: Haul) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(place.name.localized).font(.title3.weight(.black))
                Spacer()
                if let best = haul.best {
                    Text(String(format: "%d마리 · 최대 %@".localized, haul.count, best.best.kilos)).font(.body.weight(.semibold).monospacedDigit()).foregroundStyle(Board.gold)
                }
            }
            if haul.kinds.isEmpty {
                Text("아직 여기서 잡은 것이 없어요.").font(.body.weight(.semibold))
                Text(place.character.localized).font(.body).foregroundStyle(.secondary)
            }
            ForEach(haul.kinds) { kind in
                HStack(spacing: 12) {
                    SquidPicture(species: kind.species, size: kind.species.size(of: kind.best), found: true).frame(width: 70, height: 34)
                    Text(kind.species.name.localized).font(.body.weight(.semibold))
                    Spacer()
                    Text("×\(kind.count)").font(.body.weight(.heavy).monospacedDigit())
                    Text(kind.best.kilos).font(.body.monospacedDigit()).foregroundStyle(.secondary).frame(minWidth: 84, alignment: .trailing)
                }
                .accessibilityElement(children: .combine)
            }
            if !haul.spots.isEmpty {
                Text(haul.spots.map { "\($0.trip.name.localized) \($0.count)" }.joined(separator: " · ")).font(.body).foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
