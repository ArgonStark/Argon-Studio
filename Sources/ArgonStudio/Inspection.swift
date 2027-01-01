import Foundation

struct VideoInspection {
  typealias Frame = MediaCore.Frame
  var source: Asset
  var frames: [Frame]
  var step: Double
  var peak: Double?
  var rms: Double?
  var cuts: [Double] = []
  var captionBand = [Frame]()
  func mean(_ key: KeyPath<Frame, Double>) -> Double {
    frames.reduce(0) { $0 + $1[keyPath: key] } / Double(max(1, frames.count))
  }
  func center(_ key: KeyPath<Frame, Double>) -> Double {
    let sorted = frames.filter { $0.contrast > 0.03 }.map { $0[keyPath: key] }.sorted()
    return sorted.isEmpty ? 0.5 : sorted[sorted.count / 2]
  }
  var colors: [String] {
    let samples = (0..<min(5, frames.count)).map { i in
      let j = (frames.count - 1) * i / max(1, min(5, frames.count) - 1)
      return frames[j].hex
    }
    return samples
  }
  var findings: [String] {
    var notes = [String]()
    let dark = frames.indices.filter { frames[$0].shadows > 0.985 }
    let light = frames.indices.filter { frames[$0].highlights > 0.985 }
    func times(_ matches: [Int]) -> String {
      matches.prefix(6).map { clock(Double($0) * step, true) }.joined(separator: ", ")
    }
    if !dark.isEmpty { notes.append("\(dark.count) near-black samples · " + times(dark)) }
    if !light.isEmpty { notes.append("\(light.count) near-white samples · " + times(light)) }
    if let peak {
      if peak >= -0.1 {
        notes.append("Signal near full scale. Check for clipping before publishing.")
      }
      if peak < -55 { notes.append("Very quiet or silent audio channel.") }
    }
    if source.audio && peak == nil { notes.append("Audio level unavailable.") }
    return notes
  }
  var description: String {
    var lines = ["Source · " + source.name]
    if source.kind == "video" {
      lines += [
        "Estimated hard cuts · \(cuts.count)",
        "Mean shot length · \(number(source.length/Double(cuts.count+1))) s",
      ]
      if !cuts.isEmpty {
        lines.append(
          "Cut positions · " + cuts.prefix(80).map { clock($0, true) }.joined(separator: ", "))
      }
    }
    let y = mean(\.mean)
    let lighting = y < 0.32 ? "Low-key" : y > 0.65 ? "High-key" : "Mid-tone"
    lines += [
      "\(lighting) · mean luma \(Int(y*100))% · contrast σ \(Int(mean(\.contrast)*100))%",
      "Saturation range · \(Int(mean(\.saturation)*100))% channel spread",
      "Average sample colors · " + colors.joined(separator: "  "),
      "Edge center · x \(Int(center(\.focusX)*100))%   y \(Int(center(\.focusY)*100))%",
    ]
    if source.kind == "video" {
      let average = mean(\.change)
      lines.append("Mean luma change · \(number(average*100))% between samples")
      let opening = cuts.first ?? source.length
      lines.append("Opening hold · \(number(opening)) s before the first detected cut.")
      let quiet = frames.dropFirst().filter { $0.change < 0.008 }.count
      lines.append("Little movement in \(quiet) / \(max(0,frames.count-1)) intervals")
    }
    if let peak {
      lines.append("Sample peak · \(number(peak)) dBFS   RMS · \(number(rms ?? -.infinity)) dBFS")
    }
    if !source.audio { lines.append("No audio track.") }
    lines.append(
      "Measured locally from \(frames.count) RGB samples. Scene changes, edges and exposure are estimates."
    )
    return (lines + findings).joined(separator: "\n")
  }
}

