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
    if ocr {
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
