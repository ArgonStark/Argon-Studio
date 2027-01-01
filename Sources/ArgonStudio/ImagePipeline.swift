import Foundation

/// Builds only trusted FFmpeg filter names. Model responses and project strings are
/// treated as identifiers, never evaluated as parts of the filter expression.
struct ImagePipeline {
  let directory: URL
  let w, h, fps: Int

  // Palette studies use the same five stops in the library, the editor and exports.
  // Rust colors the grid once per look. FFmpeg interpolates it on the full-size frames.
  func look(_ name: String) throws -> String {
    switch name {
    case "Solar dusk": return "colorbalance=rm=.10:bm=-.10,eq=contrast=1.08"
    case "Glacial blue": return "colorbalance=bs=.12:rm=-.11:bm=.15"
    case "Lunar silver": return "hue=s=0,eq=contrast=1.18"
    case "Archive 70":
      return "eq=saturation=.7:brightness=.03,colorbalance=rm=.12:bm=-.08,noise=alls=6:allf=t"
    case "Borealis": return "colorbalance=gm=.12:bs=.08:rm=-.05"
    case "Stellar bloom": return "colorbalance=rm=.18:gm=-.08:bm=.12"
    case "Amber glass": return "colorbalance=rh=.08:bm=-.18,eq=contrast=1.15"
    default: break
    }
    guard let i = paletteGrades.firstIndex(where: { $0.title == name }) else { return "null" }
    let filename = "look-\(i).cube"
    let file = directory.appendingPathComponent(filename)
    if !fm.fileExists(atPath: file.path) {
      var colors = [UInt8]()
      for stop in paletteGrades[i].colors {
        guard stop.count == 7, stop.first == "#", let rgb = UInt32(stop.dropFirst(), radix: 16)
        else {
          throw Failure("Invalid palette color.")
        }
        colors += [UInt8(rgb >> 16), UInt8((rgb >> 8) & 255), UInt8(rgb & 255)]
      }
      let steps = 17
      let values = (0..<steps).map { UInt8(($0 * 255 + 8) / 16) }
      var table = Data(capacity: steps * steps * steps * 4)
      for b in values {
        for g in values {
          for r in values {
            table.append(contentsOf: [r, g, b, 255])
          }
        }
      }
      try MediaCore.palette(&table, colors: colors, strength: 0.72)
      let decimal = (0...255).map { exact(Double($0) / 255) }
      var cube = "LUT_3D_SIZE \(steps)\n"
      for j in stride(from: 0, to: table.count, by: 4) {
        cube +=
          decimal[Int(table[j])] + " " + decimal[Int(table[j + 1])] + " "
          + decimal[Int(table[j + 2])] + "\n"
      }
      try cube.write(to: file, atomically: true, encoding: .utf8)
    }
    return "lut3d=file=\(filename):interp=tetrahedral"
  }

  func color(_ c: Clip, shot: Int) throws -> String {
    let tone = c.tone
    var pipe: String
    if tone.blend == 0 || tone.secondary == c.grade {
      pipe = try look(c.grade)
    } else {
      let a = try look(c.grade)
      let b = try look(tone.secondary)
      pipe =
        "split[l\(shot)][r\(shot)];[l\(shot)]\(a),format=yuv444p[primary\(shot)];[r\(shot)]\(b),format=yuv444p[secondary\(shot)];[primary\(shot)][secondary\(shot)]blend=all_mode=normal:all_opacity=\(number(1-tone.blend))"
    }
    if tone.contrast != 1 || tone.saturation != 1 || tone.brightness != 0 {
      pipe +=
        ",eq=brightness=\(number(tone.brightness)):contrast=\(number(tone.contrast)):saturation=\(number(tone.saturation))"
    }
    switch tone.effect {
    case "Bloom":
      pipe +=
        ",split[light\(shot)][orb\(shot)];[orb\(shot)]gblur=sigma=10[blur\(shot)];[light\(shot)][blur\(shot)]blend=all_mode=screen:all_opacity=0.34"
    case "Film dust": pipe += ",noise=alls=16:allf=t+u"
    case "Haze": pipe += ",eq=contrast=0.74:brightness=0.08:saturation=0.84,gblur=sigma=1.8"
    case "Focus blur": pipe += ",gblur=sigma=8"
    case "Vignette": pipe += ",vignette=angle=PI/4"
    case "Chromatic offset": pipe += ",rgbashift=rh=4:bh=-4"
    case "Negative": pipe += ",negate"
    case "Pixelate": pipe += ",scale=80:-2,scale=\(w):\(h):flags=neighbor"
    case "Posterize":
      pipe += ",lutrgb=r='floor(val/36)*36':g='floor(val/36)*36':b='floor(val/36)*36'"
    case "Freeze cadence": pipe += ",fps=8,tpad=stop_mode=clone:stop_duration=0.15,fps=\(fps)"
    default: break
    }
    return pipe
  }

