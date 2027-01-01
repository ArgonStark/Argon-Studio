import ArgonCore
import Foundation

/// The Swift boundary owns memory. Rust borrows these buffers for one call.
/// Keeping this conversion in one place also keeps UI state off the worker thread.
enum MediaCore {
  static var abi: UInt32 { argon_core_abi() }
  enum Problem: LocalizedError {
    case invalidAudio, incompatible, malformedFrames
    var errorDescription: String? {
      switch self {
      case .invalidAudio: return "Audio is silent, too short or not mono PCM."
      case .incompatible: return "Incompatible media engine. Rebuild Argon Studio."
      case .malformedFrames: return "The video proxy did not contain complete RGB frames."
      }
    }
  }
  static func audio(_ pcm: Data) throws -> ([Double], [Double], Double) {
    guard abi == 3 else { throw Problem.incompatible }
    guard pcm.count >= 1602, pcm.count % 2 == 0, pcm.count <= 28_800_000 else {
      throw Problem.invalidAudio
    }
    let peakCapacity = 1200
    let beatCapacity = pcm.count / 320 / 12 + 8
    var wave = [Double](repeating: 0, count: peakCapacity)
    var beats = [Double](repeating: 0, count: beatCapacity)
    var used = 0
    var count = 0
    var tempo = 0.0
    let status = pcm.withUnsafeBytes { raw -> Int32 in
      let samples = raw.bindMemory(to: Int16.self)
      return argon_audio_analyze(
        samples.baseAddress, samples.count, &wave, peakCapacity, &beats, beatCapacity, &used,
        &count, &tempo)
    }
    guard status == 0 else { throw Problem.invalidAudio }
    wave.removeLast(peakCapacity - used)
    beats.removeLast(beatCapacity - count)
    return (wave, beats, tempo)
  }
  static func screenLayout(
    _ width: Int, _ height: Int, aspect: Double = 1, x: Double = 0.5, y: Double = 0.5
  ) -> [Double] {
    var buffer = [Double](repeating: 0, count: 10)
    // Geometry is validated when media enters the project. Invalid dimensions
    // still get a finite tiny fallback before an export reports the problem.
    if argon_screen_layout(width, height, aspect, x, y, &buffer, 10) != 0 {
      return [0, 0, 2, 2, 0, 0, 2, 2, 0.5, 0.5]
    }
    return buffer
  }
  static func offsets(_ seconds: [Double]) -> [Double] {
    if seconds.isEmpty { return [0] }
    var starts = [Double](repeating: 0, count: seconds.count + 1)
    guard argon_offsets(seconds, seconds.count, &starts) == 0 else {
      return [Double](repeating: 0, count: seconds.count + 1)
    }
    return starts
  }
  static func snap(
    _ duration: [Double], _ limits: [Double], _ beats: [Double], tolerance: Double = 0.35
  ) -> [Double] {
    guard duration.count == limits.count, !duration.isEmpty, !beats.isEmpty else { return duration }
    var result = [Double](repeating: 0, count: duration.count)
    guard argon_snap(duration, limits, duration.count, beats, beats.count, tolerance, &result) == 0
    else { return duration }
    return result
  }
  struct Frame: Equatable {
    var mean, contrast, saturation, shadows, highlights, change, focusX, focusY, red, green,
      blue: Double
    var hex: String {
      String(format: "#%02X%02X%02X", Int(red * 255), Int(green * 255), Int(blue * 255))
    }
  }
  static func frames(_ rgb: Data, width: Int, height: Int) throws -> [Frame] {
    guard (2...16384).contains(width), (2...16384).contains(height), !rgb.isEmpty,
      rgb.count % (width * height * 3) == 0
    else { throw Problem.malformedFrames }
    let size = rgb.count / (width * height * 3) * 11
    var out = [Double](repeating: 0, count: size)
    let status = rgb.withUnsafeBytes { data in
      argon_measure(
        data.bindMemory(to: UInt8.self).baseAddress, data.count, width, height, &out, size)
    }
    guard status == 0 else { throw Problem.malformedFrames }
    return stride(from: 0, to: size, by: 11).map { i in
      Frame(
        mean: out[i], contrast: out[i + 1], saturation: out[i + 2], shadows: out[i + 3],
        highlights: out[i + 4], change: out[i + 5], focusX: out[i + 6], focusY: out[i + 7],
        red: out[i + 8], green: out[i + 9], blue: out[i + 10])
    }
  }
  static func presence(_ rgb: Data, swatches: [String]) throws -> [Double] {
    guard !rgb.isEmpty, (1...12).contains(swatches.count) else { throw Problem.malformedFrames }
    let palette = try swatches.flatMap { code -> [UInt8] in
      guard code.utf8.count == 6, let n = UInt32(code, radix: 16) else {
        throw Problem.malformedFrames
      }
      return [UInt8(n >> 16), UInt8((n >> 8) & 255), UInt8(n & 255)]
    }
    var shares = [Double](repeating: 0, count: swatches.count)
    let result = rgb.withUnsafeBytes { raw in
      argon_swatch_coverage(
        raw.bindMemory(to: UInt8.self).baseAddress, raw.count, palette, swatches.count, &shares)
    }
    guard result == 0 else { throw Problem.malformedFrames }
    return shares
  }
  static func palette(_ rgba: inout Data, colors: [UInt8], strength: Double) throws {
    guard !rgba.isEmpty, colors.count == 15 else { throw Problem.malformedFrames }
    let result = rgba.withUnsafeMutableBytes { bytes in
      argon_palette_rgba(
        bytes.bindMemory(to: UInt8.self).baseAddress, bytes.count, colors, strength)
    }
    guard result == 0 else { throw Problem.malformedFrames }
  }
}
