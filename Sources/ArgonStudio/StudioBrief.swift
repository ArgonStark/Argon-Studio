import Foundation

/// A small stable input schema for guided creation. Packages use the full
/// project format, so follow-up edits keep tracks, motion and source timing.
struct StudioBrief: Decodable {
  struct Scene: Decodable {
    var file, plate: String?
    var speaker: LocalNarrator?
    var seconds: Double
    var start: Double?
    var heading, caption, voiceover, grade, motion, transition, label, effect, credit: String?
    var x, y, zoom, sample, effectDelay, effectGain: Double?
    var cropX, cropY, cropZoom, sourceGain: Double?
    var filter: String?
  }
  struct Track: Decodable {
    var file, role: String
    var offset, trim, gain, seconds, fadeIn, fadeOut: Double?
    var license: String?
  }
  var name: String
  var brand, brief, accent, ratio, pointer, design, destination: String?
  var fps: Int?
  var clicks, keepSourceAudio, fit, burn, stretch, duck, backdrop: Bool?
  var captionSize, captionX, captionY, captionWidth: Double?
  var shots: [Scene]
  var tracks: [Track]?

  static let plates: [String: String] = {
    guard let data = try? Data(contentsOf: resources.appendingPathComponent("Plates.json")),
      let entries = try? JSONDecoder().decode([String: String].self, from: data)
    else { return [:] }
    return entries.filter { id, _ in
      id.range(of: #"^[a-z]+-[0-9]{2}$"#, options: .regularExpression) != nil
        && fm.fileExists(atPath: resources.appendingPathComponent("Stills/" + id + ".jpg").path)
    }
  }()

  static func parse(_ data: Data) throws -> Self {
    let brief = try JSONDecoder().decode(Self.self, from: data)
    func verify(_ record: [String: Any], _ names: String, _ path: String) throws {
      let known = Set(names.split(separator: " ").map(String.init))
      if let bad = Set(record.keys).subtracting(known).sorted().first {
        throw Failure(
          "Unknown field in \(path) · \(String(bad.prefix(80))). Check the brief format.")
      }
    }
    if let json = try JSONSerialization.jsonObject(with: data) as? [String: Any] {
      try verify(
        json,
        "name brand brief accent ratio pointer design destination fps clicks keepSourceAudio fit burn stretch duck backdrop captionX captionY captionSize captionWidth shots tracks",
        "brief")
      for (i, item) in (json["shots"] as? [[String: Any]] ?? []).enumerated() {
        try verify(
          item,
          "file plate seconds start heading caption voiceover speaker grade motion transition label effect credit x y zoom sample effectDelay effectGain cropX cropY cropZoom filter sourceGain",
          "shot \(i+1)")
      }
      for (i, item) in (json["tracks"] as? [[String: Any]] ?? []).enumerated() {
        try verify(
          item, "file role offset trim gain seconds fadeIn fadeOut license", "track \(i+1)")
      }
    }
    guard !brief.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
      brief.name.count <= 90,
      (brief.brand?.count ?? 0) <= 90, (brief.brief?.count ?? 0) <= 16000,
      (brief.destination?.count ?? 0) <= 256,
      DrawingRecipe.colorValid(brief.accent ?? "83F0C6"),
      ratios.contains(brief.ratio ?? "9:16"), rates.contains(brief.fps ?? 30),
      ["none", "click", "arrow"].contains(brief.pointer ?? "none"),
      (0...1).contains(brief.captionX ?? 0.5), (0...1).contains(brief.captionY ?? 0.715),
      (0.5...2).contains(brief.captionSize ?? 1),
      (0.25...0.96).contains(brief.captionWidth ?? 0.745),
      StudioCLI.designs.contains(brief.design ?? "cap-quiet"),
      (1...1000).contains(brief.shots.count), (brief.tracks?.count ?? 0) <= 256
    else {
      throw Failure(
        "Check name, brand, accent, ratio, frame rate, caption design, size, position and track counts. Run --studio options."
      )
    }
    return brief
  }

  private func mediaURL(_ name: String, at folder: URL) throws -> URL {
    let media = folder.resolvingSymlinksInPath().appendingPathComponent("Media", isDirectory: true)
    let file = media.appendingPathComponent(name)
    guard name.utf8.count <= 255, !name.isEmpty, !name.hasPrefix("."), !name.contains(".."),
      !name.contains(where: { "/\\:".contains($0) || $0.isNewline || $0.asciiValue == 0 }),
      StudioCLI.formats.contains(file.pathExtension.lowercased()),
      file.resolvingSymlinksInPath().path == file.path,
      try file.resourceValues(forKeys: [.isRegularFileKey]).isRegularFile == true
    else {
      throw Failure(
        "Use one regular media filename inside the adjacent Media folder. Paths, links and URLs are not accepted."
      )
    }
    return file
  }

  func compose(at folder: URL, runner: Runner, temp: URL, voice: String?) throws -> Project {
    var project = Project()
    project.name = name
    project.brandName = brand
    project.brief = brief ?? ""
    project.palette = accent ?? "83F0C6"
    project.ratio = ratio ?? "9:16"
    project.fps = fps ?? 30
    project.destination = destination ?? ""
    project.captionDesign = design
    var sources = [URL: Asset]()
    func source(_ url: URL, credit: String?) throws -> Asset {
      if let item = sources[url] {
        if let credit, !credit.isEmpty, item.credit?.author != credit {
          throw Failure("Put the credit on the first use of a file and keep it consistent.")
        }
        return item
      }
      var item = try runner.probe(url)
      if let credit, !credit.isEmpty {
        guard credit.count <= 4096 else { throw Failure("Credit text too long.") }
        item.credit = MediaCredit(
          title: url.lastPathComponent, author: credit, platform: "", source: "", license: "",
          licenseURL: "", modifications: "")
      }
      sources[url] = item
      return item
    }
    var ideas = [ShotIdea]()
    for (i, scene) in shots.enumerated() {
      let prefix = "Shot \(i+1) · "
      let url: URL
      if let file = scene.file, scene.plate == nil {
        url = try mediaURL(file, at: folder)
      } else if let plate = scene.plate, scene.file == nil, Self.plates[plate] != nil {
        url = resources.appendingPathComponent("Stills/" + plate + ".jpg")
      } else {
        throw Failure(prefix + "choose either a file in Media or an available plate.")
      }
      let a = try source(url, credit: scene.credit)
      let begin = scene.start ?? 0
      let label = (scene.label ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      let focused = scene.x != nil || !label.isEmpty
      guard a.kind != "audio", (0.25...600).contains(scene.seconds), begin >= 0,
        a.kind == "video" ? begin + scene.seconds <= a.length + 0.0005 : begin == 0,
        (scene.caption?.count ?? 0) < 1000, (scene.voiceover?.count ?? 0) <= 4000,
        (scene.heading?.count ?? 0) <= 160, label.count <= 100,
        grades.contains(scene.grade ?? "Original"), motions.contains(scene.motion ?? "Still"),
        cuts.contains(scene.transition ?? "Cut")
      else {
        throw Failure(
          prefix + "check the media type, start, seconds, text, grade, motion and transition.")
      }
      guard (scene.x == nil) == (scene.y == nil),
        (0...1).contains(scene.x ?? 0.5), (0...1).contains(scene.y ?? 0.5),
        (0...1).contains(scene.sample ?? 0.22), (1...8).contains(scene.zoom ?? 2.8),
        focused || (scene.zoom == nil && scene.sample == nil),
        !focused || (scene.motion ?? "Still") == "Still"
      else {
        throw Failure(
          prefix
            + "use x and y between 0 and 1 or a unique label, zoom between 1 and 8 and Still for screen details."
        )
      }
      guard (0...1).contains(scene.cropX ?? 0.5), (0...1).contains(scene.cropY ?? 0.5),
        (1...4).contains(scene.cropZoom ?? 1), (0...3).contains(scene.sourceGain ?? 1),
        effects.contains(scene.filter ?? "Clean"),
        (scene.cropX == nil && scene.cropY == nil && scene.cropZoom == nil)
          || (!focused && fit == false),
        scene.sourceGain == nil || keepSourceAudio != false
      else {
        throw Failure(
          prefix
            + "check the filter and gain. Cropping requires fit set to false on a shot without a screen detail."
        )
      }
      if let effect = scene.effect {
        guard Foley.names.contains(effect), (0...3).contains(scene.effectGain ?? 0.16),
          (0...(scene.seconds - 0.12)).contains(scene.effectDelay ?? 0)
        else {
          throw Failure(prefix + "check effect name, gain and delay.")
        }
      } else if scene.effectDelay != nil || scene.effectGain != nil {
        throw Failure(prefix + "choose an effect first.")
      }
      if !project.media.contains(where: { $0.id == a.id }) { project.media.append(a) }
      ideas.append(
        ShotIdea(
          title: scene.heading ?? "", caption: scene.caption ?? "", keywords: "",
          seconds: scene.seconds,
          grade: scene.grade ?? "Original", camera: scene.motion ?? "Still",
          transition: scene.transition ?? "Cut",
          assetID: a.id, plate: scene.plate, inPoint: begin, voiceover: scene.voiceover,
          focusLabel: label))
    }
    project.storyboard = Storyboard(
      brief: project.brief, title: name, ratio: project.ratio, shots: ideas)
    var cut = try ScreenCut(project: project)
    cut.keepAudio = keepSourceAudio ?? true
    cut.pointer = pointer == "click" ? .click : (pointer == "arrow" ? .arrow : .none)
    cut.addClicks = clicks ?? false
    cut.stretch = stretch ?? true
    for (i, scene) in shots.enumerated() {
      var step = cut.steps[i]
      step.voice = scene.voiceover ?? ""
      step.speaker = scene.speaker
      step.label = ideas[i].focusLabel ?? ""
      step.framed = false
      step.style.heading = scene.heading ?? step.label
      step.sample = scene.sample ?? 0.22
      if let x = scene.x, let y = scene.y {
        step.point(x, y)
      } else if !step.label.isEmpty {
        let screen = try runner.screenRead(step.clip, at: step.time)
        guard step.findUnique(in: screen, ratio: project.ratio) else {
          throw Failure(
            "Shot \(i+1) · no unique screen label. Inspect the source and supply x and y.")
        }
      }
      if let zoom = scene.zoom { step.style.magnification = zoom }
      cut.steps[i] = step
    }
    switch voice {
    case "mixed": cut.speech = .mixed
    case "mac": cut.speech = .mac
    case "piper": cut.speech = .piper
    case "none": cut.speech = .off
    default: cut.speech = cut.voiceCount > 0 ? .plan : .off
    }
    if cut.speech.generates && cut.voiceCount == 0 {
      throw Failure("Add voiceover lines to the shots before requesting narration.")
    }
    var options = VoiceOptions.saved()
    options.externalEffects = false
    var result = try cut.build(project, runner: runner, folder: temp, voice: options) { n, count in
      StudioCLI.log("Preparing shot \(n) of \(count)")
    }
    result.duck = duck ?? true
    result.burn = burn ?? true
    result.fit = fit ?? true
    for (i, scene) in shots.enumerated() {
      result.clips[i].motion = ideas[i].camera
      if let volume = scene.sourceGain { result.clips[i].gain = volume }
      if scene.cropX != nil || scene.cropY != nil || scene.cropZoom != nil || scene.filter != nil {
        result.clips[i].adjustment = Adjustment(
          focusX: scene.cropX ?? 0.5, focusY: scene.cropY ?? 0.5, zoom: scene.cropZoom ?? 1,
          effect: scene.filter ?? "Clean")
      }
      result.storyboard?.shots[i].camera = ideas[i].camera
      if let effect = scene.effect {
        let delay = scene.effectDelay ?? 0
        let cue = SoundCue(
          kind: .effect, shot: result.clips[i].id, delay: delay,
          duration: min(Foley.length(effect), result.clips[i].seconds - delay),
          text: effect, effect: effect, gain: scene.effectGain ?? 0.16)
        try result.applySound(
          cue, produced: runner.prepareSound(cue, options: options, folder: temp))
        result.soundDraft?.append(cue)
        result.storyboard?.shots[i].effect = effect
      }
    }
    if cut.focusedCount == 0 {
      result.position = result.ratio == "9:16" ? 0.715 : 0.84
      result.textCenter = 0.5
    }
    result.backdrop = backdrop ?? false
    if let captionSize { result.subtitleSize = captionSize }
    if let captionY { result.position = captionY }
    if let captionWidth { result.textWidth = captionWidth }
    if let captionX { result.textCenter = captionX }
    for (i, spec) in (tracks ?? []).enumerated() {
      let a = try source(mediaURL(spec.file, at: folder), credit: nil)
      let offset = spec.offset ?? 0
      let trim = spec.trim ?? 0
      let length = spec.seconds ?? min(a.length - trim, result.duration - offset)
      guard a.kind == "audio", a.audio, ["Voice", "Effect", "Music"].contains(spec.role),
        (0...3).contains(spec.gain ?? 1), offset >= 0, trim >= 0, length >= 0.01,
        trim + length <= a.length + 0.001, offset + length <= result.duration + 0.001,
        (0...min(length, 120)).contains(spec.fadeIn ?? 0),
        (0...min(length, 120)).contains(spec.fadeOut ?? 0),
        (spec.license?.count ?? 0) <= 4096
      else {
        throw Failure("Track \(i+1) · check role, audio, gain, offset, trim, fades and duration.")
      }
      let (wave, beats, bpm) = try runner.analyze(a)
      if !result.media.contains(where: { $0.id == a.id }) { result.media.append(a) }
      result.sounds.append(
        Sound(
          asset: a, role: spec.role, offset: offset,
          gain: spec.gain ?? (spec.role == "Music" ? 0.16 : 1), trim: trim,
          license: spec.license ?? "", fadeIn: spec.fadeIn, fadeOut: spec.fadeOut, playFor: length,
          peaks: wave, beats: beats, bpm: bpm))
    }
    return try result.checked()
  }
}
