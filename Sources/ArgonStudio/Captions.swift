import AppKit

struct CaptionFrame {
  var start, end: Double
  var text: String
  var index: Int
  var highlight: NSRange?
}
private let tokenPattern = try! NSRegularExpression(pattern: #"\S+"#)
private func words(_ text: String) -> [NSRange] {
  tokenPattern.matches(in: text, range: NSRange(text.startIndex..., in: text)).map(\.range)
}

extension Project {
  var highlightsWords: Bool {
    ["cap-words", "fa-kinetic", "kinetic", "cap-note"].contains(captionDesign ?? "")
  }
  /// A one-word transcription preserves the actual provider timestamps. For
  /// sentence cues we interpolate word durations, leaving the SRT unchanged.
  func captionFrames() -> [CaptionFrame] {
    let all = visibleCaptions
    var frames: [CaptionFrame] = []
    var i = 0
    while i < all.count {
      let c = all[i]
      let tokens = words(c.text)
      defer { i += 1 }
      if tokens.isEmpty { continue }
      if !highlightsWords {
        frames.append(CaptionFrame(start: c.start, end: c.end, text: c.text, index: i))
        continue
      }
      if tokens.count == 1 && !cues.isEmpty {
        let first = i
        while i + 1 < all.count && i - first < 5 && all[i + 1].start - all[i].end < 0.48
          && all[i + 1].start >= all[i].end - 0.02 && words(all[i + 1].text).count == 1
        {
          i += 1
          if ".!?؟".contains(all[i].text.last ?? " ") { break }
        }
        let phrase = all[first...i].map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }
          .joined(separator: " ")
        let ranges = words(phrase)
        for j in first...i {
          frames.append(
            CaptionFrame(
              start: all[j].start, end: j < i ? all[j + 1].start : all[j].end, text: phrase,
              index: j, highlight: ranges[j - first]))
        }
        continue
      }
      var time = c.start
      let total = Double(tokens.reduce(0) { $0 + min(10, $1.length + 3) })
      for range in tokens {
        let until = time + Double(min(10, range.length + 3)) / total * (c.end - c.start)
        frames.append(
          CaptionFrame(start: time, end: until, text: c.text, index: i, highlight: range))
        time = until
      }
    }
    return frames
  }
  var captionNotes: [String] {
    var result = [String]()
    var previous = 0.0
    for (i, cue) in visibleCaptions.enumerated() {
      let label = "Caption \(i+1) · "
      if cue.start < previous - 0.001 {
        result.append(label + "Overlaps the previous cue. Later text may be hidden.")
      }
      previous = max(previous, cue.end)
      if cue.end > duration + 0.01 { result.append(label + "Extends past the video.") }
      if cue.start < 0 || cue.start >= cue.end { result.append(label + "Invalid time range.") }
      if cue.text.count > 85 || cue.text.components(separatedBy: "\n").count > 2 {
        result.append(label + "Split for readability.")
      }
      if Double(cue.text.count) > 19 * max(0.01, cue.end - cue.start) {
        result.append(label + "May be too fast to read.")
      }
      if cue.text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
        result.append(label + "No text.")
      }
    }
    if subtitleSize < 0.75 { result.append("Small captions. Review on a phone-sized screen.") }
    return result
  }
}

private func tint(_ rgb: Int) -> NSColor {
  NSColor(
    srgbRed: CGFloat((rgb >> 16) & 255) / 255, green: CGFloat((rgb >> 8) & 255) / 255,
    blue: CGFloat(rgb & 255) / 255, alpha: 1)
}

/// The output painter and accessibility review share one text layout.
/// Coordinates inside this layout use the native bottom-left origin.
struct CaptionLayout {
  let text: NSAttributedString
  let size: CGFloat
  let box, measured, bg: NSRect
  let background, accent: NSColor
  let left, ribbon: Bool
  func normalized(width: Int, height: Int) -> CGRect {
    let w = Double(width)
    let h = Double(height)
    return CGRect(
      x: measured.minX / w, y: 1 - measured.maxY / h, width: measured.width / w,
      height: measured.height / h)
  }
}

