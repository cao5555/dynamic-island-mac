// Generates the app icon: an aurora gradient background with a black pill-shaped island.
// Usage: swift make_icon.swift output.icns
import AppKit

let outputPath = CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "AppIcon.icns"

func draw(ctx: NSGraphicsContext, size: CGFloat) {
    NSGraphicsContext.current = ctx
    let rect = NSRect(x: 0, y: 0, width: size, height: size)
    let radius = size * 0.223
    let shape = NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius)

    // Aurora gradient background
    NSGraphicsContext.saveGraphicsState()
    shape.addClip()
    let stops: [(CGFloat, NSColor)] = [
        (0.00, NSColor(calibratedRed: 0.10, green: 0.12, blue: 0.50, alpha: 1)),
        (0.45, NSColor(calibratedRed: 0.50, green: 0.20, blue: 0.80, alpha: 1)),
        (0.75, NSColor(calibratedRed: 0.96, green: 0.40, blue: 0.55, alpha: 1)),
        (1.00, NSColor(calibratedRed: 1.00, green: 0.66, blue: 0.30, alpha: 1)),
    ]
    let gradient = NSGradient(colors: stops.map { $0.1 }, atLocations: stops.map { $0.0 },
                               colorSpace: NSColorSpace.deviceRGB)!
    gradient.draw(in: NSRect(x: -size * 0.2, y: -size * 0.2, width: size * 1.4, height: size * 1.4), angle: 35)

    // Soft glows (radial gradients, smooth without banding)
    func glow(cx: CGFloat, cy: CGFloat, radius: CGFloat, color: NSColor) {
        let center = NSPoint(x: size * cx, y: size * cy)
        let g = NSGradient(colors: [color.withAlphaComponent(0.55), color.withAlphaComponent(0)],
                           atLocations: [0, 1], colorSpace: .deviceRGB)!
        g.draw(fromCenter: center, radius: 0, toCenter: center, radius: radius, options: [])
    }
    glow(cx: 0.24, cy: 0.78, radius: size * 0.34, color: NSColor(calibratedRed: 0.25, green: 0.85, blue: 1.0, alpha: 1))
    glow(cx: 0.80, cy: 0.20, radius: size * 0.34, color: NSColor(calibratedRed: 1.0, green: 0.30, blue: 0.55, alpha: 1))
    NSGraphicsContext.restoreGraphicsState()

    // The island pill
    let pill = NSRect(x: size * 0.17, y: size * 0.40, width: size * 0.66, height: size * 0.20)
    let pillPath = NSBezierPath(roundedRect: pill, xRadius: pill.height / 2, yRadius: pill.height / 2)

    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = NSColor(calibratedWhite: 0, alpha: 0.45)
    shadow.shadowBlurRadius = size * 0.05
    shadow.shadowOffset = NSSize(width: 0, height: -size * 0.015)
    shadow.set()
    NSColor(calibratedWhite: 0.05, alpha: 1).setFill()
    pillPath.fill()
    NSGraphicsContext.restoreGraphicsState()

    // Inside the pill: a timer ring on the left, a music note on the right
    let line = max(1, size * 0.009)
    NSColor.white.setStroke()
    let ringSize = pill.height * 0.46
    let ring = NSBezierPath(ovalIn: NSRect(x: pill.minX + pill.height * 0.30, y: pill.midY - ringSize / 2,
                                           width: ringSize, height: ringSize))
    ring.lineWidth = line
    ring.stroke()

    NSColor.white.setFill()
    let dotR = pill.height * 0.085
    let headX = pill.maxX - pill.height * 0.52
    let headY = pill.midY - pill.height * 0.16
    NSBezierPath(ovalIn: NSRect(x: headX - dotR, y: headY - dotR, width: dotR * 2, height: dotR * 2)).fill()
    let stem = NSBezierPath()
    stem.move(to: NSPoint(x: headX + dotR * 0.8, y: headY))
    stem.line(to: NSPoint(x: headX + dotR * 0.8, y: pill.midY + pill.height * 0.28))
    stem.lineWidth = line
    stem.lineCapStyle = .round
    stem.stroke()
}

func pngData(pixels: Int) -> Data {
    let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: pixels, pixelsHigh: pixels,
                               bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                               colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    let ctx = NSGraphicsContext(bitmapImageRep: rep)!
    NSGraphicsContext.saveGraphicsState()
    draw(ctx: ctx, size: CGFloat(pixels))
    NSGraphicsContext.restoreGraphicsState()
    return rep.representation(using: .png, properties: [:])!
}

let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("DynamicIsland.iconset", isDirectory: true)
try? FileManager.default.removeItem(at: tmp)
try? FileManager.default.createDirectory(at: tmp, withIntermediateDirectories: true)
for (points, scale) in [(16, 1), (16, 2), (32, 1), (32, 2), (128, 1), (128, 2), (256, 1), (256, 2), (512, 1), (512, 2)] {
    let name = "icon_\(points)x\(points)\(scale == 2 ? "@2x" : "").png"
    try pngData(pixels: points * scale).write(to: tmp.appendingPathComponent(name))
}

let target = URL(fileURLWithPath: outputPath)
let proc = Process()
proc.executableURL = URL(fileURLWithPath: "/usr/bin/iconutil")
proc.arguments = ["-c", "icns", tmp.path, "-o", target.path]
try proc.run()
proc.waitUntilExit()
if proc.terminationStatus != 0 { fatalError("iconutil failed") }
print("icon written to \(target.path)")
