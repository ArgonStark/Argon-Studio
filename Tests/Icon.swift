import AppKit

let dir = URL(fileURLWithPath: CommandLine.arguments[1])
try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
for n in [16, 32, 128, 256, 512] {
  for scale in [1, 2] {
    let width = n * scale
    let image = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: width, bitsPerSample: 8,
      samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
      bytesPerRow: 0, bitsPerPixel: 0)!
    let ctx = NSGraphicsContext(bitmapImageRep: image)!
    NSGraphicsContext.current = ctx
    ctx.cgContext.scaleBy(x: Double(width) / 1024, y: Double(width) / 1024)
    let shape = NSBezierPath(
      roundedRect: NSRect(x: 64, y: 64, width: 896, height: 896), xRadius: 212, yRadius: 212)
    NSGradient(
      starting: NSColor(calibratedRed: 0.08, green: 0.09, blue: 0.12, alpha: 1),
      ending: NSColor(calibratedRed: 0.16, green: 0.22, blue: 0.23, alpha: 1))!.draw(
        in: shape, angle: 76)
    NSColor.white.withAlphaComponent(0.25).setStroke()
    shape.lineWidth = 5
    shape.stroke()
    for points in [
      [[152, 241], [471, 810], [595, 810], [277, 241]],
      [[363, 241], [637, 732], [702, 614], [496, 241]], [[584, 241], [744, 533], [894, 241]],
    ] {
      let p = NSBezierPath()
      for (i, xy) in points.enumerated() {
        let v = NSPoint(x: xy[0], y: xy[1])
        if i == 0 { p.move(to: v) } else { p.line(to: v) }
      }
      p.close()
      NSGradient(
        starting: NSColor(calibratedRed: 0.30, green: 0.81, blue: 0.76, alpha: 1),
        ending: NSColor(calibratedRed: 0.71, green: 1, blue: 0.82, alpha: 1))!.draw(
          in: p, angle: 65)
    }
    let file = "icon_\(n)x\(n)" + (scale == 1 ? "" : "@2x") + ".png"
    try image.representation(using: .png, properties: [:])!.write(
      to: dir.appendingPathComponent(file))
  }
}
