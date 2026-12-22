// Draws the Game Center badges: `swift tools/badges/main.swift docs/achievements`. One 1024 px medal for each.
import AppKit

let cream = NSColor(red: 1, green: 0.9, blue: 0.62, alpha: 1), ink = NSColor(red: 0.04, green: 0.12, blue: 0.2, alpha: 1)

/// Everything is drawn by hand here, in a square of -1...1 with y up: no symbol or letter of anyone else's is used.
func path(_ points: [(Double, Double)], closed: Bool = true) -> NSBezierPath {
    let path = NSBezierPath()
    path.move(to: NSPoint(x: points[0].0, y: points[0].1))
    for point in points.dropFirst() { path.line(to: NSPoint(x: point.0, y: point.1)) }
    if closed { path.close() }
    path.lineJoinStyle = .round
    path.lineCapStyle = .round
    return path
}
func oval(_ x: Double, _ y: Double, _ rx: Double, _ ry: Double) -> NSBezierPath { NSBezierPath(ovalIn: NSRect(x: x - rx, y: y - ry, width: 2 * rx, height: 2 * ry)) }
func stroke(_ path: NSBezierPath, _ width: Double, _ color: NSColor = cream) { color.setStroke(); path.lineWidth = width; path.lineCapStyle = .round; path.lineJoinStyle = .round; path.stroke() }
func fill(_ path: NSBezierPath, _ color: NSColor = cream) { color.setFill(); path.fill() }
/// Draws in a frame moved, turned and sized.
func placed(_ x: Double, _ y: Double, scale: Double = 1, turn: Double = 0, _ draw: () -> Void) {
    NSGraphicsContext.saveGraphicsState()
    let move = NSAffineTransform()
    move.translateX(by: x, yBy: y); move.rotate(byDegrees: turn); move.scale(by: scale)
    move.concat()
    draw()
    NSGraphicsContext.restoreGraphicsState()
}

/// A squid, its fins up and its arms trailing down.
func squid() {
    for (i, x) in [-0.15, -0.09, -0.03, 0.03, 0.09, 0.15].enumerated() {
        let arm = NSBezierPath()
        arm.move(to: NSPoint(x: x, y: -0.3))
        arm.curve(to: NSPoint(x: x * 2.4 + (i % 2 == 0 ? 0.05 : -0.05), y: -0.92), controlPoint1: NSPoint(x: x * 1.2, y: -0.55), controlPoint2: NSPoint(x: x * 3.2, y: -0.7))
        stroke(arm, 0.06)
    }
    fill(path([(0, 1.0), (0.44, 0.62), (0.1, 0.36), (-0.1, 0.36), (-0.44, 0.62)]))          // fins
    let mantle = NSBezierPath()
    mantle.move(to: NSPoint(x: 0, y: 0.98))
    mantle.curve(to: NSPoint(x: 0.24, y: -0.1), controlPoint1: NSPoint(x: 0.3, y: 0.7), controlPoint2: NSPoint(x: 0.3, y: 0.2))
    mantle.line(to: NSPoint(x: -0.24, y: -0.1))
    mantle.curve(to: NSPoint(x: 0, y: 0.98), controlPoint1: NSPoint(x: -0.3, y: 0.2), controlPoint2: NSPoint(x: -0.3, y: 0.7))
    fill(mantle)
    fill(oval(0, -0.2, 0.22, 0.16))
    for x in [-0.13, 0.13] { fill(oval(x, -0.2, 0.06, 0.06), ink) }
}

/// A fish, its head to the right.
func fish() {
    fill(path([(-0.55, 0), (-0.98, 0.34), (-0.86, 0), (-0.98, -0.34)]))
    fill(path([(-0.1, 0.3), (0.2, 0.52), (0.4, 0.28)]))
    fill(oval(0.05, 0, 0.68, 0.36))
    fill(oval(0.42, 0.08, 0.065, 0.065), ink)
    let gill = NSBezierPath()
    gill.appendArc(withCenter: NSPoint(x: 0.1, y: 0), radius: 0.26, startAngle: -50, endAngle: 50)
    stroke(gill, 0.035, ink)
}

