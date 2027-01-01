import Foundation

struct DeliveryRecipe: Codable, Equatable {
  enum Step: String, Codable, CaseIterable, Identifiable {
    case fit = "Caption margins"
    case duck = "Duck music"
    case brand = "Place logo"
    case beats = "Snap to beats"
    case pace = "Rhythmic cuts"
    case look = "Apply grade"
    case burn = "Burn captions"
    case plain = "Clean picture"
    case mute = "Mute source clips"
    case noMusic = "Omit music tracks"
    var id: String { rawValue }
    var detail: String {
      switch self {
      case .fit: return "Keep captions clear of typical social controls."
      case .duck: return "Lower music while a voice track plays."
      case .brand: return "Add the brand mark to the top left."
      case .beats: return "Use transients from the first analyzed music track."
      case .pace: return "Alternate crops on long shots without changing total time."
      case .look: return "Use a consistent base grade on every shot."
      case .burn: return "Include the current subtitles in the picture."
      case .plain: return "Keep the subtitles as a separate SRT."
      case .mute: return "Keep voice, music and effects on their own tracks."
      case .noMusic:
        return
          "Leave out separate music tracks. Keep speech, effects and sound embedded in source clips."
      }
    }
  }
  enum Outlet: String, Codable, CaseIterable, Identifiable {
    case current = "Current frame"
    case reels = "Instagram Reels"
    case tiktok = "TikTok"
    case shorts = "YouTube Shorts"
    case feed = "Instagram feed"
    case youtube = "YouTube"
    case square = "Square"
    case x = "X"
    var id: String { rawValue }
    var ratio: String? {
      switch self {
      case .current: return nil
      case .reels, .tiktok, .shorts: return "9:16"
      case .feed: return "4:5"
      case .youtube, .x: return "16:9"
      case .square: return "1:1"
      }
    }
  }
  struct Destination: Codable, Equatable {
    var outlet = Outlet.current
    var edge = 1080, fps = 30
    var valid: Bool { Self.sizes.contains(edge) && rates.contains(fps) }
    static let sizes = [360, 540, 720, 1080, 1440, 2160]
    var title: String { outlet.rawValue + " · \(edge)p · \(fps) fps" }
  }
  var schema = 1
  var name = "Social cut"
  var steps: [Step] = [.fit, .duck, .burn]
  var grade = "Original"
  var interval = 2.5
  var targets = [Destination(outlet: .reels)]
  var loop: Double?
  var valid: Bool {
    schema == 1 && !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
      && name.count <= 180 && !targets.isEmpty && targets.allSatisfy(\.valid)
      && Set(steps).count == steps.count && grades.contains(grade) && (0.75...60).contains(interval)
      && (loop == nil || (0.1...3.0).contains(loop ?? 0))
      && !(steps.contains(.burn) && steps.contains(.plain))
  }
  static var presets: [Self] {
    [
      Self(),
      Self(
        name: "Shorts with a loop", steps: [.pace, .fit, .burn],
        targets: [Destination(outlet: .shorts)], loop: 0.4),
      Self(
        name: "Landscape master & review", steps: [.plain, .duck],
        targets: [
          Destination(outlet: .youtube, edge: 2160, fps: 24),
          Destination(outlet: .youtube, edge: 540, fps: 24),
        ]),
      Self(
        name: "Social set", steps: [.fit, .duck, .burn],
        targets: [
          Destination(outlet: .reels), Destination(outlet: .feed), Destination(outlet: .youtube),
        ]),
    ]
  }
  func make(_ original: Project, target: Destination) throws -> Project {
    guard valid, target.valid, !original.clips.isEmpty else {
      throw Failure("Add footage and check the recipe, delivery sizes and captions.")
    }
    var p = original
    if let ratio = target.outlet.ratio {
      p.ratio = ratio
      p.destination = target.outlet.rawValue
    }
    p.fps = target.fps
    for step in steps {
      switch step {
      case .duck: p.duck = true
      case .burn: p.burn = true
      case .plain: p.burn = false
      case .mute: for i in p.clips.indices { p.clips[i].gain = 0 }
      case .noMusic: p.omitMusic()
      case .look: for i in p.clips.indices { p.clips[i].grade = grade }
      case .fit:
        let tall = p.ratio == "9:16"
        p.position = min(p.position, tall ? 0.665 : 0.76)
        p.textWidth = tall ? 0.7 : 0.83
        p.textCenter = tall ? 0.44 : 0.5
        p.fitCaptions(PlatformGuide.forOutput(p), addBacking: false)
      case .brand:
        guard let logo = p.logoAsset else {
          throw Failure("Choose a logo in Brand kits or remove Place logo.")
        }
        p.layers.append(
          Layer(
            asset: logo, duration: p.duration, x: 0.145, y: 0.165, endX: 0.145, endY: 0.165,
            size: 0.13, opacity: 0.94, fade: false))
      case .beats:
        guard let music = p.sounds.first(where: { $0.role == "Music" && !$0.beats.isEmpty }) else {
          throw Failure("Analyze a supplied music track before using Snap to beats.")
        }
        let grid = MediaCore.snap(
          p.clips.map(\.seconds), p.clips.map(\.maxDuration),
          music.beats.map { $0 + music.offset - music.trim })
        for i in p.clips.indices { p.clips[i].seconds = grid[i] }
      case .pace: p = try p.rhythmic(interval)
      }
    }
    if steps.contains(.beats) || steps.contains(.pace) { p.alignGeneratedSound() }
    if loop != nil && p.duration < 0.6 {
      throw Failure("A loop needs at least 0.6 seconds of picture.")
    }
    return try p.checked()
  }
  static func read(_ data: Data) throws -> Self {
    guard data.count < 2_000_000, let decoded = try? JSONDecoder().decode(Self.self, from: data),
      decoded.valid
    else { throw Failure("Unsupported recipe. Import a valid Argon workflow JSON.") }
    return decoded
  }
}
struct PerformanceSummary {
  var count = 0
  var views = 0.0, shares = 0.0, seconds = 0.0
  var average: Double { views == 0 ? 0 : seconds / views }
  var rate: Double { views == 0 ? 0 : shares * 100 / views }
  init(_ entries: [Metric]) {
    for m in entries where m.valid {
      count += 1
      views += Double(m.views)
      shares += Double(m.shares)
      seconds += Double(m.views) * m.seconds
    }
  }
}
extension Metric {
  var valid: Bool {
    !label.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && views > 0 && shares >= 0
      && seconds >= 0 && seconds <= 86_400
  }
  var percentage: Double { Double(shares) * 100 / Double(max(1, views)) }
  static func readCSV(_ text: String) throws -> [Self] {
    guard text.utf8.count < 10_000_000 else { throw Failure("Import files up to 10 MB.") }
    var rows = [[String]]()
    var row = [String]()
    var field = ""
    var quoted = false
    var closing = false
    func endField() {
      row.append(field.trimmingCharacters(in: .whitespaces))
      field = ""
      closing = false
    }
    func endRow() {
      endField()
      if row.contains(where: { !$0.isEmpty }) { rows.append(row) }
      row = []
    }
    var input = text.replacingOccurrences(of: "\u{FEFF}", with: "").replacingOccurrences(
      of: "\r\n", with: "\n"
    ).replacingOccurrences(of: "\r", with: "\n").makeIterator()
    while let c = input.next() {
      if quoted {
        if c == "\"" {
          quoted = false
          closing = true
        } else {
          field.append(c)
        }
      } else if c == "\"" && closing {
        quoted = true
        field.append(c)
        closing = false
      } else if c == "," {
        endField()
      } else if c == "\n" {
        endRow()
      } else if c == "\"" && field.isEmpty {
        quoted = true
      } else if closing && c.isWhitespace {
        continue
      } else if closing || c == "\"" {
        throw Failure("Unclosed or misplaced quote in CSV.")
      } else {
        field.append(c)
      }
    }
    guard !quoted else { throw Failure("Incomplete quoted field in CSV.") }
    endRow()
    guard rows.count > 1 else { throw Failure("Add a header row and at least one result.") }
    let header = rows.removeFirst().map { $0.lowercased().filter { $0.isLetter } }
    func column(_ choices: [String]) throws -> Int {
      guard let n = header.firstIndex(where: { choices.contains($0) }) else {
        throw Failure("The CSV needs label, views, shares and seconds columns.")
      }
      return n
    }
    let a = try column(["label", "title", "videotitle", "video", "version", "variant"])
    let b = try column(["views", "videoviews", "plays"])
    let c = try column(["shares", "videoshares"])
    let d = try column([
      "seconds", "averageseconds", "avgsec", "averageviewduration", "averagewatchtime",
      "averagewatchtimeseconds",
    ])
    func seconds(_ s: String) -> Double? {
      let pieces = s.components(separatedBy: ":").map { Double($0) }
      guard pieces.count <= 3, pieces.allSatisfy({ ($0 ?? -1) >= 0 }) else { return nil }
      return pieces.compactMap { $0 }.reduce(0) { $0 * 60 + $1 }
    }
    return try rows.enumerated().map { i, row -> Self in
      let error = Failure(
        "Check result row \(i+2). Views must be positive. Use seconds or mm:ss for average watch time."
      )
      guard row.count == header.count, let v = Int(row[b].replacingOccurrences(of: ",", with: "")),
        let s = Int(row[c].replacingOccurrences(of: ",", with: "")), let len = seconds(row[d])
      else { throw error }
      let item = Metric(label: row[a], views: v, shares: s, seconds: len)
      guard item.valid else { throw error }
      return item
    }
  }
  static func csv(_ data: [Metric]) -> String {
    var rows = ["label,views,shares,seconds"]
    for item in data {
      var label = item.label.trimmingCharacters(in: .whitespacesAndNewlines)
      if let ch = label.first, "=+-@".contains(ch) { label = "'" + label }
      rows.append(
        "\"\(label.replacingOccurrences(of:"\"",with:"\"\""))\",\(item.views),\(item.shares),\(number(item.seconds))"
      )
    }
    return rows.joined(separator: "\r\n") + "\r\n"
  }
}
