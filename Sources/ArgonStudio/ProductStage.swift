import AppKit

/// Window and inset are both read from the exact same source frame.
struct ProductStage {
  struct Panel {
    var x, y, w, h: Int
    var bounds: CGRect { CGRect(x: x, y: y, width: w, height: h) }
    var aspect: Double { Double(w) / Double(h) }
  }
  let width, height: Int
  let screen, detail: Panel
  let wide, tall: Bool
  init(_ w: Int, _ h: Int) {
    width = w
    height = h
    wide = w > h
    tall = Double(h) / Double(w) > 1.50
    func pane(_ x: Double, _ y: Double, _ a: Double, _ b: Double) -> Panel {
      func even(_ n: Double) -> Int { 2 * Int((n / 2).rounded()) }
      return Panel(
        x: even(Double(w) * x), y: even(Double(h) * y), w: max(2, even(Double(w) * a)),
        h: max(2, even(Double(h) * b)))
    }
    if w > h {
      screen = pane(0.391, 0.196, 0.553, 0.553)
      detail = pane(0.054, 0.52, 0.299, 0.229)
    } else if Double(h) / Double(w) > 1.5 {
      screen = pane(0.063, 0.245, 0.745, 0.236)
      detail = pane(0.063, 0.552, 0.745, 0.113)
    } else {
      let r = Double(w) / Double(h)
      let a = min(0.80, 0.352 * 16 / 9 / r)
      screen = pane((1 - a) / 2, 0.233, a, a * 9 / 16 * r)
      detail = pane((1 - a) / 2, 0.655, a, 0.132)
    }
  }
  func point(for clip: Clip) -> InkPoint {
    let aspect = clip.pictureAspect
    let region = screen.bounds
    let fitWidth = min(region.width, region.height * aspect)
    let fitHeight = min(region.height, region.width / aspect)
    return InkPoint(
      (region.midX + ((clip.detail?.x ?? 0.5) - 0.5) * fitWidth) / Double(width),
      (region.midY + ((clip.detail?.y ?? 0.5) - 0.5) * fitHeight) / Double(height))
  }
  func plate(_ style: ScreenDetail, index: Int, count: Int, to file: URL) throws {
    let w = CGFloat(width)
    let h = CGFloat(height)
    let unit = min(w, h)
    guard
      let rep = NSBitmapImageRep(
        bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height, bitsPerSample: 8,
        samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB,
        bytesPerRow: 0, bitsPerPixel: 0), let ctx = NSGraphicsContext(bitmapImageRep: rep)
    else { throw Failure("Cannot allocate a product layout.") }
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = ctx
    defer { NSGraphicsContext.restoreGraphicsState() }
    let a = NSColor(cgColor: DrawingRecipe.color(style.accent)) ?? .white
    let ink = NSColor(srgbRed: 0.046, green: 0.063, blue: 0.083, alpha: 1)
    let upper = ink.blended(withFraction: 0.095, of: a) ?? ink
    NSGradient(starting: upper, ending: ink)?.draw(
      in: NSRect(x: 0, y: 0, width: w, height: h), angle: 238)
    NSGradient(starting: a.withAlphaComponent(0.105), ending: a.withAlphaComponent(0))?.draw(
      fromCenter: CGPoint(x: w * 0.51, y: h * 0.96), radius: 0,
      toCenter: CGPoint(x: w * 0.51, y: h * 0.96), radius: max(w, h) * 0.81, options: [])
    let rim = NSColor.white.withAlphaComponent(0.23)
    for (i, p) in [screen, detail].enumerated() {
      let area = p.bounds
      let rect = CGRect(x: area.minX, y: h - area.maxY, width: area.width, height: area.height)
      let r = unit * 0.012
      for j in 1...6 {
        let offset = CGFloat(j) * r * 0.44
        NSColor.black.withAlphaComponent(0.038).setFill()
        NSBezierPath(
          roundedRect: rect.insetBy(dx: -offset, dy: -offset).offsetBy(dx: 0, dy: -r * 0.55),
          xRadius: r + offset, yRadius: r + offset
        ).fill()
      }
      let frame = NSBezierPath(
        roundedRect: rect.insetBy(dx: -r * 0.8, dy: -r * 0.8), xRadius: r, yRadius: r)
      ink.setFill()
      frame.fill()
      frame.lineWidth = max(1, unit * 0.002)
      (i == 0 ? rim : a.withAlphaComponent(0.79)).setStroke()
      frame.stroke()
    }
    func label(
      _ text: String, box: CGRect, points: CGFloat, color: NSColor, weight: NSFont.Weight,
      mono: Bool = false, align: NSTextAlignment = .natural
    ) {
      guard !text.isEmpty else { return }
      let para = NSMutableParagraphStyle()
      para.alignment = align
      para.lineBreakMode = .byWordWrapping
      let options: NSString.DrawingOptions = [.usesLineFragmentOrigin, .usesFontLeading]
      var px = points
      var rich = NSAttributedString(string: "")
      var bounds: CGRect = .zero
      repeat {
        let font =
          mono
          ? NSFont.monospacedSystemFont(ofSize: px, weight: weight)
          : NSFont.systemFont(ofSize: px, weight: weight)
        rich = NSAttributedString(
          string: text,
          attributes: [
            .font: font, .foregroundColor: color, .paragraphStyle: para,
            .kern: mono ? px * 0.04 : -px * 0.02,
          ])
        bounds = rich.boundingRect(with: CGSize(width: box.width, height: h * 8), options: options)
        px *= 0.96
      } while (bounds.height > box.height || bounds.width > box.width) && px > max(4, unit * 0.012)
      let y = h - box.midY - min(box.height, bounds.height) * 0.5
      rich.draw(
        with: CGRect(
          x: box.minX, y: y, width: box.width, height: min(box.height, bounds.height + 1)),
        options: options)
    }
    let x = wide ? 0.054 * w : CGFloat(screen.x)
    let top = wide ? h * 0.09 : tall ? h * 0.133 : h * 0.059
    let extent = wide ? w * 0.891 : CGFloat(screen.w)
    let bar = max(1.5, unit * 0.0065)
    a.setFill()
    NSBezierPath(
      roundedRect: CGRect(x: x, y: h - top - unit * 0.014, width: bar, height: unit * 0.028),
      xRadius: bar / 2, yRadius: bar / 2
    ).fill()
    let title = style.brand.isEmpty ? "Feature walkthrough" : style.brand
    label(
      title,
      box: CGRect(
        x: x + unit * 0.022, y: top - unit * 0.022, width: extent * 0.72, height: unit * 0.044),
      points: unit * (wide ? 0.029 : 0.027), color: a, weight: .semibold)
    label(
      String(format: "%02d / %02d", index + 1, count),
      box: CGRect(
        x: x + extent * 0.74, y: top - unit * 0.023, width: extent * 0.26, height: unit * 0.046),
      points: unit * 0.023, color: .white.withAlphaComponent(0.78), weight: .medium, mono: true,
      align: .right)
    let header =
      wide
      ? CGRect(x: x, y: h * 0.176, width: w * 0.30, height: h * 0.224)
      : CGRect(
        x: x, y: h * (tall ? 0.150 : 0.094), width: extent, height: h * (tall ? 0.078 : 0.111))
    label(
      style.heading, box: header, points: unit * (wide ? 0.076 : tall ? 0.075 : 0.055),
      color: .white, weight: .bold)
    let stripe = CGRect(
      x: CGFloat(detail.x), y: CGFloat(detail.y) - unit * (tall ? 0.083 : 0.056),
      width: CGFloat(detail.w), height: 0.035 * unit)
    label(
      String(format: "DETAIL  /  %.1f×", style.magnification), box: stripe, points: unit * 0.0195,
      color: a, weight: .medium, mono: true)
    let start = stripe.minX + unit * 0.213
    let rail = NSRect(
      x: start, y: h - stripe.midY, width: max(1, stripe.maxX - start),
      height: max(1, unit * 0.0017))
    a.withAlphaComponent(0.3).setFill()
    rail.fill()
    guard let png = rep.representation(using: .png, properties: [:]) else {
      throw Failure("Cannot encode the product background.")
    }
    try png.write(to: file)
  }
  func filters(
    _ style: ScreenDetail, shot: Int, plate: Int, transform: Adjustment, photo: Bool, frames: Int,
    fps: Int
  ) -> String {
    let ratio = exact(detail.aspect)
    let z = exact(style.magnification)
    let regionW = "min(iw,ih*\(ratio))/\(z)"
    let regionH = "min(ih,iw/\(ratio))/\(z)"
    let x = "max(0,min(iw-\(regionW),iw*\(exact(style.x))-(\(regionW))/2))"
    let y = "max(0,min(ih-\(regionH),ih*\(exact(style.y))-(\(regionH))/2))"
    var pre = ""
    if transform.quarterTurns == 1 { pre += "transpose=clock," }
    if transform.quarterTurns == 2 { pre += "hflip,vflip," }
    if transform.quarterTurns == 3 { pre += "transpose=cclock," }
    if transform.mirrored { pre += "hflip," }
    if photo { pre += "loop=loop=\(frames):size=1:start=0,setpts=N/\(fps)/TB," }
    let lines =
      style.outline
      ? "drawbox=x='\(x)':y='\(y)':w='\(regionW)':h='\(regionH)':t='max(2,min(iw,ih)*0.005)':color=0x\(style.accent),"
      : ""
    return pre + "format=yuv444p,split=2[whole\(shot)][focus\(shot)];"
      + "[whole\(shot)]\(lines)scale=\(screen.w):\(screen.h):force_original_aspect_ratio=decrease:flags=lanczos,pad=\(screen.w):\(screen.h):(ow-iw)/2:(oh-ih)/2:0x0C1015,setsar=1[window\(shot)];"
      + "[focus\(shot)]crop=w='\(regionW)':h='\(regionH)':x='\(x)':y='\(y)':exact=1,scale=\(detail.w):\(detail.h):flags=lanczos,setsar=1[detail\(shot)];"
      + "[\(plate):v:0][window\(shot)]overlay=x=\(screen.x):y=\(screen.y):shortest=1[desk\(shot)];"
      + "[desk\(shot)][detail\(shot)]overlay=x=\(detail.x):y=\(detail.y):shortest=1,setsar=1,format=yuv444p,"
  }
}
