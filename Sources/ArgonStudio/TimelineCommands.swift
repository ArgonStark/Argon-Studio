import Foundation

/// A small, inspectable grammar for routine timeline changes. The result uses
/// the same review, validation, undo and render paths as a connected edit plan.
extension Plan {
  static func local(_ request: String, project: Project, selection: Int) throws -> Plan {
    guard !project.clips.isEmpty, project.clips.indices.contains(selection) else {
      throw Failure("Select a shot in the timeline first.")
    }
    let lines = request.split(whereSeparator: \.isNewline).map {
      $0.trimmingCharacters(in: .whitespaces)
    }.filter { !$0.isEmpty }
    guard (1...32).contains(lines.count), request.utf8.count <= 8192 else {
      throw Failure("Write up to 32 short changes, one per line.")
    }
    var result = Plan(
      summary: "",
      shots: project.clips.enumerated().map { n, clip in
        Shot(
          source: n, seconds: clip.seconds, caption: clip.caption, grade: clip.grade,
          motion: clip.motion, transition: clip.transition)
      }, narration: "", visualPrompt: "")
    var edits = [String]()
    for (lineNo, line) in lines.enumerated() {
      let prefix = "Line \(lineNo + 1) · "
      let normalized = String(
        line.map { c -> Character in
          if let d = c.wholeNumberValue, (0...9).contains(d) { return Character(String(d)) }
          switch c {
          case "٪": return "%"
          case "٫": return "."
          case "،": return ","
          case "ي": return "ی"
          case "ك": return "ک"
          default: return c
          }
        }
      ).lowercased()
      let quote = try NSRegularExpression(pattern: #"[\"«“]([^\"»”]*)[\"»”]"#)
      let full = NSRange(line.startIndex..., in: line)
      let quotes = quote.matches(in: line, range: full)
      guard quotes.count <= 1 else {
        throw Failure(prefix + "Use one quoted title or caption per line.")
      }
      let literal = quotes.first.map { (line as NSString).substring(with: $0.range(at: 1)) }
      let text = quote.stringByReplacingMatches(
        in: normalized, range: NSRange(normalized.startIndex..., in: normalized), withTemplate: "")
      func match(_ pattern: String) -> [[String]] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { found in
          (0..<found.numberOfRanges).map { n in
            let r = found.range(at: n)
            return r.location == NSNotFound ? "" : (text as NSString).substring(with: r)
          }
        }
      }
      func any(_ words: [String]) -> Bool {
        words.contains { word in
          let p = NSRegularExpression.escapedPattern(for: word.lowercased())
          return text.range(
            of: #"(?<![\p{L}\p{N}])"# + p + #"(?![\p{L}\p{N}])"#, options: .regularExpression)
            != nil
        }
      }
      func choice(_ list: [String]) -> String? {
        list.sorted { $0.count > $1.count }.first { any([$0]) }
      }
      let locations = match(#"(?:\bshot\b|\bscene\b|شات|صحنه|نما)\s*#?\s*(\d+)"#)
      let all = any([
        "all", "every shot", "each shot", "every scene", "whole timeline", "همه", "تمام صحنه‌ها",
        "هر صحنه", "تمام شات‌ها",
      ])
      guard locations.count <= 1, locations.isEmpty || !all else {
        throw Failure(prefix + "Use one shot or all shots on each line.")
      }
      let target: Int
      if let number = locations.first {
        guard let n = Int(number[1]), (1...project.clips.count).contains(n) else {
          throw Failure(prefix + "Use a shot number from 1 to \(project.clips.count).")
        }
        target = n - 1
      } else if any([
        "first shot", "opening shot", "first scene", "شات اول", "صحنه اول", "نمای اول",
      ]) {
        target = 0
      } else if any(["last shot", "closing shot", "last scene", "شات آخر", "صحنه آخر", "نمای آخر"])
      {
        target = project.clips.count - 1
      } else {
        target = selection
      }
      let selected = result.shots.indices.filter { all || result.shots[$0].source == target }
      guard !selected.isEmpty else { throw Failure(prefix + "This shot has already been removed.") }
      let scope = all ? "All shots" : "Shot \(target+1)"
      // Sequence-changing operations require a complete, unambiguous line.
      if let order = match(#"^(?:move\s+shot|جابجا کن شات)\s+(\d+)\s+(?:to|به)\s+(\d+)\.?$"#).first
      {
        guard let n = Int(order[2]), (1...result.shots.count).contains(n), let i = selected.first
        else {
          throw Failure(prefix + "Choose a position inside the timeline.")
        }
        result.shots.insert(result.shots.remove(at: i), at: n - 1)
        edits.append("\(scope) → \(n)")
        continue
      }
      if !match(#"^(?:remove|delete)\s+shot\s+\d+\.?$|^شات\s+\d+\s+(?:را |رو )?حذف کن$"#).isEmpty {
        guard result.shots.count > 1, let i = selected.first else {
          throw Failure(prefix + "Keep at least one shot.")
        }
        result.shots.remove(at: i)
        edits.append("Remove shot \(target+1) and its attached cues")
        continue
      }
      if !match(#"^duplicate\s+shot\s+\d+\.?$|^شات\s+\d+\s+(?:را |رو )?تکرار کن$"#).isEmpty,
        let i = selected.first
      {
        let copy = result.shots[i]
        result.shots.insert(copy, at: i + 1)
        edits.append("Duplicate picture for shot \(target+1)")
        continue
      }
      if text == "reverse shot order" || text == "ترتیب شات‌ها رو برعکس کن" {
        result.shots.reverse()
        edits.append("Reverse shot order")
        continue
      }
      var global = [String]()
      if let r = choice(ratios)
        ?? (any(["portrait", "vertical", "reel", "ریلز", "عمودی"])
          ? "9:16"
          : any(["landscape", "horizontal", "افقی"])
            ? "16:9" : any(["square", "مربع"]) ? "1:1" : nil)
      {
        result.ratio = r
        global.append(r)
      }
      if let item = match(#"(?<![-.\d])(\d+)\s*(?:fps|فریم بر ثانیه)"#).first {
        guard let rate = Int(item[1]), rates.contains(rate) else {
          throw Failure(prefix + "Use 24, 25, 30, 50 or 60 fps.")
        }
        result.frameRate = rate
        global.append("\(rate) fps")
      }
      if any([
        "hide captions", "captions off", "no subtitles", "hide subtitles", "without captions",
        "بدون زیرنویس", "زیرنویس خاموش",
      ]) {
        result.showCaptions = false
        global.append("Captions off")
      } else if any([
        "show captions", "captions on", "show subtitles", "burn captions", "زیرنویس روشن",
      ]) {
        result.showCaptions = true
        global.append("Captions on")
      }
      var changes = [String]()
      var seconds: Double?
      let timings = match(#"(?<![-.\d])(\d+(?:\.\d+)?)\s*(?:seconds?|secs?|s\b|ثانیه)"#)
      guard timings.count <= 1 else {
        throw Failure(prefix + "Choose a single duration for each line.")
      }
      if let n = timings.first {
        guard let value = Double(n[1]), (0.15...600).contains(value) else {
          throw Failure(prefix + "Each shot can run from 0.15 to 600 seconds.")
        }
        seconds = value
        changes.append("\(n[1])s each")
      }
      var gain: Double?
      if any(["unmute", "restore audio", "صدای اصلی روشن"]) {
        gain = 1
        changes.append("Original sound on")
      } else if any(["mute", "mute source", "silence source", "بی‌صدا", "بی صدا", "صدای اصلی خاموش"])
      {
        gain = 0
        changes.append("Mute original sound")
      }
      var speed: Double?
      if let n = match(#"(?:speed|سرعت)\s*(?:to |of |را |رو )?(\d+(?:\.\d+)?)\s*(?:x|×)?"#).first {
        guard let v = Double(n[1]), (0.5...3).contains(v) else {
          throw Failure(prefix + "Use a speed from 0.5× to 3×.")
        }
        speed = v
        changes.append("Speed \(n[1])×")
      }
      let grade =
        choice(grades.filter { $0 != "Original" })
        ?? (any(["warm", "golden", "گرم"])
          ? "Amber glass"
          : any(["cool", "cold", "سرد"])
            ? "Glacial blue"
            : any(["monochrome", "noir", "سیاه و سفید"])
              ? "Lunar silver"
              : any(["original grade", "reset color", "reset grade", "رنگ اصلی"])
                ? "Original" : nil)
      let motion =
        choice(motions)
        ?? (any(["zoom in", "زوم به جلو"])
          ? "Push in" : any(["zoom out", "زوم به عقب"]) ? "Pull out" : nil)
      let cut =
        choice(cuts.filter { !["Cut", "Zoom", "Blur", "Mirror", "Page", "Pixel"].contains($0) })
        ?? (any(["transition"]) ? choice(cuts) : any(["hard cut", "کات"]) ? "Cut" : nil)
      if let grade { changes.append(grade) }
      if let motion { changes.append(motion) }
      if let cut { changes.append(cut) }
      let clear = any([
        "remove detail", "remove screen detail", "no detail", "hide detail", "بدون بزرگنمایی",
        "حذف جزئیات",
      ])
      let focus = match(
        #"(?:focus|point|تمرکز|نقطه)\s*(?:at |on |روی )?(\d+(?:\.\d+)?)\s*%\s*[, ]+\s*(\d+(?:\.\d+)?)\s*%"#
      ).first
      let zoom = match(#"(?:magnify|zoom|بزرگنمایی|زوم)\s*(?:to |by )?(\d+(?:\.\d+)?)\s*(?:×|x)?"#)
        .first
      if any(["focus", "تمرکز"]) && focus == nil {
        throw Failure(prefix + "Write focus 75% 30% to choose a location from the top left.")
      }
      let heading = any(["heading", "headline", "عنوان"]) ? literal : nil
      let caption = any(["caption", "subtitle", "زیرنویس"]) ? literal : nil
      if literal != nil && heading == nil && caption == nil {
        throw Failure(prefix + "Use heading or caption before quoted text.")
      }
      let detail =
        !clear
        && (any(["screen detail", "product layout", "نمای جزئیات", "جزئیات صفحه"]) || focus != nil
          || zoom != nil || heading != nil)
      if clear { changes.append("Remove screen detail") }
      if detail { changes.append("Screen detail") }
      if caption != nil { changes.append("Replace shot caption") }
      if changes.isEmpty && global.isEmpty {
        throw Failure(
          prefix
            + "No local edit recognized. Try “Shot 2, 3 seconds, warm, fade” or review this request with a model."
        )
      }
      if !global.isEmpty { edits.append(global.joined(separator: " · ")) }
      if !changes.isEmpty { edits.append(scope + " · " + changes.joined(separator: " · ")) }
      for i in selected {
        let source = result.shots[i].source
        let clip = project.clips[source]
        if let seconds { result.shots[i].seconds = seconds }
        if let grade { result.shots[i].grade = grade }
        if let motion { result.shots[i].motion = motion }
        if let cut { result.shots[i].transition = cut }
        if let caption { result.shots[i].caption = caption }
        if let gain { result.shots[i].sourceGain = gain }
        if let speed { result.shots[i].speed = speed }
        if clear {
          result.shots[i].detail = nil
          result.shots[i].clearDetail = true
        }
        if detail {
          var value =
            result.shots[i].detail ?? clip.detail
            ?? ScreenDetail(
              heading: "Step \(source+1)",
              brand: String((project.brandName ?? project.name).prefix(90)))
          if let heading { value.heading = heading }
          if let pos = focus, let x = Double(pos[1]), let y = Double(pos[2]) {
            value.x = x / 100
            value.y = y / 100
          }
          if let factor = zoom, let z = Double(factor[1]) { value.magnification = z }
          guard value.valid else {
            throw Failure(
              prefix + "Use a short heading, coordinates from 0% to 100% and zoom from 1× to 8×.")
          }
          result.shots[i].detail = value
          result.shots[i].clearDetail = nil
        }
      }
    }
    result.summary = "On device · Review the recognized changes\n" + edits.joined(separator: "\n")
    let checked = try result.apply(project)
    for i in result.shots.indices {
      if abs(result.shots[i].seconds - checked.clips[i].seconds) > 0.01 {
        result.summary += "\nShot \(i+1) limited to available footage."
        result.shots[i].seconds = checked.clips[i].seconds
      }
    }
    if !project.cues.isEmpty {
      result.summary +=
        "\nTimed subtitles keep their original positions. Check them after changing timing."
    }
    return result
  }
}
