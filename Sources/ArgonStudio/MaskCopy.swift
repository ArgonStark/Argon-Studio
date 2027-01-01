import Foundation

struct ScreenMask: Identifiable, Equatable {
  let id = UUID()
  let area: CGRect
  init(_ area: CGRect) { self.area = area }
  init(label: ControlLabel) {
    self.init(
      label.rect.insetBy(dx: -0.009, dy: -0.009)
        .intersection(CGRect(x: 0, y: 0, width: 1, height: 1)))
  }
  var valid: Bool {
    let r = area
    return !r.isNull && !r.isInfinite && r.minX >= 0 && r.minY >= 0 && r.maxX <= 1.0000001
      && r.maxY <= 1.0000001
      && r.width >= 0.001 && r.height >= 0.001
  }
  var filter: String {
    // Round away from the selected area. Cover a small margin on each side.
    let x = exact(area.minX)
    let y = exact(area.minY)
    let w = exact(area.width)
    let h = exact(area.height)
    return
      "drawbox=x='max(0,floor(iw*\(x))-2)':y='max(0,floor(ih*\(y))-2)':w='ceil(iw*\(w))+6':h='ceil(ih*\(h))+6':color=0x101820:t=fill"
  }
}

struct MaskSource: Identifiable {
  var id = UUID()
  let asset: Asset
  var start: Double
  var end: Double
  var time: Double
  var masks = [ScreenMask]()
  var retainAudio = false

  init(_ asset: Asset, start: Double = 0, end: Double? = nil) throws {
    guard asset.kind == "video" || asset.kind == "image",
      asset.length.isFinite && asset.length >= 0.05,
      !asset.bundled
    else { throw Failure("Choose a screenshot or recording from your media.") }
    self.asset = asset
    self.start = asset.kind == "image" ? 0 : start
    self.end = asset.kind == "image" ? asset.length : end ?? asset.length
    time = self.start
    guard validRange else { throw Failure("Set a valid range within the recording.") }
  }
  var validRange: Bool {
    start.isFinite && end.isFinite && start >= 0 && end - start >= 0.05 && end <= asset.length
  }
  var ready: Bool { validRange && (1...128).contains(masks.count) && masks.allSatisfy(\.valid) }
  mutating func append(_ proposed: ScreenMask) {
    if proposed.valid && masks.count < 128 && !masks.contains(where: { $0.area == proposed.area }) {
      masks.append(proposed)
    }
  }
}

extension Runner {
  /// Make a standalone derivative. The source path and editable masks never
  /// enter a media recipe or the new project. Only the first picture and
  /// an optional first audio stream are decoded and re-encoded.
  func maskedCopy(_ request: MaskSource, in folder: URL) throws -> Asset {
    guard request.ready else {
      throw Failure("Review the recording range and draw one or more masks.")
    }
    let item = request.asset
    let still = item.kind == "image"
    let keep = !still && item.audio && request.retainAudio
    let input = item.url
    let target = folder.appendingPathComponent(
      "Masked-" + UUID().uuidString + (still ? ".png" : ".mp4"))
    try makeDir(folder)
    var ok = false
    defer { if !ok { try? fm.removeItem(at: target) } }
    var args = ["-v", "error", "-nostdin", "-n", "-protocol_whitelist", "file,pipe"]
    if !still { args += ["-ss", exact(request.start)] }
    args += [
      "-i", input.path, "-map", "0:V:0", "-map_metadata", "-1", "-map_metadata:s:v", "-1",
      "-map_chapters", "-1", "-sn", "-dn",
    ]
    var filters = ["format=rgb24"] + request.masks.map(\.filter)
    if still {
      args += ["-an", "-frames:v", "1", "-c:v", "png", "-pix_fmt", "rgb24", "-update", "1"]
    } else {
      filters += ["pad=ceil(iw/2)*2:ceil(ih/2)*2", "format=yuv420p"]
      args += [
        "-t", exact(request.end - request.start), "-c:v", "libx264", "-preset", "veryfast", "-crf",
        "17", "-movflags", "+faststart",
      ]
      if keep {
        args += ["-map", "0:a:0", "-map_metadata:s:a", "-1", "-c:a", "aac", "-b:a", "192k"]
      } else {
        args.append("-an")
      }
    }
    args += ["-vf", filters.joined(separator: ","), target.path]
    try exec(ff, args)
    try Task.checkCancellation()
    var result = try probe(target)
    guard result.kind == item.kind && result.audio == keep else {
      throw Failure("Unexpected media in masked copy. Check the source.")
    }
    if var credit = item.credit {
      credit.modifications += " · Fixed screen regions covered in Argon Studio."
      result.credit = credit
    }
    ok = true
    return result
  }
}

extension Project {
  static func maskedSession(_ assets: [Asset]) throws -> Self {
    guard !assets.isEmpty && assets.allSatisfy({ $0.kind == "image" || $0.kind == "video" }) else {
      throw Failure("Make at least one masked copy before continuing.")
    }
    var p = Project()
    p.name = "Masked screens"
    p.ratio = (assets[0].displayAspect ?? 1) >= 1 ? "16:9" : "9:16"
    p.fit = true
    p.media = assets
    p.clips = assets.map { Clip(asset: $0, seconds: $0.length) }
    return try p.checked()
  }
}
