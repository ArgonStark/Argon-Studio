import AppKit
import ArgonCore

struct AccessReview {
  var summary: String
  var issues: [String]
}

extension PlatformGuide {
  var visibleRect: CGRect {
    CGRect(x: 0.06, y: upper, width: 1 - 0.06 - trailing, height: 1 - upper - lower)
  }
  static func forOutput(_ project: Project) -> Self {
    if let selected = all.first(where: {
      $0.ratio == project.ratio
        && $0.name.localizedCaseInsensitiveCompare(project.destination) == .orderedSame
    }) {
      return selected
    }
    if let fallback = all.first(where: { $0.ratio == project.ratio }) { return fallback }
    return PlatformGuide(
      name: "Square", ratio: "1:1", upper: 0.08, lower: 0.12, trailing: 0.06, icons: [])
  }
}

enum TextContrast {
  static func linear(_ value: Double) -> Double {
    value <= 0.04045 ? value / 12.92 : pow((value + 0.055) / 1.055, 2.4)
  }
  static func light(_ r: Double, _ g: Double, _ b: Double) -> Double {
    0.2126 * linear(r) + 0.7152 * linear(g) + 0.0722 * linear(b)
  }
  static func light(_ value: NSColor, overWhite: Bool = false) -> Double {
    guard let c = value.usingColorSpace(.sRGB) else { return 1 }
    let a = overWhite ? c.alphaComponent : 1.0
    return light(
      c.redComponent * a + 1 - a, c.greenComponent * a + 1 - a, c.blueComponent * a + 1 - a)
  }
  static func ratio(_ x: Double, _ y: Double) -> Double { (max(x, y) + 0.05) / (min(x, y) + 0.05) }
  /// Sample immediately above and below the measured text. Ink, antialiasing
  /// and shadows inside the text would contaminate background estimates.
  static func surroundings(_ frame: Int, box: CGRect, rgb: Data) -> [Double] {
    let w = 160
    let h = 90
    let x1 = min(w - 1, max(0, Int(box.minX * Double(w))))
    let x2 = min(w - 1, max(x1, Int(box.maxX * Double(w))))
    let y1 = max(0, min(h - 1, Int(box.minY * Double(h)) - 2))
    let y2 = max(0, min(h - 1, Int(ceil(box.maxY * Double(h))) + 1))
    guard frame >= 0, frame < rgb.count / (w * h * 3) else { return [] }
    var values = [Double]()
    for y in [y1, y2] {
      for x in stride(from: x1, through: x2, by: max(1, (x2 - x1) / 16)) {
        let k = ((frame * h + y) * w + x) * 3
        values.append(
          light(Double(rgb[k]) / 255, Double(rgb[k + 1]) / 255, Double(rgb[k + 2]) / 255))
      }
    }
    return values
  }
}

extension Project {
  /// Keep timing, words, writing direction and style. Apply the same inset
  /// values as the optional platform overlay in the native viewer.
  mutating func fitCaptions(_ guide: PlatformGuide, addBacking: Bool = true) {
    let target = guide.visibleRect.insetBy(dx: 0.012, dy: 0.014)
    textWidth = min(textWidth, target.width)
    textCenter = max(target.minX + textWidth / 2, min(textCenter, target.maxX - textWidth / 2))
    if addBacking { backdrop = true }
    let (w, h) = dimensions(ratio, 720)
    var half = 0.02
    for (n, cue) in visibleCaptions.prefix(2000).enumerated() {
      if let layout = try? measureCaption(cue.text, self, w, h, index: n) {
        half = max(half, layout.bg.height / Double(h) / 2)
      }
    }
    if highlightsWords { half = max(half, 0.065 * min(1, Double(w) / Double(h)) * subtitleSize) }
    position = max(target.minY + half, min(position, target.maxY - half))
    if half * 2 > target.height { position = target.midY }
  }