extension Runner {
  func statistics(
    _ asset: Asset, start: Double = 0, length: Double? = nil, budget: Int = 480,
    captionY: Double? = nil
  )
    throws -> VideoInspection
  {
    guard asset.kind != "audio" else { throw Failure("Choose a video or still image.") }
    let duration = min(asset.length - start, length ?? asset.length)
    let photo = asset.kind == "image"
    let limit = max(1, min(600, budget))
    let step = min(duration, max(0.25, duration / Double(limit)))
    guard step > 0 else { throw Failure("No frames remain after trimming.") }
    var args = ["-v", "error", "-nostdin"]
    if !photo { args += ["-ss", exact(start), "-t", exact(duration)] }
    args += ["-i", asset.url.path, "-an", "-map", "0:v:0"]
    let resize = "scale=160:90:flags=area,format=rgb24"
    let filter = photo ? resize : "fps=fps=1/\(exact(step)):round=up," + resize
    let bytes = try exec(
      ff,
      args + [
        "-vf", filter, "-frames:v", String(photo ? 1 : limit), "-pix_fmt", "rgb24", "-f",
        "rawvideo", "-",
      ])
    let rgb = try MediaCore.frames(bytes, width: 160, height: 90)
    var inspection = VideoInspection(source: asset, frames: rgb, step: step)
    if let y = captionY {
      // Reuse the decoded frames. Measure the strip behind the text in 5
      // adjacent cells so a bright feature is visible even against a dark sky.
      let upper = min(82, max(0, Int(y * 90) - 4))
      var strip = Data(capacity: rgb.count * 100 * 8 * 3)
      for i in rgb.indices {
        for col in 0..<5 {
          for row in upper..<(upper + 8) {
            let j = ((i * 90 + row) * 160 + 30 + col * 20) * 3
            strip.append(bytes[j..<(j + 60)])
          }
        }
      }
      inspection.captionBand = try MediaCore.frames(strip, width: 20, height: 8)
    }
    return inspection
  }
  func inspect(_ asset: Asset, cutAnalysis: Bool = true, captionY: Double? = nil) throws
    -> VideoInspection
  {
    var report = try statistics(asset, captionY: captionY)
    if cutAnalysis && asset.kind == "video" {
      let data = try exec(
        ff,
        [
          "-v", "error", "-nostdin", "-i", asset.url.path, "-an", "-vf",
          "scale=320:-2,select='gt(scene,0.35)',metadata=print:file=-", "-f", "null", "-",
        ])
      report.cuts = String(decoding: data, as: UTF8.self).split(separator: "\n").compactMap {
        line in
        guard
          let part = line.components(separatedBy: "pts_time:").dropFirst().first?.split(
            separator: " "
          ).first
        else { return nil }
        return Double(part)
      }
    }
    if asset.audio {
      let bytes = try exec(
        ff,
        [
          "-hide_banner", "-nostdin", "-nostats", "-i", asset.url.path, "-vn", "-af",
          "astats=reset=0:measure_perchannel=none:measure_overall=Peak_level+RMS_level", "-f",
          "null", "-",
        ], readLog: true)
      let lines = String(decoding: bytes, as: UTF8.self).components(separatedBy: "\n")
      func level(_ field: String) -> Double? {
        let marker = field + " level dB: "
        guard
          let detail = lines.last(where: { $0.contains(marker) })?.components(separatedBy: marker)
            .last
        else { return nil }
        return Double(detail.trimmingCharacters(in: .whitespacesAndNewlines))
      }
      report.peak = level("Peak")
      report.rms = level("RMS")
    }
    return report
  }
  func review(_ a: Asset, project: Project) throws -> String {
    let report = try inspect(
      a, cutAnalysis: false, captionY: project.burn && !project.backdrop ? project.position : nil)
    let offsets = MediaCore.offsets(project.clips.map(\.seconds))
    var msg = [
      "Argon Studio · Output review", a.name,
      "\(project.ratio) · \(project.fps) fps · \(number(a.length)) s",
      "RGB sample interval · \(number(report.step)) s",
    ]
    if let peak = report.peak {
      msg.append(
        "Sample peak · \(number(peak)) dBFS · RMS \(number(report.rms ?? -.infinity)) dBFS")
    } else {
      msg.append(a.audio ? "Audio levels unavailable." : "No audio track.")
    }
    var notes = report.findings + project.captionNotes + project.musicIssues
    if !report.captionBand.isEmpty {
      for (i, cue) in project.visibleCaptions.enumerated() {
        let lo = max(0, Int(cue.start / report.step))
        let hi = min(report.frames.count, Int(ceil(cue.end / report.step)))
        guard lo < hi else { continue }
        let bright = (lo..<hi).filter { frame in
          report.captionBand[frame * 5..<(frame * 5 + 5)].contains {
            $0.mean > 0.57 || $0.highlights > 0.27
          }
        }
        if bright.count * 4 >= hi - lo {
          notes.append(
            "Caption \(i+1) · bright pixels near text. Check contrast or use a solid backing.")
        }
      }
    }
    if abs(a.length - project.duration) > 1 / Double(project.fps) + 0.03 {
      notes.append("Check duration against timeline.")
    }
    var previous: MediaCore.Frame?
    for i in project.clips.indices {
      let midpoint = (offsets[i] + offsets[i + 1]) / 2
      let k = min(report.frames.count - 1, Int(midpoint / report.step))
      let frame = report.frames[k]
      if let prior = previous {
        if abs(prior.mean - frame.mean) > 0.35 {
          notes.append("Shot \(i+1) · large exposure jump.")
        }
        let difference =
          abs(prior.red - frame.red) + abs(prior.blue - frame.blue) + abs(prior.green - frame.green)
        if difference > 0.98 { notes.append("Shot \(i+1) · average palette changes sharply.") }
      }
      previous = frame
    }
    msg += ["", "Review notes"] + (notes.isEmpty ? ["No warnings from sampled checks."] : notes)
    msg += [
      "",
      "Visual checks sample frames. Level checks use decoded samples rather than inter-sample true peaks. Review edits, intentional flashes and platform controls before posting.",
    ]
    return msg.joined(separator: "\n")
  }
}