/// An egi, its nose up to the right and its crown of needles behind.
func egi() {
    let body = NSBezierPath()
    body.move(to: NSPoint(x: 0.9, y: 0.12))
    body.curve(to: NSPoint(x: -0.62, y: 0.0), controlPoint1: NSPoint(x: 0.5, y: 0.42), controlPoint2: NSPoint(x: -0.2, y: 0.26))
    body.curve(to: NSPoint(x: 0.9, y: 0.12), controlPoint1: NSPoint(x: -0.1, y: -0.34), controlPoint2: NSPoint(x: 0.6, y: -0.3))
    fill(body)
    fill(path([(0.5, -0.16), (0.82, -0.02), (0.7, -0.4), (0.52, -0.42)]))       // the lead under its chin
    stroke(path([(0.05, -0.12), (-0.25, -0.5), (0.02, -0.34)], closed: false), 0.05) // a feather
    stroke(path([(-0.62, 0), (-0.8, 0)], closed: false), 0.06)
    for (x, reach) in [(-0.74, 0.2), (-0.84, 0.26)] {
        for side in [-1.0, 1.0] {
            let needle = NSBezierPath()
            needle.move(to: NSPoint(x: x, y: 0))
            needle.curve(to: NSPoint(x: x + 0.12, y: side * reach), controlPoint1: NSPoint(x: x - 0.14, y: side * 0.04), controlPoint2: NSPoint(x: x - 0.1, y: side * reach))
            stroke(needle, 0.035)
        }
    }
    stroke(oval(0.99, 0.14, 0.07, 0.07), 0.035)
    fill(oval(0.6, 0.1, 0.085, 0.085), ink)
    fill(oval(0.6, 0.1, 0.035, 0.035))
}

func star(_ x: Double, _ y: Double, _ r: Double) {
    fill(path((0..<8).map { i in let a = Double(i) * .pi / 4, d = i % 2 == 0 ? r : r * 0.32; return (x + d * sin(a), y + d * cos(a)) }))
}

