import AppKit
import ImageIO

extension Runner {
  func renderDrawing(
    _ drawing: DrawingRecipe, edge: Int, folder: URL,
    progress: @escaping (Double) -> Void = { _ in }
  ) throws -> Asset {
    guard drawing.valid, drawing.visible, (90...2160).contains(edge), drawing.seconds >= 0.05 else {
      throw Failure("Add a mark, use a title and hold the drawing for at least 0.05 seconds.")
    }
    let temp = try tempDir()
    defer { try? fm.removeItem(at: temp) }
    try makeDir(folder)
    let size = dimensions(drawing.ratio, edge)
    let fps = drawing.fps
    let multiple = drawing.cels.count > 1
    let ext = multiple ? (drawing.transparent ? "mov" : "mp4") : "png"
    let result = folder.appendingPathComponent(UUID().uuidString + "." + ext)
    var completed = false
    defer { if !completed { try? fm.removeItem(at: result) } }
    var list = "ffconcat version 1.0\n"
    for (i, cel) in drawing.cels.enumerated() {
      try Task.checkCancellation()
      let name = "cel\(i).png"
      let path = multiple ? temp.appendingPathComponent(name) : result
      try autoreleasepool {
        guard let image = drawing.image(i, width: size.0, height: size.1),
          let file = CGImageDestinationCreateWithURL(
            path as CFURL, "public.png" as CFString, 1, nil)
        else { throw Failure("Could not prepare a drawing frame.") }
        CGImageDestinationAddImage(file, image, nil)
        guard CGImageDestinationFinalize(file) else {
          throw Failure("Could not write a drawing frame.")
        }
      }
      let seconds = Double(cel.hold) / Double(fps)
      list += "file '\(name)'\noption framerate \(fps)\nduration \(exact(seconds))\n"
      progress(0.75 * Double(i + 1) / Double(drawing.cels.count))
    }
    if multiple {
      list += "file 'cel\(drawing.cels.count-1).png'\noption framerate \(fps)\n"
      let index = temp.appendingPathComponent("frames.ffconcat")
      try list.write(to: index, atomically: true, encoding: .utf8)
      let format =
        drawing.transparent
        ? ["-c:v", "qtrle", "-pix_fmt", "argb"]
        : ["-c:v", "libx264", "-crf", "14", "-pix_fmt", "yuv420p", "-movflags", "+faststart"]
      try exec(
        ff,
        [
          "-v", "error", "-nostdin", "-protocol_whitelist", "file,pipe", "-f", "concat", "-safe",
          "0", "-i", index.path, "-an", "-vf", "fps=\(fps)", "-frames:v", String(drawing.frames),
        ] + format + [result.path])
    }
    var item = try probe(result)
    if multiple {
      guard item.kind == "video", abs(item.length - drawing.seconds) < 0.9 / Double(fps) else {
        throw Failure("Unexpected drawing duration. Check the frame holds.")
      }
    } else {
      item.length = drawing.seconds
    }
    item.drawing = drawing
    completed = true
    progress(1)
    return item
  }

  /// Render the actual cropped, graded shot behind the vector canvas, including its camera position.
  func drawingGuide(_ project: Project, at position: Double, excluding layer: UUID?) throws -> Data
  {
    guard !project.clips.isEmpty else { throw Failure("Add a shot for a guide.") }
    let time = max(0, min(position, project.duration - 1 / Double(project.fps)))
    let index = project.shotAt(time)
    let offset = max(0, time - MediaCore.offsets(project.clips.map(\.seconds))[index])
    var guide = project.shotProxy(index, skip: offset)
    guide.layers.removeAll { $0.id == layer }
    let source = guide.clips[0]
    let length = min(source.seconds, 0.22)
    guide.clips[0].seconds = length
    if let last = source.endSpeed {
      guide.clips[0].endSpeed = source.speed + (last - source.speed) * length / source.seconds
    }
    let temp = try tempDir()
    defer { try? fm.removeItem(at: temp) }
    let target = temp.appendingPathComponent("guide.mp4")
    try render(guide, to: target, edge: 540, previewSource: project, previewSkip: offset)
    return try exec(
      ff,
      [
        "-v", "error", "-i", target.path, "-frames:v", "1", "-c:v", "mjpeg", "-q:v", "2", "-f",
        "image2pipe", "pipe:1",
      ])
  }
}
