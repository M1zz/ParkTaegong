// Draws the Game Center badges: `swift tools/badges/main.swift docs/achievements`. One 1024 px medal for each.
import AppKit

let badges: [(id: String, symbol: String, rim: NSColor)] = [
    ("first", "figure.fishing", .systemTeal), ("ten", "fish.fill", .systemTeal), ("hundred", "trophy.fill", .systemYellow),
    ("kilo", "scalemass.fill", .systemOrange), ("monster", "crown.fill", .systemYellow),
    ("blind", "eye.slash.fill", .systemPurple), ("night", "moon.stars.fill", .systemIndigo), ("limit", "shippingbox.fill", .systemOrange),
    ("squids", "water.waves", .systemPink), ("everything", "book.closed.fill", .systemYellow), ("everywhere", "map.fill", .systemGreen),
    ("merchant", "wonsign", .systemOrange),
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
    // What it is for.
    let config = NSImage.SymbolConfiguration(pointSize: 400, weight: .bold).applying(.init(paletteColors: [NSColor(red: 1, green: 0.9, blue: 0.62, alpha: 1)]))
    if let symbol = NSImage(systemSymbolName: badge.symbol, accessibilityDescription: nil)?.withSymbolConfiguration(config) {
        let fit = min(480 / symbol.size.width, 440 / symbol.size.height), size = NSSize(width: symbol.size.width * fit, height: symbol.size.height * fit)
        let shadow = NSShadow()
        shadow.shadowColor = NSColor.black.withAlphaComponent(0.55)
        shadow.shadowBlurRadius = 30
        shadow.shadowOffset = NSSize(width: 0, height: -14)
        shadow.set()
        symbol.draw(in: NSRect(x: (1024 - size.width) / 2, y: (1024 - size.height) / 2 + 10, width: size.width, height: size.height))
    }
    NSGraphicsContext.current = nil
    try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out).appendingPathComponent(badge.id + ".png"))
}
