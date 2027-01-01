import CoreGraphics
import Foundation

enum MarkTool: String, Codable, CaseIterable, Identifiable {
  case pen = "Pen"
  case marker = "Highlighter"
  case line = "Line"
  case arrow = "Arrow"
  case box = "Outline"
  case circle = "Ellipse"
  case fill = "Solid box"
  case dot = "Disc"
  case cursor = "Pointer"
  var id: String { rawValue }
  var symbol: String {
    switch self {
    case .pen: return "pencil.tip"
    case .marker: return "highlighter"
    case .line: return "line.diagonal"
    case .arrow: return "arrow.up.right"
    case .box: return "rectangle"
    case .circle: return "circle"
    case .fill: return "rectangle.fill"
    case .dot: return "circle.fill"
    case .cursor: return "cursorarrow"
    }
  }
  var brush: Bool { self == .pen || self == .marker }
}

struct InkPoint: Equatable, Codable {
  var x, y: Double
  init(_ x: Double, _ y: Double) {
    self.x = min(1, max(0, x))
    self.y = min(1, max(0, y))
  }
  var valid: Bool { (0...1).contains(x) && (0...1).contains(y) }
  func position(_ size: CGSize) -> CGPoint { CGPoint(x: x * size.width, y: y * size.height) }
}
struct InkStroke: Equatable, Codable, Identifiable {
  var id = UUID()
  var tool: MarkTool
  var points: [InkPoint]
  var color = "83F0C6"
  var width = 0.012
  var valid: Bool {
    (0.001...0.16).contains(width) && DrawingRecipe.colorValid(color)
      && (1...8192).contains(points.count) && points.allSatisfy(\.valid)
  }
  func shifted(x dx: Double, y dy: Double) -> Self {
    var out = self
    let x = max(-(points.map(\.x).min() ?? 0), min(dx, 1 - (points.map(\.x).max() ?? 1)))
    let y = max(-(points.map(\.y).min() ?? 0), min(dy, 1 - (points.map(\.y).max() ?? 1)))
    out.points = points.map { InkPoint($0.x + x, $0.y + y) }
    return out
  }
  func paint(_ c: CGContext, size: CGSize) {
    guard let a = points.first?.position(size), let b = points.last?.position(size) else { return }
    c.saveGState()
    defer { c.restoreGState() }
    let span = min(size.width, size.height)
    let weight = max(0.85, span * width)
    let bounds = CGRect(
      x: min(a.x, b.x), y: min(a.y, b.y), width: max(0.5, abs(a.x - b.x)),
      height: max(0.5, abs(a.y - b.y)))
    let tint = DrawingRecipe.color(color, alpha: tool == .marker ? 0.42 : 1)
    c.setStrokeColor(tint)
    c.setFillColor(tint)
    c.setLineCap(.round)
    c.setLineJoin(.round)
    c.setLineWidth(weight)
    switch tool {
    case .circle: c.strokeEllipse(in: bounds)
    case .fill: c.fill(bounds)
    case .dot: c.fillEllipse(in: bounds)
    case .box: c.stroke(bounds)
    case .cursor:
      let scale = max(weight * 5, hypot(a.x - b.x, a.y - b.y))
      let vertices = [
        (0.0, 0.0), (0.74, 0.60), (0.43, 0.64), (0.62, 0.95), (0.43, 1.04), (0.26, 0.70),
        (0.03, 0.93),
      ]
      c.addLines(between: vertices.map { CGPoint(x: a.x + $0.0 * scale, y: a.y + $0.1 * scale) })
      c.closePath()
      c.setStrokeColor(CGColor(gray: 0.06, alpha: 1))
      c.setLineWidth(max(1, scale * 0.055))
      c.drawPath(using: .fillStroke)
    case .pen, .marker, .line, .arrow:
      if tool == .marker { c.setLineWidth(weight * 3.25) }
      if points.count == 1 {
        c.fillEllipse(
          in: CGRect(x: a.x - weight / 2, y: a.y - weight / 2, width: weight, height: weight))
        return
      }
      if tool.brush {
        c.addLines(between: points.map { $0.position(size) })
      } else {
        c.move(to: a)
        c.addLine(to: b)
      }
      if tool == .arrow {
        let direction = atan2(b.y - a.y, b.x - a.x)
        let length = min(hypot(b.x - a.x, b.y - a.y) * 0.48, max(span * 0.035, weight * 4.1))
        for angle in [direction - 0.52, direction + 0.52] {
          c.move(to: b)
          c.addLine(to: CGPoint(x: b.x - length * cos(angle), y: b.y - length * sin(angle)))
        }
      }
      c.strokePath()
    }
  }
}

