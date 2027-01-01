import Darwin
import Foundation

extension Runner {
  /// Stream RGBA to the encoder, keeping a single frame resident in Swift.
  func animate(
    _ motion: MotionRecipe, ratio: String, edge: Int, fps: Int, folder: URL,
    notify: (Double) -> Void = { _ in }
  ) throws -> Asset {
    guard motion.valid, ratios.contains(ratio), rates.contains(fps) else {
      throw Failure("Check animation settings.")
    }
    try makeDir(folder)
    let name = UUID().uuidString + (motion.overlay ? ".mov" : ".mp4")
    let url = folder.appendingPathComponent(name)
    let frameCount = max(1, Int((motion.seconds * Double(fps)).rounded()))
    let (w, h) = dimensions(ratio, edge)
    let process = Process()
    let stdin = Pipe()
    let log = folder.appendingPathComponent(UUID().uuidString + ".log")
    fm.createFile(atPath: log.path, contents: nil)
    let err = try FileHandle(forWritingTo: log)
    let writer = stdin.fileHandleForWriting
    var completed = false
    defer {
      try? writer.close()
      try? err.close()
      if process.isRunning { process.terminate() }
      try? fm.removeItem(at: log)
      if !completed { try? fm.removeItem(at: url) }
      lock.lock()
      if proc === process { proc = nil }
      lock.unlock()
    }
    process.executableURL = URL(fileURLWithPath: ff)
    let format =
      motion.overlay
      ? ["-c:v", "qtrle", "-pix_fmt", "argb"]
      : [
        "-c:v", "libx264", "-preset", "veryfast", "-crf", "15", "-pix_fmt", "yuv420p", "-movflags",
        "+faststart",
      ]
    process.arguments =
      [
        "-v", "error", "-nostdin", "-f", "rawvideo", "-pixel_format", "rgba", "-video_size",
        "\(w)x\(h)", "-framerate", String(fps), "-i", "pipe:0", "-an",
      ] + format + [url.path]
    process.standardInput = stdin
    process.standardOutput = FileHandle.nullDevice
    process.standardError = err
    _ = fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1)
    lock.lock()
    if stopped {
      lock.unlock()
      throw CancellationError()
    }
    do { try process.run() } catch {
      lock.unlock()
      throw error
    }
    proc = process
    lock.unlock()
    for i in 0..<frameCount {
      lock.lock()
      let end = stopped
      lock.unlock()
      if end { throw CancellationError() }
      let phase = Double(i) / Double(max(1, frameCount - (motion.overlay ? 1 : 0)))
      try autoreleasepool {
        let bytes = try motion.frame(width: w, height: h, progress: phase)
        try writer.write(contentsOf: bytes)
      }
      if i % 4 == 0 { notify(Double(i + 1) / Double(frameCount)) }
    }
    try writer.close()
    process.waitUntilExit()
    guard process.terminationStatus == 0 else {
      let detail = (try? Data(contentsOf: log)) ?? Data()
      throw Failure(
        "Animation encoding failed. " + String(decoding: detail.suffix(1024), as: UTF8.self))
    }
    var asset = try probe(url)
    guard !asset.audio, asset.kind == "video", abs(asset.length - motion.seconds) < 0.09 else {
      throw Failure("Invalid animation output.")
    }
    asset.animation = motion
    completed = true
    notify(1)
    return asset
  }
}
