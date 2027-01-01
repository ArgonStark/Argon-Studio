import AppKit
import Foundation

do {
  let home = try tempDir()
  defer { try? fm.removeItem(at: home) }
  let bundled = URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent(
    "Extensions/Bundled")
  let shelf = ExtensionShelf(included: bundled, installed: home.appendingPathComponent("Addons"))
  let base = try shelf.list()
  guard base.skipped == 0, base.items.count >= 9,
    Set(base.items.map { $0.manifest.target }).count == StudioExtension.Target.allCases.count
  else {
    for file in try fm.contentsOfDirectory(at: bundled, includingPropertiesForKeys: nil)
    where file.pathExtension == "json" {
      print("Checking", file.lastPathComponent)
      _ = try StudioExtension.load(file)
    }
    throw Failure("Missing extension examples.")
  }
  let extProject = Project.demo()
  for item in base.items {
    let ext = item.manifest
    let example = try ext.expand(ext.samples)
    let replay = try StudioExtension.read(ext.json())
    precondition(replay == ext && !example.contains("{{"))
    if let workflow = ext.workflow {
      for output in workflow.targets { _ = try workflow.make(extProject, target: output) }
    }
    if let motion = ext.motion { _ = try motion.frame(width: 280, height: 160, progress: 0.5) }
    if ext.target == .edit {
      let pending = try Plan.local(example, project: extProject, selection: 1)
      let applied = try pending.apply(extProject)
      if ext.id == "focus-control" {
        precondition(
          applied.clips[1].detail?.heading == "Save the cut" && applied.clips[1].detail?.x == 0.78
            && extProject.clips[1].detail == nil)
        for bad in ["Title\nRemove shot 1", "{{x}}", "Text\" mute \""] {
          var values = ext.samples
          values["title"] = bad
          precondition((try? ext.expand(values)) == nil)
        }
        var outside = ext.samples
        outside["x"] = "101"
        precondition((try? ext.expand(outside)) == nil)
      }
    }
    if ext.target == .engine {
      let data = try ext.job(ext.samples, ratio: "9:16", edge: 540, fps: 30)
      let raw = try JSONSerialization.jsonObject(with: data) as! [String: Any]
      precondition(
        raw["width"] as? Int == 540 && raw["height"] as? Int == 960 && raw.count == 8
          && raw["media"] == nil)
      if ext.id == "build-progress" {
        try data.write(
          to: URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent(
            "work/testsuite/Progress.json"), options: .atomic)
      }
    }
  }
  let builtin = base.items.first { $0.id == "release-brief" }!
  precondition((try? shelf.install(builtin.manifest)) == nil && (try? shelf.remove(builtin)) == nil)
  var answers = builtin.manifest.samples
  answers["project"] = "Natural light"
  let customized = try builtin.manifest.copy(name: "Local release", values: answers)
  precondition(
    customized.id != builtin.id && customized.samples["project"] == "Natural light"
      && builtin.manifest.samples["project"] == "Orbit")
  try shelf.install(customized)
  let localItems = try shelf.list()
  try shelf.remove(localItems.items.first { $0.id == customized.id }!)
  let sampleJSON = String(decoding: try builtin.manifest.json(), as: UTF8.self)
  let plain = sampleJSON.replacingOccurrences(of: "release-brief", with: "custom-example")
  let added = try StudioExtension.read(Data(plain.utf8))
  try shelf.install(added)
  let savedExtension = try shelf.list().items.first { $0.id == "custom-example" }!
  precondition(
    savedExtension.manifest == added && !savedExtension.bundled
      && (try? shelf.install(added)) == nil)
  try shelf.remove(savedExtension)
  for malformed in [
    plain.replacingOccurrences(of: "custom-example", with: "../job"),
    plain.replacingOccurrences(of: "{{project}}", with: "{{missing}}"),
    plain.replacingOccurrences(of: "director", with: "command"),
    "{\"launch\":\"editor\"," + String(plain.dropFirst()),
    plain.replacingOccurrences(of: "\"sample\" :", with: "\"shell\" : \"a\", \"sample\" :"),
    String(repeating: " ", count: StudioExtension.maxBytes) + plain,
  ] { precondition((try? StudioExtension.read(Data(malformed.utf8))) == nil) }
  print(
    "Extension samples, typed fields, real edit, motion, delivery, private job and installation boundaries OK"
  )
  let path = home.appendingPathComponent("Projects.sqlite").path
  let id = UUID()
  var workspaceSample = Project.demo()
  workspaceSample.name = "Owner's cut"
  workspaceSample.brand = "Short, clear phrases"
  workspaceSample.brandName = "Lunar lab"
  workspaceSample.logo = workspaceSample.media[0].id
  workspaceSample.cast = [Persona(name: "Guide", reference: workspaceSample.media.last!.id)]
  workspaceSample.tasks = [Commitment(title: "Review", destination: "Video")]
  workspaceSample.allowed = ["Codex"]
  workspaceSample.charges = ["Example": 2]
  let kit = workspaceSample.asKit
  precondition(kit.media.count == 2 && kit.clips.isEmpty && kit.allowed.isEmpty && kit.spend == 0)
  var preset = workspaceSample.copyForReuse(title: "Demo")
  precondition(preset.tasks.isEmpty && preset.allowed.isEmpty && preset.spend == 0)
  var empty = Project()
  empty.applyKit(kit)
  precondition(empty.logoAsset == workspaceSample.logoAsset && empty.direction.contains("Guide"))
  let scene = try workspaceSample.component(2)
  preset.appendComponent(scene)
  preset.appendComponent(scene)
  _ = try preset.checked()
  precondition(preset.clips.count == workspaceSample.clips.count + 2)
  let template = UUID()
  do {
    let db = WorkspaceStore(path)
    try db.write(workspaceSample, id: id, active: true)
    try db.write(preset, id: template, kind: .template)
    try db.write(kit, id: UUID(), kind: .brand)
    try db.write(workspaceSample, id: UUID(), kind: .version, title: "Before edits", owner: id)
    try db.archive(template, true)
  }
  do {
    let db = WorkspaceStore(path)
    guard let (key, value) = try db.last() else { throw Failure("No active project after restart") }
    precondition(key == id && value == workspaceSample)
    let list = try db.list()
    precondition(list.count == 4 && list.first(where: { $0.id == template })?.archived == true)
    try db.archive(template, false)
    var bad = workspaceSample
    bad.clips[0].speed = 0
    precondition((try? db.write(bad, id: id, active: true)) == nil)
    let recovered = try db.read(id)
    precondition(recovered == workspaceSample)
  }
  print("SQLite reopen, recovery, snapshot, brand, calendar, archive and component copies OK")
  do {
    var demo = Project.demo()
    demo.clips = Array(demo.clips.prefix(3))
    let images = try GuideArtwork.Pose.allCases.map {
      try GuideArtwork(palette: 0, pose: $0).save(in: home)
    }
    var guide = GuideArtwork().persona(name: "Sprig", reference: images[0].id)
    guide.poses = [
      CastPose(title: "Point", id: images[1].id), CastPose(title: "Celebrate", id: images[2].id),
    ]
    demo.cast = [guide]
    demo.media += images
    let titles = Set(demo.clips.map(\.id))
    var followUp = demo.nextEpisode("New use")
    precondition(followUp.storySources.isEmpty && ContentBrief().available(followUp).isEmpty)
    followUp.episode = ContentBrief(kind: .demo, sources: [images[1].id])
    precondition(followUp.episode?.available(followUp) == [images[1]])
    let variant = try demo.settingArtwork(
      guide, asset: images[0].id, shots: titles, position: .left, size: 0.3)
    let q = try variant.settingArtwork(
      guide, asset: images[1].id, shots: [demo.clips[1].id], position: .right, size: 0.28)
    precondition(
      q.asKit.media.count == 3 && q.uses(images[2]) == 1 && q.layers.count == 3
        && q.artworkWarnings.isEmpty)
    precondition(q.layers[1].id == variant.layers[1].id && q.layers[1].asset?.id == images[1].id)
    precondition(
      (try? q.settingArtwork(
        guide, asset: demo.media[0].id, shots: titles, position: .left, size: 0.22)) == nil)
    let table = try Runner().continuity(q, person: guide, shots: titles, fraction: 0.45)
    let request = try table.review(
      guide, selected: [q.clips[2].id], question: "What should I change?")
    precondition(
      request.pictures.count == 2 && request.pictures[0] == table.reference.jpeg
        && request.pictures[1] == table.takes[2].still.jpeg)
    precondition(
      request.prompt.contains("shot 3") && !request.prompt.contains("shot 1")
        && !request.prompt.contains(home.path))
    precondition((try? table.review(guide, selected: [], question: "")) == nil)
    for portrait in [true, false] {
      let quick = try ArtworkInput.make(images[2], title: "Action", portrait: portrait)
      guard let jpg = NSBitmapImageRep(data: quick.bytes),
        jpg.pixelsWide == (portrait ? 720 : 1280), jpg.pixelsHigh == (portrait ? 1280 : 720)
      else {
        throw Failure("Unexpected pose framing.")
      }
      try Client.verifyStills([quick.bytes])
    }
    let sheet = try table.export()
    guard let thumb = NSImage(data: sheet), thumb.size.width > 1000, table.takes.count == 3,
      table.takes[1].label == "Linked · Point", table.swatches.count == 2,
      table.referencePresence.max()! > 0.01, table.takes.allSatisfy({ $0.presence.max()! > 0.001 })
    else { throw Failure("Unexpected artwork or color coverage.") }
    try sheet.write(
      to: URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent(
        "work/testsuite/Continuity.jpg"))
    let package = home.appendingPathComponent("Guide")
    try q.package(at: package)
    var copy = try Project.loadFile(package.appendingPathComponent("Project.argon")).0
    precondition(
      copy.cast == q.cast && copy.artworkWarnings.isEmpty
        && copy.layers.allSatisfy({ $0.asset!.path.contains("/Media/") }))
    precondition(copy.splitShot(1, at: 1.15))
    precondition(
      copy.layers.count == 4 && copy.layers[2].artwork?.shot == copy.clips[2].id
        && copy.artworkWarnings.isEmpty)
    copy.clips.swapAt(0, 2)
    copy.alignGeneratedSound()
    precondition(copy.artworkWarnings.isEmpty && copy.layers[2].start == 0)
    let repeated = try q.rhythmic(1.6)
    precondition(repeated.layers.count == repeated.clips.count && repeated.artworkWarnings.isEmpty)
    let doubled = try Plan.local("Duplicate shot 2", project: q, selection: 0).apply(q)
    precondition(doubled.layers.count == 4 && doubled.artworkWarnings.isEmpty)
    let reduced = try Plan.local("Remove shot 2", project: q, selection: 0).apply(q)
    precondition(reduced.layers.count == 2 && reduced.artworkWarnings.isEmpty)
    let scene = try q.component(1)
    copy.appendComponent(scene)
    precondition(copy.cast.count == 1 && copy.layers.last?.artwork?.shot == copy.clips.last?.id)
    var fresh = Project()
    fresh.appendComponent(scene)
    precondition(
      fresh.cast == q.cast && fresh.asKit.media.count == 3 && fresh.artworkWarnings.isEmpty)
    fresh.cast[0].name = "Redesigned"
    fresh.appendComponent(scene)
    fresh.appendComponent(scene)
    precondition(
      fresh.cast.count == 2 && fresh.cast[0].name == "Redesigned"
        && fresh.cast[1].name == "Sprig" && fresh.cast[1].id != guide.id
        && fresh.layers[1].artwork?.character == fresh.cast[1].id
        && fresh.layers[2].artwork?.character == fresh.cast[1].id && fresh.artworkWarnings.isEmpty)
    _ = try fresh.checked()
    copy.detachArtwork(at: 0)
    precondition(copy.layers[0].artwork == nil)
    print(
      "Original poses, artwork links, movement, split, component reuse, Rust coverage and rendered contact sheet OK"
    )
  }
  let r = Runner()
  let dir = URL(fileURLWithPath: fm.currentDirectoryPath).appendingPathComponent("work")
  let companion = dir.appendingPathComponent("CrossPortable/Project.argon")
  if fm.fileExists(atPath: companion.path) {
    let (incoming, portable) = try Project.loadFile(companion)
    precondition(
      portable && incoming.clips.count == 4 && incoming.sounds.count == 1
        && incoming.allowed.isEmpty)
    precondition(
      incoming.clips[1].caption == "سفر از زمین" && incoming.layers[0].asset?.animation?.style == 6)
    let target = home.appendingPathComponent("Shared.mp4")
    try r.render(incoming, to: target, edge: 360)
    let shared = try r.probe(target)
    precondition(shared.audio && abs(shared.length - incoming.duration) < 0.15)
    print(
      "Companion portable import, timing, sound, motion, Persian caption and native re-render OK")
  }
  var p = Project.demo()
  let sample = dir.appendingPathComponent("Original-Demo.mp4")
  try r.render(p, to: sample, edge: 720)
  let source = try r.probe(sample)
  precondition(abs(source.length - 30) < 0.05)
  print("Demo OK")
  let tone = dir.appendingPathComponent("testtone.wav")
  try r.exec(
    ff,
    [
      "-y", "-v", "error", "-f", "lavfi", "-i", "sine=frequency=220:duration=5", "-af",
      "volume='if(lt(mod(t,0.5),0.15),0.3,0.01)':eval=frame", tone.path,
    ])
  let testAudio = try r.probe(tone)
  let (_, markers, bpm) = try r.analyze(testAudio)
  precondition(markers.count >= 5)
  print("Pulse test", bpm, markers.count)
  let av = dir.appendingPathComponent("source-av.mp4")
  try r.exec(
    ff,
    [
      "-v", "error", "-y", "-i", sample.path, "-i", tone.path, "-t", "5", "-c:v", "copy", "-c:a",
      "aac", av.path,
    ])
  let asset = try r.probe(av)
  precondition(asset.audio)
  for i in p.clips.indices {
    p.clips[i].seconds = 0.9
    p.clips[i].grade = grades[i + 1]
    p.clips[i].motion = motions[i]
    p.clips[i].transition = cuts[i]
  }
  p.clips[1].asset = asset
  p.clips[1].start = 0.5
  p.clips[1].speed = 1.5
  p.clips[4].asset = asset
  p.clips[4].speed = 0.6
  p.sounds = [
    Sound(asset: testAudio, role: "Music", gain: 0.2),
    Sound(asset: testAudio, offset: 1, trim: 2, denoise: true),
  ]
  p.layers = [
    Layer(text: "آزمایش", start: 0.5, x: 0.2, y: 0.24, endX: 0.8, endY: 0.24),
    Layer(asset: p.media[3], start: 0.45, x: 0.5, y: 0.5, endX: 0.5, endY: 0.6),
  ]
  for ratio in ratios {
    if ratio == "4:5" {
      p.cues = try Cue.parse(
        "1\n00:00:00,100 --> 00:00:01,500\nسلام\n\n2\n00:00:02,500 --> 00:00:04,500\nTest timing")
    }
    p.ratio = ratio
    let path = dir.appendingPathComponent(
      "QA-" + ratio.replacingOccurrences(of: ":", with: "x") + ".mp4")
    try r.render(p, to: path, edge: 360)
    let output = try r.probe(path)
    precondition(output.audio && abs(output.length - 5.4) < 0.15)
    print("Render OK", ratio, output.length)
  }
  let balanced = try r.animate(
    MotionRecipe(style: 1, seconds: 1.3), ratio: "16:9", edge: 360, fps: 30, folder: home)
  let overlay = try r.animate(
    MotionRecipe(style: 4, seconds: 1.3), ratio: "16:9", edge: 360, fps: 30, folder: home)
  var generated = Project()
  generated.rate = 30
  generated.clips = [Clip(asset: balanced, seconds: 1.3)]
  generated.layers = [Layer(asset: overlay, duration: 1.3, size: 1, fade: false)]
  let composed = dir.appendingPathComponent("QA-rust-motion.mp4")
  try r.render(generated, to: composed, edge: 360)
  let generatedAsset = try r.probe(composed)
  precondition(!generatedAsset.audio && abs(generatedAsset.length - 1.3) < 0.05)
  print("Rust scene plus transparent animated chart compositing OK")
  var ramp = Clip(
    asset: asset, start: 0.25, seconds: 2, caption: "این برای یک پروژه است", speed: 0.55,
    endSpeed: 2.25)
  let reference = try r.inputFrame(p.media[0], portrait: true)
  precondition(reference.prefix(2) == Data([255, 216]) && reference.count < 3_600_000)
  let selection = home.appendingPathComponent("selected.mp3")
  try r.extractAudio(ramp, to: selection)
  let track = try r.probe(selection)
  precondition(track.audio && abs(track.length - ramp.seconds * ramp.meanSpeed) < 0.17)
  print("Transcription trim and cropped image request input OK")
  let pieces = split(ramp, at: 0.72)
  precondition(abs(pieces[1].start - ramp.start - ramp.elapsedSource(0.72)) < 0.00001)
  for t in stride(from: 0.0, through: 2, by: 0.01) {
    let offset = ramp.elapsedSource(t)
    let second = t > 0.72
    let part = pieces[second ? 1 : 0]
    let sub = part.start - ramp.start + part.elapsedSource(second ? t - 0.72 : t)
    precondition(abs(offset - sub) < 0.00001)
    precondition(abs(ramp.playbackTime(ramp.start + offset) - t) < 0.00001)
  }
  var mix = Project()
  mix.rate = 30
  mix.captionDesign = "cap-words"
  ramp.motion = "Ease in"
  ramp.tone = Adjustment(
    secondary: "Glacial blue", blend: 0.4, contrast: 1.2, focusY: 0.62, zoom: 1.15, mirrored: true,
    quarterTurns: 1, effect: "Bloom")
  ramp.grade = "Lapis and gold"
  mix.clips = [ramp]
  precondition(mix.captionFrames().count == 5)
  mix.layers = [
    Layer(
      text: "TEST", start: 0.1, duration: 1.7, x: 0.1, y: 0.22, endX: 0.88, endY: 0.18,
      keys: [LayerKey(fraction: 0.38, x: 0.36, y: 0.5), LayerKey(fraction: 0.56, x: 0.60, y: 0.5)],
      smooth: true)
  ]
  let timeline = dir.appendingPathComponent("QA-ramp.mp4")
  try r.render(mix, to: timeline, edge: 360)
  let ramps = try r.probe(timeline)
  precondition(ramps.audio && abs(ramps.length - 2) < 0.08)
  let report = try r.inspect(ramps)
  let review = try r.review(ramps, project: mix)
  precondition(
    report.peak != nil && report.rms != nil && !report.frames.isEmpty
      && review.contains("Sample peak"))
  precondition(review.contains("Rapid change screen") && review.contains("Caption layout"))
  let testChanges = Data(
    (0..<24).flatMap { n in Array(repeating: UInt8(n % 4 < 2 ? 255 : 0), count: 12) })
  let changes = try MediaCore.rapidChanges(testChanges, cells: 4, fps: 24)
  precondition(
    changes.contains(1) && (try? MediaCore.rapidChanges(Data([45]), cells: 100, fps: 60)) == nil)
  var captionsQC = Project.demo()
  captionsQC.clips = [captionsQC.clips[2]]
  captionsQC.clips[0].caption = "مراحل ساخت ویدیو"
  captionsQC.clips[0].seconds = 1.5
  captionsQC.captionDesign = "cap-fa"
  captionsQC.ratio = "9:16"
  captionsQC.destination = "Instagram Reels"
  captionsQC.position = 0.96
  captionsQC.backdrop = false
  let strip = Data(repeating: 255, count: 160 * 90 * 3)
  let sampled = VideoInspection(
    source: ramps, frames: try MediaCore.frames(strip, width: 160, height: 90), step: 1.5,
    proxyRGB: strip)
  let beforeFix = captionsQC.accessibility(inspection: sampled)
  precondition(
    beforeFix.issues.contains { $0.contains("contrast") }
      && beforeFix.issues.contains { $0.contains("controls") })
  captionsQC.fitCaptions(PlatformGuide.forOutput(captionsQC))
  let afterFix = captionsQC.accessibility(inspection: sampled)
  precondition(
    afterFix.issues.isEmpty && afterFix.summary.contains("contrast")
      && captionsQC.clips[0].caption == "مراحل ساخت ویدیو")
  precondition(TextContrast.ratio(1, 0) == 21 && TextContrast.ratio(0, 0) == 1)
  print(
    "SDR temporal flags, captions over a white background, measured RTL bounds and platform fit OK")
  let still = try r.statistics(p.media[0])
  precondition(still.frames.count == 1 && (0...1).contains(still.center(\.focusX)))
  print("Rust image analysis, crop center and peak level QC OK")
  let darkURL = home.appendingPathComponent("black.png")
  let whiteURL = home.appendingPathComponent("white.png")
  for (path, source) in [(darkURL, "black:s=320x180"), (whiteURL, "white:s=160x60")] {
    try r.exec(
      ff,
      ["-v", "error", "-y", "-f", "lavfi", "-i", "color=c=" + source, "-frames:v", "1", path.path])
  }
  var animated = Project()
  animated.ratio = "16:9"
  animated.rate = 24
  animated.clips = [Clip(asset: try r.probe(darkURL), seconds: 2)]
  for preset in InkPreset.allCases {
    let drawing = DrawingRecipe.example(preset, ratio: "9:16", fps: 30)
    precondition(drawing.valid && drawing.index(at: drawing.frames - 1) == drawing.cels.count - 1)
    let item = try r.renderDrawing(drawing, edge: 180, folder: home)
    precondition(item.drawing == drawing && item.kind == "video" && !item.audio)
  }
  var boxes = DrawingRecipe()
  let rectangle = InkStroke(
    tool: .fill, points: [InkPoint(0.05, 0.05), InkPoint(0.25, 0.25)], color: "FFFFFF")
  boxes.cels = [
    DrawingCel(hold: 6, strokes: [rectangle]),
    DrawingCel(hold: 18, strokes: [rectangle.shifted(x: 0.65, y: 0.6)]),
  ]
  let animBox = try r.renderDrawing(boxes, edge: 180, folder: home)
  var testDrawing = animated
  testDrawing.layers = [Layer(asset: animBox, start: 0.25, duration: 1, size: 1, fade: false)]
  let draftPath = home.appendingPathComponent("Overlay.mp4")
  try r.render(testDrawing, to: draftPath, edge: 180)
  let samples = try r.exec(
    ff, ["-v", "error", "-i", draftPath.path, "-pix_fmt", "gray", "-f", "rawvideo", "-"])
  func marked(_ f: Int, _ x: Int, _ y: Int) -> Bool { samples[(f * 180 + y) * 320 + x] > 210 }
  precondition(
    samples.count == 48 * 320 * 180 && !marked(5, 40, 22) && marked(6, 40, 22) && marked(11, 40, 22)
  )
  precondition(!marked(12, 40, 22) && marked(12, 252, 135) && !marked(31, 252, 135))
  precondition(!marked(8, 240, 90))
  let guideFrame = try r.drawingGuide(testDrawing, at: 0.37, excluding: nil)
  precondition(guideFrame.count > 100)
  let drawingFolder = home.appendingPathComponent("Drawing project")
  try testDrawing.package(at: drawingFolder)
  let (roundTrip, _) = try Project.loadFile(drawingFolder.appendingPathComponent("Project.argon"))
  precondition(roundTrip.layers[0].asset?.drawing == boxes)
  boxes.cels.removeLast()
  for (n, tool) in MarkTool.allCases.enumerated() {
    let x = Double(n + 1) / 11.0
    boxes.cels[0].strokes.append(
      InkStroke(tool: tool, points: [InkPoint(x, 0.4), InkPoint(x + 0.08, 0.6)]))
  }
  let staticBox = try r.renderDrawing(boxes, edge: 180, folder: home)
  precondition(staticBox.kind == "image" && staticBox.drawing?.containsBox == true)
  boxes.cels[0].hold = -1
  precondition(!boxes.valid)
  print(
    "Vector drawing presets, cel timing, vertical coordinates, clean transparency and portable re-edit OK"
  )
  var product = Project()
  product.clips = [
    Clip(
      asset: try r.probe(
        dir.deletingLastPathComponent().appendingPathComponent("Documentation/Images/editor.jpg")),
      seconds: 0.65), Clip(asset: source, start: 2, seconds: 0.75),
  ]
  product.clips[0].detail = ScreenDetail(
    heading: "Pick a frame", brand: "Argon Studio", x: 0.5, y: 0.5)
  product.clips[1].detail = ScreenDetail(
    heading: "مراحل ادیت ویدیو", brand: "نسخهٔ نمونه", x: 0.76, y: 0.2, magnification: 1.35)
  product.layers = [
    Layer(
      asset: staticBox, start: 0.0, duration: 0.25, size: 1, fade: false,
      marker: DetailMarker(shot: product.clips[0].id, point: InkPoint(0.15, 0.15), delay: 0))
  ]
  for ratio in ratios {
    product.ratio = ratio
    let output = home.appendingPathComponent(
      "Product-\(ratio.replacingOccurrences(of:":",with:"x")).mp4")
    try r.render(product, to: output, edge: 270)
    let movie = try r.probe(output)
    precondition(abs(movie.length - product.duration) < 0.07)
    let (w, h) = dimensions(ratio, 270)
    let view = ProductStage(w, h)
    let spot = view.point(for: product.clips[0])
    let frame = try r.exec(
      ff,
      [
        "-v", "error", "-i", output.path, "-frames:v", "1", "-pix_fmt", "gray", "-f", "rawvideo",
        "-",
      ])
    precondition(frame[Int(spot.y * Double(h)) * w + Int(spot.x * Double(w))] > 210)
    var phone = product.clips[0]
    phone.asset.displayAspect = 0.5
    phone.detail?.x = 1
    let edge = view.point(for: phone)
    precondition(edge.x > spot.x && edge.x < view.screen.bounds.maxX / Double(w))
  }
  product.clips[1].detail?.accent = "broken="
  precondition((try? product.checked()) == nil)
  print("Product windows, detail insets, image and video in four formats OK")
  let high = LayerTransform(zoom: 1.5, angle: 90, alpha: 1)
  let low = LayerTransform(zoom: 0.3, angle: 0, alpha: 0)
  var badge = Layer(
    asset: try r.probe(whiteURL), duration: 2, size: 0.25, fade: false,
    keys: [LayerKey(fraction: 0.5, transform: high)], startStyle: low, endStyle: low)
  for curve in TimingCurve.allCases {
    badge.timing = curve
    let quarter = badge.key(at: 0.25)
    precondition(abs(quarter.style.alpha - curve.ease(0.5)) < 1e-5)
    precondition(abs(badge.key(at: 0.5).style.angle - 90) < 1e-5)
  }
  badge.timing = .linear
  animated.layers = [badge]
  let layerMovie = home.appendingPathComponent("layer-keys.mp4")
  try r.render(animated, to: layerMovie, edge: 180)
  let pixels = try r.exec(
    ff,
    [
      "-v", "error", "-i", layerMovie.path, "-vf", "scale=320:180", "-pix_fmt", "gray", "-f",
      "rawvideo", "-",
    ])
  precondition(pixels.count == 320 * 180 * 48)
  func level(_ n: Int, _ x: Int = 160, _ y: Int = 90) -> UInt8 { pixels[(n * 180 + y) * 320 + x] }
  print(
    "Layer levels", level(0), level(12), level(24), level(24, 160, 42), level(24, 111, 90),
    level(47))
  precondition(level(0) < 18 && (80...185).contains(level(12)) && level(24) > 230 && level(47) < 30)
  precondition(level(24, 160, 42) > 210 && level(24, 111, 90) < 40)
  print("Per-frame scale, rotation and alpha verified against decoded pixels")
  print("Speed ramp, color blend, motion, RTL word highlights and keyframes OK")
  mix = Project()
  mix.rate = 25
  precondition(paletteGrades.count == 14)
  for (i, name) in grades.enumerated() {
    var clip = Clip(
      asset: p.media[i % p.media.count], seconds: 0.6, grade: name,
      motion: motions[i % motions.count], transition: cuts[i % cuts.count])
    clip.tone.effect = effects[i % effects.count]
    mix.clips.append(clip)
  }
  let gradesURL = dir.appendingPathComponent("QA-looks.mp4")
  try r.render(mix, to: gradesURL, edge: 270)
  let looks = try r.probe(gradesURL)
  precondition(!looks.audio && abs(looks.length - mix.duration) < 0.1)
  print("All grades, motion presets, transitions, and effects compiled at 25 fps")
  var proxyTest = Project.demo()
  proxyTest.layers = [Layer(asset: overlay, start: 2.4, duration: 1.3)]
  var catalogCut = Project.demo()
  catalogCut.publicationRegion = "IT"
  let clearance = TrackTerms(
    basis: .licensed, outlets: ["YouTube"], regions: "IT, DE", attribution: "Audio test credit")
  catalogCut.sounds = [
    Sound(asset: testAudio, role: "Music", musicTerms: clearance),
    Sound(asset: testAudio, role: "Voice"),
  ]
  let youtube = try DeliveryRecipe().make(catalogCut, target: .init(outlet: .youtube))
  var shorts = try DeliveryRecipe().make(catalogCut, target: .init(outlet: .shorts))
  precondition(youtube.musicIssues.isEmpty && youtube.credits.contains("Audio test credit"))
  precondition(shorts.musicIssues.count == 1)
  shorts.sponsored = true
  shorts.publicationRegion = "FR"
  shorts.sounds[0].terms.expiration = Date(timeIntervalSince1970: 0)
  precondition(shorts.musicIssues.count == 4)
  let stem = try DeliveryRecipe(steps: [.noMusic]).make(catalogCut, target: .init(outlet: .tiktok))
  precondition(
    stem.sounds.count == 1 && stem.sounds[0].role == "Voice" && catalogCut.sounds.count == 2)
  precondition(stem.credits.isEmpty && stem.musicIssues.isEmpty)
  let reopened = try JSONDecoder().decode(Project.self, from: JSONEncoder().encode(shorts))
  precondition(reopened.musicIssues == shorts.musicIssues)
  print("Music notes by outlet, end date, region, paid use and music-free delivery copy OK")
  let proxy = proxyTest.shotProxy(1)
  precondition(abs((proxy.layers.first?.timeOrigin ?? 0) - 0.6) < 0.01)
  try r.render(proxy, to: home.appendingPathComponent("proxy.mp4"), edge: 270)
  proxyTest.sounds = [
    Sound(asset: testAudio, role: "Music", offset: 0.25, gain: 0.15, fadeIn: 1, fadeOut: 0.6),
    Sound(asset: testAudio, offset: 6.4, trim: 1.5, playFor: 2.02),
    Sound(asset: testAudio, role: "Effect", offset: 23),
  ]
  proxyTest.clips[2].transition = "Dissolve"
  proxyTest.cues = [
    Cue(start: 1.25, end: 5.0, text: "Sample caption"), Cue(start: 10, end: 13.2, text: "Second"),
  ]
  var precise = Project.demo()
  let anchor = SoundCue(kind: .effect, shot: precise.clips[2].id, delay: 2.7, duration: 0.3)
  precise.soundDraft = [anchor]
  precondition(
    precise.shotAt(0) == 0 && precise.shotAt(3) == 1 && precise.shotAt(precise.duration) == 5)
  precondition(precise.splitShot(2, at: 1.25))
  precondition(precise.soundDraft?[0].shot == precise.clips[3].id)
  precondition(abs(precise.soundDraft![0].start(precise)! - 8.7) < 0.0001)
  var segmented = Project.demo()
  let pin = DetailMarker(shot: segmented.clips[2].id, point: InkPoint(0.5, 0.4), delay: 2.5)
  let lastBeat = SoundCue(kind: .effect, shot: pin.shot, delay: 2.7, duration: 0.2)
  let boundary = SoundCue(kind: .effect, shot: pin.shot, delay: 1.8, duration: 0.2)
  segmented.soundDraft = [lastBeat, boundary]
  segmented.sounds = [
    Sound(asset: testAudio, role: "Effect", offset: 8.7, generatedCue: lastBeat.id)
  ]
  segmented.layers = [Layer(text: "Focus", start: 8.5, duration: 0.15, marker: pin)]
  let paced = try DeliveryRecipe(steps: [.pace], interval: 0.9).make(
    segmented, target: .init(outlet: .shorts))
  let finalShot = paced.clips[paced.shotAt(8.7)]
  let markerShot = paced.clips[paced.shotAt(8.5)]
  precondition(
    paced.soundDraft![0].shot == finalShot.id
      && abs(paced.soundDraft![0].start(paced)! - 8.7) < 1e-8)
  precondition(paced.soundDraft![1].shot == markerShot.id && abs(paced.soundDraft![1].delay) < 1e-8)
  precondition(abs(paced.sounds[0].offset - 8.7) < 1e-8 && abs(paced.layers[0].start - 8.5) < 1e-8)
  precondition(
    paced.layers[0].marker?.shot == markerShot.id && abs(paced.layers[0].marker!.delay - 0.7) < 1e-8
  )
  precondition(
    segmented.soundDraft!.first?.delay == 2.7 && segmented.layers[0].marker?.delay == 2.5)
  print("Seek, cues, generated sound and click anchors survive manual and rhythmic splits")
  let sequence = proxyTest.shotProxy(1, scope: .sequence, audio: true)
  precondition(sequence.sounds.count == 2 && sequence.clips.count == 3 && sequence.duration == 15)
  precondition(sequence.cues.first?.start == 0 && sequence.cues.first?.end == 2)
  precondition(sequence.sounds[0].trim == 2.75 && abs(sequence.sounds[0].length - 2.25) < 0.01)
  precondition(abs(sequence.sounds[1].offset - 3.4) < 0.01)
  let listeningURL = home.appendingPathComponent("listening.mp4")
  try r.render(sequence, to: listeningURL, edge: 180, previewSource: proxyTest)
  let listening = try r.probe(listeningURL)
  precondition(listening.audio && abs(listening.length - 15) < 0.055)
  let entire = proxyTest.shotProxy(5, scope: .full, audio: true)
  precondition(
    entire.sounds.count == 3 && entire.duration == proxyTest.duration && entire.clips.count == 6)
  precondition(proxyTest.shotProxy(1).sounds.isEmpty)
  var long = Project.demo()
  long.clips = Array(long.clips.prefix(1))
  long.clips[0].seconds = 23
  long.clips[0].motion = "Pan right"
  long.sounds = [Sound(asset: testAudio, role: "Voice", offset: 14)]
  long.cues = [Cue(start: 16, end: 18, text: "Later in the recording")]
  let lead = long.previewSkip(0, scope: .shot, at: 20)
  precondition(lead == 15 && long.previewSkip(0, scope: .sequence, at: 22) == 8)
  precondition(long.previewSkip(0, scope: .full, at: 16) == 0)
  let window = long.shotProxy(0, scope: .shot, audio: true, skip: lead)
  precondition(
    window.duration == 8 && window.cues.first?.start == 1 && window.sounds.first?.trim == 1)
  try r.render(
    window, to: home.appendingPathComponent("Long shot.mp4"), edge: 180, previewSource: long,
    previewSkip: lead)
  var ramped = long
  ramped.clips[0].asset.kind = "video"
  ramped.clips[0].asset.length = 65
  ramped.clips[0].start = 2
  ramped.clips[0].speed = 0.5
  ramped.clips[0].endSpeed = 1.75
  let moving = ramped.shotProxy(0, skip: 8).clips[0]
  for t in [0.0, 4.0, 8.0] {
    precondition(
      abs(moving.start + moving.elapsedSource(t) - 2 - ramped.clips[0].elapsedSource(t + 8))
        < 0.0001)
  }
  print(
    "Live preview, long-shot windows, sequence joins, synced audio ranges, captions and full cut OK"
  )
  let exportFolder = home.appendingPathComponent("Share")
  try generated.package(at: exportFolder)
  let (shared, portable) = try Project.loadFile(
    exportFolder.appendingPathComponent("Project.argon"))
  precondition(portable && shared.clips.first?.asset.animation?.style == 1)
  var unsafe = shared
  unsafe.clips[0].asset.path = "Media/../../outside.mov"
  try write(unsafe, to: exportFolder.appendingPathComponent("invalid.argon"))
  precondition((try? Project.loadFile(exportFolder.appendingPathComponent("invalid.argon"))) == nil)
  print("Proxy overhanging layer and portable media boundaries OK")
  var bilingual = Project.demo()
  let localized = try LanguageTrack.translated(
    #"{"captions":["قدم اول","قدم دوم","قدم سوم","قدم چهارم","قدم پنجم","قدم ششم"]}"#,
    source: bilingual.visibleCaptions, language: "Persian")
  try bilingual.select(localized)
  precondition(
    bilingual.visibleCaptions.count == 6
      && bilingual.languages.first?.entries.first?.text == "Close your eyes.")
  precondition(
    (try? LanguageTrack.translated(
      #"{"captions":["one"]}"#, source: bilingual.visibleCaptions, language: "English")) == nil)
  let fitted = try r.fitVoice(testAudio, duration: 4.3)
  precondition(abs(fitted.length - 4.3) < 0.06)
  try fm.removeItem(at: fitted.url)
  print("Translation timing, count rejection and non-destructive voice fitting OK")
  let drafts = CutVariant.drafts(topic: "زمین", persian: true, goal: "Discussion")
  let tested = try workspaceSample.applying(drafts[1])
  precondition(
    tested.srt() == workspaceSample.srt() && tested.layers.count == 2
      && tested.layers[0].text.contains("دقت"))
  let cut = try tested.rhythmic(1.9)
  precondition(
    abs(cut.duration - tested.duration) < 0.01 && tested.srt() == cut.srt()
      && cut.clips.count > tested.clips.count)
  let thumbnail = try r.cover(tested, shot: 0, title: drafts[0].cover, edge: 360)
  precondition(NSImage(data: thumbnail) != nil)
  let seamless = home.appendingPathComponent("loop.mp4")
  let skipped = try r.loopMovie(av, to: seamless, at: 24, bridge: 0.5, seconds: 5)
  let fileInfo = try r.probe(seamless)
  precondition(fileInfo.audio && abs(fileInfo.length - 4.5) < 0.05 && skipped == 0.5)
  let loopText = try Cue.parse(tested.loopCaptions(skipping: skipped))
  precondition(loopText[0].start == 0 && loopText[0].end == 2.5)
  _ = try r.loopMovie(
    gradesURL, to: home.appendingPathComponent("silent-loop.mp4"), at: 25, bridge: 0.3,
    seconds: mix.duration)
  print("Variant timing, Persian thumbnail, retention cuts, audio and silent loops OK")
  for preset in DeliveryRecipe.presets {
    let data = try JSONEncoder().encode(preset)
    let checked = try DeliveryRecipe.read(data)
    for target in checked.targets {
      let cooked = try checked.make(workspaceSample, target: target)
      precondition(
        cooked.ratio == target.outlet.ratio && cooked.fps == target.fps
          && cooked.duration == workspaceSample.duration)
    }
  }
  var badRecipe = DeliveryRecipe()
  badRecipe.steps = [.plain, .burn]
  precondition(!badRecipe.valid)
  precondition((try? DeliveryRecipe.read(Data(#"{"steps":["shell"]}"#.utf8))) == nil)
  let metrics = try Metric.readCSV(
    "Video title,Views,Shares,Average view duration\r\n\"Test, \"\"A\"\"\",\"1,000\",15,00:10\r\nB,200,10,16"
  )
  let summary = PerformanceSummary(metrics)
  precondition(metrics[0].label == "Test, \"A\"" && summary.average == 11 && summary.views == 1200)
  let outCSV = try Metric.readCSV(Metric.csv(metrics))
  precondition(outCSV[0].label == metrics[0].label && outCSV[1].seconds == 16)
  precondition((try? Metric.readCSV("label,views,shares,seconds\nA,5,-1,1")) == nil)
  print("Delivery recipe validation, CSV quotes, multilingual labels, weighted watch time OK")
  var tagged = Project.demo()
  tagged.tag(tagged.media[0], text: "sky, evening")
  let savedAsset = tagged.libraryItem(tagged.media[0])
  var otherProject = Project()
  try otherProject.insertSaved(savedAsset)
  precondition(
    otherProject.media.count == 1 && otherProject.notes(otherProject.media[0]).contains("sky"))
  let reconnected = try tagged.relinking(tagged.media[0], to: tagged.media[1])
  precondition(
    reconnected.media[0].id == tagged.media[0].id
      && reconnected.clips[2].asset.url == tagged.media[1].url)
  precondition((try? tagged.relinking(tagged.media[0], to: testAudio)) == nil)
  print("Reusable assets, annotations and safe timeline relink OK")
  var targeted = Project.demo()
  let tiedID = targeted.clips[1].id
  let bound = SoundCue(kind: .speech, shot: tiedID, delay: 0.2, duration: 1.5, text: "Hello")
  targeted.soundDraft = [bound]
  targeted.sounds = [
    Sound(asset: testAudio, offset: 5.2, generatedCue: bound.id),
    Sound(asset: testAudio, offset: 0.8),
  ]
  targeted.layers = [
    Layer(
      asset: staticBox, start: 5.1, duration: 0.25, size: 1,
      marker: DetailMarker(shot: tiedID, point: InkPoint(0.15, 0.15), delay: 0.1))
  ]
  let edits = try Plan.local(
    """
    All shots, 3 seconds, 9:16, 30 fps, show captions
    Shot 2, screen detail, focus 75% 30%, zoom 3x, heading "Press 42"
    Shot 1, warm, fade, slow push, speed 1.25x
    شات ۲، زیرنویس «هر روز ۱۵ ثانیه، از ۱۲:۳۰ تا ۱۲:۳۱»
    شات ۲، بی‌صدا
    Move shot 2 to 1
    """, project: targeted, selection: 4)
  let changed = try edits.apply(targeted)
  precondition(
    changed.clips[0].id == tiedID && changed.clips[0].gain == 0 && changed.clips[0].seconds == 3)
  precondition(
    changed.clips[0].detail?.heading == "Press 42" && changed.clips[0].detail?.x == 0.75
      && changed.clips[0].detail?.magnification == 3)
  precondition(
    changed.clips[0].caption.contains("هر روز ۱۵") && changed.sounds[0].offset == 0.2
      && changed.sounds[1].offset == 0.8 && changed.layers[0].start == 0.1)
  precondition(
    changed.clips[1].grade == "Amber glass" && changed.clips[1].speed == 1.25
      && changed.clips[1].motion == "Slow push")
  precondition(changed.ratio == "9:16" && changed.fps == 30 && changed.burn)
  let localPersian = try Plan.local(
    "شات ۲، ۳٫۵ ثانیه، رنگ گرم، تمرکز ۶۰٪ ۲۰٪، زوم ۴", project: targeted, selection: 0
  ).apply(targeted)
  precondition(
    localPersian.clips[1].seconds == 3.5 && localPersian.clips[1].detail?.x == 0.60
      && localPersian.clips[1].detail?.y == 0.2 && localPersian.clips[1].detail?.magnification == 4)
  for invalid in [
    "", "shot 0, mute", "Shot 7, 2 seconds", "Shot 2, 30 seconds, 40 seconds", "Focus 101% 30%",
    "Speed 4x", "4 fps", "zoom 15x", "remove everything", "shot 2, 2 seconds, shot 3, fade",
  ] {
    precondition((try? Plan.local(invalid, project: targeted, selection: 0)) == nil, invalid)
  }
  let reorderedPlan = try Plan.parse(
    #"{"summary":"Test","ratio":"4:5","frameRate":25,"showCaptions":false,"shots":[{"source":1,"seconds":2,"caption":"Check","grade":"Original","motion":"Still","transition":"Cut","detail":{"heading":"Zoom","brand":"Demo","x":0.25,"y":0.75,"magnification":4,"outline":true,"accent":"00FF66"}},{"source":1,"seconds":2,"caption":"Again","grade":"Original","motion":"Still","transition":"Cut"}],"narration":"","visualPrompt":""}"#
  )
  let doubled = try reorderedPlan.apply(targeted)
  precondition(
    doubled.clips.count == 2 && doubled.clips[0].id != doubled.clips[1].id
      && doubled.clips[0].id == tiedID)
  precondition(
    doubled.clips[0].detail?.magnification == 4 && doubled.layers[0].start == 0.1
      && doubled.sounds[0].offset == 0.2 && !doubled.burn)
  let removed = try Plan.local("Remove shot 2", project: targeted, selection: 1).apply(targeted)
  precondition(
    removed.sounds.count == 1 && removed.sounds[0].offset == 0.8 && removed.layers.isEmpty
      && removed.soundDraft?.isEmpty == true)
  let lost = try testDrawing.relinking(animBox, to: animBox)
  precondition(lost.layers.first?.asset?.drawing != nil)
  print(
    "English and Persian local edits, source indexes, duplicate, deletion, linked pointers, sound and relink OK"
  )
  let costs = WorkspaceStore(home.appendingPathComponent("Costs.sqlite").path)
  let customer = UUID()
  var item = UsageEntry(
    project: customer, provider: .router, action: "Plan edit", reserved: 0.35, characters: 41)
  try costs.write(changed, id: customer, active: true, reservation: item)
  let saved = try costs.usage(customer)
  precondition(saved.count == 1 && saved[0] == item && saved[0].status == .pending)
  item.status = .received
  item.usage = ReportedUsage(input: 100, output: 10, total: 110, credits: 0.14)
  try costs.saveUsage(item)
  let received = try costs.usage(customer)
  precondition(received.count == 1 && received[0].usage.total == 110)
  precondition(
    UsageEntry.csv(received).contains("100,10,110,0.14")
      && !UsageEntry.csv(received).contains("هر روز"))
  let otherID = UUID()
  do {
    try costs.write(targeted, id: otherID, active: true, reservation: item)
    preconditionFailure("cross-project reservation")
  } catch {}
  let unrelated = try costs.usage(otherID)
  precondition(unrelated.isEmpty && (try? costs.read(otherID)) == nil)
  let forecast = ProductionForecast(
    images: 2, videos: 1, voices: 4, effects: 3, takes: 2, imageRate: 0.1, videoRate: 1.2,
    voiceRate: 0.05, extra: 0.4)
  precondition(
    forecast.valid && forecast.attempts == 13 && forecast.unpriced == 3
      && abs(forecast.total - 3.4) < 0.00001)
  precondition(ProductionForecast.remaining(changed).voices == 0)
  print(
    "Atomic project reservations, usage isolation, CSV, status replacement and cost forecast OK")
  let plan = try Plan.parse(
    #"{"summary":"Launch","shots":[{"source":0,"seconds":3,"caption":"سلام","grade":"Solar dusk","motion":"Still","transition":"Fade"}],"narration":"Voice","visualPrompt":"Earth"}"#
  )
  let project = try plan.apply(p)
  precondition(project.clips.count == 1 && project.srt().contains("سلام"))
  let restored = try JSONDecoder().decode(Project.self, from: JSONEncoder().encode(p)).checked()
  precondition(restored == p)
  print("Edit plan, SRT, project OK")
} catch {
  print(error.localizedDescription)
  exit(1)
}