struct DrawingCel: Equatable, Codable, Identifiable {
  var id = UUID()
  var hold = 4
  var strokes = [InkStroke]()
  var valid: Bool {
    (1...3600).contains(hold) && strokes.count <= 500
      && Set(strokes.map(\.id)).count == strokes.count && strokes.allSatisfy(\.valid)
  }
  func copy() -> DrawingCel { DrawingCel(hold: hold, strokes: strokes) }
}
enum InkPreset: String, CaseIterable, Identifiable {
  case click = "Click pulse"
  case guide = "Draw an arrow"
  case underline = "Underline"
  case tick = "Check mark"
  case bounce = "Bouncing dot"
  var id: String { rawValue }
}
struct DrawingRecipe: Equatable, Codable {
  var name = "Drawing"
  var ratio = "16:9"
  var fps = 24
  var transparent = true
  var backdrop = "121316"
  var cels = [DrawingCel(hold: 48)]
  var frames: Int { cels.reduce(0) { $0 + max(1, min(3600, $1.hold)) } }
  var seconds: Double { Double(frames) / Double(max(1, fps)) }
  var containsBox: Bool { cels.contains { $0.strokes.contains { $0.tool == .fill } } }
  var valid: Bool {
    !name.isEmpty && name.count <= 128 && ratios.contains(ratio) && rates.contains(fps)
      && Self.colorValid(backdrop) && (1...1200).contains(cels.count)
      && Set(cels.map(\.id)).count == cels.count && cels.allSatisfy(\.valid)
      && cels.reduce(0, { acc, cell in acc + cell.strokes.reduce(0, { $0 + $1.points.count }) })
        <= 250000
      && seconds <= 600
  }
  var visible: Bool { cels.contains { !$0.strokes.isEmpty } }
  static func colorValid(_ s: String) -> Bool {
    s.utf8.count == 6
      && s.utf8.allSatisfy {
        (48...57).contains($0) || (65...70).contains($0) || (97...102).contains($0)
      }
  }
  static func color(_ source: String, alpha: Double = 1) -> CGColor {
    let n = Int(source, radix: 16) ?? 0
    return CGColor(
      red: Double((n >> 16) & 255) / 255, green: Double((n >> 8) & 255) / 255,
      blue: Double(n & 255) / 255, alpha: alpha)
  }
  func index(at frame: Int) -> Int {
    var at = 0
    for (n, cel) in cels.enumerated() {
      at += cel.hold
      if frame < at { return n }
    }
    return max(0, cels.count - 1)
  }
  func paint(_ cel: DrawingCel, in c: CGContext, size: CGSize, background: Bool = true) {
    if background && !transparent {
      c.setFillColor(Self.color(backdrop))
      c.fill(CGRect(origin: .zero, size: size))
    }
    for stroke in cel.strokes { stroke.paint(c, size: size) }
  }
  func image(_ index: Int, width: Int, height: Int) -> CGImage? {
    guard cels.indices.contains(index), (1...4096).contains(width), (1...4096).contains(height),
      let c = CGContext(
        data: nil, width: width, height: height, bitsPerComponent: 8, bytesPerRow: 0,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
    else { return nil }
    c.translateBy(x: 0, y: CGFloat(height))
    c.scaleBy(x: 1, y: -1)
    paint(cels[index], in: c, size: CGSize(width: width, height: height))
    return c.makeImage()
  }
  static func example(
    _ preset: InkPreset, ratio: String, fps: Int, point: InkPoint = InkPoint(0.5, 0.5),
    color: String = "83F0C6", width: Double = 0.012
  ) -> DrawingRecipe {
    var book = DrawingRecipe(
      name: preset.id, ratio: ratio, fps: fps, transparent: preset != .bounce, cels: [])
    let size = dimensions(ratio, 540)
    let axis = Double(size.1) / Double(size.0)
    let ax = min(1, axis)
    let ay = min(1, 1 / axis)
    let count = preset == .bounce ? 24 : 12
    for i in 0..<count {
      let t = Double(i) / Double(count - 1)
      let p = 1 - pow(1 - t, 2)
      var marks = [InkStroke]()
      let x = point.x
      let y = point.y
      func line(_ tool: MarkTool, _ xy: [(Double, Double)], _ c: String? = nil, _ w: Double? = nil)
      {
        marks.append(
          InkStroke(
            tool: tool, points: xy.map { InkPoint($0.0, $0.1) }, color: c ?? color,
            width: w ?? width))
      }
      switch preset {
      case .click:
        let r = (0.018 + p * 0.095)
        if i + 1 < count {
          line(
            .circle, [(x - r * ax, y - r * ay), (x + r * ax, y + r * ay)], nil,
            max(0.001, width * (1 - t)))
        }
        let length = 0.065 - 0.019 * sin(.pi * t)
        line(.cursor, [(x, y), (x + length * ax, y)], "FFFFFF", 0.005)
      case .guide:
        let sign = x > 0.5 ? -1.0 : 1.0
        let vertical = y > 0.5 ? -1.0 : 1.0
        let dx = sign * 0.31 * ax
        let dy = vertical * 0.15 * ay
        line(.arrow, [(x + dx, y + dy), (x + dx * (1 - p), y + dy * (1 - p))])
      case .underline:
        let start = max(0.02, x - 0.21 * ax)
        let end = min(0.98, x + 0.21 * ax)
        line(
          .pen,
          (0...20).map { j in
            let u = p * Double(j) / 20
            return (start + (end - start) * u, y + ay * 0.012 * cos(4.9 * u))
          })
      case .tick:
        let u = min(1, p / 0.36)
        var path = [(x - ax * 0.10, y), (x + ax * (-0.10 + 0.064 * u), y + ay * 0.064 * u)]
        if p > 0.36 {
          let v = (p - 0.36) / 0.64
          let tipX = x + ax * (-0.036 + 0.148 * v)
          let tipY = y + ay * (0.064 - 0.155 * v)
          path.append((tipX, tipY))
        }
        line(.pen, path)
      case .bounce:
        let cycle = Double(i) / Double(count)
        let z = 4 * cycle * (1 - cycle)
        let squash = 1 + 0.28 * exp(-12 * z)
        let cy = 0.77 - 0.52 * z
        line(.dot, [(x - ax * 0.11 * squash, 0.865), (x + ax * 0.11 * squash, 0.9)], "3E424B")
        line(
          .dot,
          [
            (x - ax * 0.09 * squash, cy - ay * 0.09 / squash),
            (x + ax * 0.09 * squash, cy + ay * 0.09 / squash),
          ])
      }
      let hold =
        i + 1 == count && preset != .bounce ? fps / 2 : max(1, Int((Double(fps) / 24).rounded()))
      book.cels.append(DrawingCel(hold: hold, strokes: marks))
    }
    return book
  }
}
