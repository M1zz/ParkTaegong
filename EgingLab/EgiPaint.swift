import UIKit

/// Paints the cloth of an egi from nothing but its colors and pattern: back to belly, the tape shining through, the weave,
/// the eye and the feather. Laid out as the body is seen from the side, in the pixels of `EgiShape.side`.
@MainActor
enum EgiPaint {
    private static let size = CGSize(width: 1669, height: 362)
    private static let back = 24.0, keel = 326.0, nose = 82.0, tail = 1388.0

    static func cloth(_ egi: Egi) -> CGImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 0.75
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let cg = context.cgContext
            let body = egi.body.ui, belly = egi.belly.ui, dark = body.mixed(with: .black, 0.5)
            blend(cg, [(0, dark), (0.24, body), (0.58, body), (0.82, belly), (1, belly)], from: CGPoint(x: 0, y: back), to: CGPoint(x: 0, y: keel))
            pattern(cg, egi, dark, belly)
            weave(cg)
            // The seam along the back, and the thread that closes nose and tail.
            UIColor.black.withAlphaComponent(0.35).setFill()
            for x in [nose - 10, tail - 34] { cg.fill(CGRect(x: x, y: 0, width: 40, height: size.height)) }
            feather(cg, belly)
            eye(cg, egi)
        }.cgImage
    }

    private static func blend(_ cg: CGContext, _ stops: [(CGFloat, UIColor)], from: CGPoint, to: CGPoint) {
        guard let gradient = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: stops.map(\.1.cgColor) as CFArray,
                                        locations: stops.map(\.0)) else { return }
        cg.drawLinearGradient(gradient, start: from, end: to, options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
    }

    private static func pattern(_ cg: CGContext, _ egi: Egi, _ dark: UIColor, _ belly: UIColor) {
        func stroke(_ color: UIColor, _ width: CGFloat, _ draw: (UIBezierPath) -> Void) {
            let path = UIBezierPath()
            draw(path)
            path.lineWidth = width
            path.lineCapStyle = .round
            color.setStroke()
            path.stroke()
        }
        switch egi.pattern {
        case .plain:
            stroke(belly.withAlphaComponent(0.5), 26) { $0.move(to: CGPoint(x: 330, y: 150)); $0.addLine(to: CGPoint(x: tail, y: 160)) }
        case .bars:
            // A shrimp's bars, leaning back and fading down the side.
            for i in 0..<11 {
                let x = 370 + 92 * CGFloat(i)
                stroke(dark.withAlphaComponent(0.75), i % 2 == 0 ? 26 : 14) {
                    $0.move(to: CGPoint(x: x, y: 10))
                    $0.addQuadCurve(to: CGPoint(x: x + 46, y: 200), controlPoint: CGPoint(x: x - 26, y: 110))
                }
            }
        case .waves:
            // The scribble on a mackerel's back, and its row of spots.
            for i in 0..<22 {
                let x = 340 + 48 * CGFloat(i)
                stroke(dark.withAlphaComponent(0.85), 11) {
                    $0.move(to: CGPoint(x: x, y: 10))
                    $0.addCurve(to: CGPoint(x: x + 12, y: 138), controlPoint1: CGPoint(x: x + 44, y: 52), controlPoint2: CGPoint(x: x - 34, y: 92))
                }
            }
        case .dots:
            for i in 0..<60 {
                let x = 350 + 17 * CGFloat(i), y = 60 + CGFloat((i * 67) % 150), r = 6 + CGFloat((i * 37) % 11)
                dark.withAlphaComponent(0.7).setFill()
                cg.fillEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
            }
        case .scales:
            for row in 0..<8 {
                for column in 0..<40 {
                    let c = CGPoint(x: 340 + 27 * CGFloat(column) + (row % 2 == 0 ? 0 : 13.5), y: 50 + 22 * CGFloat(row))
                    stroke(dark.withAlphaComponent(0.55), 3) { $0.addArc(withCenter: c, radius: 14, startAngle: -1.3, endAngle: 1.3, clockwise: true) }
                }
            }
        case .head:
            let red = UIColor(red: 0.85, green: 0.1, blue: 0.12, alpha: 1)
            red.setFill()
            let head = UIBezierPath()
            head.move(to: .zero)
            head.addLine(to: CGPoint(x: 430, y: 0))
            head.addQuadCurve(to: CGPoint(x: 400, y: size.height), controlPoint: CGPoint(x: 350, y: 190))
            head.addLine(to: CGPoint(x: 0, y: size.height))
            head.fill()
        case .bands:
            for i in 0..<7 {
                let x = 400 + 140 * CGFloat(i)
                stroke(dark.withAlphaComponent(0.45), 40) { $0.move(to: CGPoint(x: x, y: 0)); $0.addQuadCurve(to: CGPoint(x: x, y: 350), controlPoint: CGPoint(x: x + 60, y: 180)) }
            }
        case .shine:
            // Foil under the cloth, turning through the colors as it catches the light.
            for i in 0..<30 {
                let x = 320 + 36 * CGFloat(i)
                stroke(UIColor(hue: CGFloat((i * 7) % 30) / 30, saturation: 0.45, brightness: 1, alpha: 0.6), 20) {
                    $0.move(to: CGPoint(x: x, y: 96)); $0.addLine(to: CGPoint(x: x + 60, y: 250))
                }
            }
        }
    }

    private static func weave(_ cg: CGContext) {
        // Over and under: each thread is lit where it rises and shaded where it dips.
        for (color, shift) in [(UIColor.black.withAlphaComponent(0.2), CGFloat(0)), (UIColor.white.withAlphaComponent(0.16), 4)] {
            color.setFill()
            for x in stride(from: shift, to: size.width, by: 8) { cg.fill(CGRect(x: x, y: 0, width: 2.6, height: size.height)) }
            for y in stride(from: shift, to: size.height, by: 8) { cg.fill(CGRect(x: 0, y: y, width: size.width, height: 2.6)) }
        }
    }

    private static func feather(_ cg: CGContext, _ color: UIColor) {
        let root = CGPoint(x: 384, y: 222)
        for side in [-1.0, 1.0] {
            for i in 0..<26 {
                let t = CGFloat(i) / 25, path = UIBezierPath()
                path.move(to: root)
                path.addQuadCurve(to: CGPoint(x: root.x + 130 + 150 * t, y: root.y + side * (16 + 52 * t * (1.25 - t) * 1.6)),
                                  controlPoint: CGPoint(x: root.x + 90, y: root.y + side * (4 + 40 * t)))
                path.lineWidth = 2.6
                color.mixed(with: .white, 0.5).withAlphaComponent(0.5).setStroke()
                path.stroke()
            }
        }
        UIColor(white: 0.2, alpha: 0.8).setFill()
        cg.fillEllipse(in: CGRect(x: root.x - 13, y: root.y - 13, width: 26, height: 26))
    }

    private static func eye(_ cg: CGContext, _ egi: Egi) {
        let center = CGPoint(x: 264, y: 158)
        func disc(_ r: CGFloat, _ color: UIColor, _ dx: CGFloat = 0, _ dy: CGFloat = 0) {
            color.setFill()
            cg.fillEllipse(in: CGRect(x: center.x + dx - r, y: center.y + dy - r, width: 2 * r, height: 2 * r))
        }
        disc(54, UIColor(white: 0.1, alpha: 0.9))
        disc(48, UIColor(white: 0.92, alpha: 1))
        disc(43, egi.glow > 0.8 ? UIColor(red: 0.75, green: 1, blue: 0.6, alpha: 1) : UIColor(red: 1, green: 0.79, blue: 0.25, alpha: 1))
        disc(29, UIColor(white: 0.03, alpha: 1))
        disc(9, .white, -10, -11)
    }
}

extension RGB {
    var ui: UIColor { UIColor(red: r, green: g, blue: b, alpha: 1) }
}

private extension UIColor {
    func mixed(with other: UIColor, _ share: CGFloat) -> UIColor {
        var a = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0)), b = a
        getRed(&a.0, green: &a.1, blue: &a.2, alpha: &a.3)
        other.getRed(&b.0, green: &b.1, blue: &b.2, alpha: &b.3)
        return UIColor(red: a.0 + (b.0 - a.0) * share, green: a.1 + (b.1 - a.1) * share, blue: a.2 + (b.2 - a.2) * share, alpha: 1)
    }
}
