import AppKit

/// Render an example from our own local demo screens, speech and linked layers.
/// The source folder contains the full project plus the twelve reusable PNGs.
@main struct GuideFilm {
  static func background(_ to: URL) throws {
    let w = 1080
    let h = 1920
    guard
      let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: w, pixelsHigh: h, bitsPerSample: 8, samplesPerPixel: 4,
        hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
      ),
      let ctx = NSGraphicsContext(bitmapImageRep: rep)
    else { throw Failure("Could not allocate the backdrop.") }
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = ctx
    func tint(_ code: String, _ a: Double = 1) -> NSColor {
      NSColor(cgColor: DrawingRecipe.color(code, alpha: a))!
    }
    let g = ctx.cgContext
    NSGradient(starting: tint("1A3A3A"), ending: tint("0A101A"))?.draw(
      in: CGRect(x: 0, y: 0, width: w, height: h), angle: 244)
    let x = 480.0
    let y = 1030.0
    NSGradient(starting: tint("469C81", 0.39), ending: tint("377B6A", 0))?.draw(
      fromCenter: CGPoint(x: x, y: y), radius: 0, toCenter: CGPoint(x: x, y: y), radius: 760,
      options: [])
    for n in 0...15 {
      for k in 0...29 {
        g.setFillColor(tint("A7DCBB", 0.14).cgColor)
        g.fillEllipse(in: CGRect(x: 25 + 68 * n, y: 28 + 68 * k, width: 3, height: 3))
      }
    }
    for r in [294.0, 323, 355] {
      g.setLineWidth(2)
      g.setStrokeColor(tint("85EABE", r == 323 ? 0.42 : 0.13).cgColor)
      g.strokeEllipse(in: CGRect(x: x - r, y: y - r, width: 2 * r, height: 2 * r))
    }
    for n in 0..<60 {
      let t = Double(n) * Double.pi / 30
      let r = n % 5 == 0 ? 349.0 : 341.0
      g.setLineWidth(n % 5 == 0 ? 3 : 1.5)
      g.setStrokeColor(tint("D9F6DB", n % 5 == 0 ? 0.8 : 0.4).cgColor)
      g.move(to: CGPoint(x: x + 335 * cos(t), y: y + 335 * sin(t)))
      g.addLine(to: CGPoint(x: x + r * cos(t), y: y + r * sin(t)))
      g.strokePath()
    }
    func type(_ label: String, _ font: NSFont, _ y: Double, _ color: String, _ space: Double) {
      let a = NSAttributedString(
        string: label, attributes: [.font: font, .foregroundColor: tint(color), .kern: space])
      a.draw(at: CGPoint(x: x - a.size().width * 0.5, y: y))
    }
    type(
      "ARGON    /    STUDIO", .monospacedSystemFont(ofSize: 24, weight: .semibold), 1634, "85EABE",
      5)
    type(
      "CHARACTER     STUDY      01", .monospacedSystemFont(ofSize: 21, weight: .semibold), 604,
      "99BEAE", 3)
    for (n, tone) in ["91F3C0", "FDD993", "FFA77C"].enumerated() {
      g.setFillColor(tint(tone).cgColor)
      g.fillEllipse(in: CGRect(x: 430 + 42 * n, y: 666, width: 18, height: 18))
    }
    g.flush()
    try rep.representation(using: .png, properties: [:])!.write(to: to)
  }
  static func main() throws {
    let cwd = URL(fileURLWithPath: fm.currentDirectoryPath)
    let dest = cwd.appendingPathComponent("work/guide-film")
    let temp = try tempDir()
    defer { try? fm.removeItem(at: temp) }
    let api = Runner()
    let en = CommandLine.arguments.contains("--english")
    let sound = CommandLine.arguments.contains("--narrate")
    let full = CommandLine.arguments.contains("--full")
    let base = dest.appendingPathComponent("Sprig-" + UUID().uuidString)
    try makeDir(base)
    let poses = base.appendingPathComponent("Poses")
    try makeDir(poses)
    var p = Project()
    p.name = "Meet Sprig"
    p.brandName = "Argon Studio"
    p.brand = "Show the actual controls. Use gentle movements, dark teal and a clear focus."
    p.ratio = "9:16"
    p.palette = "#72E8B6 #218C7B #FFD572"
    p.destination = "Instagram Reels"
    p.fps = 30
    p.position = 0.717
    p.textWidth = 0.745
    p.textCenter = 0.44
    p.subtitleSize = 0.84
    p.captionDesign = en ? "cap-quiet" : "cap-fa"
    p.brief =
      "Make a short vertical walkthrough about saving a project character. Use brief, conversational lines. Keep separate poses, text and spoken cues for reuse."
    var guide: Persona?
    var expressions = [Asset]()
    for (n, color) in GuideArtwork.palettes.enumerated() {
      var stills = [Asset]()
      for pose in GuideArtwork.Pose.allCases {
        let made = try GuideArtwork(palette: n, pose: pose).save(in: temp)
        let url = poses.appendingPathComponent(color + "-" + pose.rawValue + ".png")
        try fm.copyItem(at: made.url, to: url)
        var owned = made
        owned.path = url.path
        stills.append(owned)
      }
      if n == 0 {
        guide = GuideArtwork().persona(name: "Sprig", reference: stills[0].id)
        guide?.poses = [
          CastPose(title: "Point", id: stills[1].id),
          CastPose(title: "Celebrate", id: stills[2].id),
        ]
        expressions = stills
      }
    }
    guard let cast = guide else { throw Failure("Missing poses.") }
    p.cast = [cast]
    p.media += expressions
    let paper = temp.appendingPathComponent("Cover.png")
    try background(paper)
    let backdrop = try api.probe(paper)
    let create = try api.probe(cwd.appendingPathComponent("Documentation/Images/guide.jpg"))
    let active = try api.probe(cwd.appendingPathComponent("Documentation/Images/continuity.jpg"))
    p.media += [backdrop, create, active]
    let english = [
      "Want a familiar guide in every video?", "Pick a color and make three poses.",
      "Link each pose to the shot you want.", "Check your frames side by side.",
      "Save the kit for your next episode.",
    ]
    let persian = [
      "یه شخصیت ثابت برای ویدیوهات می‌خوای؟", "اول رنگ رو انتخاب کن و سه حالت مختلف بساز.",
      "حالا برای هر صحنه، یه حالت انتخاب کن.", "رنگ و جای شخصیت رو توی هر تصویر بررسی کن.",
      "برای قسمت بعد، همین بسته رو ذخیره کن.",
    ]
    let lines = en ? english : persian
    let seconds = [3.7, 4.1, 4.2, 4.4, 3.6]
    let headings = [
      "Meet Sprig", "Make three poses", "Link to a shot", "Check the result", "Save your kit",
    ]
    let sources = [backdrop, create, active, active, backdrop]
    let foci = [(0.0, 0.0), (0.249, 0.371), (0.093, 0.578), (0.721, 0.252), (0.0, 0.0)]
    let style = ProductStage(1080, 1920)
    var cues = [SoundCue]()
    var board = [ShotIdea]()
    for n in 0..<5 {
      let start = p.duration
      let title = headings[n]
      let length = seconds[n]
      var shot = Clip(asset: sources[n], seconds: length, caption: lines[n])
      let hero = n == 0 || n == 4
      if !hero {
        shot.detail = ScreenDetail(
          heading: title, brand: "Argon Studio", x: foci[n].0, y: foci[n].1,
          magnification: n == 2 ? 4 : 4.8)
        let click = style.point(for: shot)
        let png = DrawingRecipe.example(
          .click, ratio: p.ratio, fps: p.fps, point: click, width: 0.009)
        let press = try api.renderDrawing(png, edge: 720, folder: temp)
        p.media.append(press)
        p.layers.append(
          Layer(
            asset: press, start: start + 0.45, duration: press.length, size: 1, fade: false,
            marker: DetailMarker(shot: shot.id, point: click, delay: 0.45)))
      } else {
        p.layers.append(
          Layer(
            text: title, start: start, duration: length, x: 0.445, y: 0.207, endX: 0.445,
            endY: 0.207, size: 0.44, fade: false))
      }
      p.clips.append(shot)
      let pose = expressions[[0, 0, 1, 1, 2][n]]
      var art = Layer(
        asset: pose, start: start, duration: length, x: 0.445, y: 0.47, endX: 0.445, endY: 0.46,
        size: hero ? 0.508 : 0.16, fade: false,
        artwork: ArtworkLink(character: cast.id, shot: shot.id))
      let x = hero ? 0.445 : 0.77
      let y = hero ? 0.464 : 0.493
      art.x = x
      art.endX = x
      art.y = y + 0.025
      art.endY = y
      art.startStyle = LayerTransform(zoom: 0.84, angle: -6, alpha: 1)
      art.keys = [
        LayerKey(
          fraction: 0.13, x: x, y: y - 0.008,
          transform: LayerTransform(zoom: 1.035, angle: 2, alpha: 1)),
        LayerKey(
          fraction: 0.25, x: x, y: y, transform: LayerTransform(zoom: 1, angle: 0, alpha: 1)),
        LayerKey(
          fraction: 0.61, x: x, y: y - 0.005,
          transform: LayerTransform(zoom: 1.012, angle: -1, alpha: 1)),
      ]
      art.timing = .smooth
      p.layers.append(art)
      let effect = hero ? "Air sweep" : "Soft tap"
      cues.append(
        SoundCue(
          kind: .speech, shot: shot.id, delay: n == 0 ? 0.15 : 0.32, duration: length - 0.4,
          text: lines[n],
          gain: 0.96, voiceLine: shot.id))
      cues.append(
        SoundCue(
          kind: .effect, shot: shot.id, delay: hero ? 0.01 : 0.58, duration: Foley.length(effect),
          text: effect, effect: effect, gain: hero ? 0.09 : 0.12))
      board.append(
        ShotIdea(
          title: title, caption: lines[n], keywords: "Project guide", seconds: length,
          assetID: sources[n].id, voiceover: lines[n], effect: effect))
    }
    p.storyboard = Storyboard(brief: p.brief, title: p.name, ratio: p.ratio, shots: board)
    p.soundDraft = cues
    var v = VoiceOptions.saved()
    v.service = en ? .native : .piper
    v.macVoice = "Samantha"
    v.fit = true
    v.externalEffects = false
    for cue in cues where cue.kind == .effect || sound {
      try p.applySound(cue, produced: api.prepareSound(cue, options: v, folder: temp))
    }
    let project = base.appendingPathComponent("Sprig")
    try p.package(at: project)
    let (q, portable) = try Project.loadFile(project.appendingPathComponent("Project.argon"))
    guard portable, q.artworkWarnings.isEmpty, q.layers.count == 10,
      q.cast.first?.poses?.count == 2,
      abs(q.duration - 20) < 0.01
    else { throw Failure("Project transfer failed.") }
    let sheet = try api.continuity(q, person: cast, shots: Set(q.clips.map(\.id)), fraction: 0.45)
    try sheet.export().write(to: base.appendingPathComponent("Contact-sheet.jpg"))
    try q.srt().write(
      to: base.appendingPathComponent("Captions.srt"), atomically: true, encoding: .utf8)
    let readme = """
      Meet Sprig · 20 seconds · English app, \(en ? "English":"Persian") captions
      Open Sprig/Project.argon in Argon Studio 0.2.0 or newer. Keep its Media folder alongside it.
      Select the project name → Characters and continuity. Open Continuity on the character card.
      Select a pose and a shot. Link the artwork to place it on that shot. Replacing an existing
      linked layer resets its keyframes. Use Undo to restore the previous movement.
      Use Layers to edit the two titles, keyframes and graphic placement.
      Select a screen in Inspector to change the target or replace the screenshot.
      The supplied screens come from the isolated demo. Save a brand kit to reuse Sprig.
      Poses contains twelve transparent PNGs in four colorways. The illustration is original
      to Argon Studio. It can be reused under the included MIT license.
      Video credits and third-party notices in screenshots follow the project's attribution guide.
      \(sound ? "Narration uses a local synthetic voice.":"The speech cues are ready to record or synthesize.")
      All effects are non-musical. No song is included.
      """
    try readme.write(
      to: base.appendingPathComponent("Read me.txt"), atomically: true, encoding: .utf8)
    try fm.copyItem(
      at: cwd.appendingPathComponent("Documentation/Attribution.md"),
      to: base.appendingPathComponent("Attribution.md"))
    try fm.copyItem(
      at: cwd.appendingPathComponent("LICENSE"), to: base.appendingPathComponent("LICENSE"))
    let output = temp.appendingPathComponent("Result.mp4")
    try api.render(q, to: output, edge: full ? 1080 : 540) { print($0) }
    let movie = try api.probe(output)
    precondition(movie.audio && abs(movie.length - 20) < 0.045)
    for sound in q.sounds where sound.role == "Voice" {
      print("Voice", number(sound.offset), number(sound.length))
    }
    print(q.captionNotes, q.artworkWarnings, q.soundWarnings, try api.review(movie, project: q))
    try Data(contentsOf: output).write(
      to: dest.appendingPathComponent(full ? "Meet-Sprig.mp4" : "Proof.mp4"), options: .atomic)
    try base.path.write(
      to: dest.appendingPathComponent(full ? "Final.txt" : "Proof.txt"), atomically: true,
      encoding: .utf8)
  }
}