  func frame(_ tone: Adjustment, fit: Bool) -> String {
    var pipe = ""
    if tone.quarterTurns == 1 { pipe += "transpose=clock," }
    if tone.quarterTurns == 2 { pipe += "hflip,vflip," }
    if tone.quarterTurns == 3 { pipe += "transpose=cclock," }
    if tone.mirrored { pipe += "hflip," }
    if fit {
      pipe +=
        "scale=\(w):\(h):force_original_aspect_ratio=decrease,pad=\(w):\(h):(ow-iw)/2:(oh-ih)/2:black"
      if tone.zoom == 1 { return pipe }
      pipe += ","
    }
    // Crop around the center of the strongest edges, clamped at the image boundary.
    // Crop the source before scaling so a large zoom never creates an oversized buffer.
    let ratio = exact(Double(w) / Double(h))
    let x = "max(0,min(iw-ow,iw*\(number(tone.focusX))-ow/2))"
    let y = "max(0,min(ih-oh,ih*\(number(tone.focusY))-oh/2))"
    let width = "max(2,min(iw,ih*\(ratio))/\(number(tone.zoom)))"
    let height = "max(2,min(ih,iw/\(ratio))/\(number(tone.zoom)))"
    return pipe
      + "crop=w='\(width)':h='\(height)':x='\(x)':y='\(y)':exact=1,scale=\(w):\(h):flags=lanczos"
  }

  func camera(_ c: Clip, frames: Int, motionFrames: Int? = nil, motionOffset: Int = 0) -> String {
    let photo = c.asset.kind == "image"
    let cursor = "(on+\(motionOffset))"
    let f = "(\(cursor)/\(max(1,(motionFrames ?? frames)-1)))"
    var z = "1.15"
    var x = "0.5"
    var y = "0.5"
    switch c.motion {
    case "Push in": z = "1+0.12*\(f)"
    case "Pull out": z = "1.12-0.12*\(f)"
    case "Pan left": x = "1-\(f)"
    case "Pan right": x = f
    case "Rise": y = "1-\(f)"
    case "Tilt down": y = f
    case "Slow push": z = "1+0.06*\(f)"
    case "Quick punch": z = "1+0.27*(1-exp(-14*\(f)))"
    case "Drift":
      z = "1.08"
      x = "0.5+0.34*sin(2*PI*\(f))"
      y = "0.5+0.31*cos(PI*\(f))"
    case "Arc pan":
      x = "0.5-0.49*cos(PI*\(f))"
      y = "0.73-0.56*sin(PI*\(f))"
    case "Handheld":
      z = "1.06"
      x = "0.5+0.14*sin(\(cursor)*7.0/\(fps))+0.11*sin(\(cursor)*11.7/\(fps))"
      y = "0.5+0.15*cos(\(cursor)*5.2/\(fps))+0.09*cos(\(cursor)*14.3/\(fps))"
    case "Ease in": z = "1+0.19*pow(\(f),2)"
    case "Ease out": z = "1+0.19*pow(1-\(f),2)"
    case "Follow left":
      z = "1.20"
      x = "0.92-0.85*\(f)"
      y = "0.56-0.13*sin(PI*\(f))"
    default: return photo ? "loop=loop=\(frames):size=1:start=0,setpts=N/\(fps)/TB" : "null"
    }
    return
      "zoompan=z='\(z)':x='(iw-iw/zoom)*(\(x))':y='(ih-ih/zoom)*(\(y))':d=\(photo ? frames:1):s=\(w)x\(h):fps=\(fps)"
  }
}

extension Clip {
  // Invert s(t) = v0*t + a*t*t/2 without subtracting nearly equal numbers.
  var playbackPTS: String {
    guard let last = endSpeed, ramping else { return "(PTS-STARTPTS)/\(exact(speed))" }
    let k = exact(2 * (last - speed) / seconds)
    return
      "2*(PTS-STARTPTS)/(\(exact(speed))+sqrt(max(0,\(exact(speed*speed))+(\(k))*(PTS-STARTPTS)*TB)))"
  }
  func audioFilter(input: Int, shot: Int, at: Double, duration: Double) -> String {
    var filter = "[\(input):a:0]asetpts=PTS-STARTPTS,aresample=48000,"
    if ramping && seconds >= 0.4 {
      // Pitch-preserving tempo approximation with the same integrated source times.
      let pieces = min(48, max(2, Int(seconds / 0.2)))
      let span = seconds / Double(pieces)
      let indices = 0..<pieces
      filter += "asplit=\(pieces)" + indices.map { "[in\(shot)_\($0)]" }.joined() + ";"
      for j in indices {
        let a = elapsedSource(Double(j) * span)
        let b = elapsedSource(Double(j + 1) * span)
        filter +=
          "[in\(shot)_\(j)]atrim=start=\(exact(a)):end=\(exact(b)),asetpts=PTS-STARTPTS,atempo=\(exact((b-a)/span)),apad,atrim=duration=\(exact(span))[out\(shot)_\(j)];"
      }
      filter += indices.map { "[out\(shot)_\($0)]" }.joined() + "concat=n=\(pieces):v=0:a=1,"
    } else {
      filter += "atempo=\(exact(meanSpeed)),"
    }
    return filter
      + "atrim=duration=\(exact(duration)),volume=\(number(gain)),adelay=\(Int(at*1000)):all=1[a\(shot)]"
  }
}

