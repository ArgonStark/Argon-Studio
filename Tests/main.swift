import AppKit
import Foundation

do {
  let home = try tempDir()
  defer { try? fm.removeItem(at: home) }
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
  let still = try r.statistics(p.media[0])
  precondition(still.frames.count == 1 && (0...1).contains(still.center(\.focusX)))
  print("Rust image analysis, crop center and peak level QC OK")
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
  let proxy = proxyTest.shotProxy(1)
  precondition(abs((proxy.layers.first?.timeOrigin ?? 0) - 0.6) < 0.01)
  try r.render(proxy, to: home.appendingPathComponent("proxy.mp4"), edge: 270)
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
