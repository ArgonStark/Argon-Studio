import ArgonCore
import CoreGraphics
import Foundation

/// Stored on generated media so a project can reopen the parameters.
struct MotionRecipe: Codable, Equatable {
  static let names = [
    "Ringed orbit", "Kinetic balance", "Tidal field", "Radial identity", "Bar chart", "Line chart",
    "Playback bar", "Name plate", "Countdown", "Floating dust",
  ]
  static let palettes = ["Midnight", "Verdigris", "Violet", "Studio paper", "Monochrome"]
  static let stops = [
    ["#090B15", "#262E55", "#259ACE", "#F89C53", "#FFE9C5"],
    ["#0C121B", "#2A464F", "#2CAA9C", "#EF9B52", "#F7F2DE"],
    ["#0D0E24", "#402C70", "#6169DE", "#71EFD7", "#F6CBE1"],
    ["#EDE8DD", "#BDAD97", "#294E48", "#D15939", "#171D25"],
    ["#090B0F", "#303338", "#747885", "#E4E6EB", "#FFFFFF"],
  ]
  var style = 0, palette = 0
  var values = [12.0, 36, 25, 54, 48, 76]
  var seconds = 4.0
  var name: String { Self.names.indices.contains(style) ? Self.names[style] : "Animation" }
  var overlay: Bool { style >= 4 }
  var chart: Bool { style == 4 || style == 5 }
  var valid: Bool {
    Self.names.indices.contains(style) && (0.25...600).contains(seconds)
      && Self.stops.indices.contains(palette) && (1...1024).contains(values.count)
      && values.allSatisfy { (0...1e9).contains($0) }
  }
  var colors: [UInt8] {
    guard Self.stops.indices.contains(palette) else { return [] }
    return Self.stops[palette].flatMap { stop -> [UInt8] in
      let color = UInt32(stop.dropFirst(), radix: 16) ?? 0
      return [UInt8(color >> 16), UInt8((color >> 8) & 255), UInt8(color & 255)]
    }
  }
  func frame(width: Int, height: Int, progress: Double) throws -> Data {
    guard valid, (2...8192).contains(width), (2...8192).contains(height) else {
      throw Failure("Invalid animation dimensions or settings.")
    }
    var pixels = Data(count: width * height * 4)
    let stops = colors
    let code = pixels.withUnsafeMutableBytes { buffer -> Int32 in
      argon_paint(
        width, height, progress, UInt32(style), stops, values, values.count,
        buffer.bindMemory(to: UInt8.self).baseAddress, buffer.count)
    }
    guard code == 0 else { throw Failure("Could not draw motion frame.") }
    return pixels
  }
  func image(_ w: Int, _ h: Int, _ progress: Double) -> CGImage? {
    guard let rgba = try? frame(width: w, height: h, progress: progress),
      let data = CGDataProvider(data: rgba as CFData)
    else { return nil }
    return CGImage(
      width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: w * 4,
      space: CGColorSpaceCreateDeviceRGB(),
      bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.last.rawValue), provider: data,
      decode: nil, shouldInterpolate: true, intent: .defaultIntent)
  }
}
