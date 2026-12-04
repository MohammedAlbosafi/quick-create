// Renders Resources/AppIcon.icns. Run: swift scripts/make_icon.swift <output.iconset>
import AppKit

let out = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
try? FileManager.default.createDirectory(at: out, withIntermediateDirectories: true)

func render(_ px: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: px, pixelsHigh: px, bitsPerSample: 8,
                               samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
                               bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
    let s = CGFloat(px)
    let inset = s * 0.1
    let rect = NSRect(x: inset, y: inset, width: s - 2 * inset, height: s - 2 * inset)
    let bg = NSBezierPath(roundedRect: rect, xRadius: rect.width * 0.225, yRadius: rect.width * 0.225)
    NSGradient(starting: NSColor(srgbRed: 0.27, green: 0.55, blue: 1.0, alpha: 1),
               ending: NSColor(srgbRed: 0.33, green: 0.25, blue: 0.86, alpha: 1))!.draw(in: bg, angle: -90)
    // Page
    let pw = rect.width * 0.46, ph = rect.height * 0.58
    let page = NSRect(x: rect.midX - pw / 2 - rect.width * 0.04, y: rect.midY - ph / 2, width: pw, height: ph)
    let fold = pw * 0.28
    let p = NSBezierPath()
    p.move(to: NSPoint(x: page.minX, y: page.minY))
    p.line(to: NSPoint(x: page.maxX, y: page.minY))
    p.line(to: NSPoint(x: page.maxX, y: page.maxY - fold))
    p.line(to: NSPoint(x: page.maxX - fold, y: page.maxY))
    p.line(to: NSPoint(x: page.minX, y: page.maxY))
    p.close()
    NSColor.white.setFill(); p.fill()
    // Plus badge
    let r = rect.width * 0.17
    let c = NSPoint(x: page.maxX - r * 0.2, y: page.minY + r * 0.6)
    let badge = NSBezierPath(ovalIn: NSRect(x: c.x - r, y: c.y - r, width: 2 * r, height: 2 * r))
    NSColor(srgbRed: 0.2, green: 0.78, blue: 0.35, alpha: 1).setFill(); badge.fill()
    NSColor.white.setStroke()
    let plus = NSBezierPath()
    plus.lineWidth = r * 0.28
    plus.lineCapStyle = .round
    plus.move(to: NSPoint(x: c.x - r * 0.5, y: c.y)); plus.line(to: NSPoint(x: c.x + r * 0.5, y: c.y))
    plus.move(to: NSPoint(x: c.x, y: c.y - r * 0.5)); plus.line(to: NSPoint(x: c.x, y: c.y + r * 0.5))
    plus.stroke()
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

for (name, px) in [("16x16", 16), ("16x16@2x", 32), ("32x32", 32), ("32x32@2x", 64), ("128x128", 128),
                   ("128x128@2x", 256), ("256x256", 256), ("256x256@2x", 512), ("512x512", 512), ("512x512@2x", 1024)] {
    try! render(px).write(to: out.appendingPathComponent("icon_\(name).png"))
}
