import AppKit
let S = 1024, r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: S, pixelsHigh: S, bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: r)
func box(_ x: CGFloat, _ y: CGFloat, _ w: CGFloat, _ h: CGFloat, _ rad: CGFloat, _ c: [CGFloat]) { NSColor(red: c[0], green: c[1], blue: c[2], alpha: 1).setFill(); NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: rad, yRadius: rad).fill() }
box(100, 100, 824, 824, 185, [0.09, 0.09, 0.10])
box(262, 232, 500, 500, 90, [0.70, 0.36, 0.17])    // keycap side
box(312, 330, 400, 400, 70, [0.96, 0.60, 0.33])    // keycap top
NSColor(red: 0.09, green: 0.09, blue: 0.10, alpha: 1).setFill()
for (i, h) in [90, 190, 130, 60].enumerated() { NSBezierPath(roundedRect: NSRect(x: 395 + i * 66, y: 530 - h / 2, width: 36, height: h), xRadius: 18, yRadius: 18).fill() }
try! r.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