func measureCaption(
  _ text: String, _ project: Project, _ w: Int, _ h: Int, highlight: NSRange? = nil, index: Int = 0
) throws -> CaptionLayout {
  let design = project.captionDesign ?? ""
  let style = NSMutableParagraphStyle()
  style.alignment = .center
  style.baseWritingDirection = .natural
  let shadow = NSShadow()
  shadow.shadowColor = NSColor.black.withAlphaComponent(0.86)
  shadow.shadowBlurRadius = CGFloat(w) * 0.004
  shadow.shadowOffset = NSSize(width: 0, height: -max(1, CGFloat(h) / 420))
  let left = [
    "lower-third", "cap-label", "mg-lower", "mg-ribbon", "mg-list", "mono", "chapters", "cap-inset",
  ].contains(design)
  if left { style.alignment = .natural }
  let width =
    CGFloat(w) * (design == "cap-inset" ? min(project.textWidth, 0.69) : project.textWidth)
  let center = CGFloat(w) * project.textCenter
  let height = CGFloat(h)
  var size = CGFloat(min(w, h)) * 0.055 * project.subtitleSize
  let mint = tint(0x86ECCE)
  let honey = tint(0xFFDA67)
  var foreground = NSColor.white
  var accent = honey
  var background = tint(0x0D1119).withAlphaComponent(0.84)
  switch design {
  case "cap-dialogue": foreground = index % 2 == 0 ? .white : tint(0x95D6D8)
  case "cap-access": if text.contains("[") || text.contains("(") { foreground = honey }
  case "cap-fa", "fa-kinetic", "fa-dialogue", "mg-end": accent = mint
  case "cap-box", "contrast": background = .black
  case "cap-quiet", "quote", "cap-block", "serif", "mg-quote": foreground = tint(0xFBF1DB)
  case "cap-inset", "mono", "mg-list": foreground = tint(0xB7F7E2)
  case "cap-label", "mg-lower", "lower-third", "mg-ribbon": accent = tint(0x98CDFF)
  case "kinetic", "cover", "chapters", "mg-question", "cap-note": accent = tint(0xFFAF69)
  default: break
  }
  var str = NSAttributedString(string: "")
  var bh: CGFloat = 0
  var bw: CGFloat = 0
  repeat {
    let font =
      NSFont(name: project.font, size: size) ?? NSFont.systemFont(ofSize: size, weight: .bold)
    var attributes: [NSAttributedString.Key: Any] = [
      .font: font, .paragraphStyle: style, .foregroundColor: foreground, .shadow: shadow,
    ]
    if ["cap-outline", "cover", "kinetic"].contains(design) {
      attributes[.strokeWidth] = -3.0
      attributes[.strokeColor] = NSColor.black
    }
    if ["mono", "chapters"].contains(design) { attributes[.kern] = size * 0.07 }
    let rich = NSMutableAttributedString(string: text, attributes: attributes)
    var range = highlight
    if range == nil
      && [
        "cap-label", "cap-block", "fa-learning", "cap-fa", "chapters", "mg-list", "cover",
        "mg-feature",
      ].contains(design)
    {
      range = words(text).first
    }
    if range == nil && ["cap-dual", "fa-mixed"].contains(design),
      let newline = text.firstIndex(of: "\n")
    {
      range = NSRange(text.index(after: newline)..<text.endIndex, in: text)
    }
    if let mark = range, NSMaxRange(mark) <= rich.length {
      rich.addAttribute(.foregroundColor, value: accent, range: mark)
      if design == "cap-note" {
        rich.addAttribute(.underlineStyle, value: NSUnderlineStyle.single.rawValue, range: mark)
      }
    }
    str = rich
    let bounds = str.boundingRect(
      with: NSSize(width: width, height: 100000),
      options: [.usesLineFragmentOrigin, .usesFontLeading])
    bh = ceil(bounds.height)
    bw = min(width, ceil(bounds.width))
    if bh <= height * 0.53 || size <= 10 { break }
    size *= 0.9
  } while true
  guard bh < height * 0.85 else { throw Failure("Caption too long. Split the text across scenes.") }
  let y = max(height * 0.05, min(height * 0.95 - bh, height * (1 - project.position) - bh / 2))
  let box = NSRect(x: center - width / 2, y: y, width: width, height: bh)
  let measured = left ? box : NSRect(x: center - bw / 2, y: y, width: bw, height: bh)
  let bg = measured.insetBy(dx: -size * 0.25, dy: -size * 0.11)
  let ribbon = [
    "mg-lower", "mg-ribbon", "lower-third", "cap-label", "mg-quote", "quote", "cap-inset",
  ].contains(design)
  return CaptionLayout(
    text: str, size: size, box: box, measured: measured, bg: bg, background: background,
    accent: accent, left: left, ribbon: ribbon)
}

