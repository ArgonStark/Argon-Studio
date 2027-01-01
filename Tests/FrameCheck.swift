import Foundation

@main struct FrameCheck {
  static func main() throws {
    let live = CommandLine.arguments.contains("--live")
    let ocr = live || CommandLine.arguments.contains("--ocr")
    let runner = Runner()
    let root = URL(fileURLWithPath: fm.currentDirectoryPath)
    let a = try runner.probe(root.appendingPathComponent("Prompts/media/studio-feature-demo.mp4"))
    let still = try runner.probe(root.appendingPathComponent("Documentation/Images/editor.jpg"))
    precondition((try? FrameSample.points(in: a, start: -1, end: a.length, count: 3)) == nil)
    precondition((try? FrameSample.points(in: a, start: 0, end: a.length, count: 25)) == nil)
    var frames = try runner.sampleFrames(a, start: 1, end: 21, count: 4, recognize: false)
    let other = try runner.sampleFrames(still, start: 0, end: 0, count: 3, recognize: ocr)
    precondition(frames.count == 4 && other.count == 1)
    precondition(frames[2].time == 11 && Set(frames.map(\.jpeg)).count == 4)
    precondition(frames.allSatisfy { $0.text.isEmpty && !$0.review })
    frames.append(contentsOf: other)
    frames[0].review = true
    frames[2].review = true
    frames[4].review = true
    let testWord = ControlLabel(
      text: "Create three poses", rect: CGRect(x: 0.18, y: 0.30, width: 0.13, height: 0.03),
      confidence: 1)
    let plate = ProductStage(1080, 1920)
    let focus = testWord.focus(ScreenDetail(), stage: plate, aspect: 16 / 9)
    precondition(abs(focus.x - 0.245) < 0.0001 && abs(focus.y - 0.315) < 0.0001 && focus.valid)
    precondition(ControlLabel.quoted("روی «Save kit» بزن.") == "Save kit")
    precondition(ControlLabel.quoted("Choose “One” or “Two”") == nil)
    precondition(
      ControlLabel.matches([testWord], for: "  Create THREE poses…", whole: true) == [testWord])
    precondition(
      ControlLabel.matches([testWord, testWord], for: "create three poses", whole: true).count == 2)
    precondition(ControlLabel.matches([testWord], for: "poses", whole: true).isEmpty)
    precondition(ControlLabel.matches([testWord], for: "poses", whole: false) == [testWord])
    let screen = try runner.probe(root.appendingPathComponent("Documentation/Images/guide.jpg"))
    let c = Clip(asset: screen)
    let guide = try runner.screenRead(c, at: 0, recognize: ocr)
    var rotated = c
    rotated.tone.quarterTurns = 1
    let swapped = try runner.screenRead(rotated, at: 0, recognize: false)
    precondition(abs(swapped.aspect * guide.aspect - 1) < 0.01)
    if ocr {
      let found = ControlLabel.matches(guide.labels, for: "Create three poses", whole: true)
      guard let hit = found.first, found.count == 1, abs(hit.point.x - 0.249) < 0.03,
        abs(hit.point.y - 0.371) < 0.03
      else {
        throw Failure(
          "Could not locate Create three poses in the sample at the expected position. Matches = \(found.count)."
        )
      }
      print("Located an on-screen control locally at", hit.point)

      guard frames[4].selectionText.localizedCaseInsensitiveContains("Editor") else {
        throw Failure("Could not read the demo controls.")
      }
      print("Apple Vision recognized the editor in a sample product image")
    }
    frames[4].text.append("private local OCR only")
    let selection = FrameSelection(frames, allowed: [a, still])
    let request = selection.prompt(.demo, question: "Describe the interface.")
    precondition(selection.items.count == 3 && selection.metrics.contains("luma"))
    precondition(
      !request.contains("private local OCR") && !request.contains(a.name)
        && !request.contains(a.path))
    precondition(request.contains("Image 2 = source 1 at 11.000"))
    precondition(FrameSelection(frames, allowed: [still]).items.count == 1)
    var p = Project()
    p.media = [a, still]
    p.episode = ContentBrief(
      kind: .demo, subject: "Editing", facts: "Choose shots.\nAdd a caption.")
    let base = try p.episode!.board(p)
    let aligned = selection.assigned(to: base)
    precondition(
      aligned.shots[1].inPoint == 11 && aligned.shots[2].assetID == still.id && aligned.valid)
    print(
      "Frame extraction, private OCR, scope, source mapping, camera times and local assignment OK")
    if live {
      let auth = try runner.appServer(.probe)
      guard auth.account.lowercased() == "chatgpt" else {
        throw Failure("Live check requires active ChatGPT access.")
      }
      let response = try runner.appServer(
        .turn,
        prompt:
          "Study these product screenshots. Reply with the application name exactly as written on the top left of the last image, then name two visible controls. Do not run tools.",
        pictures: selection.pictures)
      let note = response.reply
      guard note.localizedCaseInsensitiveContains("Argon Studio"),
        ["Create", "Editor", "Library", "Sound", "Export", "Songs"].contains(where: {
          note.localizedCaseInsensitiveContains($0)
        })
      else {
        throw Failure("The visual content was not verified.")
      }
      print(
        "Real App Server correctly recognized the product and a control in a public screenshot · \(selection.items.count) images"
      )
    }
  }
}
