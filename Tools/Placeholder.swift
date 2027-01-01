import AppKit

// Non-photographic slates used in drafts where project evidence is missing.
@main struct Placeholder {
  static func main() throws {
    let root = URL(fileURLWithPath: "Sources/ArgonStudio/Resources/Stills")
    let shades = ["#83F0C6", "#C0DCFF", "#FFD599", "#BBA7FA"]
    for (n, c) in ["screen", "recording", "graphic", "visual"].enumerated() {
      let image = NSImage(size: NSSize(width: 1280, height: 720))
      image.lockFocus()
      func color(_ hex: String) -> NSColor {
        let x = Int(hex.dropFirst(), radix: 16)!
        return NSColor(
          srgbRed: CGFloat(x >> 16) / 255, green: CGFloat((x >> 8) & 255) / 255,
          blue: CGFloat(x & 255) / 255, alpha: 1)
      }
      func rect(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ r: CGFloat, _ fill: NSColor) {
        fill.setFill()
        NSBezierPath(roundedRect: NSRect(x: x, y: y, width: w, height: h), xRadius: r, yRadius: r)
          .fill()
      }
      func label(_ title: String, _ font: NSFont, _ shade: NSColor, _ y: Double) {
        let line = NSAttributedString(
          string: title, attributes: [.font: font, .foregroundColor: shade])
        line.draw(at: CGPoint(x: (1280 - line.size().width) / 2, y: y))
      }
      let fg = color(shades[n])
      let ink = color("#101517")
      rect(0, 0, 1280, 720, 0, ink)
      for y in stride(from: 8, to: 720, by: 32) {
        for x in stride(from: 8, to: 1280, by: 32) {
          rect(x, y, 3, 3, 1, fg.withAlphaComponent(0.12))
        }
      }
      rect(291, 146, 698, 426, 38, color("#191F22"))
      rect(575, 383, 130, 96, 16, fg)
      rect(581, 389, 118, 84, 10, color("#191F22"))
      if n == 0 {
        rect(595, 448, 90, 7, 3, fg)
        rect(595, 406, 24, 31, 4, fg.withAlphaComponent(0.4))
        rect(628, 406, 57, 31, 4, fg.withAlphaComponent(0.7))
      } else if n == 1 {
        for i in 0...6 {
          let h = [16, 31, 24, 50, 17, 39, 21][i]
          rect(592 + i * 15, 431 - h / 2, 7, h, 3, fg)
        }
      } else if n == 2 {
        for i in 0...3 {
          rect(
            599 + i * 22, 405, 14, 16 + i * 13, 4, fg.withAlphaComponent(0.47 + Double(i) * 0.165))
        }
      } else {
        rect(616, 425, 48, 10, 5, fg)
        rect(635, 406, 10, 48, 5, fg)
      }
      label(
        "D R A F T    •    S O U R C E   N E E D E D",
        .monospacedSystemFont(ofSize: 18, weight: .medium), fg, 323)
      label(
        ["Record this step", "Add the original clip", "Build your graphic", "Add your footage"][n],
        .systemFont(ofSize: 45, weight: .semibold), .white, 246)
      image.unlockFocus()
      let rep = NSBitmapImageRep(data: image.tiffRepresentation!)!
      try rep.representation(using: .jpeg, properties: [.compressionFactor: 0.87])!.write(
        to: root.appendingPathComponent("pending-" + c + ".jpg"))
    }
  }
}
