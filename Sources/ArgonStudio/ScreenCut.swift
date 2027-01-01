import Foundation

/// Editable, temporary decisions for a walkthrough built from the user's
/// actual sources. No OCR strings are copied into the narration or headings.
struct ScreenStep: Identifiable {
  var idea: ShotIdea
  var clip: Clip
  var style: ScreenDetail
  var label: String
  var voice: String
  var framed: Bool
  var confirmed: Bool
  var sample = 0.22
  var speaker: LocalNarrator?
  var resolvedSpeaker: LocalNarrator? { speaker ?? LocalNarrator.suggested(voice) }
  var id: UUID { idea.id }
  var needsPoint: Bool { framed && !confirmed }
  var time: Double {
    guard clip.asset.kind == "video" else { return 0 }
    return min(
      max(0, clip.asset.length - 0.05), clip.start + clip.elapsedSource(clip.seconds * sample))
  }
  var delay: Double {
    min(
      clip.seconds * 0.7, clip.asset.kind == "image" ? 0.48 : max(0, clip.seconds * sample - 0.14))
  }

  mutating func use(_ hit: ControlLabel, in frame: ScreenRead, ratio: String) {
    let (w, h) = dimensions(ratio, 1080)
    style = hit.focus(style, stage: ProductStage(w, h), aspect: frame.aspect)
    confirmed = true
    framed = true
  }
  mutating func point(_ x: Double, _ y: Double) {
    style.x = min(1, max(0, x))
    style.y = min(1, max(0, y))
    framed = true
    confirmed = true
  }
  mutating func findUnique(in frame: ScreenRead, ratio: String) -> Bool {
    let found = ControlLabel.matches(frame.labels, for: label, whole: true)
    guard found.count == 1, let match = found.first else { return false }
    use(match, in: frame, ratio: ratio)
    return true
  }
}

struct ScreenCut {
  enum Speech: String, CaseIterable, Identifiable {
    case off = "No narration"
    case plan = "Prepare voice cues"
    case mac = "Mac voice"
    case piper = "Piper"
    case mixed = "Mac + Piper"
    var id: String { rawValue }
    var generates: Bool { self == .mac || self == .piper || self == .mixed }
  }
  enum Pointer: String, CaseIterable, Identifiable {
    case none = "None"
    case click = "Click pulse"
    case arrow = "Arrow"
    var id: String { rawValue }
  }
  var steps: [ScreenStep]
  var name: String
  var ratio: String
  var brand: String
  var speech = Speech.off
  var pointer = Pointer.click
  var keepAudio = true
  var addClicks = false
  var stretch = true
  var focusedCount: Int { steps.filter { $0.confirmed && $0.framed }.count }
  var unresolved: Int { steps.filter(\.needsPoint).count }
  var voiceCount: Int {
    steps.filter { !$0.voice.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }.count
  }
  var needsPiper: Bool {
    speech == .piper
      || (speech == .mixed && steps.contains { !$0.voice.isEmpty && $0.resolvedSpeaker == .piper })
  }
  var unclearLine: Int? {
    speech == .mixed
      ? steps.firstIndex {
        !$0.voice.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
          && $0.resolvedSpeaker == nil
      } : nil
  }
  var hasSound: Bool { steps.contains { $0.clip.asset.audio } }
  var pending: [Int] { steps.indices.filter { steps[$0].needsPoint && !steps[$0].label.isEmpty } }

