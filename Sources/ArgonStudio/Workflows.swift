import SwiftUI
import UniformTypeIdentifiers

let briefs: [(String, String)] = [
  ("Ideas", "Pitch five distinct video concepts with audiences and objectives."),
  (
    "Production brief",
    "Create a brief covering audience, promise, distribution, timeline, risks, cost drivers and a production checklist."
  ),
  (
    "Creative directions",
    "Compare three creative directions. Propose palette, typography, motion, shot types, trending track names and tests."
  ),
  ("Script", "Write a timed two-column shooting script with voice, B-roll, pauses and CTA."),
  (
    "Storyboard",
    "Build a shot-by-shot storyboard with index, duration, action, lens, light, framing, audio and visual generation prompts."
  ),
  ("Assets", "Create a grouped asset list, licenses to check, shot schedule and dependencies."),
  (
    "Character bible",
    "Design an original character sheet with silhouette, proportions, palette, expressions, turnaround prompts and continuity rules."
  ),
  (
    "Research",
    "Research the subject using current public sources. Return links, dates, uncertainties and creative takeaways."
  ),
  (
    "Trend radar",
    "Check current public trend charts and platform sources for the target region. Report dated links and relevance. No lyrics, downloads or invented rankings."
  ),
  (
    "Trending songs",
    "Research trending song titles and artists for this audience. Include the social platform, country, observation date and public chart URL. Only recommend verifiable entries. Do not provide audio, lyrics or download links. I will provide my own files."
  ),
  (
    "A/B openings",
    "Propose three alternative hooks, first-frame visuals, thumbnail text and CTAs. Include an A/B test hypothesis."
  ),
  (
    "Translate",
    "Translate captions in order into the requested language. Preserve tone, names and boundaries."
  ),
  ("Retention", "Improve pacing and visual rhythm. Cut repetition and preserve the facts."),
  ("Loop", "Match the opening and closing visuals and suggest a spoken bridge for looping."),
  (
    "Continuity",
    "Check notes for consistency of light, character, camera direction and brand. Separate unknowns from observed evidence."
  ),
  (
    "Performance",
    "Compare share rate and average view time using only supplied results. Propose one experiment without inferring causality."
  ),
]
extension Studio {
  func briefAction(_ i: Int) {
    let references = library.filter { p.favorites.contains($0.id) }.map {
      $0.title + ": " + $0.prompt
    }.joined(separator: "\n")
    let metrics = p.metrics.map {
      "\($0.label) · \($0.views) views, \($0.shares) shares, \($0.seconds) average seconds"
    }.joined(separator: "\n")
    let input = [briefs[i].1, p.brief, references, i == 15 ? metrics : p.script].joined(
      separator: "\n")
    research = (7...9).contains(i)
    route(.codexCLI, (12...13).contains(i) && !p.clips.isEmpty ? "Plan edit" : "Write", input)
    showing = false
  }
  func storeLook() {
    guard let c = current, !lookName.isEmpty else { return }
    presets.append(
      Preset(
        title: lookName, grade: c.grade, motion: c.motion, cut: c.transition, font: p.font,
        ratio: p.ratio))
    lookName = ""
    storePresets()
  }
  func storePresets() {
    if let data = try? JSONEncoder().encode(presets) {
      UserDefaults.standard.set(data, forKey: "presets")
    }
  }
  func quality() -> [String] {
    var problems = [String]()
    if p.clips.isEmpty { problems.append("Add a shot to the timeline.") }
    for (i, c) in p.clips.enumerated() {
      let prefix = "Shot \(i+1) · "
      if !fm.fileExists(atPath: c.asset.url.path) {
        problems.append(prefix + "Missing " + c.asset.name)
      }
      if c.asset.path.hasPrefix("plate:pending-") {
        problems.append(prefix + "Replace the draft slate with real media.")
      }
      if c.seconds < 0.3 { problems.append(prefix + "Review rapid cut.") }
    }
    problems += p.captionNotes
    problems += p.soundWarnings
    for a in p.sounds {
      if a.role == "Music" && a.license.isEmpty {
        problems.append("Record rights for " + a.asset.name)
      }
      if a.offset + a.length > p.duration {
        problems.append("Audio extends past picture · " + a.asset.name)
      }
      if !fm.fileExists(atPath: a.asset.url.path) { problems.append("Missing " + a.asset.name) }
    }
    for l in p.layers where l.visible {
      if l.start >= p.duration { problems.append("Layer outside picture.") }
      if let a = l.asset, !fm.fileExists(atPath: a.url.path) {
        problems.append("Missing layer " + a.name)
      }
    }
    if p.burn && !p.backdrop { problems.append("Check caption contrast on light footage.") }
    if p.position > 0.82 {
      problems.append("Check bottom caption clearance against platform controls.")
    }
    if p.sounds.isEmpty && !p.clips.contains(where: { $0.asset.audio }) {
      problems.append("This timeline exports without audio.")
    }
    return problems
  }
  func archive() {
    let o = NSOpenPanel()
    o.canChooseDirectories = true
    o.canChooseFiles = false
    o.canCreateDirectories = true
    guard o.runModal() == .OK, let root = o.url else { return }
    let dir = root.appendingPathComponent("Argon-" + UUID().uuidString.prefix(8))
    let snapshot = p
    showing = false
    startJob("Copying local project") { _ in
      try await Task.detached { try snapshot.package(at: dir) }.value
      self.status = "Portable folder ready"
      NSWorkspace.shared.open(dir)
    }
  }
  func analyzeVideo() {
    guard let a = current?.asset else { return }
    showing = false
    startJob("Analyzing reference cuts") { r in
      let report = try await Task.detached { try r.inspect(a).description }.value
      self.history.add("Local reference · " + a.name, "Analyze source", report)
      self.result = report
      self.inspector = 0
      self.page = 0
      self.status = "Reference analysis complete"
    }
  }
  func autoFrame(all: Bool) {
    let clips = all ? p.clips : [current].compactMap { $0 }
    guard !clips.isEmpty else { return }
    startJob("Measuring visual centers") { r in
      let focus = try await Task.detached {
        var positions = [UUID: CGPoint]()
        for clip in clips {
          let frame = try r.statistics(
            clip.asset, start: clip.start, length: clip.seconds * clip.meanSpeed, budget: 24)
          var x = frame.center(\.focusX)
          var y = frame.center(\.focusY)
          for _ in 0..<clip.tone.quarterTurns { (x, y) = (1 - y, x) }
          if clip.tone.mirrored { x = 1 - x }
          positions[clip.id] = CGPoint(x: x, y: y)
        }
        return positions
      }.value
      var q = self.p
      q.fit = false
      for i in q.clips.indices {
        if let point = focus[q.clips[i].id] {
          q.clips[i].tone.focusX = point.x
          q.clips[i].tone.focusY = point.y
        }
      }
      self.p = q
      self.status = "Centered \(focus.count) shots · check the crop in Preview"
    }
  }
  func inspectRender() {
    let snapshot = p
    showing = false
    startJob("Reviewing a preview render") { r in
      let report = try await Task.detached {
        let dir = try tempDir()
        defer { try? fm.removeItem(at: dir) }
        let url = dir.appendingPathComponent("Review.mp4")
        try r.render(snapshot, to: url, edge: 360)
        return try r.review(r.probe(url), project: snapshot)
      }.value
      self.result = report
      self.history.add(self.p.name + " · Output review", "Inspect preview", report)
      self.inspector = 0
      self.page = 0
      self.hideInspector = false
      self.status = "Preview checked · report in History"
    }
  }
  func engine(_ kind: String, composition: String, blenderFPS: Int = 24) {
    let open = NSOpenPanel()
    open.title =
      kind == "Blender"
      ? "Select a trusted .blend project"
      : kind == "Remotion"
        ? "Select a trusted entry file in a Remotion project"
        : "Select a trusted ComfyUI API workflow JSON"
    guard open.runModal() == .OK, let u = open.url else { return }
    let confirm = NSAlert()
    confirm.messageText = "Run \(kind) on \(u.lastPathComponent)?"
    confirm.informativeText =
      "Use only trusted projects. Third-party code and nodes can access files and networks. The app will import the result."
    confirm.addButton(withTitle: "Run")
    confirm.addButton(withTitle: "Cancel")
    guard confirm.runModal() == .alertFirstButtonReturn else { return }
    let file = generated.appendingPathComponent(UUID().uuidString + ".mp4")
    showing = false
    startJob("Running " + kind) { r in
      try makeDir(self.generated)
      let asset = try await Task.detached {
        if kind == "ComfyUI" {
          let output = try await localWorkflow(
            u, output: file.deletingPathExtension().appendingPathExtension("png"))
          return try r.probe(output)
        } else if kind == "Blender" {
          guard u.pathExtension == "blend" else { throw Failure("Select a .blend project.") }
          let tmp = try tempDir()
          defer { try? fm.removeItem(at: tmp) }
          try r.exec(
            blender,
            [
              "--background", "--factory-startup", "--disable-autoexec", u.path, "-o",
              tmp.appendingPathComponent("frame-######").path, "-F", "PNG", "-a",
            ], limit: 7200)
          let names = try fm.contentsOfDirectory(atPath: tmp.path).filter { $0.hasSuffix(".png") }
            .sorted()
          guard let first = names.first, let index = Int(first.dropFirst(6).prefix(6)) else {
            throw Failure("No PNG frames from Blender.")
          }
          try r.exec(
            ff,
            [
              "-v", "error", "-framerate", String(blenderFPS), "-start_number", String(index), "-i",
              tmp.appendingPathComponent("frame-%06d.png").path, "-pix_fmt", "yuv420p", "-c:v",
              "libx264", file.path,
            ])
        } else {
          guard composition.range(of: "^[A-Za-z0-9-]+$", options: .regularExpression) != nil else {
            throw Failure("Enter a composition ID.")
          }
          var dir = u.deletingLastPathComponent()
          for _ in 0..<6 {
            if fm.isExecutableFile(
              atPath: dir.appendingPathComponent("node_modules/.bin/remotion").path)
            {
              break
            }
            dir = dir.deletingLastPathComponent()
          }
          let cli = dir.appendingPathComponent("node_modules/.bin/remotion")
          guard fm.isExecutableFile(atPath: cli.path) else {
            throw Failure("Select an entry file in a project with @remotion/cli installed.")
          }
          var args = ["render", u.path, composition, file.path, "--muted"]
          if let chrome = LocalTool.chrome.detected {
            args.append("--browser-executable=" + chrome)
          }
          try r.exec(cli.path, args, dir: dir, limit: 7200)
        }
        return try r.probe(file)
      }.value
      self.add(asset)
      self.page = 0
      self.status = "Rendered with " + kind
    }
  }
}
func localWorkflow(_ url: URL, output: URL) async throws -> URL {
  typealias M = [String: Any]
  let workflow = try JSONSerialization.jsonObject(with: Data(contentsOf: url))
  let base = "http://127.0.0.1:8188"
  func load(_ path: String, body: M? = nil) async throws -> Data {
    guard let location = URL(string: base + path) else { throw Failure("Invalid local URL.") }
    var req = URLRequest(url: location)
    if let body {
      req.httpMethod = "POST"
      req.setValue("application/json", forHTTPHeaderField: "Content-Type")
      req.httpBody = try JSONSerialization.data(withJSONObject: body)
    }
    let (data, resp) = try await Client.secure.data(for: req)
    guard (resp as? HTTPURLResponse)?.statusCode == 200 else {
      throw Failure("ComfyUI did not accept the workflow.")
    }
    return data
  }
  let data = try await load("/prompt", body: ["prompt": workflow])
  guard let job = (try JSONSerialization.jsonObject(with: data) as? M)?["prompt_id"] as? String,
    UUID(uuidString: job) != nil
  else { throw Failure("Missing local job ID.") }
  for _ in 0..<360 {
    try await Task.sleep(nanoseconds: 2_000_000_000)
    let report = try await load("/history/" + job)
    if let obj = (try JSONSerialization.jsonObject(with: report) as? M)?[job] as? M {
      if let results = obj["outputs"] as? [String: M] {
        for node in results.values {
          if let image = (node["images"] as? [M])?.first {
            var query = URLComponents()
            query.queryItems = ["filename", "subfolder", "type"].map {
              URLQueryItem(name: $0, value: image[$0] as? String ?? "")
            }
            let imageData = try await load("/view?" + (query.percentEncodedQuery ?? ""))
            try imageData.write(to: output)
            return output
          }
        }
      }
      throw Failure("No output image in ComfyUI history. Check the local queue.")
    }
  }
  throw Failure("Local workflow timed out. Check ComfyUI before submitting again.")
}
