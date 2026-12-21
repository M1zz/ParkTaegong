import UIKit

/// Paints the cloth of an egi from nothing but its colors and pattern: back to belly, the tape shining through and the weave.
/// The eyes and the feathers stand on it as solids. Laid out as the cloth is wrapped: nose to tail, and from the keel up one
/// side, over the back and down the other.
@MainActor
enum EgiPaint {
    private static let size = CGSize(width: 2048, height: 1024)
    // The patterns are drawn as one flank is seen in `EgiShape.side`, between these pixels of it, and laid on both flanks.
    private static let back = 24.0, keel = 326.0, nose = 82.0, tail = 1388.0

    static func cloth(_ egi: Egi) -> CGImage? {
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: size, format: format).image { context in
            let cg = context.cgContext
            let body = egi.body.ui, belly = egi.belly.ui, dark = body.mixed(with: .black, 0.5)
            for flank in [1.0, -1.0] {
                cg.saveGState()
                cg.translateBy(x: 0, y: size.height / 2)
                cg.scaleBy(x: size.width / (tail - nose), y: flank * size.height / 2 / (keel - back))
                cg.translateBy(x: -nose, y: -back)
                cg.clip(to: CGRect(x: nose, y: back, width: tail - nose, height: keel - back))
                blend(cg, [(0, dark), (0.2, body), (0.52, body), (0.74, belly), (1, belly)], from: CGPoint(x: 0, y: back), to: CGPoint(x: 0, y: keel))
                tape(cg, egi)
                pattern(cg, egi, dark, belly)
                // Thread closes the cloth at the nose and the tail, and ties the feather on.
                dark.mixed(with: .black, 0.3).setFill()
                cg.fill(CGRect(x: nose, y: 0, width: 26, height: size.height))
                belly.mixed(with: .white, 0.4).setFill()
                cg.fill(CGRect(x: tail - 44, y: 0, width: 44, height: size.height))
                UIColor(white: 0.15, alpha: 0.85).setFill()
                cg.fillEllipse(in: CGRect(x: 366, y: 204, width: 36, height: 36))
                cg.restoreGState()
            }
            weave(cg)
        }.cgImage
    }

    /// The weave as it stands up from the cloth, for the light to catch thread by thread: a normal map laid out as `cloth` is.
    /// The same for every egi.
    static let relief: CGImage? = {
        let w = Int(size.width), h = Int(size.height), pitch = 9.0, depth = 5.0
        var pixels = [UInt8](repeating: 255, count: w * h * 4)
        let across = (0..<w).map { x -> (Double, Double) in let a = .pi * Double(x) / pitch; return (sin(a) * sin(a), sin(2 * a)) }
        let down = (0..<h).map { y -> (Double, Double) in let a = .pi * Double(y) / pitch; return (sin(a) * sin(a), sin(2 * a)) }
        for y in 0..<h {
            for x in 0..<w {
                // Each crossing of two threads is a small mound.
                let dx = -depth * .pi / pitch * across[x].1 * down[y].0, dy = -depth * .pi / pitch * across[x].0 * down[y].1
                let long = (dx * dx + dy * dy + 1).squareRoot(), i = (y * w + x) * 4
                pixels[i] = UInt8(127.5 + 127.5 * dx / long)
                pixels[i + 1] = UInt8(127.5 + 127.5 * dy / long)
                pixels[i + 2] = UInt8(127.5 + 127.5 / long)
            }
        }
        return pixels.withUnsafeMutableBytes { bytes in
            CGContext(data: bytes.baseAddress, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
                      bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue)?.makeImage()
        }
    }()

    /// The foil tape under the cloth, glinting through where the flank and the belly are thin.
    private static func tape(_ cg: CGContext, _ egi: Egi) {
        for i in 0..<1500 {
            let x = nose + Double((i * 733) % 1306), y = 110 + Double((i * 389) % 216), long = 3.0 + Double(i % 5)
            let glint = egi.pattern == .shine ? UIColor(hue: CGFloat(i % 24) / 24, saturation: 0.35, brightness: 1, alpha: 0.6)
                : UIColor(white: 1, alpha: 0.2 + 0.3 * egi.flash * Double(i % 3) / 2)
            glint.setFill()
            cg.fill(CGRect(x: x, y: y, width: long, height: 2.2))
        }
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
        for (color, shift) in [(UIColor.black.withAlphaComponent(0.22), CGFloat(0)), (UIColor.white.withAlphaComponent(0.2), 4.5)] {
            color.setFill()
            for x in stride(from: shift, to: size.width, by: 9) { cg.fill(CGRect(x: x, y: 0, width: 3, height: size.height)) }
            for y in stride(from: shift, to: size.height, by: 9) { cg.fill(CGRect(x: 0, y: y, width: size.width, height: 3)) }
        }
    }

    /// The lacquer of a hard lure, the rubber of a worm or the paint of a lead head, laid out along the body and round it:
    /// a side at the top, then the belly, the other side, the back, and the first side again.
    static func lacquer(_ egi: Egi) -> CGImage? {
        let w = 1024.0, h = 512.0, body = egi.body.ui, belly = egi.belly.ui, dark = body.mixed(with: .black, 0.5)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        return UIGraphicsImageRenderer(size: CGSize(width: w, height: h), format: format).image { context in
            let cg = context.cgContext
            blend(cg, [(0, body), (0.14, belly), (0.36, belly), (0.5, body), (0.62, dark), (0.88, dark), (1, body)], from: .zero, to: CGPoint(x: 0, y: h))
            /// Draws the same thing on both sides, given the middle of each and which way is up the body.
            func sides(_ draw: (_ y: Double, _ up: Double) -> Void) {
                draw(0, -1); draw(h, -1); draw(h / 2, 1)
            }
            func line(_ color: UIColor, _ width: CGFloat, _ points: [CGPoint]) {
                let path = UIBezierPath()
                path.move(to: points[0])
                points.dropFirst().forEach { path.addLine(to: $0) }
                path.lineWidth = width
                path.lineCapStyle = .round
                color.setStroke()
                path.stroke()
            }
            let hard = egi.kind == .minnow || egi.kind == .jig
            if egi.kind == .worm {
                // Flakes set in the rubber, each one sharp.
                for i in 0..<420 {
                    let x = Double((i * 613) % 1024), y = Double((i * 331) % 512), size = 2.0 + Double(i % 3)
                    (i % 2 == 0 ? UIColor.white.withAlphaComponent(0.75) : dark.withAlphaComponent(0.7)).setFill()
                    cg.fill(CGRect(x: x, y: y, width: size, height: size))
                }
            } else {
                // Scales on the flanks, a row at a time, each catching the light at its edge.
                sides { y, up in
                    for row in 0..<7 {
                        for column in 0..<52 {
                            let c = CGPoint(x: (hard ? 150 : 40) + 17 * Double(column) + (row % 2 == 0 ? 0 : 8.5), y: y + up * (14.0 * Double(row) - 50))
                            let arc = UIBezierPath(arcCenter: c, radius: 9, startAngle: -1.25, endAngle: 1.25, clockwise: true)
                            arc.lineWidth = 2
                            (row % 2 == 0 ? UIColor.white.withAlphaComponent(0.5) : dark.withAlphaComponent(0.35)).setStroke()
                            arc.stroke()
                        }
                    }
                }
            }
            switch egi.pattern {
            case .bands, .bars:
                for i in 0..<9 { line(dark.withAlphaComponent(0.75), 22, [CGPoint(x: 150 + Double(i) * 96, y: 0), CGPoint(x: 150 + Double(i) * 96, y: h)]) }
            case .waves:
                // The scribble on a mackerel's back.
                for i in 0..<30 {
                    let x = 130 + 29 * Double(i)
                    line(UIColor.black.withAlphaComponent(0.6), 7, [CGPoint(x: x, y: h * 0.6), CGPoint(x: x + 16, y: h * 0.68), CGPoint(x: x - 10, y: h * 0.8), CGPoint(x: x + 10, y: h * 0.9)])
                }
            case .shine:
                // Foil under the lacquer, cut in small squares that each turn a different color.
                for column in 0..<64 {
                    for row in 0..<32 where row < 14 || row > 29 {
                        UIColor(hue: CGFloat((column * 5 + row * 11) % 32) / 32, saturation: 0.5, brightness: 1, alpha: (column + row) % 2 == 0 ? 0.5 : 0.18).setFill()
                        cg.fill(CGRect(x: Double(column) * 16, y: Double(row) * 16, width: 15, height: 15))
                    }
                }
            case .head:
                UIColor(red: 0.85, green: 0.12, blue: 0.12, alpha: 1).setFill()
                cg.fill(CGRect(x: 0, y: 0, width: 215, height: h))
            case .scales, .dots, .plain: break
            }
            guard hard else { return }
            sides { y, up in
                // The gill cover, and the line along the flank.
                let gill = UIBezierPath(arcCenter: CGPoint(x: 120, y: y), radius: 64, startAngle: -1.1, endAngle: 1.1, clockwise: true)
                gill.lineWidth = 5
                dark.withAlphaComponent(0.8).setStroke()
                gill.stroke()
                line(dark.withAlphaComponent(0.5), 3, [CGPoint(x: 190, y: y + up * 6), CGPoint(x: 980, y: y + up * 2)])
            }
        }.cgImage
    }
}

extension RGB {
    var ui: UIColor { UIColor(red: r, green: g, blue: b, alpha: 1) }
}

extension UIColor {
    func mixed(with other: UIColor, _ share: CGFloat) -> UIColor {
        var a = (CGFloat(0), CGFloat(0), CGFloat(0), CGFloat(0)), b = a
        getRed(&a.0, green: &a.1, blue: &a.2, alpha: &a.3)
        other.getRed(&b.0, green: &b.1, blue: &b.2, alpha: &b.3)
        return UIColor(red: a.0 + (b.0 - a.0) * share, green: a.1 + (b.1 - a.1) * share, blue: a.2 + (b.2 - a.2) * share, alpha: 1)
    }
}
