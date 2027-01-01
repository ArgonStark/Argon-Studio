import AppKit
import Vision

/// Local and ephemeral. Projects keep the selected point and magnification.
struct ControlLabel: Identifiable, Equatable {
  let id = UUID()
  let text: String
  let rect: CGRect
  let confidence: Double
  var point: CGPoint { CGPoint(x: rect.midX, y: rect.midY) }

  static func normalized(_ value: String) -> String {
    let folded = value.folding(
      options: [.caseInsensitive, .diacriticInsensitive, .widthInsensitive],
      locale: Locale(identifier: "en_US_POSIX")
    )
    .replacingOccurrences(of: "ي", with: "ی").replacingOccurrences(of: "ك", with: "ک")
    return folded.split(whereSeparator: { !$0.isLetter && !$0.isNumber }).joined(separator: " ")
  }

  /// Suggest a target only for a unique complete label. Multiple matches
  /// and substring searches need an explicit choice on the source frame.
  static func matches(_ labels: [Self], for term: String, whole: Bool) -> [Self] {
    let key = normalized(term)
    if key.isEmpty { return whole ? [] : labels }
    let rows = labels.map { ($0, normalized($0.text)) }
    let exact = rows.filter { $0.1 == key }.map(\.0)
    if whole { return exact }
    return exact + rows.filter { $0.1 != key && $0.1.contains(key) }.map(\.0)
  }

  static func quoted(_ text: String) -> String? {
    guard let regex = try? NSRegularExpression(pattern: #"[«“"]([^»”"\r\n]{1,90})[»”"]"#) else {
      return nil
    }
    let body = text as NSString
    let fields = regex.matches(in: text, range: NSRange(location: 0, length: body.length))
    guard fields.count == 1 else { return nil }
    return body.substring(with: fields[0].range(at: 1))
  }

  func focus(_ detail: ScreenDetail, stage: ProductStage, aspect: Double) -> ScreenDetail {
    var style = detail
    style.x = min(1, max(0, point.x))
    style.y = min(1, max(0, point.y))
    let w = min(1, stage.detail.aspect / aspect)
    let h = min(1, aspect / stage.detail.aspect)
    let size = min(w / max(0.01, rect.width * 1.55), h / max(0.01, rect.height * 3.3))
    style.magnification = (min(6.5, max(1, size)) * 10).rounded(.down) / 10
    return style
  }
}

struct ScreenRead {
  var jpeg: Data
  var aspect: Double
  var labels: [ControlLabel]
  var sourceTime: Double

  static func read(_ jpeg: Data, time: Double, recognize: Bool = true) throws -> Self {
    guard let stream = CGImageSourceCreateWithData(jpeg as CFData, nil),
      let frame = CGImageSourceCreateImageAtIndex(stream, 0, nil),
      frame.width <= 2304, frame.height <= 2304
    else {
      throw Failure("Could not read this screen. Choose another frame.")
    }
    var labels = [ControlLabel]()
    if recognize {
      let request = VNRecognizeTextRequest()
      request.recognitionLevel = .accurate
      request.automaticallyDetectsLanguage = true
      request.usesLanguageCorrection = false
      try VNImageRequestHandler(cgImage: frame).perform([request])
      for region in (request.results ?? []).prefix(550) {
        guard let best = region.topCandidates(1).first,
          best.confidence >= 0.42, !best.string.isEmpty
        else { continue }
        let box = region.boundingBox
        let rect = CGRect(
          x: box.minX, y: 1 - box.maxY, width: box.width,
          height: box.height
        ).intersection(CGRect(x: 0, y: 0, width: 1, height: 1))
        if rect.isNull || rect.isEmpty { continue }
        labels.append(
          ControlLabel(
            text: String(best.string.prefix(240)), rect: rect, confidence: Double(best.confidence)))
      }
    }
    return Self(
      jpeg: jpeg, aspect: Double(frame.width) / Double(frame.height), labels: labels,
      sourceTime: time)
  }
}

extension Runner {
  /// Read an oriented source frame, before inset graphics or subtitles.
  func screenRead(_ clip: Clip, at seconds: Double, recognize: Bool = true) throws -> ScreenRead {
    guard ["image", "video"].contains(clip.asset.kind), seconds.isFinite,
      seconds >= 0, clip.asset.kind == "image" || seconds < clip.asset.length,
      clip.tone.valid
    else { throw Failure("Choose a time within the shot.") }
    var args = ["-loglevel", "error", "-nostdin", "-protocol_whitelist", "file,pipe"]
    if clip.asset.kind == "video" { args += ["-ss", exact(seconds)] }
    var filters = [String]()
    if clip.tone.quarterTurns == 1 { filters.append("transpose=clock") }
    if clip.tone.quarterTurns == 2 { filters.append("hflip,vflip") }
    if clip.tone.quarterTurns == 3 { filters.append("transpose=cclock") }
    if clip.tone.mirrored { filters.append("hflip") }
    filters.append(
      "scale=w='min(2304,iw)':h='min(2304,ih)':force_original_aspect_ratio=decrease:force_divisible_by=2,setsar=1"
    )
    args += [
      "-i", clip.asset.url.path, "-map_metadata", "-1", "-an", "-sn", "-dn", "-map", "0:v:0",
      "-frames:v", "1", "-vf", filters.joined(separator: ","), "-c:v", "mjpeg", "-q:v", "2",
      "-f", "image2pipe", "pipe:1",
    ]
    let image = try exec(ff, args, limit: 45)
    try Task.checkCancellation()
    return try ScreenRead.read(image, time: seconds, recognize: recognize)
  }
}
