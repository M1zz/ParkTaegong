import SwiftUI

/// The water in front of the angler cut through from the side: the bottom as it falls away, the foam on top, and a blur
/// where each kind is thought to be. A guess to cast by, not a fish finder.
struct GroundsMap: View {
    let sim: EgingSimulation
    let target: Species
    let choose: (Species) -> Void

    private var sea: Sea { sim.sea }
    private var across: Double { max(sea.place.reach.upperBound + 8, 26) }
    private let top = 0.24          // of the height is sky

    var body: some View {
        GeometryReader { space in
            let size = space.size
            ZStack {
                Canvas { context, size in draw(context, size) }
                ForEach(sea.kinds) { species in
                    let p = spot(species, in: size), chosen = species == target
                    Button { choose(species) } label: {
                        SquidPicture(species: species, size: species.sizes[species.sizes.count - 1], found: true)
                            .frame(width: chosen ? 58 : 42, height: chosen ? 30 : 22)
                            .opacity(chosen ? 1 : 0.6)
                            .padding(8)
                            .overlay { if chosen { Ellipse().strokeBorder(.white.opacity(0.9), style: StrokeStyle(lineWidth: 1.5, dash: [5, 4])).padding(-2) } }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .position(p)
                    .accessibilityLabel("\(species.name.localized), \(sea.whereabouts(of: species))")
                }
            }
            .animation(.easeOut(duration: 0.25), value: target)
        }
        .clipped()
    }

    private func x(_ meters: Double, _ size: CGSize) -> Double { 26 + meters / across * (size.width - 26) }
    private func y(_ depth: Double, _ size: CGSize) -> Double {
        size.height * (top + (0.9 - top) * depth / sea.place.depth(at: across))
    }

    private func spot(_ species: Species, in size: CGSize) -> CGPoint {
        let out = sea.ground(of: species) ?? across / 2, habits = species.habits
        let height = (habits.height.lowerBound + habits.height.upperBound) / 2
        let floor = y(sea.place.depth(at: out), size)
        let up = habits.bottomDweller ? 4 : max(30, floor - y(max(1, sea.place.depth(at: out) - height), size))
        return CGPoint(x: min(size.width - 36, max(40, x(out, size))), y: max(size.height * top + 18, floor - up))
    }

    private func draw(_ context: GraphicsContext, _ size: CGSize) {
        let surface = size.height * top
        let (sky, shallow, deep): (Color, Color, Color) = switch sea.light {
        case .day: (Color(red: 0.5, green: 0.72, blue: 0.86), Color(red: 0.16, green: 0.5, blue: 0.64), Color(red: 0.04, green: 0.2, blue: 0.34))
        case .dusk: (Color(red: 0.85, green: 0.45, blue: 0.32), Color(red: 0.34, green: 0.3, blue: 0.42), Color(red: 0.08, green: 0.1, blue: 0.22))
        case .night: (Color(red: 0.06, green: 0.09, blue: 0.18), Color(red: 0.07, green: 0.2, blue: 0.32), Color(red: 0.02, green: 0.06, blue: 0.13))
        }
        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(sky))
        if sea.sky != .fair { context.fill(Path(CGRect(x: 0, y: 0, width: size.width, height: surface + 6)), with: .color(.gray.opacity(0.55))) }
        // The surface, as rough as it is today.
        var water = Path()
        water.move(to: CGPoint(x: 0, y: size.height))
        for step in stride(from: 0.0, through: size.width, by: 3) {
            let swell = (1 + 3.2 * min(1.6, sea.wave)) * (sin(step * 0.09) + 0.5 * sin(step * 0.21 + 1))
            water.addLine(to: CGPoint(x: step, y: surface + swell))
        }
        water.addLine(to: CGPoint(x: size.width, y: size.height))
        context.fill(water, with: .linearGradient(Gradient(colors: [shallow, deep]), startPoint: CGPoint(x: 0, y: surface), endPoint: CGPoint(x: 0, y: size.height)))
        // Where each kind is thought to be.
        for species in sea.kinds {
            let p = spot(species, in: size), wide = 6.5 / across * size.width, chosen = species == target
            var blur = context
            blur.addFilter(.blur(radius: 10))
            blur.fill(Path(ellipseIn: CGRect(x: p.x - wide, y: p.y - 17, width: 2 * wide, height: 34)),
                      with: .color(chosen ? .teal.opacity(0.95) : .white.opacity(0.2)))
        }
        var ground = Path()
        ground.move(to: CGPoint(x: 0, y: size.height))
        for step in stride(from: 0.0, through: size.width, by: 4) {
            ground.addLine(to: CGPoint(x: step, y: y(sea.place.depth(at: max(0, (step - 26) / (size.width - 26) * across)), size) + 8 + 1.5 * sin(step * 0.13)))
        }
        ground.addLine(to: CGPoint(x: size.width, y: size.height))
        context.fill(ground, with: .color(Color(red: 0.42, green: 0.36, blue: 0.27)))
        context.stroke(ground, with: .color(Color(red: 0.75, green: 0.66, blue: 0.48).opacity(0.5)), lineWidth: 1)
        // Where the angler stands.
        var stand = Path()
        if sea.place.isAfloat {
            stand.move(to: CGPoint(x: -10, y: surface - 12))
            stand.addLine(to: CGPoint(x: 24, y: surface - 12))
            stand.addLine(to: CGPoint(x: 16, y: surface + 7))
            stand.addLine(to: CGPoint(x: -10, y: surface + 7))
        } else {
            stand.addRect(CGRect(x: 0, y: surface - 10, width: 20, height: size.height))
        }
        context.fill(stand, with: .color(Color(white: sea.place.isAfloat ? 0.85 : 0.5)))
        context.draw(Text(Image(systemName: "figure.fishing")).font(.system(size: 20, weight: .semibold)).foregroundColor(.white), at: CGPoint(x: 14, y: surface - 22))
        // Foam over the bait.
        if let school = sea.school {
            for i in 0..<7 {
                let spot = x(school, size) + Double(i - 3) * 5
                context.fill(Path(ellipseIn: CGRect(x: spot - 3, y: surface - 2 + 1.5 * sin(Double(i) * 2), width: 6, height: 3)), with: .color(.white.opacity(0.9)))
            }
        }
        // How far this tackle goes, and a scale.
        let far = min(across, sim.longestCast)
        var mark = Path()
        mark.move(to: CGPoint(x: x(far, size), y: surface - 14))
        mark.addLine(to: CGPoint(x: x(far, size), y: size.height))
        context.stroke(mark, with: .color(.white.opacity(0.45)), style: StrokeStyle(lineWidth: 1, dash: [3, 4]))
        context.draw(Text(String(format: "최대 %.0fm".localized, sim.longestCast)).font(.caption2.weight(.semibold)).foregroundColor(.white),
                     at: CGPoint(x: x(far, size) - 4, y: surface - 24), anchor: .trailing)
        for meters in stride(from: 10.0, to: across - 3, by: 10) {
            context.draw(Text(verbatim: "\(Int(meters))m").font(.caption2).foregroundColor(.white.opacity(0.75)), at: CGPoint(x: x(meters, size), y: size.height - 8))
        }
    }
}
