import Foundation

/// A self-contained screen tutorial. All screenshots were captured in the
/// isolated test session of this app. The drawings and audio remain editable.
enum StarterFilm {
  struct Beat {
    let file, heading, english, persian: String
    let seconds, x, y, zoom: Double
    let graphic: InkPreset
    init(
      _ file: String, _ heading: String, _ english: String, _ persian: String, _ seconds: Double,
      _ x: Double, _ y: Double, _ zoom: Double, _ graphic: InkPreset
    ) {
      self.file = file
      self.heading = heading
      self.english = english
      self.persian = persian
      self.seconds = seconds
      self.x = x
      self.y = y
      self.zoom = zoom
      self.graphic = graphic
    }
  }
  static let steps = [
    Beat(
      "create", "Start with a few frames",
      "Turn a few screenshots into a short tutorial.",
      "با چند عکس، یه آموزش کوتاه بساز.", 4.0, 0.207, 0.677, 4.4, .click),
    Beat(
      "frames", "Find the right moment", "Choose the range and sample it on your Mac.",
      "بخش مورد نظرت رو انتخاب کن و ازش چند تصویر بگیر.", 4.5, 0.092, 0.687, 3.1, .click),
    Beat(
      "frames", "Choose what to share", "Attach just the frames you want the model to see.",
      "فقط عکس‌های دلخواهت رو برای مدل بفرست.", 4.0, 0.882, 0.747, 2.9, .guide),
    Beat(
      "drawing", "Point to the action", "Draw an arrow to show people where to click.",
      "یه فِلِش بکش تا جایِ دقیقِ کلیک رو نشون بِدی.", 4.0, 0.043, 0.299, 4.5, .click),
    Beat(
      "sound", "Give each shot a voice", "Add a separate voice line for each shot.",
      "برای هر صحنه، یه جمله ضبط کن.", 3.5, 0.661, 0.127, 4.6, .guide),
    Beat(
      "editor", "Check the final cut", "Play the video with sound, then export it.",
      "حالا ویدیو رو با صدا ببین و خروجی بگیر.", 4.0, 0.957, 0.043, 5.0, .click),
  ]
  static func make(
    _ runner: Runner, images: URL, folder: URL, persian: Bool, narrate: Bool = false,
    includeEffects: Bool = true, options: VoiceOptions? = nil,
    progress: @escaping (Int, Int) -> Void = { _, _ in }
  ) throws -> Project {
    try makeDir(folder)
    var story = Project()
    story.name = persian ? "Screen tutorial · Persian" : "Screen tutorial"
    story.ratio = "9:16"
    story.fps = 30
    story.brandName = "Argon Studio"
    story.audience = "Creators making their first product tutorial"
    story.palette = "#83F0C6 #0C1015 #FAFAFA"
    story.captionDesign = persian ? "cap-fa" : "cap-quiet"
    story.position = 0.721
    story.subtitleSize = 0.84
    story.textWidth = 0.745
    story.textCenter = 0.435
    story.destination = "Instagram Reels"
    story.brand =
      "Use a calm voice and a short sentence for each visible action. Pair a full screen with one detail."
    story.brief =
      "Create a 24-second vertical tutorial showing how to choose what a model sees, annotate a control and review the sound. Use only my screenshots. Preserve the control names."
    story.soundNotes =
      "Read each line in a conversational tone. Add one quiet tap when a control is shown."
    let layout = ProductStage(1080, 1920)
    var files = [String: Asset]()
    var sounds = [SoundCue]()
    var shots = [ShotIdea]()
    var voice = options ?? VoiceOptions.saved()
    voice.service = persian ? .piper : .native
    voice.externalEffects = false
    if !persian { voice.macVoice = "Samantha" }
    for (i, step) in steps.enumerated() {
      try Task.checkCancellation()
      progress(i + 1, steps.count)
      let offset = story.duration
      let title = persian ? step.persian : step.english
      let image: Asset
      if let file = files[step.file] {
        image = file
      } else {
        let file = folder.appendingPathComponent(step.file + ".jpg")
        try fm.copyItem(at: images.appendingPathComponent(step.file + ".jpg"), to: file)
        image = try runner.probe(file)
        story.media.append(image)
        files[step.file] = image
      }
      let style = ScreenDetail(
        heading: step.heading, brand: "Argon Studio", x: step.x, y: step.y, magnification: step.zoom
      )
      let shot = Clip(asset: image, seconds: step.seconds, caption: title, detail: style)
      story.clips.append(shot)
      let effect = i == 0 || i == 3 ? "Key press" : "Soft tap"
      shots.append(
        ShotIdea(
          title: step.heading, caption: title, keywords: "UI", seconds: step.seconds,
          assetID: image.id, voiceover: title, effect: effect))
      let point = layout.point(for: shot)
      let drawing = DrawingRecipe.example(
        step.graphic, ratio: story.ratio, fps: story.fps, point: point, width: 0.008)
      let tip = try runner.renderDrawing(drawing, edge: 720, folder: folder)
      story.media.append(tip)
      story.layers.append(
        Layer(
          asset: tip, start: offset + 0.50, duration: tip.length, size: 1, fade: false,
          marker: DetailMarker(shot: shot.id, point: point, delay: 0.5)))
      sounds.append(
        SoundCue(
          kind: .speech, shot: shot.id, delay: 0.16, duration: step.seconds - 0.31, text: title,
          gain: 0.96, voiceLine: shot.id))
      sounds.append(
        SoundCue(
          kind: .effect, shot: shot.id, delay: step.graphic == .click ? 0.63 : 0.87,
          duration: Foley.length(effect), text: effect, effect: effect, gain: 0.12))
    }
    story.soundDraft = sounds
    story.episode = ContentBrief(
      kind: .demo, subject: "A first product walkthrough", opening: shots[0].caption,
      facts: shots.dropFirst().dropLast().map(\.caption).joined(separator: "\n"),
      closing: shots.last!.caption,
      language: persian ? "Persian" : "English", runtime: story.duration, ratio: story.ratio,
      audience: story.audience, narrate: true, effects: true,
      sources: story.media.filter { $0.kind == "image" }.map(\.id))
    story.storyboard = Storyboard(
      brief: story.brief, title: story.name, ratio: story.ratio, shots: shots)
    for cue in sounds where cue.kind == .speech ? narrate : includeEffects {
      try Task.checkCancellation()
      let made = try runner.prepareSound(cue, options: voice, folder: folder)
      try story.applySound(cue, produced: made)
    }
    return try story.checked()
  }
}
