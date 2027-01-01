import SwiftUI

enum EngineKit: String, Identifiable, CaseIterable {
  case remotion = "Remotion"
  case blender = "Blender"
  var id: String { rawValue }
  var entry: String { self == .blender ? "studio.py" : "index.jsx" }
  var settings: String { self == .blender ? "scene.json" : "story.json" }
  var directory: URL { resources.appendingPathComponent("Engines/" + rawValue) }
  var code: String {
    (try? String(contentsOf: directory.appendingPathComponent(entry), encoding: .utf8)) ?? ""
  }
  var guide: String {
    switch self {
    case .remotion:
      return """
        # Story

        This silent, editable motion typography composition uses your shot captions, colors and durations.
        The footage, private settings and sound files stay in the Argon project.
        Edit story.json or index.jsx. Review the dependencies and Remotion terms before installation.
        Run npm ci in this directory, then npm start to edit in Remotion Studio or npm run render to export.
        From Argon Studio, choose Remotion composition and select index.jsx. The composition ID is Story.
        https://www.remotion.dev/docs/cli/render
        """
    case .blender:
      return """
        # Orbit

        Open Studio.blend in Blender to edit the model, materials, lights, keyframes and camera.
        Edit scene.json to change the render settings and studio.py to change the model.
        To rebuild with Blender on your PATH, run the following in this folder.

            blender --background --factory-startup --disable-autoexec --python-exit-code 1 --python studio.py -- scene.json Revised.blend

        Import any trusted .blend animation through Production desk → Engines at its original frame rate.
        """
    }
  }
  func payload(_ project: Project, edge: Int, seconds: Double, samples: Int) throws -> Data {
    let (w, h) = dimensions(project.ratio, edge)
    guard rates.contains(project.fps), (0.25...120).contains(seconds), (1...256).contains(samples)
    else { throw Failure("Check the animation settings.") }
    let defaults = ["#93EACC", "#FFC388", "#B8ADFF", "#79BDF7"]
    let custom = project.palette.matches(of: try Regex("#[A-Fa-f0-9]{6}")).map {
      String(project.palette[$0.range])
    }
    let colors = custom.isEmpty ? defaults : custom
    var obj: [String: Any] = ["width": w, "height": h, "fps": project.fps]
    if self == .remotion {
      guard !project.clips.isEmpty else { throw Failure("Add one or more shots first.") }
      obj["name"] = project.name
      let offsets = MediaCore.offsets(project.clips.map(\.seconds))
      obj["scenes"] = project.clips.enumerated().map { i, c -> [String: Any] in
        let color =
          paletteGrades.first { $0.title == c.grade }?.colors[3] ?? colors[i % colors.count]
        let text =
          project.cues.first { $0.start < offsets[i + 1] && $0.end > offsets[i] }?.text ?? c.caption
        return [
          "title": text.isEmpty ? "Scene \(i+1)" : text, "seconds": c.seconds, "accent": color,
        ]
      }
    } else {
      obj["seconds"] = seconds
      obj["samples"] = samples
      obj["accent"] = colors[0]
    }
    return try JSONSerialization.data(
      withJSONObject: obj, options: [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes])
  }
  func export(_ folder: URL, code: String, config: Data, buildWith runner: Runner?) throws {
    guard !code.isEmpty, !fm.fileExists(atPath: folder.path) else {
      throw Failure("Choose a fresh export folder and check the source code.")
    }
    try makeDir(folder)
    try code.write(to: folder.appendingPathComponent(entry), atomically: true, encoding: .utf8)
    try config.write(to: folder.appendingPathComponent(settings), options: .atomic)
    try guide.write(
      to: folder.appendingPathComponent("README.md"), atomically: true, encoding: .utf8)
    if self == .remotion {
      for file in ["package.json", "package-lock.json"] {
        try fm.copyItem(
          at: directory.appendingPathComponent(file), to: folder.appendingPathComponent(file))
      }
    } else if let runner {
      try runner.exec(
        blenderPath(),
        [
          "--background", "--factory-startup", "--disable-autoexec", "--python-exit-code", "1",
          "--python", folder.appendingPathComponent(entry).path, "--",
          folder.appendingPathComponent(settings).path,
          folder.appendingPathComponent("Studio.blend").path,
        ], dir: folder, limit: 180)
      guard fm.fileExists(atPath: folder.appendingPathComponent("Studio.blend").path) else {
        throw Failure("Blender did not create a scene. Check the script.")
      }
    }
  }
  private func blenderPath() -> String { LocalTool.blender.path }
}

