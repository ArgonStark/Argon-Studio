import Foundation

/// The chat operates on an explicit portable project, never the active GUI
/// document. All writes are staged and published in one new sibling folder.
struct StudioCLI {
  static let skill = resources.appendingPathComponent("argon-studio/SKILL.md")
  static var projectPrompt: String {
    """
    Use Argon Studio to create an editable project video from the files I provide here.
    Read the local skill at \(skill.path)
    The app executable is \(Bundle.main.executableURL?.path ?? "ArgonStudio"). Use its --studio commands.
    Show the result first, explain one useful step, then close with a specific action.
    Use a 15–25 second vertical cut unless I specify otherwise. Keep my product UI and claims accurate.
    Check for private information, then build an editable project, reviewed MP4 and subtitles in a new folder.
    Use local tools. Leave voice lines as cues unless I ask for narration. Use only audio I provide for music.
    """
  }
  static let help = """
    Argon Studio · local project tools
    Run the app executable with --studio and one command
      options
      sample NEW_JOB
      inspect PACKAGE/Project.argon [--text]
      create JOB/brief.json NEW_FOLDER [--voice plan|none|mac|piper|mixed] [--edge N]
      edit PACKAGE/Project.argon NEW_FOLDER --changes FILE [--shot N] [--edge N]
      render PACKAGE/Project.argon NEW_FOLDER --edge N [--voice mac|piper|mixed]
    Use a new folder under an existing directory. The app never edits the input.
    Input media live in Media/ beside the JSON file. Choose an edge of 360, 540,
    720, 1080 or 2160 to include an MP4, poster and review. Voice lines stay as
    cues by default. No connected services are called by this interface.
    """
  static let edges = [360, 540, 720, 1080, 2160]
  static let formats =
    imageTypes + [
      "mov", "mp4", "m4v", "mkv", "webm", "avi", "mpeg", "mpg", "mts", "m2ts", "gif", "wav", "aac",
      "mp3", "aif", "aiff", "m4a", "caf", "flac", "opus", "ogg",
    ]
  static let designs = [
    "cap-quiet", "cap-fa", "cap-dialogue", "cap-access", "cap-box", "cap-inset", "cap-label",
    "cap-note", "cap-outline", "cap-words", "cap-block", "fa-kinetic", "fa-learning", "fa-dialogue",
    "kinetic", "lower-third", "mono", "serif",
  ]
  static func log(_ message: String) {
    FileHandle.standardError.write(Data((message + "\n").utf8))
  }
  static func json(_ object: [String: Any]) throws {
    let bytes = try JSONSerialization.data(
      withJSONObject: object, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
    FileHandle.standardOutput.write(bytes + Data([10]))
  }
  static func run(_ args: [String]) -> Int32 {
    do {
      if args.isEmpty || args == ["help"] || args == ["--help"] {
        print(help)
        return 0
      }
      if args == ["options"] {
        try json([
          "commands": ["sample", "create", "inspect", "edit", "render"], "edges": edges,
          "ratios": ratios, "fps": rates, "grades": grades, "transitions": cuts,
          "plates": StudioBrief.plates, "motions": motions, "filters": effects,
          "foley": Foley.names,
          "captions": designs, "extensions": formats,
          "local": [
            "ffmpeg": LocalTool.ffmpeg.detected != nil,
            "ffprobe": LocalTool.probe.detected != nil, "piper": VoiceOptions.saved().piperReady,
          ],
        ])
        return 0
      }
      try StudioCLI(args).perform()
      return 0
    } catch let problem as DecodingError {
      var path: [CodingKey] = []
      switch problem {
      case .dataCorrupted(let context), .typeMismatch(_, let context),
        .valueNotFound(_, let context):
        path = context.codingPath
      case .keyNotFound(let key, let context): path = context.codingPath + [key]
      @unknown default: break
      }
      let field = path.map(\.stringValue).joined(separator: ".")
      log(
        "Invalid JSON or unsupported document field\(field.isEmpty ? "" : " at "+field). Check the example and data types."
      )
    } catch {
      log("Argon Studio · " + error.localizedDescription)
    }
    return 1
  }

  enum Command: String { case sample, create, inspect, edit, render }
  let command: Command
  var paths = [URL]()
  var flags = [String: String]()
  let runner = Runner()
  var edge: Int? { flags["--edge"].flatMap { Int($0) } }
  init(_ arguments: [String]) throws {
    guard let verb = arguments.first, let selected = Command(rawValue: verb) else {
      throw Failure(Self.help)
    }
    command = selected
    let valid: [String]
    switch selected {
    case .inspect: valid = ["--text"]
    case .create, .render: valid = ["--voice", "--edge"]
    case .sample: valid = []
    case .edit: valid = ["--changes", "--shot", "--edge"]
    }
    var rest = arguments.dropFirst()
    while let word = rest.popFirst() {
      guard !word.isEmpty else { throw Failure("Empty argument.") }
      if word.hasPrefix("--") {
        guard valid.contains(word), flags[word] == nil else {
          throw Failure("Unknown or repeated option. Run --studio help.")
        }
        if word == "--text" {
          flags[word] = "true"
          continue
        }
        guard let value = rest.popFirst(), !value.isEmpty, !value.hasPrefix("--") else {
          throw Failure("Missing value for \(word).")
        }
        flags[word] = value
      } else {
        paths.append(URL(fileURLWithPath: word).standardizedFileURL)
      }
    }
    guard paths.count == (selected == .sample || selected == .inspect ? 1 : 2),
      command != .render || edge != nil, command != .edit || flags["--changes"] != nil
    else { throw Failure(Self.help) }
    if flags["--edge"] != nil && !Self.edges.contains(edge ?? 0) {
      throw Failure("Choose an edge of 360, 540, 720, 1080 or 2160 pixels.")
    }
    if let choice = flags["--voice"],
      !(selected == .render
        ? ["mac", "piper", "mixed"] : ["plan", "none", "mac", "piper", "mixed"]).contains(choice)
    {
      throw Failure("Unsupported voice option. Run --studio help.")
    }
  }
  private func read(_ url: URL, limit: Int) throws -> Data {
    let info = try url.resourceValues(forKeys: [
      .fileSizeKey, .isRegularFileKey, .isSymbolicLinkKey,
    ])
    guard info.isRegularFile == true, info.isSymbolicLink != true, let size = info.fileSize,
      size > 0, size <= limit
    else { throw Failure("Use a regular non-empty file up to \(limit) bytes.") }
    return try Data(contentsOf: url)
  }

  private func perform() throws {
    if command == .inspect {
      let project = try load(paths[0])
      try Self.json(describe(project, includeText: flags["--text"] != nil))
      return
    }
    guard let destination = paths.last, !fm.fileExists(atPath: destination.path),
      (try? fm.destinationOfSymbolicLink(atPath: destination.path)) == nil
    else { throw Failure("Choose a new output folder. Nothing was replaced.") }
    let stage = destination.deletingLastPathComponent().appendingPathComponent(
      ".argon-" + UUID().uuidString, isDirectory: true)
    try fm.createDirectory(
      at: stage, withIntermediateDirectories: false, attributes: [.posixPermissions: 0o700])
    defer { try? fm.removeItem(at: stage) }
    var report = [String: Any]()
    if command == .sample {
      let media = stage.appendingPathComponent("Media")
      try makeDir(media)
      for name in ["guide.jpg", "continuity.jpg"] {
        try fm.copyItem(
          at: resources.appendingPathComponent("Tutorial/" + name),
          to: media.appendingPathComponent(name))
      }
      try fm.copyItem(
        at: resources.appendingPathComponent("Tutorial/brief.json"),
        to: stage.appendingPathComponent("brief.json"))
      report = ["brief": "brief.json", "media": 2]
    } else {
      let temp = try tempDir()
      defer { try? fm.removeItem(at: temp) }
      var project: Project
      if command == .create {
        let input = try read(paths[0], limit: 2_000_000)
        let job = try StudioBrief.parse(input)
        project = try job.compose(
          at: paths[0].deletingLastPathComponent(), runner: runner, temp: temp,
          voice: flags["--voice"])
      } else {
        project = try load(paths[0])
        if command == .edit, let filename = flags["--changes"] {
          let data = try read(URL(fileURLWithPath: filename), limit: 8192)
          guard let changes = String(data: data, encoding: .utf8),
            let shot = Int(flags["--shot"] ?? "1"), shot > 0, shot <= project.clips.count
          else { throw Failure("Choose a valid shot number and a UTF-8 changes file.") }
          let plan = try Plan.local(changes, project: project, selection: shot - 1)
          project = try plan.apply(project).checked()
          try plan.summary.write(
            to: stage.appendingPathComponent("Changes.txt"), atomically: true, encoding: .utf8)
        }
        if let voice = flags["--voice"] { try narrate(&project, voice: voice, folder: temp) }
      }
      report = try deliver(project, stage: stage)
    }
    try fm.moveItem(at: stage, to: destination)
    try Self.json(report)
  }

  private func load(_ file: URL) throws -> Project {
    guard file.pathExtension.lowercased() == "argon",
      try file.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink != true
    else { throw Failure("Use a portable Project.argon file.") }
    let p = try Project.loadFile(file, portableOnly: true).0
    let assets =
      p.media + p.clips.map(\.asset) + p.sounds.map(\.asset) + p.layers.compactMap(\.asset)
    var known = Set<String>()
    for a in assets where known.insert(a.path).inserted {
      guard Self.formats.contains(a.url.pathExtension.lowercased()),
        fm.fileExists(atPath: a.url.path)
      else { throw Failure("Missing or unsupported file in the package. Re-export it with media.") }
    }
    return p
  }
  private func narrate(_ project: inout Project, voice: String, folder: URL) throws {
    var options = VoiceOptions.saved()
    options.service = voice == "piper" ? .piper : .native
    options.externalEffects = false
    let present = Set(project.sounds.compactMap(\.generatedCue))
    var lines = (project.soundDraft ?? []).filter {
      $0.enabled && $0.kind == .speech && !present.contains($0.id)
    }
    guard !lines.isEmpty else {
      throw Failure("No unvoiced speech cues. Existing audio was preserved.")
    }
    for i in lines.indices {
      if voice == "mixed" {
        guard let speaker = lines[i].speaker ?? LocalNarrator.suggested(lines[i].text) else {
          throw Failure("Voice line \(i+1) · choose Mac or Piper for mixed-script text.")
        }
        lines[i].speaker = speaker
      } else {
        lines[i].speaker = voice == "piper" ? .piper : .mac
      }
      if let index = project.soundDraft?.firstIndex(where: { $0.id == lines[i].id }) {
        project.soundDraft?[index].speaker = lines[i].speaker
      }
    }
    _ = try options.review(lines, in: project, connected: [])
    for (i, line) in lines.enumerated() {
      Self.log("Narration \(i+1) of \(lines.count)")
      let track = try runner.prepareSound(line, options: options, folder: folder)
      try project.applySound(line, produced: track)
    }
    _ = try project.checked()
  }
  private func describe(_ p: Project, includeText: Bool = false) -> [String: Any] {
    let clips: [[String: Any]] = p.clips.enumerated().map { i, clip in
      var info: [String: Any] = [
        "shot": i + 1, "seconds": clip.seconds, "sourceStart": clip.start,
        "kind": clip.asset.kind, "motion": clip.motion, "grade": clip.grade,
        "transition": clip.transition,
        "speed": clip.speed, "sourceAudio": clip.asset.audio && clip.gain > 0,
        "focus": clip.detail != nil,
      ]
      if includeText {
        info["caption"] = clip.caption
        info["heading"] = clip.detail?.heading
        let speech = (p.soundDraft ?? []).filter {
          $0.shot == clip.id && $0.kind == .speech && $0.enabled
        }
        info["speakers"] = speech.map { $0.speaker?.rawValue ?? "default" }
        info["voiceover"] = speech.map(\.text)
      }
      return info
    }
    let present = Set(p.sounds.compactMap(\.generatedCue))
    let pending = (p.soundDraft ?? []).filter {
      $0.kind == .speech && $0.enabled && !present.contains($0.id)
    }.count
    let warnings = p.captionNotes + p.soundWarnings + p.artworkWarnings + p.musicIssues
    var report: [String: Any] = [
      "shots": clips, "seconds": p.duration, "fps": p.fps, "ratio": p.ratio,
      "captions": p.visibleCaptions.count, "burn": p.burn, "overlays": p.layers.count,
      "voice": p.sounds.filter { $0.role == "Voice" }.count,
      "effect": p.sounds.filter { $0.role == "Effect" }.count,
      "music": p.sounds.filter { $0.role == "Music" }.count, "pendingSpeech": pending,
      "warningCount": warnings.count,
    ]
    if includeText {
      report["name"] = p.name
      report["warnings"] = warnings
      report["subtitles"] = p.visibleCaptions.map {
        ["start": $0.start, "end": $0.end, "text": $0.text] as [String: Any]
      }
    }
    return report
  }
  private func deliver(_ project: Project, stage: URL) throws -> [String: Any] {
    try project.package(at: stage)
    let copy = try load(stage.appendingPathComponent("Project.argon"))
    var report = describe(copy)
    report["project"] = "Project.argon"
    let subtitles = copy.srt()
    if !subtitles.isEmpty {
      try subtitles.write(
        to: stage.appendingPathComponent("Captions.srt"), atomically: true, encoding: .utf8)
      report["subtitles"] = "Captions.srt"
    }
    let warnings = copy.captionNotes + copy.soundWarnings + copy.artworkWarnings + copy.musicIssues
    var notes = warnings
    if let edge {
      let movie = stage.appendingPathComponent("Movie.mp4")
      try runner.render(copy, to: movie, edge: edge) { Self.log($0) }
      let out = try runner.probe(movie)
      let (w, h) = dimensions(copy.ratio, edge)
      guard out.kind == "video", abs(out.length - copy.duration) <= 0.1 + 1 / Double(copy.fps)
      else { throw Failure("The rendered duration differs from the timeline. Check the cut.") }
      let review = try runner.review(out, project: copy)
      notes = [review] + copy.soundWarnings + copy.artworkWarnings
      let poster = try runner.exec(
        ff,
        [
          "-v", "error", "-nostdin", "-ss", exact(min(copy.clips[0].seconds * 0.5, 1.0)), "-i",
          movie.path, "-frames:v", "1", "-q:v", "2", "-f", "image2pipe", "-vcodec", "mjpeg", "-",
        ])
      guard poster.count > 100 else { throw Failure("Could not decode the cover frame.") }
      try poster.write(to: stage.appendingPathComponent("Poster.jpg"))
      report["movie"] =
        ["path": "Movie.mp4", "width": w, "height": h, "seconds": out.length, "audio": out.audio]
        as [String: Any]
      report["poster"] = "Poster.jpg"
    }
    if !notes.isEmpty {
      try (notes.joined(separator: "\n") + "\n").write(
        to: stage.appendingPathComponent("Review.txt"), atomically: true, encoding: .utf8)
      report["review"] = "Review.txt"
    }
    try write(
      StudioReceipt(
        project: copy.name, shots: copy.clips.count, seconds: copy.duration, ratio: copy.ratio,
        fps: copy.fps, edge: edge), to: stage.appendingPathComponent("Summary.json"))
    return report
  }
}

private struct StudioReceipt: Encodable {
  var project: String
  var shots: Int
  var seconds: Double
  var ratio: String
  var fps: Int
  var edge: Int?
}
