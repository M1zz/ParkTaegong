import SwiftUI

/// Rain falling before the eyes, leaning with the wind.
struct RainView: View {
    let slant: Double       // m/s of wind toward the angler
    let bolt: Date?         // when lightning last struck
    @Environment(\.accessibilityReduceMotion) private var calm

    // Near drops are long, quick and few; far ones short, slow and many.
    private static let sheets: [(count: Int, length: Double, speed: Double, alpha: Double)] = [(26, 46, 1500, 0.34), (90, 22, 950, 0.22)]

    var body: some View {
        TimelineView(.animation) { timeline in
            Canvas { context, size in
                let time = timeline.date.timeIntervalSinceReferenceDate, lean = -0.02 * slant
                for sheet in Self.sheets {
                    var drops = Path()
                    let fall = size.height + 2 * sheet.length
                    for i in 0..<sheet.count {
                        // Each drop falls again and again, every time somewhere else.
                        let trip = time * sheet.speed / fall + Double(i) * 0.618034
                        let across = (trip.rounded(.down) * 0.754878 + Double(i) * 0.569840).truncatingRemainder(dividingBy: 1)
                        let y = (trip - trip.rounded(.down)) * fall - sheet.length
                        let x = (across * 1.4 - 0.2) * size.width + lean * y
                        drops.move(to: CGPoint(x: x, y: y))
                        drops.addLine(to: CGPoint(x: x + lean * sheet.length, y: y + sheet.length))
                    }
                    context.stroke(drops, with: .color(.white.opacity(sheet.alpha)), lineWidth: 1)
                }
                // Lightning: the whole sky pales, flickers once and dims. Kept soft, for eyes that flashes hurt.
                if let bolt, !calm {
                    let since = timeline.date.timeIntervalSince(bolt)
                    let glow = since < 0 ? 0 : 0.4 * exp(-since * 7) + (since > 0.35 ? 0.28 * exp(-(since - 0.35) * 4) : 0)
                    if glow > 0.01 {
                        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(red: 0.85, green: 0.9, blue: 1).opacity(glow)))
                    }
                }
            }
        }
    }
}