let badges: [(id: String, rim: NSColor, draw: () -> Void)] = [
    // The first: the lure that did it.
    ("first", .systemTeal, { placed(0, 0, scale: 0.92, turn: 18) { egi() } }),
    ("ten", .systemTeal, { placed(0, 0.02, scale: 0.86, turn: -22) { squid() } }),
    ("hundred", .systemYellow, {
        placed(-0.5, -0.08, scale: 0.6, turn: 14) { squid() }
        placed(0.5, -0.08, scale: 0.6, turn: -14) { squid() }
        placed(0, 0.1, scale: 0.8) { squid() }
    }),
    // On the scale: a ring to hang it by, the dial, and the squid on the hook.
    ("kilo", .systemOrange, {
        stroke(oval(0, 0.86, 0.08, 0.08), 0.05)
        fill(oval(0, 0.46, 0.34, 0.34))
        fill(oval(0, 0.46, 0.25, 0.25), ink)
        stroke(path([(0, 0.46), (0.15, 0.6)], closed: false), 0.05)
        stroke(path([(0, 0.12), (0, -0.02)], closed: false), 0.05)
        placed(0, -0.42, scale: 0.44) { squid() }
    }),
    ("monster", .systemYellow, {
        fill(path([(-0.4, 0.5), (-0.46, 0.92), (-0.2, 0.7), (0, 0.98), (0.2, 0.7), (0.46, 0.92), (0.4, 0.5)]))
        placed(0, -0.3, scale: 0.72) { squid() }
    }),
    // By feel alone: an eye shut, and the line running down from the hand.
    ("blind", .systemPurple, {
        let lid = NSBezierPath()
        lid.move(to: NSPoint(x: -0.7, y: 0.3))
        lid.curve(to: NSPoint(x: 0.7, y: 0.3), controlPoint1: NSPoint(x: -0.3, y: -0.12), controlPoint2: NSPoint(x: 0.3, y: -0.12))
        stroke(lid, 0.09)
        for (x, y, dx) in [(-0.5, 0.1, -0.1), (-0.2, 0.0, -0.04), (0.2, 0.0, 0.04), (0.5, 0.1, 0.1)] { stroke(path([(x, y), (x + dx, y - 0.2)], closed: false), 0.07) }
        placed(0, -0.6, scale: 0.36, turn: 90) { egi() }
    }),
    ("night", .systemIndigo, {
        let moon = oval(-0.1, 0.1, 0.62, 0.62)
        moon.append(oval(0.18, 0.28, 0.52, 0.52))
        moon.windingRule = .evenOdd
        NSGraphicsContext.saveGraphicsState()
        oval(-0.1, 0.1, 0.62, 0.62).addClip()
        fill(moon)
        NSGraphicsContext.restoreGraphicsState()
        star(0.42, 0.5, 0.22); star(0.72, 0.02, 0.13); star(0.3, -0.05, 0.1)
    }),
    // The cooler, full.
    ("limit", .systemOrange, {
        let handle = NSBezierPath()
        handle.appendArc(withCenter: NSPoint(x: 0, y: 0.3), radius: 0.42, startAngle: 20, endAngle: 160)
        stroke(handle, 0.07)
        fill(NSBezierPath(roundedRect: NSRect(x: -0.78, y: 0.12, width: 1.56, height: 0.26), xRadius: 0.08, yRadius: 0.08))
        fill(NSBezierPath(roundedRect: NSRect(x: -0.7, y: -0.7, width: 1.4, height: 0.76), xRadius: 0.1, yRadius: 0.1))
        NSGraphicsContext.saveGraphicsState()
        cream.set()
        placed(0, -0.34, scale: 0.42, turn: 90) { fill(oval(0, 0, 0.6, 0.9), ink) }
        NSGraphicsContext.restoreGraphicsState()
        placed(0.02, -0.32, scale: 0.5, turn: 90) { squid() }
    }),
    // All that have arms: a squid, and an octopus beside it.
    ("squids", .systemPink, {
        placed(-0.38, 0.0, scale: 0.72, turn: 10) { squid() }
        placed(0.42, 0.0, scale: 0.8) {
            for (i, x) in [-0.3, -0.18, -0.06, 0.06, 0.18, 0.3].enumerated() {
                let arm = NSBezierPath()
                arm.move(to: NSPoint(x: x, y: -0.1))
                arm.curve(to: NSPoint(x: x * 2.6, y: -0.85 + 0.12 * Double(i % 2)), controlPoint1: NSPoint(x: x * 1.5, y: -0.5), controlPoint2: NSPoint(x: x * 3.4, y: -0.45))
                stroke(arm, 0.1)
            }
            fill(oval(0, 0.35, 0.42, 0.5))
            for x in [-0.16, 0.16] { fill(oval(x, 0.1, 0.07, 0.07), ink) }
        }
    }),
    ("everything", .systemYellow, {
        placed(-0.05, 0.42, scale: 0.6) { fish() }
        placed(0.1, -0.38, scale: 0.6, turn: 180) { placed(0, 0, scale: 1) { fish() } }
        placed(-0.62, -0.3, scale: 0.42, turn: 20) { squid() }
    }),
    // As far as the feet reach: the light at the end of the breakwater.
    ("everywhere", .systemGreen, {
        for turn in [-28.0, 0, 28] { placed(0, 0.52, turn: turn) { stroke(path([(0.34, 0), (0.8, 0)], closed: false), 0.06); stroke(path([(-0.34, 0), (-0.8, 0)], closed: false), 0.06) } }
        fill(path([(-0.24, 0.72), (0, 0.98), (0.24, 0.72)]))
        fill(NSBezierPath(roundedRect: NSRect(x: -0.2, y: 0.36, width: 0.4, height: 0.34), xRadius: 0.04, yRadius: 0.04))
        fill(oval(0, 0.53, 0.09, 0.11), ink)
        fill(path([(-0.3, 0.26), (0.3, 0.26), (0.3, 0.36), (-0.3, 0.36)]))
        fill(path([(-0.22, 0.26), (0.22, 0.26), (0.36, -0.7), (-0.36, -0.7)]))
        for y in [0.02, -0.38] { fill(path([(-0.26, y), (0.26, y), (0.3, y - 0.2), (-0.3, y - 0.2)]), ink) }
        fill(NSBezierPath(roundedRect: NSRect(x: -0.6, y: -0.84, width: 1.2, height: 0.16), xRadius: 0.06, yRadius: 0.06))
    }),
    // What the catch came to: coins in a pile, a fish on the top one.
    ("merchant", .systemOrange, {
        for (n, y) in [-0.62, -0.42, -0.22].enumerated() {
            fill(oval(0, y, 0.62 - 0.03 * Double(n), 0.2))
            stroke(oval(0, y, 0.62 - 0.03 * Double(n), 0.2), 0.035, ink)
        }
        fill(oval(0, 0.36, 0.52, 0.52))
        stroke(oval(0, 0.36, 0.42, 0.42), 0.035, ink)
        NSGraphicsContext.saveGraphicsState()
        placed(0.02, 0.36, scale: 0.36) {
            fill(path([(-0.55, 0), (-0.98, 0.34), (-0.86, 0), (-0.98, -0.34)]), ink)
            fill(oval(0.05, 0, 0.68, 0.36), ink)
            fill(oval(0.42, 0.08, 0.07, 0.07))
        }
        NSGraphicsContext.restoreGraphicsState()
    }),
]
let out = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "."
let side = 1024
for badge in badges {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let all = NSRect(x: 0, y: 0, width: side, height: side)
    // Deep water, lighter where the lamp is.
    NSGradient(colors: [NSColor(red: 0.1, green: 0.3, blue: 0.42, alpha: 1), NSColor(red: 0.02, green: 0.07, blue: 0.14, alpha: 1)])!
        .draw(in: NSBezierPath(rect: all), relativeCenterPosition: NSPoint(x: 0, y: 0.35))
    // The rim, in the badge's own color running to brass.
    for (inset, width, alpha) in [(70.0, 34.0, 1.0), (118.0, 6.0, 0.6)] {
        let ring = NSBezierPath(ovalIn: all.insetBy(dx: inset, dy: inset))
        ring.lineWidth = width
        badge.rim.blended(withFraction: 0.35, of: NSColor(red: 1, green: 0.82, blue: 0.3, alpha: 1))!.withAlphaComponent(alpha).setStroke()
        ring.stroke()
    }
    // Swell along the bottom of the disc.
    let disc = NSBezierPath(ovalIn: all.insetBy(dx: 122, dy: 122))
    NSGraphicsContext.saveGraphicsState()
    disc.addClip()
    for (n, level) in [300.0, 250, 205].enumerated() {
        let wave = NSBezierPath()
        wave.move(to: NSPoint(x: 0, y: 0))
        wave.line(to: NSPoint(x: 0, y: level))
        for x in stride(from: 0.0, through: 1024, by: 8) { wave.line(to: NSPoint(x: x, y: level + 16 * sin(x / 70 + Double(n) * 2))) }
        wave.line(to: NSPoint(x: 1024, y: 0))
        wave.close()
        NSColor(red: 0.2, green: 0.6, blue: 0.75, alpha: 0.16 + 0.1 * Double(n)).setFill()
        wave.fill()
    }
    NSGraphicsContext.restoreGraphicsState()
    // What it is for, with its shadow on the water.
    let shadow = NSShadow()
    shadow.shadowColor = NSColor.black.withAlphaComponent(0.55)
    shadow.shadowBlurRadius = 26
    shadow.shadowOffset = NSSize(width: 0, height: -12)
    NSGraphicsContext.saveGraphicsState()
    shadow.set()
    NSGraphicsContext.current?.cgContext.beginTransparencyLayer(auxiliaryInfo: nil)
    placed(512, 530, scale: 270) { badge.draw() }
    NSGraphicsContext.current?.cgContext.endTransparencyLayer()
    NSGraphicsContext.restoreGraphicsState()
    NSGraphicsContext.current = nil
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out).appendingPathComponent(badge.id + ".png"))
}