  init(project p: Project) throws {
    guard let board = p.storyboard, board.valid else {
      throw Failure("Check the storyboard first.")
    }
    let available = Dictionary(
      p.media.filter { $0.kind != "audio" }.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
    let accent =
      p.palette.split(whereSeparator: { $0.isWhitespace || $0 == "#" || $0 == "," })
      .first(where: { DrawingRecipe.colorValid(String($0)) }).map(String.init) ?? "83F0C6"
    name = String(board.title.prefix(90))
    brand = String((p.brandName ?? "").prefix(90))
    ratio = board.ratio
    steps = try board.shots.enumerated().map { n, idea in
      guard let id = idea.assetID, let asset = available[id] else {
        throw Failure("Link an image or recording for shot \(n+1) before making a screen cut.")
      }
      let start = asset.kind == "image" ? 0 : idea.inPoint ?? 0
      let length = asset.kind == "image" ? idea.seconds : min(idea.seconds, asset.length - start)
      guard length >= 0.25 else {
        throw Failure("Choose an earlier starting point for shot \(n+1).")
      }
      let clip = Clip(
        asset: asset, start: start, seconds: length, caption: idea.caption,
        grade: idea.grade, transition: idea.transition)
      var label = (idea.focusLabel ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
      if label.isEmpty {
        label = ControlLabel.quoted(idea.caption) ?? ControlLabel.quoted(idea.title) ?? ""
      }
      var heading = idea.title
      if heading == idea.caption || heading.count > 58 || heading.isEmpty {
        heading = label.isEmpty ? "Step \(n+1)" : label
      }
      let detail = idea.screen ?? ScreenDetail(heading: String(heading.prefix(90)), accent: accent)
      let voice = idea.voiceover.flatMap { $0.isEmpty ? nil : $0 } ?? idea.caption
      return ScreenStep(
        idea: idea, clip: clip, style: detail, label: label, voice: voice,
        framed: idea.screen != nil || !label.isEmpty, confirmed: idea.screen != nil)
    }
    if board.shots.contains(where: { !($0.voiceover ?? "").isEmpty }) {
      speech = .plan
      for i in steps.indices where (steps[i].idea.voiceover ?? "").isEmpty { steps[i].voice = "" }
    }
    if board.shots.contains(where: {
      ["soft tap", "key press"].contains($0.effect?.lowercased() ?? "")
    }) {
      addClicks = true
    }
  }

  func build(
    _ project: Project, runner: Runner, folder: URL, voice: VoiceOptions,
    progress: @escaping (Int, Int) -> Void = { _, _ in }
  ) throws -> Project {
    guard let original = project.storyboard, original.shots == steps.map(\.idea),
      !steps.isEmpty, ratios.contains(ratio), brand.count <= 90,
      !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
      steps.allSatisfy({
        $0.style.valid && $0.label.count <= 100 && $0.voice.count <= 4000 && !$0.needsPoint
      }),
      speech == .off || voiceCount > 0
    else {
      throw Failure("Check the project name, focus points, headings and voice lines.")
    }
    if let unclearLine {
      throw Failure("Shot \(unclearLine+1) · set a speaker for mixed-script text or numbers.")
    }
    if needsPiper && !voice.piperReady {
      throw Failure("Choose a Piper executable and a voice model in Sound studio first.")
    }
    var settings = voice
    settings.service = speech == .piper ? .piper : .native
    settings.externalEffects = false
    var q = project.asKit
    q.name = String(name.prefix(110))
    q.brandName = brand.isEmpty ? nil : brand
    q.episode = project.episode
    q.fps = project.fps
    q.ratio = ratio
    q.fit = true
    q.brief = original.brief
    q.position = ratio == "9:16" ? 0.721 : 0.881
    q.textCenter = ratio == "9:16" ? 0.435 : 0.5
    q.textWidth = ratio == "9:16" ? 0.745 : 0.84
    q.subtitleSize = 0.84
    q.captionDesign =
      project.captionDesign
      ?? (steps.contains(where: {
        $0.clip.caption.range(of: #"[\u0600-\u06FF]"#, options: .regularExpression) != nil
      }) ? "cap-fa" : "cap-quiet")
    var board = [ShotIdea]()
    var draft = [SoundCue]()
    let (width, height) = dimensions(q.ratio, 1080)
    let stage = ProductStage(width, height)
    var sources = Set(q.media.map(\.id))
    for (n, item) in steps.enumerated() {
      try Task.checkCancellation()
      progress(n + 1, steps.count)
      var shot = item.clip
      var idea = item.idea
      if !keepAudio { shot.gain = 0 }
      if sources.insert(shot.asset.id).inserted { q.media.append(shot.asset) }
      var detail = item.style
      detail.brand = brand
      shot.detail = item.framed ? detail : nil
      idea.screen = shot.detail
      idea.focusLabel = item.framed && !item.label.isEmpty ? item.label : nil
      idea.caption = shot.caption
      idea.voiceover = nil
      idea.effect = nil
      let line = item.voice.trimmingCharacters(in: .whitespacesAndNewlines)
      var spoken: (SoundCue, Sound?)?
      if !line.isEmpty && speech != .off {
        let delay = min(0.18, shot.seconds * 0.1)
        var cue = SoundCue(
          kind: .speech, shot: shot.id, delay: delay, duration: shot.seconds - delay * 2,
          text: line, gain: 0.96, voiceLine: shot.id,
          speaker: speech == .mixed ? item.resolvedSpeaker : (speech == .plan ? item.speaker : nil))
        settings.fit = voice.fit && !(stretch && shot.asset.kind == "image")
        let sound =
          speech.generates ? try runner.prepareSound(cue, options: settings, folder: folder) : nil
        if let sound, stretch, shot.asset.kind == "image", sound.length > cue.duration {
          let rate = Double(q.fps)
          shot.seconds = ceil((sound.length + 2 * delay) * rate) / rate
          cue.duration = shot.seconds - delay * 2
        }
        spoken = (cue, sound)
        idea.voiceover = line
      }
      q.clips.append(shot)
      if let (line, sound) = spoken {
        draft.append(line)
        if let sound { try q.applySound(line, produced: sound) }
      }
      if item.framed && pointer != .none {
        let point = stage.point(for: shot)
        let recipe = DrawingRecipe.example(
          pointer == .click ? .click : .guide, ratio: q.ratio, fps: q.fps, point: point,
          color: detail.accent, width: 0.008)
        let graphic = try runner.renderDrawing(recipe, edge: 720, folder: folder)
        q.media.append(graphic)
        q.layers.append(
          Layer(
            asset: graphic, duration: graphic.length, size: 1, fade: false,
            marker: DetailMarker(shot: shot.id, point: point, delay: item.delay)))
      }
      if item.framed && addClicks {
        let delay = min(shot.seconds - 0.19, item.delay + (pointer == .arrow ? 0.37 : 0.13))
        let tap = SoundCue(
          kind: .effect, shot: shot.id, delay: delay, duration: 0.19, text: "Soft tap",
          effect: "Soft tap", gain: 0.13)
        try q.applySound(tap, produced: runner.prepareSound(tap, options: settings, folder: folder))
        draft.append(tap)
        idea.effect = tap.effect
      }
      idea.seconds = shot.seconds
      idea.camera = "Still"
      board.append(idea)
    }
    q.soundDraft = draft
    q.alignGeneratedSound()
    q.storyboard = Storyboard(brief: q.brief, title: q.name, ratio: q.ratio, shots: board)
    if var form = q.episode {
      var used = Set<UUID>()
      form.sources = steps.map { $0.clip.asset.id }.filter { used.insert($0).inserted }
      form.runtime = min(3600, max(1, q.duration))
      form.ratio = ratio
      form.narrate = speech != .off
      form.effects = addClicks
      q.episode = form
    }
    return try q.checked()
  }
}
