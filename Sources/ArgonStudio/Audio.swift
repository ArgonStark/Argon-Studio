import SwiftUI

extension Studio {
  func listen(_ sound: Sound) {
    startJob("Finding transients") { r in
      let (wave, markers, bpm) = try await Task.detached { try r.analyze(sound.asset) }.value
      if let i = self.p.sounds.firstIndex(where: { $0.id == sound.id }) {
        var new = sound
        new.peaks = wave
        new.beats = markers
        new.bpm = bpm
        self.p.sounds[i] = new
        self.status = "Detected \(markers.count) onsets · \(Int(bpm)) BPM estimate"
      }
    }
  }
  func sync(_ sound: Sound) {
    let beats = sound.beats.map { $0 + sound.offset - sound.trim }
    var q = p
    let grid = MediaCore.snap(q.clips.map(\.seconds), q.clips.map(\.maxDuration), beats)
    for i in q.clips.indices { q.clips[i].seconds = grid[i] }
    p = q
    status = "Snapped eligible cuts to nearby transients"
  }
}
struct Wave: View {
  let sound: Sound
  var visible: Double?
  var body: some View {
    Canvas { ctx, size in
      var path = Path()
      let source = max(0.00001, min(1800, sound.asset.length))
      let skip = visible == nil ? 0 : sound.trim
      let seconds = max(0.00001, visible ?? source)
      for (i, v) in sound.peaks.enumerated() {
        let time = Double(i) * source / Double(sound.peaks.count)
        if time < skip || time - skip > seconds { continue }
        let x = (time - skip) * size.width / seconds
        path.move(to: CGPoint(x: x, y: size.height * (1 - v) / 2))
        path.addLine(to: CGPoint(x: x, y: size.height * (1 + v) / 2))
      }
      ctx.stroke(path, with: .color(.minty), lineWidth: 1)
      for beat in sound.beats {
        if beat < skip || beat - skip > seconds { continue }
        let x = (beat - skip) * size.width / seconds
        ctx.fill(Path(CGRect(x: x, y: 0, width: 1, height: size.height)), with: .color(.orange))
      }
    }
  }
}
