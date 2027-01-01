import AppKit
import Foundation

final class Runner: @unchecked Sendable {
  let lock = NSLock()
  var proc: Process?
  var stopped = false
  func cancel() {
    lock.lock()
    defer { lock.unlock() }
    stopped = true
    if proc?.isRunning == true { proc?.terminate() }
  }
  @discardableResult func exec(
    _ tool: String, _ args: [String], dir: URL? = nil, input: URL? = nil,
    limit: TimeInterval = 1800, readLog: Bool = false
  ) throws -> Data {
    guard fm.isExecutableFile(atPath: tool) else {
      throw Failure("Missing executable \(tool). Choose its path in Production desk → Engines.")
    }
    let p = Process()
    let pipe = Pipe()
    let log = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    fm.createFile(atPath: log.path, contents: nil)
    let err = try FileHandle(forWritingTo: log)
    defer {
      try? err.close()
      try? fm.removeItem(at: log)
    }
    if tool.hasSuffix("/remotion") {
      var env = ProcessInfo.processInfo.environment
      let node = URL(fileURLWithPath: LocalTool.node.path).deletingLastPathComponent().path
      env["PATH"] = ([node, "/opt/homebrew/bin", "/usr/local/bin", "/usr/bin", "/bin"]).joined(
        separator: ":")
      p.environment = env
    }
    p.executableURL = URL(fileURLWithPath: tool)
    p.arguments = args
    p.standardOutput = pipe
    p.standardError = err
    p.currentDirectoryURL = dir
    p.standardInput = try input.map { try FileHandle(forReadingFrom: $0) } ?? FileHandle.nullDevice
    lock.lock()
    if stopped {
      lock.unlock()
      throw CancellationError()
    }
    do { try p.run() } catch {
      lock.unlock()
      throw error
    }
    proc = p
    lock.unlock()
    let timeout = DispatchWorkItem { if p.isRunning { p.terminate() } }
    DispatchQueue.global().asyncAfter(deadline: .now() + limit, execute: timeout)
    let result = pipe.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    timeout.cancel()
    lock.lock()
    proc = nil
    let cancelled = stopped
    lock.unlock()
    if cancelled { throw CancellationError() }
    guard p.terminationStatus == 0 else {
      let msg =
        tool == codex
        ? "Codex could not complete the edit. Check CLI sign-in and connectivity."
        : String(decoding: (try Data(contentsOf: log)).suffix(1450), as: UTF8.self)
      throw Failure(msg.isEmpty ? "Media processing failed." : msg)
    }
    return readLog ? try Data(contentsOf: log) : result
  }
  func probe(_ url: URL) throws -> Asset {
    let data = try exec(
      ffprobe,
      [
        "-v", "error", "-protocol_whitelist", "file,pipe", "-show_entries",
        "stream=codec_type,width,height,display_aspect_ratio:stream_disposition=attached_pic:stream_side_data=rotation:format=duration",
        "-of", "json",
        url.path,
      ], limit: 30)
    let json = try JSONSerialization.jsonObject(with: data) as? [String: Any]
    let streams = json?["streams"] as? [[String: Any]] ?? []
    let picture = streams.first {
      ($0["codec_type"] as? String) == "video"
        && ($0["disposition"] as? [String: Int])?["attached_pic"] != 1
    }
    let video = picture != nil
    var aspect: Double?
    if let track = picture, let w = track["width"] as? Int, let h = track["height"] as? Int, w > 0,
      h > 0
    {
      var a = Double(w) / Double(h)
      if let dar = track["display_aspect_ratio"] as? String {
        let parts = dar.split(separator: ":").compactMap { Double($0) }
        if parts.count == 2, parts[0] > 0, parts[1] > 0 { a = parts[0] / parts[1] }
      }
      let side = track["side_data_list"] as? [[String: Any]] ?? []
      if let rotation = side.compactMap({ $0["rotation"] as? Int }).first, rotation % 180 != 0 {
        a = 1 / a
      }
      if (0.001...1000).contains(a) { aspect = a }
    }
    let audio = streams.contains { ($0["codec_type"] as? String) == "audio" }
    let image = video && imageTypes.contains(url.pathExtension.lowercased())
    let duration = Double((json?["format"] as? [String: Any])?["duration"] as? String ?? "") ?? 0
    guard image || ((video || audio) && duration.isFinite && duration >= 0.05 && duration < 86400)
    else { throw Failure("Unsupported media or unknown duration for \(url.lastPathComponent)") }
    return Asset(
      path: url.path, kind: image ? "image" : video ? "video" : "audio",
      length: image ? 5 : duration, audio: audio, displayAspect: aspect)
  }
  func extractAudio(_ clip: Clip, to out: URL) throws {
    try exec(
      ff,
      [
        "-v", "error", "-nostdin", "-ss", exact(clip.start), "-t",
        exact(clip.elapsedSource(clip.seconds)), "-i", clip.asset.url.path, "-map_metadata", "-1",
        "-vn", "-ac", "1", "-ar", "16000", "-b:a", "64k", out.path,
      ])
  }
  func inputFrame(_ asset: Asset, portrait: Bool) throws -> Data {
    guard asset.kind == "image" else { throw Failure("Select a still image first.") }
    let frame = portrait ? "720:1280" : "1280:720"
    return try exec(
      ff,
      [
        "-v", "error", "-nostdin", "-i", asset.url.path, "-map_metadata", "-1", "-vf",
        "scale=\(frame):force_original_aspect_ratio=increase,crop=\(frame)", "-frames:v", "1",
        "-q:v", "2", "-f", "image2pipe", "-vcodec", "mjpeg", "-",
      ])
  }
}
extension Runner {
  func render(
    _ project: Project, to url: URL, edge: Int = 720, previewSource: Project? = nil,
    previewSkip: Double = 0,
    progress: (String) -> Void = { _ in }
  ) throws {
    let p = try project.checked()
    let originalClips = Dictionary(
      (previewSource?.clips ?? []).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    let originalSounds = Dictionary(
      (previewSource?.sounds ?? []).map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    guard !p.clips.isEmpty else { throw Failure("Add a shot first.") }
    let dir = try tempDir()
    defer { try? fm.removeItem(at: dir) }
    let (w, h) = dimensions(p.ratio, edge)
    let fps = p.fps
    let rate = Double(fps)
    let pipeline = ImagePipeline(directory: dir, w: w, h: h, fps: fps)
    let frames = max(1, Int((p.duration * rate).rounded()))
    var index = 0
    var inputs = [String]()
    var filters = [String]()
    var audio = [String]()
    var last = ""
    var time = 0.0
    var previousFrames = 0
    let positions = MediaCore.offsets(p.clips.map(\.seconds))
    for (i, c) in p.clips.enumerated() {
      progress("Preparing shot \(i+1) of \(p.clips.count)")
      let isPhoto = c.asset.kind == "image"
      let stopFrames = Int((positions[i + 1] * Double(fps)).rounded())
      let n = max(1, stopFrames - previousFrames)
      let d = Double(n) / rate
      let v = index
      index += 1
      if !isPhoto {
        inputs += ["-ss", number(c.start), "-t", number(c.seconds * c.meanSpeed + 0.1)]
      }
      inputs += ["-threads", "2", "-protocol_whitelist", "file,pipe", "-i", c.asset.url.path]
      var chain = "[\(v):v:0]settb=AVTB,setpts='\(c.playbackPTS)',"
      if !isPhoto { chain += "fps=\(fps),tpad=stop_mode=clone:stop_duration=1," }
      if let style = c.detail {
        let layout = ProductStage(w, h)
        let sheet = dir.appendingPathComponent("Product-\(i).png")
        let place = previewSource?.clips.firstIndex(where: { $0.id == c.id }) ?? i
        try layout.plate(
          style, index: place, count: previewSource?.clips.count ?? p.clips.count, to: sheet)
        inputs += ["-loop", "1", "-framerate", String(fps), "-t", exact(d), "-i", sheet.path]
        chain += layout.filters(
          style, shot: i, plate: index, transform: c.tone, photo: isPhoto, frames: n, fps: fps)
        index += 1
      } else {
        chain += pipeline.frame(c.tone, fit: p.fit) + ",setsar=1,format=yuv444p,"
        // A preview ending partway through a move must keep the speed of the full shot.
        var motionFrames: Int?
        if let original = originalClips[c.id], original.seconds > c.seconds {
          motionFrames = Int((original.seconds * rate).rounded())
        }
        chain +=
          pipeline.camera(
            c, frames: n, motionFrames: motionFrames,
            motionOffset: i == 0 ? Int((previewSkip * rate).rounded()) : 0) + ","
      }
      chain += try pipeline.color(c, shot: i)
      chain += ",trim=end_frame=\(n),settb=1/\(fps),setpts=N"
      if c.transition == "Fade" || c.transition == "White flash" {
        chain += ",fade=in:0:\(max(1,min(10,n/2))):color=\(c.transition=="Fade" ? "black":"white")"
      }
      chain += ",format=yuv420p,setsar=1,fps=\(fps),settb=1/\(fps),setpts=N[v\(i)]"
      filters.append(chain)
      if i == 0 {
        last = "[v0]"
      } else {
        if let tx = cutFilters[c.transition],
          n >= 4
        {
          let extra = min(10, n - 1)
          filters.append(
            "\(last)fps=\(fps),tpad=stop_mode=clone:stop=\(extra)[pad\(i)];[pad\(i)][v\(i)]xfade=transition=\(tx):duration=\(number(Double(extra)/rate)):offset=\(number(Double(previousFrames)/rate)),settb=1/\(fps),setpts=N[j\(i)]"
          )
        } else {
          filters.append("\(last)[v\(i)]concat=n=2:v=1:a=0,settb=1/\(fps),setpts=N[j\(i)]")
        }
        last = "[j\(i)]"
      }
      if c.asset.audio && c.gain > 0 {
        filters.append(c.audioFilter(input: v, shot: i, at: time, duration: d))
        audio.append("[a\(i)]")
      }
      previousFrames = stopFrames
      time += c.seconds
    }
    let captions = p.captionFrames()
    if p.burn && !captions.isEmpty {
      progress("Rendering timed captions")
      let sheet = dir.appendingPathComponent("subtitles.ffconcat")
      let blank = dir.appendingPathComponent("blank.png")
      var blankStyle = p
      blankStyle.backdrop = false
      blankStyle.captionDesign = nil
      try overlay(" ", blankStyle, w, h, to: blank)
      var script = "ffconcat version 1.0\n"
      var cursor = 0
      func add(_ name: String, _ count: Int) {
        guard count > 0 else { return }
        script += "file '\(name)'\noption framerate \(fps)\nduration \(exact(Double(count)/rate))\n"
      }
      let list = captions
      for (i, cue) in list.enumerated() {
        let a = max(cursor, Int((cue.start * rate).rounded()))
        let b = min(frames, Int((cue.end * rate).rounded()))
        guard a < b else { continue }
        add("blank.png", a - cursor)
        let file = "cc\(i).png"
        try autoreleasepool {
          try overlay(
            cue.text, p, w, h, to: dir.appendingPathComponent(file), highlight: cue.highlight,
            index: cue.index)
        }
        add(file, b - a)
        cursor = b
      }
      add("blank.png", frames - cursor)
      script += "file 'blank.png'\noption framerate \(fps)\n"
      try script.write(to: sheet, atomically: true, encoding: .utf8)
      inputs += ["-f", "concat", "-safe", "0", "-i", sheet.path]
      filters.append("\(last)[\(index):v]overlay=eof_action=pass[captioned]")
      last = "[captioned]"
      index += 1
    }
    for (i, layer) in p.layers.enumerated()
    where layer.visible && layer.start < p.duration && (layer.asset != nil || !layer.text.isEmpty) {
      var target: InkPoint?
      if let pin = layer.marker {
        guard let clip = p.clips.first(where: { $0.id == pin.shot }), clip.detail != nil else {
          continue
        }
        target = ProductStage(w, h).point(for: clip)
      }
      let length = exact(max(0.001, layer.duration))
      let skip = layer.timeOrigin ?? 0
      let span = layer.originalDuration ?? layer.duration
      let fullText = layer.asset == nil
      if let asset = layer.asset {
        if asset.kind == "image" { inputs += ["-loop", "1", "-framerate", String(fps)] }
        if asset.kind == "video" && skip > 0 { inputs += ["-ss", exact(skip)] }
        inputs += ["-t", length, "-protocol_whitelist", "file,pipe", "-i", asset.url.path]
      } else {
        var style = p
        style.position = 0.5
        style.subtitleX = nil
        style.subtitleWidth = nil
        style.captionDesign = layer.design
        style.backdrop = layer.design != nil
        style.subtitleSize = layer.size * 4
        let u = dir.appendingPathComponent("layer-\(i).png")
        try overlay(layer.text, style, w, h, to: u)
        inputs += ["-loop", "1", "-framerate", String(fps), "-t", length, "-i", u.path]
      }
      let baseWidth =
        layer.artwork != nil
        ? Int(Double(min(w, h)) * min(1, layer.asset?.displayAspect ?? 1))
        : layer.marker == nil ? w : min(w, h)
      let width = fullText ? w : max(2, Int(Double(baseWidth) * layer.size) / 2 * 2)
      var effect =
        "[\(index):v:0]fps=\(fps),"
        + (try layer.transformFilters(width: width, layer: i, fps: fps, directory: dir))
      if layer.fade {
        let f = min(0.3, span * 0.25)
        effect +=
          ",setpts=PTS+\(exact(skip))/TB,fade=in:st=0:d=\(exact(f)):alpha=1,fade=out:st=\(exact(span-f)):d=\(exact(f)):alpha=1"
      }
      effect += layer.scaleFilter
      let start = number(layer.start)
      let end = number(layer.start + layer.duration)
      var x = layer.positionExpression(horizontal: true)
      var y = layer.positionExpression(horizontal: false)
      if let pin = layer.marker, let goal = target {
        x += "+W*(\(exact(goal.x - 0.5)))-w*(\(exact(pin.point.x - 0.5)))"
        y += "+H*(\(exact(goal.y - 0.5)))-h*(\(exact(pin.point.y - 0.5)))"
      }
      filters.append(
        effect
          + ",setpts=PTS-STARTPTS+\(start)/TB[fg\(i)];\(last)[fg\(i)]overlay=x='\(x)':y='\(y)':enable='between(t,\(start),\(end))':eof_action=pass:repeatlast=0[over\(i)]"
      )
      last = "[over\(i)]"
      index += 1
    }
    for (i, s) in p.sounds.enumerated() where s.offset < p.duration && s.gain > 0 && s.length > 0 {
      inputs += [
        "-ss", number(s.trim), "-t", exact(min(s.length, p.duration - s.offset)),
        "-protocol_whitelist", "file,pipe", "-i", s.asset.url.path,
      ]
      var dynamics = s.denoise ? "afftdn=nr=12:nf=-40," : ""
      let original = originalSounds[s.id] ?? s
      let length = min(original.length, (previewSource?.duration ?? p.duration) - original.offset)
      let skip = max(0, s.trim - original.trim)
      if skip > 0 { dynamics += "asetpts=PTS+\(exact(skip))/TB," }
      if let ease = s.fadeIn, ease > 0 {
        dynamics += "afade=t=in:st=0:d=\(exact(min(length,ease))),"
      }
      if let ease = s.fadeOut, ease > 0 {
        dynamics += "afade=t=out:st=\(exact(max(0,length-ease))):d=\(exact(min(length,ease))),"
      }
      if skip > 0 { dynamics += "asetpts=PTS-STARTPTS," }
      if p.duck && s.role == "Music" {
        let ranges = p.sounds.filter { $0.role == "Voice" && $0.gain > 0 }.map {
          "between(t,\(number($0.offset-s.offset)),\(number($0.offset+$0.length-s.offset)))"
        }
        if !ranges.isEmpty { dynamics += "volume=0.28:enable='\(ranges.joined(separator:"+"))'," }
      }
      filters.append(
        "[\(index):a:0]aresample=48000,asetpts=PTS-STARTPTS,\(dynamics)volume=\(number(s.gain)),adelay=\(Int(s.offset*1000)):all=1[s\(i)]"
      )
      audio.append("[s\(i)]")
      index += 1
    }
    var args = ["-map", last]
    if !audio.isEmpty {
      filters.append(
        audio.joined()
          + "amix=inputs=\(audio.count):normalize=0:duration=longest,alimiter=limit=0.94:latency=1,apad,atrim=duration=\(number(p.duration))[mix]"
      )
      args += ["-map", "[mix]", "-c:a", "aac", "-b:a", "192k", "-ar", "48000", "-ac", "2"]
    }
    let graph = dir.appendingPathComponent("graph")
    try filters.joined(separator: ";\n").write(to: graph, atomically: true, encoding: .utf8)
    progress("Rendering \(w) × \(h) · \(clock(p.duration))")
    let staging = dir.appendingPathComponent("movie.mp4")
    let codec =
      p.hardware && edge >= 720
      ? ["-c:v", "h264_videotoolbox", "-b:v", edge > 1080 ? "42M" : "14M", "-allow_sw", "1"]
      : [
        "-c:v", "libx264", "-preset", edge <= 540 ? "ultrafast" : "veryfast", "-crf",
        edge <= 540 ? "22" : "18",
      ]
    try exec(
      ff,
      ["-v", "error", "-nostdin", "-filter_complex_threads", "4"] + inputs + [
        "-/filter_complex", graph.path,
      ] + args + ["-t", number(Double(frames) / rate)] + codec + [
        "-pix_fmt", "yuv420p", "-r", String(fps), "-movflags", "+faststart", staging.path,
      ], dir: dir)
    let actual = try probe(staging)
    guard abs(actual.length - p.duration) < 0.2 else {
      throw Failure("Rendered length differs from the timeline. Check source media and trims.")
    }
    if fm.fileExists(atPath: url.path) {
      _ = try fm.replaceItemAt(url, withItemAt: staging)
    } else {
      try fm.moveItem(at: staging, to: url)
    }
  }
}
