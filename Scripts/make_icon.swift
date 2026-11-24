// Renders the source PNG for the app icon (Enter keycap with speed lines); iconutil turns it into Resources/AppIcon.icns
import AppKit

let size: CGFloat = 1024
let out = CommandLine.arguments.dropFirst().first ?? "AppIcon.png"

func color(_ hex: UInt32, _ a: CGFloat = 1) -> NSColor {
    NSColor(
        srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255, alpha: a)
}

let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil, pixelsWide: Int(size), pixelsHigh: Int(size), bitsPerSample: 8,
    samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
let ctx = NSGraphicsContext.current!.cgContext

// macOS icon grid: 824 pt rounded square on a 1024 canvas
let tile = NSRect(x: 100, y: 100, width: 824, height: 824)
let tilePath = NSBezierPath(roundedRect: tile, xRadius: 185, yRadius: 185)
ctx.saveGState()
let shadow = NSShadow()
shadow.shadowColor = color(0x000000, 0.35)
shadow.shadowBlurRadius = 24
shadow.shadowOffset = NSSize(width: 0, height: -10)
shadow.set()
color(0x111830).setFill()
tilePath.fill()
ctx.restoreGState()
NSGradient(colors: [color(0x26315A), color(0x0D1226)])!.draw(in: tilePath, angle: -90)

tilePath.addClip()

// Keycap position and size
let key = NSRect(x: 430, y: 300, width: 380, height: 400)
let radius: CGFloat = 70

// Afterimages: keycap outlines fading to the left
for (i, alpha) in [0.16, 0.08].enumerated() {
    let ghost = key.offsetBy(dx: -CGFloat(i + 1) * 95, dy: 0)
    color(0xFFFFFF, alpha).setFill()
    NSBezierPath(roundedRect: ghost, xRadius: radius, yRadius: radius).fill()
}

// Speed lines
let accent = color(0xFF8A3D)
for (y, length, width) in [(600.0, 300.0, 26.0), (500.0, 380.0, 30.0), (400.0, 260.0, 26.0)] as [(CGFloat, CGFloat, CGFloat)] {
    let line = NSRect(x: key.minX - length - 30, y: y - width / 2, width: length, height: width)
    let path = NSBezierPath(roundedRect: line, xRadius: width / 2, yRadius: width / 2)
    NSGradient(colors: [accent.withAlphaComponent(0), accent])!.draw(in: path, angle: 0)
}

// Keycap side (bottom thickness)
let side = key.offsetBy(dx: 0, dy: -34)
color(0xB9C2D9).setFill()
NSBezierPath(roundedRect: side, xRadius: radius, yRadius: radius).fill()

// Keycap top
let top = NSBezierPath(roundedRect: key, xRadius: radius, yRadius: radius)
NSGradient(colors: [color(0xFFFFFF), color(0xE3E8F4)])!.draw(in: top, angle: -90)

// Return symbol
if let symbol = NSImage(systemSymbolName: "return", accessibilityDescription: nil)?
    .withSymbolConfiguration(.init(pointSize: 210, weight: .bold))
{
    let tinted = NSImage(size: symbol.size, flipped: false) { rect in
        symbol.draw(in: rect)
        color(0x1B2445).set()
        rect.fill(using: .sourceAtop)
        return true
    }
    let s = tinted.size
    tinted.draw(in: NSRect(x: key.midX - s.width / 2, y: key.midY - s.height / 2, width: s.width, height: s.height))
}

NSGraphicsContext.current = nil
try! rep.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: out))
print(out)
