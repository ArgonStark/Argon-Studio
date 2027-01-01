import Foundation

/// Produce an editable reel without external assets or a paid account.
@main struct Showcase {
  static func main() throws {
    let root = URL(fileURLWithPath: CommandLine.arguments.last!, isDirectory: true)
    try makeDir(root)
    let work = try tempDir()
    defer { try? fm.removeItem(at: work) }
    var p = Project()
    p.name = "In Motion"
    p.brief = "A silent, four-beat motion study. Frame, collision, orbit, flow."
    p.ratio = "9:16"
    p.rate = 30
    p.font = "AvenirNext-Bold"
    p.position = 0.185
    p.subtitleSize = 1.24
    p.captionDesign = "cap-quiet"
    p.mood = "Kinetic, tactile, reflective"
    p.destination = "Vertical reel"
    let r = Runner()
    let clips = [
      ("A small impulse.", 1, 1, 3.0, "Cut"),
      ("A larger orbit.", 0, 0, 4.0, "Dissolve"),
      ("A wave of change.", 2, 2, 4.0, "Dissolve"),
      ("Back to the start.", 3, 1, 3.0, "Iris reveal"),
    ]
    for (text, style, palette, length, tx) in clips {
      let motion = MotionRecipe(style: style, palette: palette, seconds: length)
      let asset = try r.animate(motion, ratio: p.ratio, edge: 1080, fps: p.fps, folder: work)
      p.media.append(asset)
      p.clips.append(Clip(asset: asset, seconds: asset.length, caption: text, transition: tx))
    }
    let layer = try r.animate(
      MotionRecipe(style: 6, palette: 1, seconds: p.duration), ratio: p.ratio, edge: 360,
      fps: p.fps, folder: work)
    p.media.append(layer)
    p.layers = [Layer(asset: layer, duration: p.duration, size: 1, fade: false)]
    let url = root.appendingPathComponent("In-Motion.mp4")
    try r.render(p, to: url, edge: 1080) { print($0) }
    let asset = try r.probe(url)
    precondition(!asset.audio && abs(asset.length - 14) < 0.05)
    let sample = root.appendingPathComponent("In Motion")
    try p.package(at: sample)
    let (portable, ok) = try Project.loadFile(sample.appendingPathComponent("Project.argon"))
    precondition(
      ok && portable.clips.count == 4
        && portable.media.allSatisfy { fm.fileExists(atPath: $0.url.path) })
    let report = try r.review(asset, project: p)
    print(report)
  }
}