  func accessibility(inspection: VideoInspection? = nil, limit: Int = 1500) -> AccessReview {
    let guide = PlatformGuide.forOutput(self)
    let captions = visibleCaptions
    guard !captions.isEmpty else {
      let hasDialogue = sounds.contains {
        $0.role == "Voice" && $0.gain > 0 && $0.offset < duration
      }
      return AccessReview(
        summary: "No caption cues",
        issues: hasDialogue
          ? ["Narration has no caption track. Add supported dialogue and important sounds."] : [])
    }
    guard burn else {
      return AccessReview(
        summary: "External captions · preview their final placement in the destination player.",
        issues: [])
    }
    let (w, h) = dimensions(ratio, 720)
    let region = guide.visibleRect.insetBy(dx: -0.001, dy: -0.001)
    var warnings = [String]()
    var seen = Set<Int>()
    var lowest = 22.0
    var measured = 0
    var tested = 0
    var skipped = false
    // A sequence of highlights with the same cue uses the same bounds and colors.
    let lines = captionFrames()
    for cue in lines {
      if seen.contains(cue.index) { continue }
      if seen.count >= limit {
        skipped = true
        break
      }
      seen.insert(cue.index)
      let label = "Caption \(cue.index+1) · \(clock(cue.start,true)) · "
      guard
        let metric = try? measureCaption(
          cue.text, self, w, h, highlight: cue.highlight, index: cue.index)
      else {
        warnings.append(label + "Split the text to fit the output.")
        continue
      }
      measured += 1
      let box = metric.normalized(width: w, height: h)
      if !region.contains(box) {
        warnings.append(label + "May overlap \(guide.name) controls. Fit captions to the guide.")
      }
      if metric.size / Double(min(w, h)) < 0.037 {
        warnings.append(label + "Text shrank to fit. Review on a small display.")
      }
      var inks = [Double]()
      metric.text.enumerateAttribute(
        .foregroundColor, in: NSRange(location: 0, length: metric.text.length)
      ) { item, _, _ in
        if let ink = item as? NSColor { inks.append(TextContrast.light(ink)) }
      }
      if inks.isEmpty { continue }
      var nearby = [Double]()
      if backdrop {
        nearby = [TextContrast.light(metric.background, overWhite: true)]
      } else if let report = inspection, let rgb = report.proxyRGB, report.step > 0 {
        let start = max(0, Int(cue.start / report.step))
        let until = min(
          report.frames.count,
          Int(
            ceil(
              captions.indices.contains(cue.index)
                ? captions[cue.index].end / report.step : cue.end / report.step)))
        guard start < until else { continue }
        for index in stride(from: start, to: until, by: max(1, (until - start) / 30)) {
          nearby += TextContrast.surroundings(index, box: box, rgb: rgb)
        }
      }
      if nearby.isEmpty { continue }
      tested += 1
      let ratios = nearby.map { bg in inks.map { TextContrast.ratio($0, bg) }.min() ?? 1 }.sorted()
      let estimate = ratios[min(ratios.count - 1, ratios.count / 10)]
      lowest = min(lowest, estimate)
      if estimate < 4.5 {
        warnings.append(
          label
            + String(
              format: "Estimated contrast %.2f∶1. Try a dark backing or a new position.", estimate))
      }
    }
    if skipped {
      warnings.append(
        "Checked the first \(limit) caption layouts. Inspect remaining cues separately.")
    }
    if tested < measured && inspection != nil {
      warnings.append("Background samples unavailable for some captions.")
    }
    var summary = "Caption layout · \(measured) cues · \(guide.name) guide"
    if tested > 0 {
      summary += String(
        format: "\nEstimated contrast · %.2f∶1 minimum across %d cues · ", lowest, tested)
      summary += backdrop ? "backing over white" : "adjacent RGB samples, lower decile"
    }
    return AccessReview(summary: summary, issues: warnings)
  }
}

extension MediaCore {
  static func rapidChanges(_ frames: Data, cells: Int, fps: Int) throws -> [UInt8] {
    guard (1...4096).contains(cells), (8...120).contains(fps), !frames.isEmpty,
      frames.count % (cells * 3) == 0, frames.count <= 128 * 1024 * 1024
    else {
      throw Problem.malformedFrames
    }
    let count = frames.count / (cells * 3)
    guard count <= 100_000 else { throw Problem.malformedFrames }
    var flags = [UInt8](repeating: 0, count: count)
    let status = frames.withUnsafeBytes { raw in
      argon_rapid_changes(
        raw.bindMemory(to: UInt8.self).baseAddress, frames.count, cells, fps, &flags, count)
    }
    guard status == 0 else { throw Problem.malformedFrames }
    return flags
  }
}

extension Runner {
  /// Bounded chunks overlap by a second to catch rapid changes across a boundary.
  /// One output thumbnail per project frame, including for 50/60 fps exports.
  func rapidReview(_ movie: Asset, fps: Int) throws -> AccessReview {
    guard movie.kind == "video", rates.contains(fps), movie.length.isFinite,
      movie.length > 0, movie.length <= 86400
    else { throw MediaCore.Problem.malformedFrames }
    var base = 0.0
    var warnings = [String]()
    var last = [-3.0, -3.0]
    var regions = [0, 0]
    var reviewed = 0
    while base < movie.length - 0.00001 {
      try Task.checkCancellation()
      let from = max(0, base - 1)
      let span = min(movie.length - from, base + 90 - from)
      let count = Int(ceil(span * Double(fps)))
      let rgb = try exec(
        ff,
        [
          "-v", "error", "-nostdin", "-ss", exact(from), "-t", exact(span),
          "-protocol_whitelist", "file,pipe", "-i", movie.url.path, "-an", "-map", "0:v:0",
          "-vf", "fps=\(fps),scale=32:18:flags=area,format=rgb24", "-frames:v", String(count),
          "-pix_fmt", "rgb24", "-f", "rawvideo", "-",
        ])
      let changes = try MediaCore.rapidChanges(rgb, cells: 32 * 18, fps: fps)
      let skip = Int(((base - from) * Double(fps)).rounded())
      for i in changes.indices where i >= skip {
        reviewed += 1
        let time = from + Double(i) / Double(fps)
        for type in [0, 1] where changes[i] & (type == 0 ? 1 : 2) != 0 {
          if time - last[type] > 1.0 {
            regions[type] += 1
            if regions[type] <= 8 {
              let name = type == 0 ? "light" : "saturated red"
              warnings.append(
                "Rapid \(name) changes near \(clock(time,true)). Check the preceding second and reduce repeated changes."
              )
            }
          }
          last[type] = time
        }
      }
      base += 90
    }
    if regions.max() ?? 0 > 8 {
      warnings.append("Only the first eight intervals of each type are listed.")
    }
    if reviewed + 2 < Int(movie.length * Double(fps)) {
      warnings.append("The rapid change scan did not cover the expected frame count.")
    }
    return AccessReview(
      summary:
        "Rapid change screen · \(reviewed) SDR thumbnails · \(fps) fps · \(regions[0]) light and \(regions[1]) red regions",
      issues: warnings)
  }
}
