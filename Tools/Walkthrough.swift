import AppKit

/// A reproducible product walkthrough from the app's own sample windows.
/// Use --fa only with a local Persian Piper installation.
@main struct Walkthrough {
  struct Step {
    let file: String
    let title: [String]
    let copy: [String]
    let narration: String
    let seconds: Double
  }
  static let scenes = [
    Step(
      file: "editor", title: ["Make a", "product", "video."],
      copy: ["Your footage. Your words.", "An editable cut."],
      narration: "برای پروژه‌ات یه ویدیو می‌خوای؟", seconds: 4),
    Step(
      file: "brief", title: ["Start with", "what", "changed."],
      copy: ["Add one real example.", "Pick an audience."],
      narration: "اول بگو چه چیزی عوض شده. مخاطبت کیه؟", seconds: 4),
    Step(
      file: "community", title: ["Try an", "editing", "prompt."],
      copy: ["Watch the example.", "Make the prompt yours."],
      narration: "نمونه‌ها رو ببین، بعد متن رو برای خودت تغییر بده.", seconds: 4.75),
    Step(
      file: "create", title: ["Plan it", "shot by", "shot."],
      copy: ["Bring your recording", "or find missing footage."],
      narration: "فیلمت رو وارد کن، یا برای هر بخش تصویر پیدا کن.", seconds: 5),
    Step(
      file: "sound", title: ["Give it", "a voice."],
      copy: ["Time every line.", "Keep effects separate."],
      narration: "می‌تونی صدای خودت رو ضبط کنی، یا گوینده انتخاب کنی.", seconds: 4.5),
    Step(
      file: "editor", title: ["Review", "the cut."],
      copy: ["Check the whole mix.", "Export when ready."],
      narration: "حالا ویدیو رو ببین و خروجی بگیر.", seconds: 3.75),
  ]
  static func color(_ rgb: Int) -> NSColor {
    NSColor(
      srgbRed: Double(rgb >> 16) / 255, green: Double((rgb >> 8) & 255) / 255,
      blue: Double(rgb & 255) / 255, alpha: 1)
  }
  static func plate(_ n: Int, _ step: Step, file: URL) throws {
    let image = NSImage(size: NSSize(width: 1920, height: 1080))
    image.lockFocus()
    let mint = color(0x86f2cb)
    let dim = color(0xb8c8c8)
    let ink = color(0x0c1216)
    let blue = color(0x233b47)
    NSGradient(starting: ink, ending: blue)!.draw(
      in: NSRect(x: 0, y: 0, width: 1920, height: 1080), angle: 17)
    let glow = NSGradient(
      starting: mint.withAlphaComponent(0.22), ending: mint.withAlphaComponent(0))!
    glow.draw(
      in: NSRect(x: 450, y: -90, width: 1800, height: 1450),
      relativeCenterPosition: NSPoint(x: 0.42, y: 0.4))
    func draw(
      _ value: String, _ x: Double, _ y: Double, _ size: Double, _ weight: NSFont.Weight,
      _ hue: NSColor, mono: Bool = false, limit: Double = 480
    ) {
      var px = size
      var line = NSAttributedString(string: "")
      repeat {
        let font =
          mono
          ? NSFont.monospacedSystemFont(ofSize: px, weight: weight)
          : NSFont.systemFont(ofSize: px, weight: weight)
        line = NSAttributedString(
          string: value,
          attributes: [.font: font, .foregroundColor: hue, .kern: mono ? 1.5 : -px * 0.025])
        px -= 1
      } while line.size().width > limit && px > 12
      line.draw(at: NSPoint(x: x, y: 1080 - y - line.size().height))
    }
    for i in 0...2 {
      let x = 84.0 + Double(i) * 15.0
      let len = 34.0 - Double(i) * 7
      let path = NSBezierPath()
      path.move(to: NSPoint(x: x, y: 975))
      path.line(to: NSPoint(x: x + len * 0.47, y: 975 + len))
      path.lineWidth = 9
      mint.setStroke()
      path.stroke()
    }
    draw("Argon Studio", 150, 69, 32, .semibold, .white)
    for i in 0..<scenes.count {
      let rect = NSRect(x: 84 + i * 54, y: 837, width: 44, height: 6)
      (i == n ? mint : dim.withAlphaComponent(0.24)).setFill()
      NSBezierPath(roundedRect: rect, xRadius: 3, yRadius: 3).fill()
    }
    draw(
      String(format: "%02d   /   %02d", n + 1, scenes.count), 84, 264, 24, .semibold, mint,
      mono: true)
    for (i, part) in step.title.enumerated() {
      draw(
        part, 78, 336 + Double(i) * 103, 100, .bold, i == step.title.count - 1 ? mint : .white,
        limit: 504)
    }
    for (i, line) in step.copy.enumerated() {
      draw(line, 84, 714 + Double(i) * 47, 36, .medium, dim)
    }
    let pane = NSRect(x: 599, y: 190, width: 1278, height: 742)
    for outline in 0...8 {
      let u = Double(outline) * 3
      NSColor.black.withAlphaComponent(0.017).setFill()
      NSBezierPath(roundedRect: pane.insetBy(dx: -u, dy: -u), xRadius: 24 + u, yRadius: 24 + u)
        .fill()
    }
    let path = NSBezierPath(roundedRect: pane, xRadius: 24, yRadius: 24)
    color(0x121316).setFill()
    path.fill()
    path.lineWidth = 2
    dim.withAlphaComponent(0.25).setStroke()
    path.stroke()
    image.unlockFocus()
    let pixels = NSBitmapImageRep(data: image.tiffRepresentation!)!
    try pixels.representation(using: .png, properties: [:])!.write(to: file)
  }
  static func main() throws {
    let cwd = URL(fileURLWithPath: fm.currentDirectoryPath)
    let images = cwd.appendingPathComponent("Documentation/Images")
    let output = cwd.appendingPathComponent("work/walkthrough")
    try makeDir(output)
    let dir = try tempDir()
    defer { try? fm.removeItem(at: dir) }
    let speech = CommandLine.arguments.contains("--fa")
    var p = Project()
    p.name = "Argon Studio · Feature overview"
    p.fps = 30
    p.ratio = "16:9"
    p.fit = true
    p.brandName = "Argon Studio"
    p.palette = "#86f2cb #0c1216 #233b47"
    p.position = 0.907
    p.burn = speech
    p.backdrop = false
    p.subtitleSize = 0.86
    p.captionDesign = "cap-fa"
    p.audience = "Independent creators"
    p.episode = ContentBrief(
      kind: .demo, subject: "Making a product video in Argon Studio",
      opening: scenes.first!.narration,
      facts: scenes.dropFirst().dropLast().map(\.narration).joined(separator: "\n"),
      closing: scenes.last!.narration, language: "Persian", runtime: 26, ratio: "16:9",
      audience: p.audience, narrate: speech, effects: speech)
    let r = Runner()
    var events = [SoundCue]()
    for (i, step) in scenes.enumerated() {
      let cursor = p.duration
      let path = dir.appendingPathComponent("Frame-\(i+1).png")
      try plate(i, step, file: path)
      let still = try r.probe(path)
      let picture = try r.probe(images.appendingPathComponent(step.file + ".jpg"))
      p.media += [still, picture]
      p.episode?.sources.append(picture.id)
      let shot = Clip(asset: still, seconds: step.seconds, caption: speech ? step.narration : "")
      p.clips.append(shot)
      let y = 0.48
      var layer = Layer(
        asset: picture, start: cursor, duration: step.seconds, x: 0.645, y: y + 0.022, endX: 0.645,
        endY: y, size: 0.646, fade: i > 0 && i < scenes.count - 1)
      layer.keys = [
        LayerKey(fraction: 0.13, x: 0.645, y: y), LayerKey(fraction: 0.92, x: 0.645, y: y),
      ]
      layer.smooth = true
      p.layers.append(layer)
      if speech {
        events.append(
          SoundCue(
            kind: .speech, shot: shot.id, delay: 0.27, duration: step.seconds - 0.48,
            text: step.narration, gain: 0.93, voiceLine: shot.id))
        let fx = ["Soft brush", "Key press", "Paper slide", "Soft tap", "Air sweep", "Soft tap"][i]
        events.append(
          SoundCue(
            kind: .effect, shot: shot.id, delay: 0.055, duration: Foley.length(fx), text: fx,
            effect: fx, gain: 0.128))
      }
    }
    p.soundDraft = events
    var v = VoiceOptions.saved()
    v.service = .piper
    if let path = ProcessInfo.processInfo.environment["ARGON_PIPER"] { v.piper = path }
    if let voice = ProcessInfo.processInfo.environment["ARGON_VOICE"] { v.modelPath = voice }
    for event in events {
      let result = try r.prepareSound(event, options: v, folder: dir)
      try p.applySound(event, produced: result)
      print(result.role, number(result.asset.length), number(event.duration))
    }
    let key = speech ? "Argon-Walkthrough" : "Project-tour"
    let url = output.appendingPathComponent(key + ".mp4")
    let edge = speech ? 1080 : 720
    try r.render(p, to: url, edge: edge)
    let check = try r.probe(url)
    precondition(check.audio == speech && abs(check.length - p.duration) < 0.05)
    print("Review", p.captionNotes, p.soundWarnings, try r.review(check, project: p))
    if speech {
      let project = output.appendingPathComponent("Project-" + UUID().uuidString)
      try p.package(at: project)
      let (restored, portable) = try Project.loadFile(
        project.appendingPathComponent("Project.argon"))
      precondition(portable && restored.layers.count == 6 && restored.sounds.count == 12)
      try p.srt().write(
        to: project.appendingPathComponent("Captions.srt"), atomically: true, encoding: .utf8)
      try project.path.write(
        to: output.appendingPathComponent("LastFolder.txt"), atomically: true, encoding: .utf8)
    }
  }
}
