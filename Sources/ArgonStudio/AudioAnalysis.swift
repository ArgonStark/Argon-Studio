import SwiftUI

extension Runner {
  func analyze(_ a: Asset) throws -> ([Double], [Double], Double) {
    let samples = try exec(
      ff,
      [
        "-v", "error", "-i", a.url.path, "-t", "1800", "-vn", "-ar", "8000", "-ac", "1", "-f",
        "s16le", "-",
      ])
    return try MediaCore.audio(samples)
  }
}

extension Runner {
  func fitVoice(_ voice: Asset, duration: Double) throws -> Asset {
    guard duration > 0, voice.length > duration + 0.03 else { return voice }
    let factor = voice.length / duration
    guard factor <= 1.25 else { return voice }
    let target = voice.url.deletingLastPathComponent().appendingPathComponent("Timed-\(UUID()).wav")
    try exec(
      ff,
      [
        "-v", "error", "-nostdin", "-i", voice.url.path, "-vn", "-af", "atempo=\(exact(factor))",
        "-c:a", "pcm_s16le", target.path,
      ])
    return try probe(target)
  }
}