struct KitEditor: View {
  @EnvironmentObject var s: Studio
  @State var kit = EngineKit.remotion
  @State var sources = [EngineKit: String]()
  @State var samples = 8
  @State var seconds = 4.0
  @State var size = 540
  @State var notice = ""
  func save(build: Bool) {
    let tool = kit
    let code = sources[tool] ?? tool.code
    if build {
      let alert = NSAlert()
      alert.messageText = "Create an editable Blender project?"
      alert.informativeText =
        "Blender will run the Python code shown here on your Mac. Only run code you trust. No rendering is started."
      alert.addButton(withTitle: "Build scene")
      alert.addButton(withTitle: "Cancel")
      guard alert.runModal() == .alertFirstButtonReturn else { return }
    }
    let panel = NSOpenPanel()
    panel.canChooseDirectories = true
    panel.canChooseFiles = false
    panel.canCreateDirectories = true
    panel.prompt = "Save kit here"
    guard panel.runModal() == .OK, let root = panel.url else { return }
    let folder = root.appendingPathComponent(
      "Argon-" + kit.rawValue + "-" + UUID().uuidString.prefix(6))
    do {
      let data = try kit.payload(s.p, edge: size, seconds: seconds, samples: samples)
      s.showing = false
      s.startJob("Preparing " + tool.rawValue + " files") { r in
        try await Task.detached {
          try tool.export(folder, code: code, config: data, buildWith: build ? r : nil)
        }.value
        NSWorkspace.shared.open(folder)
        s.status = tool.rawValue + " project ready"
      }
    } catch { notice = error.localizedDescription }
  }
  var body: some View {
    VStack(alignment: .leading, spacing: 10) {
      HStack {
        Picker("Code", selection: $kit) {
          ForEach(EngineKit.allCases) { Text($0.rawValue).tag($0) }
        }.pickerStyle(.segmented)
        Picker("Short edge", selection: $size) {
          ForEach([360, 540, 720, 1080, 2160], id: \.self) { Text(String($0)) }
        }.frame(width: 165)
        Text(s.p.ratio + " · " + String(s.p.fps) + " fps").foregroundStyle(Color.muted)
      }
      if kit == .blender {
        Text(
          "Original 3D studio set with camera animation. Uses the first hex color in your brand palette."
        )
        HStack {
          Stepper(
            "Duration  \(seconds, specifier:"%.1f") s", value: $seconds, in: 0.5...120, step: 0.5)
          Stepper("Samples  \(samples)", value: $samples, in: 1...256)
        }
      } else {
        Text(
          "Turn \(s.p.clips.count) captions and shot timings into a silent typography animation. Install the kit’s dependencies with npm ci. Select index.jsx in Remotion composition and use Story as its ID."
        )
      }
      TextEditor(text: Binding(get: { sources[kit] ?? kit.code }, set: { sources[kit] = $0 })).font(
        .system(size: 11, design: .monospaced)
      ).frame(height: 187).scrollContentBackground(.hidden).padding(10).background(
        .black.opacity(0.26), in: RoundedRectangle(cornerRadius: 10))
      HStack {
        Button("Save editable kit…") { save(build: false) }
          .disabled(s.busy || (kit == .remotion && s.p.clips.isEmpty))
        if kit == .blender {
          Button("Build .blend…") { save(build: true) }.disabled(
            s.busy || LocalTool.blender.detected == nil)
        }
        Spacer()
        Button("Reset source") { sources[kit] = nil }.disabled(sources[kit] == nil)
      }
      if !notice.isEmpty { Text(notice).foregroundStyle(.orange) }
    }
  }
}
