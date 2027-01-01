import Foundation

extension CutVariant {
  static func drafts(topic: String, persian: Bool, goal: String) -> [CutVariant] {
    let key = String(topic.trimmingCharacters(in: .whitespacesAndNewlines).prefix(75))
    let subject = key.isEmpty ? (persian ? "این پروژه" : "this project") : key
    let action: [String]
    switch goal {
    case "Discussion":
      action =
        persian
        ? ["تو از کجا شروع می‌کردی؟", "به نظرت چی جا افتاد؟", "پیشنهادت رو بنویس."]
        : ["What would you try first?", "What did we miss?", "Leave your idea below."]
    case "Visit":
      action =
        persian
        ? [
          "نمونهٔ کامل توی پروفایله.", "برای دیدن مراحل، لینک پروفایل رو باز کن.",
          "توضیحات ویدیو رو ببین.",
        ]
        : [
          "See the full version on our profile.", "Find the steps at the link in our bio.",
          "Read the description for details.",
        ]
    default:
      action =
        persian
        ? ["برای دفعهٔ بعد ذخیره‌اش کن.", "این بخش رو نگه دار.", "این رو برای یه دوست بفرست."]
        : [
          "Save this for your next try.", "Keep this step handy.",
          "Send it to a friend who needs it.",
        ]
    }
    let hooks =
      persian
      ? [
        "تا حالا \(subject) رو از این زاویه دیدی؟", "فقط به این قسمت دقت کن.",
        "\(subject) از کجا شروع شد؟",
      ]
      : [
        "Have you seen \(subject) from this angle?", "Watch this small detail.",
        "Where did \(subject) begin?",
      ]
    let covers =
      persian
      ? ["از زاویه‌ای تازه", "این جزئیات رو ببین", "نقطهٔ شروع"]
      : ["Another angle", "One small detail", "The beginning"]
    return (0..<3).map { i in
      CutVariant(
        name: ["New perspective", "Detail", "Origin"][i], hook: hooks[i], closing: action[i],
        cover: covers[i],
        grade: ["Original", "Solar dusk", "Glacial blue"][i],
        camera: ["Slow push", "Quick punch", "Pull out"][i])
    }
  }
  static func decode(_ response: String) throws -> [CutVariant] {
    struct Output: Decodable {
      struct Idea: Decodable { var name, hook, closing, cover: String }
      let versions: [Idea]
    }
    guard let a = response.firstIndex(of: "{"), let b = response.lastIndex(of: "}"), a < b,
      let output = try? JSONDecoder().decode(Output.self, from: Data(response[a...b].utf8)),
      !output.versions.isEmpty
    else { throw Failure("The director did not return usable variants. See History.") }
    return try output.versions.map { idea in
      guard
        [idea.name, idea.hook, idea.closing, idea.cover].allSatisfy({
          !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.count < 500
        })
      else { throw Failure("An opening is missing text or too long.") }
      return CutVariant(name: idea.name, hook: idea.hook, closing: idea.closing, cover: idea.cover)
    }
  }
}
extension Project {
  func applying(_ item: CutVariant, withCTA: Bool = true) throws -> Project {
    guard let first = clips.first, duration >= 0.5 else {
      throw Failure("Add at least half a second of picture for an opening.")
    }
    var q = self
    q.name = name + " · " + item.name
    if let source = item.source {
      guard let a = media.first(where: { $0.id == source }),
        a.kind == "image" || (a.kind == "video" && a.length >= first.seconds)
      else { throw Failure("Choose a visual long enough for the first shot.") }
      q.clips[0].asset = a
      q.clips[0].start = 0
      q.clips[0].speed = 1
      q.clips[0].endSpeed = nil
      q.clips[0].gain = 0
    }
    if item.changeLook {
      guard grades.contains(item.grade), motions.contains(item.camera) else {
        throw Failure("Unknown grade or motion.")
      }
      q.clips[0].grade = item.grade
      q.clips[0].motion = item.camera
    }
    let includeCTA = withCTA && !item.closing.isEmpty
    let hookEnd = min(first.seconds, includeCTA ? duration / 2 : duration, 3.0)
    // Independent upper-third layers preserve the original transcript, speech and subtitle times.
    let y = position > 0.48 ? 0.23 : 0.66
    if !item.hook.isEmpty {
      q.layers.append(
        Layer(
          text: item.hook, start: 0, duration: hookEnd, x: 0.48, y: y, endX: 0.48, endY: y,
          size: 0.24, fade: false, design: "test-card"))
    }
    if includeCTA {
      let length = min(duration - hookEnd, 2.5)
      q.layers.append(
        Layer(
          text: item.closing, start: duration - length, duration: length, x: 0.48, y: y, endX: 0.48,
          endY: y, size: 0.23, design: "test-card"))
    }
    q.testCuts = nil
    return try q.checked()
  }

