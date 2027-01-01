import AppKit

@main struct Tutorial {
  static func main() throws {
    let cwd = URL(fileURLWithPath: fm.currentDirectoryPath)
    let dist = cwd.appendingPathComponent("work/tutorial")
    let name = CommandLine.arguments.contains("--fa") ? "Screen-Tutorial" : "Screen-Demo"
    let full = CommandLine.arguments.contains("--full")
    let narrate =
      CommandLine.arguments.contains("--fa") || CommandLine.arguments.contains("--speak")
    let r = Runner()
    let folder = try tempDir()
    defer { try? fm.removeItem(at: folder) }
    let saved = dist.appendingPathComponent(name + "-Folder.txt")
    let p: Project
    if CommandLine.arguments.contains("--reuse") {
      let path = try String(contentsOf: saved, encoding: .utf8)
      p = try Project.loadFile(URL(fileURLWithPath: path).appendingPathComponent("Project.argon")).0
    } else {
      p = try StarterFilm.make(
        r, images: cwd.appendingPathComponent("Documentation/Images"), folder: folder,
        persian: name == "Screen-Tutorial", narrate: narrate, includeEffects: narrate)
    }
    let project = dist.appendingPathComponent("Project-" + UUID().uuidString)
    try p.package(at: project)
    let (q, portable) = try Project.loadFile(project.appendingPathComponent("Project.argon"))
    precondition(
      portable && q.clips.count == 6 && q.layers.count == 6 && q.soundDraft?.count == 12
        && q.duration == 24)
    precondition(
      q.layers.allSatisfy { $0.asset?.drawing != nil } && q.clips.allSatisfy { $0.detail != nil })
    let movie = dist.appendingPathComponent(name + (full ? "-1080" : "-540") + ".mp4")
    let tmp = folder.appendingPathComponent("Output.mp4")
    try r.render(q, to: tmp, edge: full ? 1080 : 540) { print($0) }
    let output = try r.probe(tmp)
    precondition(output.audio == narrate && abs(output.length - 24) < 0.05)
    for sound in q.sounds where sound.role == "Voice" {
      print("Voice", number(sound.offset), number(sound.length))
    }
    print(q.captionNotes, q.soundWarnings, try r.review(output, project: q))
    try q.srt().write(
      to: project.appendingPathComponent("Captions.srt"), atomically: true, encoding: .utf8)
    let usage = """
      Open Project.argon with Argon Studio 0.2 or later. Keep Media with it.
      In Editor, select a shot and use Inspector → Replace to select your own image or recording.
      Turn on Live, edit the heading and click the control to magnify under Screen detail.
      The animated pointer follows the selected control. Use Pointer for an arrow or click pulse.
      Editing this layer in Drawing detaches the automatic pointer.
      Edit the script in Sound studio. Review permission, scope and price before using online voices.
      The sample images are from this project's isolated demo session. No music is included.
      """
    try usage.write(
      to: project.appendingPathComponent("Read me.txt"), atomically: true, encoding: .utf8)
    try Data(contentsOf: tmp).write(to: movie, options: .atomic)
    try project.path.write(
      to: dist.appendingPathComponent(name + "-Folder.txt"), atomically: true, encoding: .utf8)
    print("Rendered", movie.lastPathComponent, "from portable project")
  }
}
