import CoreGraphics
import Foundation
import ImageIO

/// An original little sprout for tutorials. A fixed silhouette, palette and
/// face geometry keep the same illustrated guide recognizable in every pose.
struct GuideArtwork: Codable, Equatable {
  enum Pose: String, CaseIterable, Codable {
    case hello = "Wave"
    case explain = "Point"
    case celebrate = "Celebrate"
  }
  static let palettes = ["Garden", "Citrus", "Iris", "Lagoon"]
  static let ramps = [
    ["D8FFAE", "72E8B6", "218C7B", "0F584F"],
    ["FFE6A4", "FFA65E", "DE6239", "933A31"],
    ["F6D7FF", "BD9CFF", "8262CD", "453486"],
    ["C1FAFD", "6AC6FF", "517FDB", "294D93"],
  ]
  var palette = 0
  var pose = Pose.hello
  var theme: [String] { Self.ramps.indices.contains(palette) ? Self.ramps[palette] : Self.ramps[0] }

  func persona(name: String, reference: UUID) -> Persona {
    Persona(
      name: name,
      silhouette:
        "An original round sprout with two leaves, a cream face and little floating boots.",
      wardrobe:
        "Keep the two-tone shell #\(theme[1]) and shaded rim #\(theme[2]). Soft charcoal mittens, apricot cheeks.",
      voice: "Curious and friendly. Short, precise gestures.",
      avoid: "Changes to leaf count, proportions, eye shape and palette.", reference: reference)
  }
  func image(_ edge: Int) -> CGImage? {
    guard (80...2048).contains(edge),
      let ctx = CGContext(
        data: nil, width: edge, height: edge, bitsPerComponent: 8, bytesPerRow: edge * 4,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    ctx.translateBy(x: 0, y: CGFloat(edge))
    ctx.scaleBy(x: CGFloat(edge) / 1000, y: -CGFloat(edge) / 1000)
    ctx.setLineCap(.round)
    ctx.setLineJoin(.round)
    func pigment(_ code: String, _ alpha: Double = 1) -> CGColor {
      DrawingRecipe.color(code, alpha: alpha)
    }
    func ellipse(_ x: Double, _ y: Double, _ w: Double, _ h: Double) -> CGPath {
      CGPath(ellipseIn: CGRect(x: x, y: y, width: w, height: h), transform: nil)
    }
    func paint(_ path: CGPath, _ colors: [String], edge: String? = nil, width: Double = 13) {
      let rect = path.boundingBoxOfPath
      ctx.saveGState()
      ctx.addPath(path)
      ctx.clip()
      if colors.count > 1,
        let gradient = CGGradient(
          colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors.map { pigment($0) } as CFArray,
          locations: nil)
      {
        ctx.drawLinearGradient(
          gradient, start: CGPoint(x: rect.midX - rect.width * 0.18, y: rect.minY),
          end: CGPoint(x: rect.midX + rect.width * 0.18, y: rect.maxY),
          options: [.drawsBeforeStartLocation, .drawsAfterEndLocation])
      } else {
        ctx.setFillColor(pigment(colors[0]))
        ctx.fill(rect)
      }
      ctx.restoreGState()
      if let edge {
        ctx.setStrokeColor(pigment(edge))
        ctx.setLineWidth(width)
        ctx.addPath(path)
        ctx.strokePath()
      }
    }
    func stroke(_ pairs: [(Double, Double)], _ color: String, _ thickness: Double) {
      ctx.addLines(between: pairs.map { CGPoint(x: $0.0, y: $0.1) })
      ctx.setStrokeColor(pigment(color))
      ctx.setLineWidth(thickness)
      ctx.strokePath()
    }
    func turn(_ x: Double, _ y: Double, _ angle: Double, _ draw: () -> Void) {
      ctx.saveGState()
      ctx.translateBy(x: x, y: y)
      ctx.rotate(by: angle)
      draw()
      ctx.restoreGState()
    }
    let ink = "172A32"
    let cream = "FFF8E8"
    let dark = "0F1C26"
    let gum = ["42616B", "213D48", "10222F"]
    func star(_ x: Double, _ y: Double, _ size: Double, _ color: String) {
      let path = CGMutablePath()
      for (n, p) in [
        (0.0, -1.0), (0.26, -0.23), (0.85, 0.0), (0.26, 0.23), (0.0, 1.0), (-0.26, 0.23),
        (-0.85, 0.0), (-0.26, -0.23),
      ].enumerated() {
        let point = CGPoint(x: x + size * p.0, y: y + size * p.1)
        if n == 0 { path.move(to: point) } else { path.addLine(to: point) }
      }
      path.closeSubpath()
      paint(path, [color], edge: ink, width: 8)
    }
    if pose == .celebrate {
      star(160, 251, 70, "FFCA62")
      star(852, 202, 56, "FFCA62")
      stroke([(102, 343), (60, 324)], theme[1], 24)
      stroke([(839, 300), (884, 277)], theme[1], 24)
    }
    let leftArm = pose == .celebrate ? (164.0, 437.0) : (158.0, 682.0)
    let rightArm = pose == .explain ? (871.0, 520.0) : (852.0, 392.0)
    for (a, b) in [(CGPoint(x: 280, y: 571), leftArm), (CGPoint(x: 701, y: 569), rightArm)] {
      stroke([(a.x, a.y), b], ink, 69)
      stroke([(a.x, a.y - 5), (b.0, b.1 - 5)], "32505A", 30)
    }
    for sign in [-1.0, 1.0] {
      turn(482 + sign * 132, 815, sign * 0.16) {
        paint(ellipse(-78, -85, 163, 141), gum, edge: ink)
        paint(ellipse(-99, -18, 194, 100), gum, edge: ink)
        stroke([(-61, 46), (-6, 54), (52, 48)], theme[1], 15)
      }
    }
    // Leaf silhouette and central stem.
    stroke([(458, 254), (482, 177), (542, 120)], ink, 40)
    turn(477, 210, 0.47) {
      let p = CGMutablePath()
      p.move(to: .zero)
      p.addCurve(
        to: CGPoint(x: -230, y: -62), control1: CGPoint(x: -58, y: 40),
        control2: CGPoint(x: -175, y: 75))
      p.addCurve(
        to: CGPoint.zero, control1: CGPoint(x: -111, y: -112), control2: CGPoint(x: -26, y: -66))
      p.closeSubpath()
      paint(p, theme, edge: ink)
      stroke([(-14, -1), (-129, -20)], theme[3], 11)
    }
    let leaf = CGMutablePath()
    leaf.move(to: CGPoint(x: 477, y: 191))
    leaf.addCurve(
      to: CGPoint(x: 709, y: 52), control1: CGPoint(x: 465, y: 97), control2: CGPoint(x: 577, y: 10)
    )
    leaf.addCurve(
      to: CGPoint(x: 477, y: 191), control1: CGPoint(x: 678, y: 187),
      control2: CGPoint(x: 566, y: 231))
    leaf.closeSubpath()
    paint(leaf, theme, edge: ink)
    stroke([(487, 195), (546, 139), (607, 113)], theme[3], 12)
    // Asymmetric pod, deeper lower rim and inset face.
    let pod = CGMutablePath()
    pod.move(to: CGPoint(x: 477, y: 213))
    pod.addCurve(
      to: CGPoint(x: 799, y: 565), control1: CGPoint(x: 697, y: 213),
      control2: CGPoint(x: 780, y: 374))
    pod.addCurve(
      to: CGPoint(x: 463, y: 842), control1: CGPoint(x: 817, y: 755),
      control2: CGPoint(x: 679, y: 857))
    pod.addCurve(
      to: CGPoint(x: 160, y: 565), control1: CGPoint(x: 252, y: 828),
      control2: CGPoint(x: 138, y: 751))
    pod.addCurve(
      to: CGPoint(x: 477, y: 213), control1: CGPoint(x: 181, y: 388),
      control2: CGPoint(x: 264, y: 213))
    pod.closeSubpath()
    paint(pod, theme, edge: ink, width: 18)
    turn(478, 510, -0.072) {
      let plate = CGPath(
        roundedRect: CGRect(x: -258, y: -159, width: 516, height: 340), cornerWidth: 160,
        cornerHeight: 160, transform: nil)
      paint(plate, [theme[3], theme[2]], edge: theme[3], width: 6)
      let face = CGPath(
        roundedRect: CGRect(x: -250, y: -143, width: 500, height: 325), cornerWidth: 151,
        cornerHeight: 151, transform: nil)
      paint(face, ["FFFFF6", cream, "F5E2BA"])
      for sign in [-1.0, 1.0] {
        let x = 99 * sign
        paint(ellipse(163 * sign - 32, 50, 64, 30), ["FFAB83", "FF9874"])
        if pose == .celebrate {
          stroke([(x - 30, 4), (x, -19), (x + 30, 4)], dark, 21)
        } else {
          let shift = pose == .explain ? 19.0 : 3.0
          paint(ellipse(x - 29 + shift, -53, 58, 97), [ink, dark])
          paint(ellipse(x - 15 + shift, -40, 20, 21), ["FFFFFF"])
        }
      }
      let smile = CGMutablePath()
      smile.move(to: CGPoint(x: -38, y: 49))
      smile.addCurve(
        to: CGPoint(x: 38, y: 49), control1: CGPoint(x: -27, y: 89), control2: CGPoint(x: 27, y: 89)
      )
      ctx.setLineWidth(17)
      ctx.setStrokeColor(pigment(ink))
      ctx.addPath(smile)
      ctx.strokePath()
    }
    turn(330, 307, -0.43) { paint(ellipse(-48, -13, 96, 26), ["F6FFDE"]) }
    paint(ellipse(405, 270, 23, 20), ["F6FFDE"])
    // Neck badge.
    paint(ellipse(442, 723, 93, 89), [theme[3], dark], edge: ink, width: 5)
    star(488, 766, 31, "FFD572")
    for (right, hand) in [(false, leftArm), (true, rightArm)] {
      turn(hand.0, hand.1, right ? 0.21 : -0.31) {
        if right && pose == .explain {
          let finger = CGPath(
            roundedRect: CGRect(x: 0, y: -52, width: 111, height: 61), cornerWidth: 28,
            cornerHeight: 28, transform: nil)
          paint(finger, gum, edge: ink)
        }
        if pose != .explain && (right || pose == .celebrate) {
          for finger in [-1.0, 0.0, 1.0] {
            turn(37 * finger, -28, finger * 0.21) {
              paint(ellipse(-25, -85 - (finger == 0 ? 17 : 0), 50, 124), gum, edge: ink, width: 9)
            }
          }
        }
        paint(ellipse(-63, -55, 126, 134), gum, edge: ink)
        paint(ellipse(right ? -78 : 18, -41, 60, 83), gum, edge: ink, width: 9)
        stroke([(-26, 35), (3, 44), (28, 38)], theme[1], 11)
      }
    }
    if pose == .hello {
      stroke([(795, 252), (781, 211)], "FFBF5A", 18)
      stroke([(866, 239), (883, 185)], "FFBF5A", 18)
      stroke([(925, 266), (965, 237)], "FFBF5A", 18)
    }
    return ctx.makeImage()
  }

  func save(in folder: URL) throws -> Asset {
    try makeDir(folder)
    let file = folder.appendingPathComponent(
      "Sprig-\(pose.rawValue)-\(UUID().uuidString.prefix(8)).png")
    guard let frame = image(1200),
      let target = CGImageDestinationCreateWithURL(file as CFURL, "public.png" as CFString, 1, nil)
    else {
      throw Failure("Could not create the guide.")
    }
    CGImageDestinationAddImage(target, frame, nil)
    guard CGImageDestinationFinalize(target) else { throw Failure("Could not write the drawing.") }
    return Asset(path: file.path, kind: "image", length: 5, displayAspect: 1)
  }
}
