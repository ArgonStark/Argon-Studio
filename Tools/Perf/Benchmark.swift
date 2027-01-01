import Foundation

// Original Swift hot loop, retained here for fair -O release comparisons.
@inline(never) func swiftAudio(_ samples: Data) -> ([Double], [Double], Double) {
  let levels: [Double] = samples.withUnsafeBytes { data in
    let pcm = data.bindMemory(to: Int16.self)
    return stride(from: 0, to: pcm.count, by: 160).map { n in
      var power = 0.0
      for x in n..<min(n + 160, pcm.count) { power += abs(Double(pcm[x])) }
      return power / 160
    }
  }
  guard let peak = levels.max(), peak > 0, levels.count > 5 else {
    preconditionFailure("expected the benchmark fixture")
  }
  let step = max(1, levels.count / 1200)
  let wave = stride(from: 0, to: levels.count, by: step).map { n in
    (levels[n..<min(n + step, levels.count)].max() ?? 0) / peak
  }
  var markers = [Double]()
  for i in 2..<(levels.count - 2) {
    let mean = levels[max(0, i - 12)..<i].reduce(0, +) / Double(min(i, 12))
    let t = Double(i) * 0.02
    if levels[i] > max(peak * 0.08, mean * 1.55), levels[i] >= levels[i + 1],
      levels[i] > levels[i - 1], t - (markers.last ?? -1) > 0.24
    {
      markers.append(t)
    }
  }
  var counts = [Int: Int]()
  for (a, b) in zip(markers, markers.dropFirst()) where b - a < 1.6 {
    var bpm = 60 / (b - a)
    if bpm > 175 { bpm /= 2 }
    if bpm < 65 { bpm *= 2 }
    counts[Int(bpm.rounded()), default: 0] += 1
  }
  return (wave, markers, Double(counts.max(by: { $0.value < $1.value })?.key ?? 0))
}

@inline(never) func oldPositions(_ d: [Double]) -> [Double] {
  (0...d.count).map { d.prefix($0).reduce(0, +) }
}
@inline(never) func oldSnap(_ durations: [Double], _ maxes: [Double], _ grid: [Double]) -> [Double]
{
  var result = durations
  var time = 0.0
  for i in durations.indices {
    let end = time + durations[i]
    if let beat = grid.min(by: { abs($0 - end) < abs($1 - end) }), abs(beat - end) < 0.35,
      beat - time > 0.2, beat - time <= maxes[i]
    {
      result[i] = beat - time
    }
    time += result[i]
  }
  return result
}
@main struct Benchmark {
  static func main() throws {
    // A fixed, unmusical transient fixture at 8 kHz. The test includes copying
    // through the Swift boundary, but deliberately excludes decoding time.
    var bytes = [Int16](repeating: 0, count: 8000 * 600)
    for i in stride(from: 1600, to: bytes.count - 260, by: 4000) {
      for x in i..<i + 230 { bytes[x] = Int16((x * 71) % 28000) }
    }
    let pcm = bytes.withUnsafeBytes { Data($0) }
    let legacy = swiftAudio(pcm)
    let next = try MediaCore.audio(pcm)
    precondition(
      legacy.0.count == next.0.count && zip(legacy.0, next.0).allSatisfy { abs($0 - $1) < 0.00001 })
    precondition(
      legacy.1.count == next.1.count && zip(legacy.1, next.1).allSatisfy { abs($0 - $1) < 0.00001 }
        && legacy.2 == next.2)
    let d = (0..<2500).map { 0.4 + Double($0 % 20) * 0.1 }
    let mx = d.map { $0 + 1.0 }
    let grid = (0..<8000).map { Double($0) * 0.47 }
    precondition(oldPositions(d) == MediaCore.offsets(d))
    precondition(oldSnap(d, mx, grid) == MediaCore.snap(d, mx, grid))
    var checksum = 0.0
    func timing(_ work: () throws -> Double) rethrows -> Double {
      var samples = [Double]()
      for n in 0...10 {
        let start = DispatchTime.now().uptimeNanoseconds
        let check = try work()
        let time = DispatchTime.now().uptimeNanoseconds - start
        checksum += check
        if n > 1 { samples.append(Double(time) * 0.000001) }
      }
      return samples.sorted()[4]
    }
    func show(_ title: String, _ before: Double, _ after: Double) {
      print(
        title, String(format: "Swift %.4f ms  Rust %.4f ms  %.2fx", before, after, before / after))
    }
    let a = timing { swiftAudio(pcm).0.reduce(0, +) }
    let b = try timing { try MediaCore.audio(pcm).0.reduce(0, +) }
    show("PCM envelope & onsets (10 min)", a, b)
    show(
      "Clip boundaries (2500 shots)", timing { oldPositions(d).reduce(0, +) },
      timing { MediaCore.offsets(d).reduce(0, +) })
    show(
      "Snap (2500 shots, 8000 events)", timing { oldSnap(d, mx, grid).reduce(0, +) },
      timing { MediaCore.snap(d, mx, grid).reduce(0, +) })
    print("Parity checks passed", Int(checksum))
  }
}