func overlay(
  _ text: String, _ project: Project, _ w: Int, _ h: Int, to url: URL,
  highlight: NSRange? = nil, index: Int = 0
) throws {
  guard
    let rep = NSBitmapImageRep(
      bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4,
      hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
    let ctx = NSGraphicsContext(bitmapImageRep: rep)
  else { throw Failure("Could not allocate caption frame.") }
  NSGraphicsContext.saveGraphicsState()
  NSGraphicsContext.current = ctx
  defer { NSGraphicsContext.restoreGraphicsState() }
  ctx.cgContext.clear(CGRect(x: 0, y: 0, width: w, height: h))
  let metric = try measureCaption(text, project, w, h, highlight: highlight, index: index)
  let bg = metric.bg
  let size = metric.size
  let background = metric.background
  if project.backdrop {
    background.setFill()
    let round = metric.left ? 0.0 : size * 0.14
    NSBezierPath(roundedRect: bg, xRadius: round, yRadius: round).fill()
  }
  if metric.ribbon {
    metric.accent.setFill()
    NSRect(x: bg.minX, y: bg.minY, width: max(2, size * 0.1), height: bg.height).fill()
  }
  metric.text.draw(with: metric.box, options: [.usesLineFragmentOrigin, .usesFontLeading])
  guard let png = rep.representation(using: .png, properties: [:]) else {
    throw Failure("Could not draw subtitle.")
  }
  try png.write(to: url)
}

struct PlatformGuide: Identifiable {
  var name: String
  var ratio: String
  var upper: CGFloat
  var lower: CGFloat
  var trailing: CGFloat
  var icons: [String]
  var id: String { name }
  static let all = [
    PlatformGuide(
      name: "Instagram Reels", ratio: "9:16", upper: 0.12, lower: 0.23, trailing: 0.18,
      icons: ["heart", "bubble.right", "paperplane", "ellipsis"]),
    PlatformGuide(
      name: "TikTok", ratio: "9:16", upper: 0.12, lower: 0.25, trailing: 0.17,
      icons: [
        "person.crop.circle", "heart.fill", "bubble.right.fill", "bookmark.fill",
        "arrowshape.turn.up.right.fill",
      ]),
    PlatformGuide(
      name: "YouTube Shorts", ratio: "9:16", upper: 0.11, lower: 0.22, trailing: 0.17,
      icons: [
        "hand.thumbsup.fill", "hand.thumbsdown.fill", "bubble.right.fill",
        "arrowshape.turn.up.right.fill",
      ]),
    PlatformGuide(
      name: "Instagram feed", ratio: "4:5", upper: 0.09, lower: 0.15, trailing: 0.06, icons: []),
    PlatformGuide(
      name: "YouTube", ratio: "16:9", upper: 0.08, lower: 0.15, trailing: 0.07, icons: []),
    PlatformGuide(name: "X", ratio: "16:9", upper: 0.07, lower: 0.17, trailing: 0.08, icons: []),
  ]
}