  /// Break long single takes into punch-ins without retiming the soundtrack.
  func rhythmic(_ interval: Double) throws -> Project {
    guard (0.75...60).contains(interval) else {
      throw Failure("Choose an interval from 0.75 to 60 seconds.")
    }
    var out = self
    out.clips = []
    var splits = [UUID: [(start: Double, id: UUID)]]()
    for original in clips {
      var clip = original
      var step = 0
      while clip.seconds > interval + min(0.6, interval * 0.5) {
        let pair = split(clip, at: interval)
        guard pair.count == 2 else { break }
        out.clips.append(pair[0])
        clip = pair[1]
        step += 1
        splits[original.id, default: []].append((Double(step) * interval, clip.id))
        clip.tone.zoom =
          step.isMultiple(of: 2) ? original.tone.zoom : min(4, original.tone.zoom * 1.13)
        clip.motion = step.isMultiple(of: 2) ? original.motion : "Slow push"
      }
      out.clips.append(clip)
    }
    out.transferAnchors(splits)
    out.alignGeneratedSound()
    if !visibleCaptions.isEmpty { out.cues = visibleCaptions }
    return try out.checked()
  }
}

extension Runner {
  func cover(_ project: Project, shot: Int, title: String, edge: Int) throws -> Data {
    guard project.clips.indices.contains(shot) else { throw Failure("Choose a cover shot.") }
    var q = project.shotProxy(shot)
    var clip = q.clips[0]
    if let last = clip.endSpeed {
      clip.endSpeed = clip.speed + (last - clip.speed) * min(1, 0.72 / clip.seconds)
    }
    clip.seconds = min(0.72, clip.seconds)
    q.clips = [clip]
    if !title.isEmpty {
      q.burn = false
      q.layers.removeAll { $0.design == "test-card" }
      q.layers.append(
        Layer(
          text: title, start: 0, duration: clip.seconds, x: 0.48, y: 0.55, endX: 0.48, endY: 0.55,
          size: 0.38, fade: false, design: "test-card"))
    }
    let dir = try tempDir()
    defer { try? fm.removeItem(at: dir) }
    let tmp = dir.appendingPathComponent("cover.mp4")
    try render(q, to: tmp, edge: edge)
    return try exec(
      ff,
      [
        "-v", "error", "-ss", number(clip.seconds * 0.4), "-i", tmp.path, "-frames:v", "1", "-f",
        "image2pipe", "-q:v", "2", "-vcodec", "mjpeg", "-",
      ])
  }
  /// The final frames blend into the omitted head. On repeat, the next frame
  /// follows the end of that head. Source footage and the main export stay intact.
  func loopMovie(_ file: URL, to output: URL, at fps: Int, bridge: Double, seconds: Double) throws
    -> Double
  {
    guard rates.contains(fps), seconds.isFinite, (0.6...86400).contains(seconds),
      (0.1...3.0).contains(bridge)
    else { throw Failure("The loop needs at least 0.6 s of picture and a 0.1–3 s blend.") }
    let source = try probe(file)
    guard source.kind == "video" else { throw Failure("Render a movie first.") }
    let rate = Double(fps)
    let count = Int((seconds * rate).rounded())
    let n = min(count / 3, max(2, Int((bridge * rate).rounded())))
    let span = Double(n) / rate
    let offset = Double(count - 2 * n) / rate
    var graph = """
      [0:v]fps=\(fps),settb=1/\(fps),split=2[v0][v1];
      [v0]trim=start_frame=\(n):end_frame=\(count),setpts=PTS-STARTPTS[body];
      [v1]trim=end_frame=\(n),setpts=PTS-STARTPTS[head];
      [body][head]xfade=transition=fade:duration=\(exact(span)):offset=\(exact(offset)),format=yuv420p[v]
      """
    var maps = ["-map", "[v]"]
    if source.audio {
      graph += """
        ;[0:a]aresample=48000,asplit=2[a0][a1];
        [a0]atrim=start=\(exact(span)):end=\(exact(seconds)),asetpts=PTS-STARTPTS[rest];
        [a1]atrim=end=\(exact(span)),asetpts=PTS-STARTPTS[start];
        [rest][start]acrossfade=d=\(exact(span)):c1=tri:c2=tri[a]
        """
      maps += ["-map", "[a]", "-c:a", "aac", "-b:a", "192k"]
    }
    let duration = Double(count - n) / rate
    try exec(
      ff,
      ["-v", "error", "-nostdin", "-i", file.path, "-filter_complex", graph] + maps + [
        "-t", exact(duration), "-c:v", "libx264", "-crf", "17", "-preset", "veryfast", "-movflags",
        "+faststart", output.path,
      ])
    let result = try probe(output)
    guard abs(result.length - duration) < 0.12, result.audio == source.audio else {
      throw Failure("Loop duration or audio changed unexpectedly. Check the master export.")
    }
    return span
  }
}
extension Project {
  func loopCaptions(skipping start: Double) -> String {
    let chosen = visibleCaptions.compactMap { cue -> Cue? in
      guard cue.end > start, cue.start < duration else { return nil }
      return Cue(
        start: max(0, cue.start - start), end: min(cue.end, duration) - start, text: cue.text)
    }
    return LanguageTrack(title: "Loop", entries: chosen).srt
  }
}