extension Layer {
  private func expression(global: Bool, value: (LayerKey) -> Double) -> String {
    let offset = (timeOrigin ?? 0) - (global ? start : 0)
    let seconds = originalDuration ?? duration
    let clock = "((t+(\(exact(offset))))/\(exact(seconds)))"
    let nodes = allKeys
    var answer = exact(value(nodes[0]))
    for (a, b) in zip(nodes, nodes.dropFirst()) {
      let delta = value(b) - value(a)
      if abs(delta) < 1e-7 { continue }
      let phase =
        "clip((\(clock)-\(exact(a.fraction)))/\(exact(max(1e-6,b.fraction-a.fraction))),0,1)"
      let u: String
      switch timing {
      case .linear: u = phase
      case .smooth: u = "(0.5-0.5*cos(PI*\(phase)))"
      case .easeIn: u = "pow(\(phase),2)"
      case .easeOut: u = "(1-pow(1-\(phase),2))"
      case .hold: u = "gte(\(clock),\(exact(b.fraction)))"
      }
      answer += "+(\(exact(delta)))*\(u)"
    }
    return answer
  }

  func positionExpression(horizontal: Bool) -> String {
    let answer = expression(global: true) { horizontal ? $0.x : $0.y }
    return (horizontal ? "W" : "H") + "*(" + answer + ")" + (horizontal ? "-w/2" : "-h/2")
  }

  // Track alpha with one bounded command per visible change instead of evaluating a
  // complete interpolation expression for every pixel of every video frame.
  func alphaEvents(rate: Int, target: String) -> String {
    let span = originalDuration ?? duration
    let skip = timeOrigin ?? 0
    let nodes = allKeys
    var lastValue = -1
    var script = ""
    let fps = Double(rate)
    for (a, b) in zip(nodes, nodes.dropFirst()) {
      let left = a.fraction * span - skip
      let right = b.fraction * span - skip
      if right < 0 || left >= duration { continue }
      let start = max(0, Int(ceil(left * fps)))
      let stop = min(Int(ceil(duration * fps)), Int(ceil(right * fps)))
      guard start < stop else { continue }
      let delta = b.style.alpha - a.style.alpha
      let interval =
        abs(delta) < 1e-7 || timing == .hold ? stop - start : max(1, (stop - start) / 4096)
      for frame in stride(from: start, to: stop, by: interval) {
        let time = Double(frame) / fps
        let u = timing.ease(min(1, max(0, (time - left) / max(0.000001, right - left))))
        let current = Int(((a.style.alpha + u * delta) * opacity * 255).rounded())
        guard current != lastValue else { continue }
        lastValue = current
        let trigger = max(0, time - 0.25 / fps)
        script += "\(exact(trigger)) \(target) aa \(exact(Double(current)/255));\n"
      }
    }
    return script
  }

  func transformFilters(width: Int, layer: Int, fps: Int, directory: URL) throws -> String {
    let style = allKeys.map(\.style)
    let rotation = style.contains { $0.angle != 0 }
    var pipeline = "setpts=PTS-STARTPTS,scale=\(width):-2,format=rgba"
    if chroma == true { pipeline += ",colorkey=0x00FF00:0.26:0.12" }
    if rotation {
      let degrees = expression(global: false) { $0.style.angle }
      pipeline += ",rotate=angle='(\(degrees))*PI/180':ow='hypot(iw,ih)':oh=ow:c=none"
    }
    if style.allSatisfy({ $0.alpha == opening.alpha }) {
      pipeline += ",colorchannelmixer=aa=\(exact(opacity*opening.alpha))"
    } else {
      let path = "alpha-\(layer).txt"
      let target = "colorchannelmixer@alpha\(layer)"
      let commands = alphaEvents(rate: fps, target: target)
      if !commands.isEmpty {
        try commands.write(
          to: directory.appendingPathComponent(path), atomically: true, encoding: .utf8)
        pipeline += ",sendcmd=f=\(path)"
      }
      pipeline += ",\(target)=aa=\(exact(opacity*opening.alpha))"
    }
    return pipeline
  }

  // Rotate, key and fade on a fixed canvas. Changing its bounds upstream of rotate
  // would clip every later frame to the first frame's area.
  var scaleFilter: String {
    guard allKeys.contains(where: { $0.style.zoom != 1 }) else { return "" }
    let multiplier = expression(global: false) { $0.style.zoom }
    return ",setpts=PTS-STARTPTS,scale=w='max(2,trunc(iw*(\(multiplier))/2)*2)':h=-2:eval=frame"
  }
}
