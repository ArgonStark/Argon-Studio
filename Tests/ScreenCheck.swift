import AppKit

@main struct ScreenCheck {
  static func main() throws {
    let args = CommandLine.arguments
    let local = args.contains("--ocr")
    let runner = Runner()
    let root = URL(fileURLWithPath: fm.currentDirectoryPath)
    let folder = try tempDir()
    defer { try? fm.removeItem(at: folder) }
    let a = try runner.probe(root.appendingPathComponent("Documentation/Images/guide.jpg"))
    let b = try runner.probe(root.appendingPathComponent("Documentation/Images/continuity.jpg"))
    var p = Project()
    p.media = [a, b]
    p.allowed = ["Codex"]
    p.charges = ["Codex": 1.5]
    p.brandName = "Studio"
    p.episode = ContentBrief(
      kind: .demo, subject: "Teach a feature", facts: "Make a guide.\nLink it.", runtime: 9,
      ratio: "9:16")
    let data = #"""
      {"title":"Teach a feature","ratio":"9:16","shots":[
       {"title":"Three poses","keywords":"control","source":1,"seconds":2,"focusLabel":"Create three poses","caption":"Choose a color.","voiceover":"Choose a color for your video guide."},
       {"title":"Add to the cut","keywords":"control","source":2,"seconds":3,"caption":"Choose “Link to 3 shots”.","voiceover":"Link the drawing to a shot."},
       {"title":"Review the result","keywords":"frames","source":2,"seconds":3,"caption":"Check the result.","focusLabel":"Render frames","voiceover":"Compare the images side by side."}
      ]}
      """#
    p.storyboard = try Storyboard.parse(data, brief: "Make a guide.", project: p)
    var missing = p
    missing.storyboard!.shots[0].assetID = nil
    precondition((try? ScreenCut(project: missing)) == nil)
    var cut = try ScreenCut(project: p)
    precondition(
      cut.unresolved == 3 && cut.speech == .plan && cut.steps[1].label == "Link to 3 shots")
    let initial = p
    var options = VoiceOptions()
    options.service = .router
    options.externalEffects = true
    precondition((try? cut.build(p, runner: runner, folder: folder, voice: options)) == nil)
    let places = [(0.249, 0.371), (0.093, 0.578), (0.721, 0.252)]
    for i in cut.steps.indices {
      if local {
        let screen = try runner.screenRead(cut.steps[i].clip, at: 0)
        let exact = cut.steps[i].findUnique(in: screen, ratio: cut.ratio)
        print("Locate", cut.steps[i].label, exact, cut.steps[i].style.x, cut.steps[i].style.y)
        guard exact, abs(cut.steps[i].style.x - places[i].0) < 0.035,
          abs(cut.steps[i].style.y - places[i].1) < 0.035
        else {
          print(screen.labels.map(\.text).filter { $0.contains("Link") || $0.contains("frames") })
          throw Failure("The demonstration control did not match on shot \(i+1).")
        }
      } else {
        cut.steps[i].point(places[i].0, places[i].1)
      }
    }
    cut.addClicks = true
    if args.contains("--speak") { cut.speech = .mac }
    let movie = try cut.build(p, runner: runner, folder: folder, voice: options)
    let generated = movie.sounds.filter { $0.role == "Voice" }
    precondition(
      (cut.speech == .mac ? generated.count == 3 : generated.isEmpty)
        && movie.sounds.filter({ $0.role == "Effect" }).count == 3 && movie.soundDraft?.count == 6)
    precondition(
      movie.allowed.isEmpty && movie.spend == 0 && movie.clips.count == 3 && movie.layers.count == 3
    )
    precondition(
      movie.layers.allSatisfy { $0.marker != nil } && movie.episode?.sources == [a.id, b.id])
    precondition(
      movie.layers.map(\.start)
        == movie.clips.indices.map { movie.clips.prefix($0).reduce(0) { $0 + $1.seconds } + 0.48 })
    precondition(movie.soundWarnings.isEmpty && movie.duration >= 8 && p == initial)
    let assembled = try ScreenCut(project: movie)
    precondition(assembled.unresolved == 0 && assembled.focusedCount == 3)
    let portable = folder.appendingPathComponent("Portable")
    try movie.package(at: portable)
    let check = try Project.loadFile(portable.appendingPathComponent("Project.argon")).0
    precondition(
      check.storyboard == movie.storyboard && check.clips[1].detail == movie.clips[1].detail)
    let file = folder.appendingPathComponent("Export.mp4")
    try runner.render(check, to: file, edge: 360)
    let result = try runner.probe(file)
    precondition(result.audio && abs(result.length - movie.duration) < 0.1)
    if local {
      try Data(contentsOf: file).write(
        to: root.appendingPathComponent("work/testsuite/Screen-cut.mp4"), options: .atomic)
    }
    cut.pointer = .none
    cut.speech = .off
    cut.addClicks = false
    cut.steps[1].framed = false
    let silent = try cut.build(p, runner: runner, folder: folder, voice: options)
    precondition(silent.sounds.isEmpty && silent.layers.isEmpty && silent.clips[1].detail == nil)
    print(
      "First cut, independent project, focused controls, sound cues, local effects, archive and export OK"
    )
  }
}
