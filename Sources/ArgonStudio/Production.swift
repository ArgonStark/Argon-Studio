import SwiftUI
import UniformTypeIdentifiers

extension Studio {
  var packs: URL { support.appendingPathComponent("Library Packs") }
  func loadPacks() {
    if let files = try? fm.contentsOfDirectory(at: packs, includingPropertiesForKeys: nil) {
      for u in files where u.pathExtension == "json" {
        do { library += try validatePack(u) } catch {
          status = "Skipped invalid pack · " + u.lastPathComponent
        }
      }
    }
  }
  func validatePack(_ u: URL) throws -> [Resource] {
    let data = try Data(contentsOf: u)
    guard data.count < 5_000_000 else { throw Failure("Reference pack exceeds 5 MB.") }
    let items = try JSONDecoder().decode([Resource].self, from: data)
    var ids = Set(library.map(\.id))
    for r in items {
      guard ids.insert(r.id).inserted, r.validForPack
      else { throw Failure("Invalid or duplicate entry · " + r.title) }
    }
    return items
  }
  func installPack() throws {
    let o = NSOpenPanel()
    o.allowedContentTypes = [.json]
    guard o.runModal() == .OK, let u = o.url else { return }
    try addCards(validatePack(u))
  }
  func animatic(_ script: String) {
    let lines = script.split(whereSeparator: \.isNewline).map {
      String($0).trimmingCharacters(in: .whitespaces)
    }.filter { !$0.isEmpty }
    let sources = p.media.filter { $0.kind != "audio" }
    guard !sources.isEmpty, !lines.isEmpty else {
      status = "Import a visual source and provide at least one line."
      return
    }
    var q = p
    q.clips = []
    q.cues = []
    for (i, text) in lines.enumerated() {
      let source = sources[i % sources.count]
      let length = min(12.0, max(2.0, Double(text.count) / 14.0))
      let clip = Clip(
        asset: source, seconds: source.kind == "image" ? length : min(length, source.length),
        caption: text, motion: source.kind == "image" ? "Push in" : "Still",
        transition: i == 0 ? "Cut" : "Dissolve")
      q.clips.append(clip)
    }
    q.reconcileCut(replacing: p.clips)
    p = q
    choose(0)
    page = 0
    showing = false
    status = "Animatic created · undo to restore the previous cut"
  }
}

extension Studio {
  func compare() {
    guard let c = current else { return }
    let project = p
    let variant = alternative
    showing = false
    startJob("Building two treatments") { r in
      let frames = try await Task.detached {
        var q = project
        var clip = c
        clip.seconds = min(1, clip.seconds)
        clip.transition = "Cut"
        q.layers = []
        q.sounds = []
        q.cues = []
        q.hardware = false
        let dir = try tempDir()
        defer { try? fm.removeItem(at: dir) }
        let movie = dir.appendingPathComponent("look.mp4")
        var frames = [Data]()
        for grade in [c.grade, variant] {
          clip.grade = grade
          q.clips = [clip]
          try r.render(q, to: movie, edge: 360)
          frames.append(
            try r.exec(
              ff,
              [
                "-v", "error", "-i", movie.path, "-frames:v", "1", "-c:v", "png", "-f",
                "image2pipe", "-",
              ]))
        }
        return frames
      }.value
      self.comparisons = frames.compactMap { NSImage(data: $0) }
      self.status = "Look comparison ready"
      self.present("Desk")
    }
  }
}
