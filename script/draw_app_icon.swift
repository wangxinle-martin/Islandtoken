import AppKit

// Draw in macOS icon coordinates, with a transparent outer margin.
let destination = CommandLine.arguments[1]
let size = 1024
let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: size, pixelsHigh: size,
  bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
  colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
NSColor.clear.setFill()
NSRect(x: 0, y: 0, width: size, height: size).fill()
let tile = NSBezierPath(roundedRect: NSRect(x: 72, y: 72, width: 880, height: 880), xRadius: 196, yRadius: 196)
func color(_ hex: Int) -> NSColor {
  NSColor(srgbRed: CGFloat(hex >> 16) / 255, green: CGFloat((hex >> 8) & 255) / 255,
          blue: CGFloat(hex & 255) / 255, alpha: 1)
}
color(0x14C9CC).setFill()
tile.fill()

// The Island holds a quota gauge and a live audio indicator.
let island = NSBezierPath(roundedRect: NSRect(x: 130, y: 337, width: 764, height: 350),
                          xRadius: 175, yRadius: 175)
color(0x091827).setFill()
island.fill()

let center = NSPoint(x: 311, y: 512)
let track = NSBezierPath(ovalIn: NSRect(x: 219, y: 420, width: 184, height: 184))
track.lineWidth = 45
color(0x294652).setStroke()
track.stroke()
let gauge = NSBezierPath()
gauge.appendArc(withCenter: center, radius: 92, startAngle: 90, endAngle: 367)
gauge.lineWidth = 45
gauge.lineCapStyle = .round
color(0x56F7C3).setStroke()
gauge.stroke()

let heights: [CGFloat] = [84, 164, 230, 128, 182, 90]
for (i, height) in heights.enumerated() {
  let bar = NSBezierPath(roundedRect: NSRect(x: CGFloat(548 + 45 * i), y: 512 - height / 2,
                                             width: 32, height: height), xRadius: 16, yRadius: 16)
  color(0x52D6FF).setFill()
  bar.fill()
}
NSGraphicsContext.restoreGraphicsState()
try bitmap.representation(using: .png, properties: [:])!.write(to: URL(fileURLWithPath: destination))
