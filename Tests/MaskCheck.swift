import Foundation

@main struct MaskCheck {
  static func main() throws {
    let temp = try tempDir()
    defer { try? fm.removeItem(at: temp) }
    let r = Runner()
    let original = temp.appendingPathComponent("Original-Private.png")
    let raw = temp.appendingPathComponent("Screen-With-Sound.mp4")
    let marker = "sample-private-title"
    try r.exec(
      ff,
      [
        "-loglevel", "error", "-f", "lavfi", "-i", "color=c=white:s=480x270", "-frames:v", "1",
        "-metadata", "title=" + marker, original.path,
      ])
    try r.exec(
      ff,
      [
        "-loglevel", "error", "-f", "lavfi", "-i", "color=c=white:s=480x270:r=30:d=2",
        "-f", "lavfi", "-i", "anoisesrc=color=pink:amplitude=0.005:d=2", "-c:a", "aac", "-c:v",
        "libx264",
        "-metadata", "title=" + marker, "-metadata:s:v:0", "title=" + marker, "-metadata:s:a:0",
        "title=" + marker, raw.path,
      ])
    let originalBytes = try Data(contentsOf: raw)
    let a = try r.probe(original)
    let b = try r.probe(raw)
    precondition(b.audio && !a.audio)
    var still = try MaskSource(a)
    precondition((try? r.maskedCopy(still, in: temp)) == nil)
    precondition((try? MaskSource(b, start: 0.5, end: 0.3)) == nil)
    precondition(!ScreenMask(CGRect(x: -0.3, y: 0.2, width: 1, height: 1)).valid)
    precondition(!ScreenMask(CGRect(x: 0.8, y: 0.5, width: 0.3, height: 0.2)).valid)
    let first = ScreenMask(CGRect(x: 0.05, y: 0.2, width: 0.21, height: 0.1))
    still.append(first)
    still.append(first)
    still.append(
      ScreenMask(
        label: ControlLabel(
          text: "Fake address", rect: CGRect(x: 0.8, y: 0.8, width: 0.2, height: 0.2), confidence: 1
        )))
    precondition(still.ready && still.masks.count == 2)
    var recording = try MaskSource(b, start: 0.2, end: 1.6)
    recording.masks = still.masks
    let picture = try r.maskedCopy(still, in: temp)
    let film = try r.maskedCopy(recording, in: temp)
    recording.retainAudio = true
    let spoken = try r.maskedCopy(recording, in: temp)
    precondition(!film.audio && spoken.audio && abs(film.length - 1.4) < 0.05)
    func verify(_ output: Asset, time: Double) throws {
      let data = try r.exec(
        ff,
        [
          "-loglevel", "error", "-ss", exact(time), "-i", output.path, "-frames:v", "1", "-pix_fmt",
          "rgb24", "-f", "rawvideo", "pipe:1",
        ])
      precondition(data.count == 480 * 270 * 3)
      func sample(_ x: Int, _ y: Int) -> Int {
        let i = 3 * (y * 480 + x)
        return (Int(data[i]) + Int(data[i + 1]) + Int(data[i + 2])) / 3
      }
      precondition(
        sample(24, 54) < 48 && sample(123, 80) < 48 && sample(479, 269) < 48
          && sample(393, 222) < 48 && sample(340, 110) > 235)
      let tags = try r.exec(
        ffprobe,
        ["-v", "error", "-show_entries", "format_tags:stream_tags", "-of", "json", output.path])
      precondition(!String(decoding: tags, as: UTF8.self).contains(marker))
    }
    try verify(picture, time: 0)
    for time in [0.0, 0.55, 1.3] { try verify(film, time: time) }
    try verify(spoken, time: 0.9)
    let unchanged = try Data(contentsOf: raw)
    precondition(unchanged == originalBytes)
    let q = try Project.maskedSession([picture, film])
    let package = temp.appendingPathComponent("Review")
    try q.package(at: package)
    let path = package.appendingPathComponent("Project.argon")
    let saved = try String(contentsOf: path, encoding: .utf8)
    let contents = try fm.contentsOfDirectory(atPath: package.appendingPathComponent("Media").path)
    precondition(
      !saved.contains(a.name) && !saved.contains(b.name) && !saved.contains("Fake address")
        && !saved.contains(temp.path) && !saved.contains("sample-private")
        && !saved.contains(b.id.uuidString)
        && q.allowed.isEmpty && contents.count == 2 && q.media.count == 2)
    print(
      "Screen copy · applied pixels on images and multiple video frames, media tags, trim range, opt-in audio and isolated project OK"
    )
  }
}
